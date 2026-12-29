"""Offline CLI contract and adversarial inputs for the FX replay."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
GOOD = ROOT / "examples/autodiff.json"
BAD = ROOT / "examples/bad-gradient.json"


def run(code, *args):
    p = subprocess.run([sys.executable, ROOT / "scripts/autodiff.py", *args],
                       text=True, capture_output=True)
    if p.returncode != code:
        raise AssertionError((p.returncode, p.stdout, p.stderr))
    return p


class Replay(unittest.TestCase):
    def test_observations(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "Proof.lean"
            a = json.loads(run(0, GOOD, "--write", path).stdout)
            self.assertEqual(a["expected_grad"], [47, -29])
            self.assertEqual(a, json.loads(run(0, GOOD, "--verify", path).stdout))
            self.assertIn("certificate mismatch", run(2, BAD, "--verify", path).stderr)
            other = Path(d) / "Other.lean"
            b = json.loads(run(1, BAD, "--write", other).stdout)
            self.assertEqual(a["value"], b["value"])
            self.assertEqual(b["observed"], [5, -29])
            self.assertEqual(b, json.loads(run(1, BAD, "--verify", other).stdout))
            temp = Path(d) / "case.json"
            temp.write_bytes(GOOD.read_bytes() + b"\n")
            self.assertIn("certificate mismatch", run(2, temp, "--verify", path).stderr)
            path.write_bytes(path.read_bytes() + b'\n#eval IO.println "injected"\n')
            p = run(2, GOOD, "--verify", path)
            self.assertIn("certificate mismatch", p.stderr)
            self.assertNotIn("injected", p.stderr + p.stdout)

    def test_fields(self):
        c = json.loads(GOOD.read_bytes())
        with tempfile.TemporaryDirectory() as d:
            temp = Path(d) / "case.json"
            for field, value in [("initial", [0, 7]), ("ops", [["add", 0, 1]] * 3),
                                 ("value", 42), ("output", 0), ("inputs", [4, -2]), ("seed", 3)]:
                temp.write_text(json.dumps(dict(c, **{field: value})))
                run(1, temp)
            for changes in [dict(seed=True), dict(output=-1), dict(ops=[["mul", 0, 2]]),
                            dict(ops=[["div", 1, 0]]), dict(extra=3), dict(initial=[]),
                            dict(ops=[["add", i, i] for i in range(1, 8)])]:
                temp.write_text(json.dumps({**c, **changes}))
                run(2, temp)
            temp.write_text('{"value":5,' + json.dumps(c)[1:])
            run(2, temp)
            temp.write_text(json.dumps(dict(c, seed=0, observed=c["initial"])))
            run(0, temp)


if __name__ == "__main__":
    unittest.main()
