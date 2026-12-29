#!/usr/bin/env python3
"""Check a small CPU observation and replay its typed Lean evidence."""
import hashlib
import json
import sys

from autodiff import require, unique, replay_cli

SCHEMA = "lean-ai-labs/cpu-v1"


def fields(obj, *names):
    require(type(obj) is dict and set(obj) == set(names), "wrong fields")


def num(x, lo=-65536, hi=65535):
    require(type(x) is int and lo <= x <= hi, f"expected integer in [{lo}, {hi}]")
    return x


def seq(x, n, elem=num):
    require(type(x) is list and len(x) == n, f"expected list of length {n}")
    return [elem(v) for v in x]


def grid(x, n, m):
    return seq(x, n, lambda row: seq(row, m))


def vec(xs):
    return "#v[" + ", ".join(vec(x) if type(x) is list else str(x) for x in xs) + "]"


def triple(xs):
    return "⟨" + ", ".join(str(x) for x in xs) + "⟩"


class Comparison:
    def __init__(self):
        self.count = 0
        self.faults = 0
        self.first = None

    def point(self, key, obs, expected):
        self.count += 1
        if obs != expected:
            self.faults += 1
            if self.first is None:
                self.first = dict(at=key, expected=expected, observed=obs)


def tile(data, cmp):
    fields(data, "planes")
    planes = seq(data["planes"], 9, lambda x: num(x, 0, 2**512 - 1))
    for i in range(128):
        for j in range(4):
            k = i * 4 + j
            # Each logical position supplies nine bits of one physical address.
            addr = sum(((plane >> k) & 1) << b for b, plane in enumerate(planes))
            cmp.point([i, j], addr, ((i % 32) * 4 + i // 32) * 4 + j)
    return triple([vec(planes)])


def tensor(data, cmp):
    fields(data, "storage", "output")
    src = seq(data["storage"], 7)
    obs = grid(data["output"], 2, 2)
    for i, row in enumerate(obs):
        for j, v in enumerate(row):
            cmp.point([i, j], v, src[1 + 3*j + i])
    return triple([vec(src), vec(obs)])


def fp4(data, cmp):
    fields(data, "positive", "negative")
    ticks = (0, 4, 8, 12, 16, 24, 32, 48)
    rows = []
    for sign, name in enumerate(("positive", "negative")):
        row = seq(data[name], 49, lambda x: num(x, 0, 15))
        rows.append(vec(row))
        for i, value in enumerate(row):
            code = min(range(8), key=lambda j: (abs(ticks[j] - i), j % 2))
            cmp.point([name, i], value, 8*sign + code)
    return triple(rows)


def compiler(data, cmp):
    fields(data, "observed")
    observed = seq(data["observed"], 256)
    for x, value in enumerate(observed, -128):
        cmp.point([x], value, (1 if x >= 0 else -1) * (abs(x) // 2))
    return triple([vec(observed)])


def ring(data, cmp):
    fields(data, "inputs", "tokens", "totals", "reference")
    src = seq(data["inputs"], 4)
    tokens = grid(data["tokens"], 4, 4)
    totals = grid(data["totals"], 4, 4)
    reference = seq(data["reference"], 4)
    for k in range(4):
        for rank in range(4):
            cmp.point(["token", k, rank], tokens[k][rank], src[(rank+k) % 4])
            cmp.point(["total", k, rank], totals[k][rank], sum((src+src)[rank:rank+k+1]))
    for rank in range(4):
        cmp.point(["reference", rank], reference[rank], sum(src))
    return triple(map(vec, (src, tokens, totals, reference)))


def attention(data, cmp):
    fields(data, "cap", "first", "second", "a", "b", "joined")
    cap = num(data["cap"], 0, 12)

    def chunk(xs):
        require(type(xs) is list and len(xs) <= 16, "chunk width")
        tokens = []
        for x in xs:
            require(type(x) is list and len(x) == 3 and type(x[2]) is bool, "bad token")
            tokens.append(triple([num(x[0], 0, cap), num(x[1]), str(x[2]).lower()]))
        return "[" + ", ".join(tokens) + "]"

    first, second = data["first"], data["second"]
    out = [cap, chunk(first), chunk(second)]
    for name, part in (("a", first), ("b", second), ("joined", first + second)):
        # Evaluate each part in one pass over its live tokens. In particular,
        # no division or chunk-merge algorithm is used for the joined state.
        live = [(s, v) for s, v, keep in part if keep]
        peak = max((s for s, _ in live), default=0)
        weights = [(1 << (cap - peak + s), v) for s, v in live]
        expected = [peak, sum(w for w, _ in weights), sum(w*v for w, v in weights)]
        row = seq(data[name], 3, lambda x: num(x, -(2**40), 2**40))
        num(row[0], 0, cap)
        for j, v in enumerate(row):
            cmp.point([name, j], v, expected[j])
        out.append(triple(row))
    return triple(out)


def pages(data, cmp):
    fields(data, "before", "write", "after")

    def bit(x):
        return num(x, 0, 1)

    def snapshot(x):
        fields(x, "table", "pool")
        table = seq(x["table"], 2, bit)
        pool = grid(x["pool"], 2, 2)
        return table, pool, triple([vec(table), vec(pool)])

    table, pool, pre = snapshot(data["before"])
    observed, rows, post = snapshot(data["after"])
    owner, lane, value, spare = seq(data["write"], 4)
    bit(owner)
    bit(lane)
    bit(spare)
    current, other = table[owner], table[1-owner]
    dst = spare if current == other else current
    cmp.point(["available", dst], dst != other, True)
    table[owner] = dst
    pool[dst] = pool[current].copy()
    pool[dst][lane] = value
    for i in range(2):
        cmp.point(["table", i], observed[i], table[i])
        for j in range(2):
            cmp.point(["pool", i, j], rows[i][j], pool[i][j])
    return triple([pre, triple(data["write"]), post])


LABS = dict(MiniGPU=tile, MiniTensor=tensor, MiniFloat=fp4, MiniCompiler=compiler,
            MiniCollectives=ring, MiniAttention=attention, MiniKVCache=pages)


def certificate(raw):
    require(len(raw) <= 16384, "capture exceeds 16 KiB")
    c = json.loads(raw.decode("utf8"), object_pairs_hook=unique)
    fields(c, "schema", "lab", "data")
    lab = c["lab"]
    require(c["schema"] == SCHEMA and type(lab) is str and lab in LABS, "unknown capture")
    cmp = Comparison()
    sample = LABS[lab](c["data"], cmp)
    valid = cmp.faults == 0
    result = ("theorem checked : Matches sample := by decide +kernel\n"
              "theorem conclusion : Spec sample := sound checked" if valid else
              "theorem rejected : ¬ Matches sample := by decide +kernel")
    source = f"""import {lab}.Capture
-- input-sha256 {hashlib.sha256(raw).hexdigest()}
namespace Observed
open {lab}.Capture
set_option maxRecDepth 32768
set_option maxHeartbeats 8000000
def sample : Record := {sample}
{result}
end Observed
"""
    return source.encode(), dict(lab=lab, accepted=valid, checks=cmp.count,
                                 differences=cmp.faults, first=cmp.first)


if __name__ == "__main__":
    sys.exit(replay_cli(certificate, __doc__))
