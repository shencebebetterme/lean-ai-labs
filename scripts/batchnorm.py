#!/usr/bin/env python3
"""Replay a logical BatchNorm1d training history and its evaluation probes."""
from fractions import Fraction
import hashlib
import json
from math import isqrt
import sys

from autodiff import replay_cli, require, unique
from experiments import fields, num

TICKS = 65536
EPSILON = Fraction(1, 100000)
STATE = ("num_batches_tracked", "running_mean", "running_var")


def vector(xs, name, length=None):
    require(type(xs) is list and 1 <= len(xs) <= 16, f"bad {name} length")
    if length is not None:
        require(len(xs) == length, f"bad {name} width")
    limit = 8192 if length is None else 2**53
    for x in xs:
        num(x, -limit, limit)


def state(s):
    fields(s, *STATE)
    num(s["num_batches_tracked"], 0, 2**31 - 1)
    num(s["running_mean"], -(2**53), 2**53)
    num(s["running_var"], 0, 2**53)


def parse(raw):
    require(len(raw) <= 16384, "capture exceeds 16 KiB")
    c = json.loads(raw.decode("utf8"), object_pairs_hook=unique)
    fields(c, "schema", "momentum", "initial", "steps", "probe", "evaluation", "frozen")
    require(c["schema"] == "batchnorm1d-f64-cpu-q16-v1", "unknown schema")
    if c["momentum"] is not None:
        num(c["momentum"], 0, TICKS)
    state(c["initial"])
    state(c["frozen"])
    vector(c["probe"], "probe")
    vector(c["evaluation"], "evaluation", len(c["probe"]))
    require(type(c["steps"]) is list and 1 <= len(c["steps"]) <= 6, "bad step count")
    for step in c["steps"]:
        fields(step, "chunks", "training", "after")
        chunks = step["chunks"]
        require(type(chunks) is list and 1 <= len(chunks) <= 16, "bad chunk count")
        for xs in chunks:
            vector(xs, "chunk")
        n = sum(map(len, chunks))
        require(2 <= n <= 16, "need 2 to 16 rows per logical batch")
        vector(step["training"], "training", n)
        state(step["after"])
    return c


def normalize(x, mean, variance):
    """Compare the squared target with the squared midpoint using rationals."""
    squared = ((x - mean) * TICKS)**2 / (variance + EPSILON)
    lower = isqrt(squared.numerator // squared.denominator)
    side = 4 * squared - (2 * lower + 1)**2
    if side == 0:
        return "half_tick_tie"
    value = lower + int(side > 0)
    return -value if x < mean else value


def predict(c):
    """Compute the ideal history without feeding observed states back into it."""
    errors = dict(training=0, buffer=0, evaluation=0, freeze=0)
    first = None

    def compare(group, step, field, observed, expected):
        nonlocal first
        if observed != expected:
            errors[group] += 1
            if first is None:
                if isinstance(expected, Fraction):
                    expected = int(expected) if expected.denominator == 1 else str(expected)
                first = dict(step=step, field=field, observed=observed, expected=expected)

    prev = c["initial"]
    count = prev["num_batches_tracked"]
    mean = Fraction(prev["running_mean"], TICKS)
    variance = Fraction(prev["running_var"], TICKS)
    training = 0
    for step, frame in enumerate(c["steps"], 1):
        xs = [x for part in frame["chunks"] for x in part]
        training += len(xs)
        avg = Fraction(sum(xs), len(xs))
        deviations = sum((x - avg)**2 for x in xs)
        for i, (x, y) in enumerate(zip(xs, frame["training"])):
            compare("training", step, f"training[{i}]", y, normalize(x, avg, deviations / len(xs)))
        count += 1
        w = Fraction(1, count) if c["momentum"] is None else Fraction(c["momentum"], TICKS)
        mean += w * (avg - mean)
        variance += w * (deviations / (len(xs) - 1) - variance)
        prev = frame["after"]
        for field, expected in zip(STATE, [count, mean * TICKS, variance * TICKS]):
            compare("buffer", step, field, prev[field], expected)
    for field in STATE:
        compare("freeze", "eval", field, c["frozen"][field], prev[field])
    for i, (x, y) in enumerate(zip(c["probe"], c["evaluation"])):
        compare("evaluation", "eval", f"evaluation[{i}]", y, normalize(x, mean, variance))
    return dict(accepted=first is None, first=first, errors=errors, steps=len(c["steps"]),
                chunks=sum(len(s["chunks"]) for s in c["steps"]), training=training,
                evaluation=len(c["evaluation"]), expected_batches=count,
                observed_batches=c["frozen"]["num_batches_tracked"])


def literal(s):
    return "⟨" + ", ".join(str(s[k]) for k in STATE) + "⟩"


def certificate(raw):
    c = parse(raw)
    report = predict(c)
    m = "none" if c["momentum"] is None else f"some {c['momentum']}"
    frames = ",\n    ".join(f"⟨{s['chunks']}, {s['training']}, {literal(s['after'])}⟩"
                             for s in c["steps"])
    if report["accepted"]:
        claim = ("theorem checked : Matches sample := by decide +kernel\n"
                 "theorem result : Result sample := sound checked")
    else:
        claim = "theorem rejected : ¬ Matches sample := by decide +kernel"
        if report["observed_batches"] != report["expected_batches"]:
            claim += """
theorem countMismatch :
    sample.frozen.batches ≠ sample.initial.batches + sample.steps.length := by decide +kernel
theorem notResult : ¬ Result sample := fun h => countMismatch h.count"""
        else:
            claim += """
theorem withinDomain : Admissible sample := by decide +kernel
theorem notResult : ¬ Result sample := fun h => rejected (complete withinDomain h)"""
    source = f"""import MiniAutodiff.BatchNorm
-- input-sha256 {hashlib.sha256(raw).hexdigest()}
namespace BatchReplay
open MiniAutodiff.BatchNorm
set_option maxRecDepth 32768
set_option maxHeartbeats 8000000
def sample : Record := {{
  momentum := {m}
  initial := {literal(c['initial'])}
  steps := [
    {frames}]
  probe := {c['probe']}
  evaluation := {c['evaluation']}
  frozen := {literal(c['frozen'])}
}}
{claim}
end BatchReplay
"""
    return source.encode(), report


if __name__ == "__main__":
    sys.exit(replay_cli(certificate, __doc__))
