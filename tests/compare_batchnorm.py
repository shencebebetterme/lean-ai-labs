#!/usr/bin/env python3
"""Optional live PyTorch sweep over activation checkpoint placements."""
import json

import torch

from capture_batchnorm import record, TICKS
from test_batchnorm import kernel_batch


def batches(i, count):
    # Shapes give exact dyadic sample variances including 0 and 5/2.
    shapes = ([-1, 1], [-1, 0, 1], [-3, -3, 3, 3], [-2, -1, 0, 1, 2], [0]*4)
    chunks = []
    for j in range(count):
        shape = shapes[(i + j) % len(shapes)]
        row = [x * (1 + i % 3) + i - 5*j - 4 for x in shape]
        cut = 1 + (2*i + j) % (len(row)-1)
        chunks.append([row[:cut], row[cut:]])
    return chunks


def main():
    if torch.__version__ != "2.8.0+cpu":
        raise RuntimeError("install the PyTorch build in requirements-cpu.txt")
    torch.set_num_threads(1)
    torch.use_deterministic_algorithms(True)
    cases = []
    hidden = rows = frames = 0
    for momentum in (None, 0, TICKS//4, TICKS//2, 3*TICKS//4, TICKS):
        for i in range(12):
            # The general cumulative warm-start case is in cumulative.json.
            # Limit double-counted cumulative runs to one logical batch so all
            # captured running buffers remain exactly representable in Q16.
            chunks = batches(i, 1 if momentum is None else 1 + i % 3)
            args = (chunks, [-9, 0, 7, 16], momentum)
            plain = record(*args)
            layer = record(*args, placement="layer")
            tail = record(*args, placement="tail")
            if tail != plain:
                raise AssertionError("checkpointing only the stateless tail changed a measurement")
            for j, (a, b) in enumerate(zip(plain["steps"], layer["steps"], strict=True), 1):
                if (a["training"] != b["training"] or a["after"]["num_batches_tracked"] != j
                        or b["after"]["num_batches_tracked"] != 2*j):
                    raise AssertionError((momentum, i, j, a, b))
                frames += 1
                rows += len(a["training"])
            same_eval = plain["evaluation"] == layer["evaluation"]
            if same_eval != (momentum in (None, 0, TICKS)):
                raise AssertionError((momentum, i, plain["evaluation"], layer["evaluation"]))
            hidden += int(same_eval)
            # The plain and tail records are identical, so one proof covers both.
            cases.extend([(plain, True), (layer, False)])
    kernel_batch(cases)
    print(json.dumps(dict(histories=len(cases)*3//2, kernel_replays=len(cases),
                          rejected=len(cases)//2, unchanged_evaluation=hidden,
                          batches_per_placement=frames, training_values_per_placement=rows),
                     sort_keys=True))


if __name__ == "__main__":
    main()
