"""Regenerate two FX captures and compare the full MiniAutodiff sample grid to autograd."""
import argparse
import json
import operator
from pathlib import Path
import subprocess

import torch

ROOT = Path(__file__).resolve().parents[1]


def polynomial(x, y):
    xy = x * y
    return xy + x * xy


def extract(gm):
    slots, ops = {}, []
    for node in gm.graph.nodes:
        if node.op == "placeholder":
            assert not ops
        elif node.op == "call_function":
            assert not node.kwargs and len(node.args) == 2
            op = {operator.add: "add", operator.mul: "mul"}[node.target]
            ops.append([op, *(slots[arg] for arg in node.args)])
        elif node.op == "output":
            return ops, slots[node.args[0]]
        else:
            raise ValueError(node.op)
        slots[node] = len(slots)
    raise ValueError("no output")


def scalar(n):
    return torch.tensor(n, dtype=torch.float64, device="cpu")


def exact(x):
    n = int(x.item())
    assert abs(n) <= 2**53 and x.item() == n
    return n


def capture(gm, ops, output, inputs, seed, initial, faulty=False):
    leaves = [scalar(i).requires_grad_() for i in inputs]
    for x, g in zip(leaves, initial):
        x.grad = scalar(g)
    if faulty:
        leaves[0].register_hook(torch.zeros_like)
    y = gm(*leaves)
    c = dict(format="fx-scalar-f64-cpu-v1", ops=ops, output=output, inputs=list(map(exact, leaves)),
             initial=[exact(x.grad) for x in leaves], seed=seed, value=exact(y))
    y.backward(scalar(seed))
    return dict(c, observed=[exact(x.grad) for x in leaves])


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    action = cli.add_mutually_exclusive_group()
    action.add_argument("--out", type=Path, help="export fresh observations")
    action.add_argument("--write", action="store_true", help="update saved captures")
    args = cli.parse_args()
    if not __debug__:
        raise RuntimeError("FX comparison requires Python assertions")
    if args.out:
        args.out.mkdir(parents=True, exist_ok=True)
    gm = torch.fx.symbolic_trace(polynomial)
    graph = extract(gm)
    records = [capture(gm, *graph, [3, -2], -3, [5, 7], fault) for fault in (False, True)]
    assert records[0]["value"] == records[1]["value"]
    assert records[0]["observed"] != records[1]["observed"]
    for name, c in zip(("autodiff", "bad-gradient"), records):
        path = ROOT / "examples" / (name + ".json")
        raw = (json.dumps(c, indent=2) + "\n").encode()
        if args.out:
            with (args.out / path.name).open("xb") as f:
                f.write(raw)
        if args.write:
            path.write_bytes(raw)
        assert path.read_bytes() == raw, path
    [lesson] = json.loads(subprocess.check_output(
        [ROOT / ".lake/build/bin/academy", "MiniAutodiff", "--samples"]))
    rows = lesson["rows"]
    assert len(rows) == 169
    assert {(r[0], r[1]) for r in rows} == {(x, y) for x in range(-6, 7) for y in range(-6, 7)}
    for x, y, _, _, v, dx, dy, seeded in rows:
        a = capture(gm, *graph, [x, y], 1, [0, 0])
        b = capture(gm, *graph, [x, y], -3, [5, 5])
        assert a["value"] == b["value"] == v and a["observed"] == [dx, dy]
        assert b["observed"] == [seeded, 5 - 3 * dy]
    print(f"PyTorch {torch.__version__} CPU, {2 * len(rows)} backward passes and two FX fixtures")


if __name__ == "__main__":
    main()
