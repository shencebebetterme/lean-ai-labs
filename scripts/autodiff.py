#!/usr/bin/env python3
"""Replay a scalar PyTorch FX capture using the Lean kernel."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def require(test, message):
    if not test:
        raise ValueError(message)


def unique(pairs):
    result = {}
    for name, value in pairs:
        require(name not in result, "duplicate field")
        result[name] = value
    return result


def integer(n):
    return type(n) is int and abs(n) <= 2**53


def parse(raw):
    require(len(raw) <= 16384, "capture exceeds 16 KiB")
    c = json.loads(raw.decode("utf8"), object_pairs_hook=unique)
    vectors = ("inputs", "initial", "observed")
    require(type(c) is dict and set(c) == {"format", *vectors, "ops", "output", "seed", "value"}
            and c["format"] == "fx-scalar-f64-cpu-v1", "unknown capture schema")
    for key in vectors:
        require(type(c[key]) is list and 1 <= len(c[key]) <= 4 and all(map(integer, c[key])),
                f"bad {key}")
    n = len(c["inputs"])
    require(len(c["initial"]) == len(c["observed"]) == n, "gradient width")
    require(integer(c["seed"]) and integer(c["value"]), "bad scalar")
    require(type(c["ops"]) is list and len(c["ops"]) <= 16, "too many operations")
    sizes = [1] * n
    for op in c["ops"]:
        require(type(op) is list and len(op) == 3 and op[0] in ("add", "mul"),
                "unsupported operation")
        _, a, b = op
        require(all(integer(i) and 0 <= i < len(sizes) for i in (a, b)), "bad operand")
        sizes.append(1 + sizes[a] + sizes[b])
        require(sizes[-1] <= 63, "expanded expression exceeds 63 nodes")
    require(integer(c["output"]) and 0 <= c["output"] < len(sizes), "bad output")
    return c


def predict(c):
    """Forward dual numbers choose the expected verdict independently of Lean's back pass."""
    values = list(c["inputs"])
    n = len(values)
    tangent = [[int(i == j) for j in range(n)] for i in range(n)]
    for op, a, b in c["ops"]:
        u, v = values[a], values[b]
        values.append(u + v if op == "add" else u * v)
        tangent.append([p + q if op == "add" else p * v + u * q
                        for p, q in zip(tangent[a], tangent[b])])
    i = c["output"]
    return values[i], [g + c["seed"] * d for g, d in zip(c["initial"], tangent[i])]


def certificate(raw):
    c = parse(raw)
    v, g = predict(c)
    verdict = (v, g) == (c["value"], c["observed"])
    ops = ", ".join(f".{op} {a} {b}" for op, a, b in c["ops"])
    conclusion = ("theorem valid : Accurate c := (check_iff c).mp replay" if verdict else
                  "theorem invalid : ¬ Accurate c := fun h => by\n"
                  "  have he := (check_iff c).mpr h\n  rw [replay] at he\n  contradiction")
    source = f"""import MiniAutodiff.Capture
-- input-sha256 {hashlib.sha256(raw).hexdigest()}
namespace Recorded
open MiniAutodiff.Capture
def c : Record := {{
  inputs := {c['inputs']}
  initial := {c['initial']}
  ops := [{ops}]
  output := {c['output']}
  seed := {c['seed']}
  value := {c['value']}
  observed := {c['observed']}
}}
theorem replay : check c = {str(verdict).lower()} := by decide +kernel
{conclusion}
end Recorded
"""
    return source.encode(), {"accepted": verdict, "expected_value": v, "expected_grad": g,
                             "value": c["value"], "observed": c["observed"]}


def replay_cli(builder, description):
    cli = argparse.ArgumentParser(description=description)
    cli.add_argument("capture", type=Path)
    action = cli.add_mutually_exclusive_group()
    action.add_argument("--write", type=Path)
    action.add_argument("--verify", type=Path)
    args = cli.parse_args()
    try:
        with args.capture.open("rb") as inp:
            source, report = builder(inp.read(16385))
        if args.verify:
            with args.verify.open("rb") as inp:
                require(inp.read(len(source) + 1) == source, "certificate mismatch")
        # Only typed, regenerated literals reach Lean.
        subprocess.run(["lake", "env", "lean", "--trust=0", "-s64000",
                        "-DwarningAsError=true", "--stdin"],
                       cwd=ROOT, input=source, stdout=sys.stderr, check=True, timeout=120,
                       env=dict(os.environ, LEAN_NUM_THREADS="4"))
        if args.write:
            with args.write.open("xb") as out:
                out.write(source)
        print(json.dumps(report, sort_keys=True))
        return int(not report["accepted"])
    except (OSError, ValueError, RecursionError, subprocess.SubprocessError) as exc:
        print(exc, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(replay_cli(certificate, __doc__))
