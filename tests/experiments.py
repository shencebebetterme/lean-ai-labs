"""Offline replay including source binding, delayed errors and valid new data."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SAMPLES = ROOT / "examples/observations"
# Counts and first failure determined separately from the CLI.
EXPECTED = {
    "MiniGPU": (512, 504, [1, 0], 16, 4),
    "MiniTensor": (4, 2, [0, 1], -3, 5),
    "MiniFloat": (98, 8, ["positive", 2], 0, 1),
    "MiniCompiler": (256, 64, [-127], -63, -64),
    "MiniCollectives": (36, 18, ["token", 1, 0], 2, 3),
    "MiniAttention": (9, 2, ["joined", 1], 5, 8),
    "MiniKVCache": (7, 4, ["table", 0], 1, 0),
}


def run(code, *args):
    proc = subprocess.run([sys.executable, "-S", ROOT / "scripts/experiments.py", *args],
                          text=True, capture_output=True, timeout=135)
    if proc.returncode != code:
        raise AssertionError((args, proc.returncode, proc.stdout, proc.stderr))
    return proc.stderr if code == 2 else json.loads(proc.stdout)


def data(lab):
    return json.loads((SAMPLES / (lab + ".json")).read_bytes())


class Replay(unittest.TestCase):
    def test_all(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            stale = folder / "stale.json"
            for lab, (count, diff, at, ref, got) in EXPECTED.items():
                for bad in (0, 1):
                    name = lab + ("-bad" if bad else "")
                    src = SAMPLES / (name + ".json")
                    proof = folder / (name + ".lean")
                    expected = dict(lab=lab, accepted=not bad, checks=count, differences=bad*diff,
                                    first=dict(at=at, expected=ref, observed=got) if bad else None)
                    self.assertEqual(expected, run(bad, src, "--write", proof))
                    self.assertEqual(expected, run(bad, src, "--verify", proof))
                    self.assertIn("¬ Matches sample" if bad else "Spec sample := sound checked",
                                  proof.read_text())
                    stale.write_bytes(src.read_bytes() + b"\n")
                    self.assertIn("certificate mismatch", run(2, stale, "--verify", proof))
                    marker = folder / "marker"
                    with proof.open("a") as stream:
                        stream.write(f'\n#eval IO.FS.writeFile "{marker}" "executed"\n')
                    self.assertIn("certificate mismatch", run(2, src, "--verify", proof))
                    self.assertFalse(marker.exists())

    def test_malformed(self):
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp) / "case.json"
            ring = data("MiniCollectives")
            for change in (dict(lab=['MiniGPU']), dict(lab="import Lean"), dict(extra=1),
                           dict(schema=None), dict(data={**ring["data"], "inputs": [1, 2, 3]})):
                src.write_text(json.dumps({**ring, **change}))
                run(2, src)
            src.write_text('{"lab":"MiniCollectives",' + json.dumps(ring)[1:])
            self.assertIn("duplicate field", run(2, src))
            src.write_bytes(json.dumps(ring).encode() + b" " * 16385)
            self.assertIn("16 KiB", run(2, src))
            for lab, key, value in [
                    ("MiniAttention", "second", [[3, 4, True]]),
                    ("MiniAttention", "b", [-1, 0, 0]),
                    ("MiniKVCache", "write", [2, 0, -9, 1]),
                    ("MiniTensor", "storage", [False] * 7),
                    ("MiniFloat", "negative", [16] * 49),
                    ("MiniCompiler", "observed", [0] * 255),
                    ("MiniGPU", "planes", [2**512] * 9)]:
                x = data(lab)
                x["data"][key] = value
                src.write_text(json.dumps(x))
                run(2, src)

    def test_recomputed(self):
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp) / "case.json"

            def check(c, code):
                src.write_text(json.dumps(c))
                return run(code, src)

            # Last probe, last bit. Same first 4,607 observations.
            tile = data("MiniGPU")
            tile["data"]["planes"][-1] ^= 1 << 511
            self.assertEqual(check(tile, 1)["first"]["at"], [127, 3])
            ring = data("MiniCollectives")
            ring["data"]["reference"][3] = 9
            self.assertEqual(check(ring, 1)["first"]["at"], ["reference", 3])
            attn = data("MiniAttention")
            attn["data"].update(first=[], second=[[1, 6, False]],
                                a=[0]*3, b=[0]*3, joined=[0]*3)
            check(attn, 0)
            attn["data"]["a"][2] = 1
            check(attn, 1)
            # In-place update of an unshared page must work. An aliased page
            # without an available spare must fail even for an idempotent write.
            kv = data("MiniKVCache")
            kv["data"].update(before={"table": [0, 1], "pool": [[1, 2], [3, 4]]},
                              write=[1, 0, -8, 0],
                              after={"table": [0, 1], "pool": [[1, 2], [-8, 4]]})
            check(kv, 0)
            kv = data("MiniKVCache")
            kv["data"].update(after=kv["data"]["before"], write=[0, 0, 11, 0])
            self.assertEqual(check(kv, 1)["first"]["at"], ["available", 0])
            view = data("MiniTensor")
            view["data"]["storage"][1] = 42
            check(view, 1)
            view["data"]["output"][0][0] = 42
            check(view, 0)
            fp4 = data("MiniFloat")
            fp4["data"]["negative"][0] = 0
            check(fp4, 1)


if __name__ == "__main__":
    unittest.main()
