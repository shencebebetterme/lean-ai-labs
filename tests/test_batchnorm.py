"""Offline BatchNorm certificate, shape, mutation and chunk-boundary checks."""
import copy
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SAMPLES = ROOT / "examples/batchnorm"
sys.path.insert(0, str(ROOT / "scripts"))
from batchnorm import certificate, parse


def run(code, *args):
    p = subprocess.run([sys.executable, "-S", ROOT / "scripts/batchnorm.py", *args],
                       text=True, capture_output=True, timeout=135)
    if p.returncode != code:
        raise AssertionError((args, p.returncode, p.stdout, p.stderr))
    return p.stderr if code == 2 else json.loads(p.stdout)


def kernel_batch(cases):
    """Combine freshly issued sources under distinct namespaces to amortize startup."""
    header = "import MiniAutodiff.BatchNorm"
    source = [header]
    for i, (record, accepted) in enumerate(cases):
        proof, report = certificate(json.dumps(record).encode())
        directive, body = proof.decode().split("\n", 1)
        theorem = "theorem result : Result sample" if accepted else "theorem notResult : ¬ Result sample"
        if directive != header or report["accepted"] is not accepted or theorem not in body:
            raise AssertionError((i, record, report))
        source.append(f"namespace Case{i}\n{body}end Case{i}")
    subprocess.run(["lake", "env", "lean", "--trust=0", "-s64000", "-DwarningAsError=true", "--stdin"],
                   cwd=ROOT, input="\n".join(source).encode(), check=True, timeout=150)


def data(name):
    return json.loads((SAMPLES / (name + ".json")).read_bytes())


def edits(value):
    """Increment exactly one numeric cell. For null momentum use fixed zero."""
    if isinstance(value, (dict, list)):
        for k in (value if isinstance(value, dict) else range(len(value))):
            for changed in edits(value[k]):
                fresh = value.copy()
                fresh[k] = changed
                yield fresh
    elif type(value) is int:
        yield value + 1
    elif value is None:
        yield 0


def partitions(xs):
    for mask in range(1 << (len(xs) - 1)):
        chunks = [[xs[0]]]
        for i, x in enumerate(xs[1:]):
            if (mask >> i) & 1:
                chunks.append([])
            chunks[-1].append(x)
        yield chunks


class Replay(unittest.TestCase):
    def test_three_records(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            proofs = {}
            for name, steps, chunks, training, code in (
                    ("direct", 4, 9, 14, 0), ("cumulative", 3, 6, 10, 0), ("checkpoint", 4, 9, 14, 1)):
                src = SAMPLES / (name + ".json")
                proof = proofs[src] = folder / (name + ".lean")
                report = run(code, src, "--write", proof)
                self.assertEqual(run(code, src, "--verify", proof), report)
                self.assertEqual(report, dict(
                    accepted=not code, steps=steps, chunks=chunks, training=training, evaluation=4,
                    expected_batches=4, observed_batches=4 + 4*code,
                    errors=dict(buffer=12*code, evaluation=4*code, freeze=0, training=0),
                    first=dict(field="num_batches_tracked", step=1, expected=1, observed=2) if code else None))
                self.assertIn(hashlib.sha256(src.read_bytes()).hexdigest(), proof.read_text())
                if code:
                    self.assertEqual(run(code, src), report)
                    self.assertIn("theorem countMismatch", proof.read_text())
                alt, replacement = folder / src.name, folder / ("Alt" + proof.name)
                alt.write_bytes(src.read_bytes() + b"\n")
                self.assertEqual(run(code, alt, "--write", replacement), report)
                self.assertEqual(run(code, alt, "--verify", replacement), report)
                self.assertNotEqual(proof.read_bytes(), replacement.read_bytes())
                for path, stale in [(alt, proof), (src, replacement)]:
                    self.assertIn("certificate mismatch", run(2, path, "--verify", stale))
                marker = folder / "executed"
                replacement.write_bytes(proof.read_bytes() + f'\n#eval IO.FS.writeFile "{marker}" "x"\n'.encode())
                self.assertIn("certificate mismatch", run(2, src, "--verify", replacement))
                self.assertFalse(marker.exists())
                replacement.write_bytes(proof.read_bytes()[:-1])
                self.assertIn("certificate mismatch", run(2, src, "--verify", replacement))
            for src, correct in proofs.items():
                for wrong in proofs.values():
                    if correct != wrong:
                        self.assertIn("certificate mismatch", run(2, src, "--verify", wrong))

    def test_checkpoint_and_bias(self):
        direct, doubled = data("direct"), data("checkpoint")
        self.assertEqual(direct["initial"], doubled["initial"])
        self.assertEqual(direct["momentum"], doubled["momentum"])
        self.assertEqual(direct["probe"], doubled["probe"])
        for i, (a, b) in enumerate(zip(direct["steps"], doubled["steps"], strict=True), 1):
            self.assertEqual(a["chunks"], b["chunks"])
            self.assertEqual(a["training"], b["training"])
            self.assertEqual(b["after"]["num_batches_tracked"], 2*i)
        self.assertTrue(all(a != b for a, b in zip(direct["evaluation"], doubled["evaluation"])))
        # Using n instead of n-1 in the first buffer update leaves every output
        # and the final state intact. Each prefix is a separate obligation.
        direct["steps"][0]["after"]["running_var"] = 5 * 65536
        kernel_batch([(direct, False)])
        _, report = certificate(json.dumps(direct).encode())
        self.assertEqual(report["first"], dict(step=1, field="running_var", expected=425984, observed=327680))
        self.assertEqual(report["errors"], dict(training=0, buffer=1, freeze=0, evaluation=0))

    def test_all_coordinates_and_cuts(self):
        changes, cuts = [], []
        for name in ("direct", "cumulative"):
            good = data(name)
            changes.extend((bad, False) for bad in edits(good))
            for i, frame in enumerate(good["steps"]):
                for parts in partitions(sum(frame["chunks"], [])):
                    if parts != frame["chunks"]:
                        new = copy.deepcopy(good)
                        new["steps"][i]["chunks"] = parts
                        cuts.append((new, True))
        self.assertEqual((len(changes), len(cuts)), (99, 45))
        kernel_batch(changes)
        kernel_batch(cuts)

    def test_limits(self):
        # At zero momentum only the batch counter moves. Exercise the maximum
        # number of batches, rows, separate chunks and evaluation probes.
        r = data("direct")
        r.update(momentum=0, probe=[0]*16, evaluation=[0]*16, steps=[])
        for step in range(1, 7):
            state = dict(r["initial"], num_batches_tracked=step)
            r["steps"].append(dict(chunks=[[-8192]]*16, training=[0]*16, after=state))
        r["frozen"] = state
        kernel_batch([(r, True)])
        r["steps"][-1]["training"][-1] = 1
        kernel_batch([(r, False)])

    def test_malformed(self):
        good = data("direct")
        first = good["steps"][0]
        for patch in (dict(schema=False), dict(extra=1), dict(steps=[]), dict(steps=[first]*7),
                      dict(momentum=True), dict(momentum=65537), dict(probe=[1.0]*4),
                      dict(probe=[8193]*4), dict(evaluation=[0]), dict(evaluation=[2**53+1]*4),
                      dict(initial=dict(good["initial"], running_var=-1)),
                      dict(frozen=dict(good["frozen"], num_batches_tracked=False)),
                      *(dict(steps=[dict(first, **s)]) for s in (
                          dict(chunks=[[0]], training=[0]), dict(chunks=[[], [0]*4]),
                          dict(chunks=[[1]*17]), dict(training=["#eval 1"]*4),
                          dict(training=[False]*4), dict(training=[1]*3), dict(after={})))):
            with self.assertRaises(ValueError):
                parse(json.dumps({**good, **patch}).encode())
        with tempfile.TemporaryDirectory() as tmp:
            src, proof = Path(tmp) / "bad.json", Path(tmp) / "Bad.lean"
            for raw in (b"\xff", b" " * 16385, b'{"momentum":0,' + json.dumps(good).encode()[1:],
                        json.dumps({**good, "momentum": float("nan")}).encode()):
                src.write_bytes(raw)
                run(2, src, "--write", proof)
                self.assertFalse(proof.exists())


if __name__ == "__main__":
    unittest.main()
