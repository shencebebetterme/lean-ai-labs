#!/usr/bin/env python3
"""Record PyTorch CPU BatchNorm1d over logical batches, with and without recomputation."""
import argparse
import json
from pathlib import Path

import torch
from torch.utils.checkpoint import checkpoint

TICKS = 65536
DIRECT = [[[-2], [-2], [4, 4]], [[1, 4], [7]], [[-3], [1]], [[3], [3, 3, 3, 3]]]
CUMULATIVE = [[[-2, -2], [0], [2, 2]], [[-3], [5]], [[1, 3, 5]]]


def exact_tick(tensor):
    scaled = tensor.item() * TICKS
    if not scaled.is_integer() or abs(scaled) > 2**53:
        raise ValueError("running buffer is outside the exact Q16 model")
    return int(scaled)


def snapshot(module):
    return dict(num_batches_tracked=module.num_batches_tracked.item(),
                running_mean=exact_tick(module.running_mean),
                running_var=exact_tick(module.running_var))


def outputs(tensor):
    return [round(v * TICKS) for v in tensor.detach().flatten().tolist()]


def column(xs):
    return torch.tensor(xs, dtype=torch.float64, device="cpu").reshape(-1, 1)


def record(chunks, probe, momentum, *, warm=None, placement="none"):
    if placement not in ("none", "layer", "tail"):
        raise ValueError("unknown checkpoint placement")
    module = torch.nn.BatchNorm1d(1, eps=1e-5, affine=False, track_running_stats=True,
                                  momentum=None if momentum is None else momentum / TICKS,
                                  dtype=torch.float64, device="cpu")
    module.train()
    if warm is not None:
        with torch.no_grad():
            module(column(warm))
    initial = snapshot(module)
    steps = []
    for batch in chunks:
        x = torch.cat([column(part) for part in batch], dim=0).requires_grad_()
        y = checkpoint(module, x, use_reentrant=False) if placement == "layer" else module(x)
        squared = checkpoint(torch.square, y, use_reentrant=False) if placement == "tail" else y.square()
        squared.sum().backward()
        if x.grad is None or not torch.isfinite(x.grad).all():
            raise RuntimeError("expected a finite input gradient")
        steps.append(dict(chunks=batch, training=outputs(y), after=snapshot(module)))
    module.eval()
    with torch.no_grad():
        evaluation = outputs(module(column(probe)))
    return dict(schema="batchnorm1d-f64-cpu-q16-v1", momentum=momentum, initial=initial,
                steps=steps, probe=probe, evaluation=evaluation, frozen=snapshot(module))


def examples():
    probe = [-5, 0, 2, 8]
    direct = record(DIRECT, probe, TICKS // 2)
    cumulative = record(CUMULATIVE, [-1, 0, 1, 3], None, warm=[-1, -1, 5, 5])
    doubled = record(DIRECT, probe, TICKS // 2, placement="layer")
    if ([s["training"] for s in direct["steps"]] != [s["training"] for s in doubled["steps"]]
            or direct["evaluation"] == doubled["evaluation"]
            or doubled["frozen"]["num_batches_tracked"] != 2 * len(DIRECT)):
        raise RuntimeError("the checkpointed call did not exhibit the expected state change")
    return dict(direct=direct, cumulative=cumulative, checkpoint=doubled)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    args = parser.parse_args()
    if torch.__version__ != "2.8.0+cpu":
        parser.error("install the PyTorch build in requirements-cpu.txt")
    torch.set_num_threads(1)
    torch.use_deterministic_algorithms(True)
    args.out.mkdir(parents=True, exist_ok=True)
    if any(args.out.iterdir()):
        parser.error("expected an empty or absent output directory")
    for name, item in examples().items():
        with (args.out / (name + ".json")).open("x", encoding="utf8") as f:
            print(json.dumps(item, indent=2, sort_keys=True), file=f)
    print("Recorded direct, cumulative and checkpointed CPU BatchNorm1d.")


if __name__ == "__main__":
    main()
