"""Independently calculate each sample with Python integer arithmetic."""

import itertools
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / ".lake/build/bin/academy"


def gpu():
    # Iterating first over small contiguous runs avoids the Lean address formula.
    for index, (lane, group, col) in enumerate(itertools.product(range(32), range(4), range(4))):
        row = 32 * group + lane
        yield [row, col, 4 * row + col, index] + [
            127 + (index >> bit & 1) for bit in range(9)
        ]


def tensor():
    keys = [[2, 5], [-3, 4]]
    for a, b in itertools.product(range(-4, 5), repeat=2):
        def dot(pair):
            return a * pair[0] + b * pair[1]
        correct = list(map(dot, keys))
        wrong = list(map(dot, zip(*keys)))
        yield [a, b] + correct + correct + wrong


def rounding():
    # An independent search of the full grid, with even significands preferred.
    levels = [0, 4, 8, 12, 16, 24, 32, 48]
    for sign, value in itertools.product(range(2), range(65)):
        winner = min(range(8), key=lambda i: (abs(levels[i] - value), i % 2))
        rounded = levels[winner]
        yield [sign, value, sign * 8 + winner, rounded, abs(value - rounded)]


def attention():
    for s, t, mask in itertools.product(range(7), range(7), range(4)):
        live = [(score, v) for i, (score, v) in enumerate(((s, 4), (t, -2))) if mask >> i & 1]
        peak = max((score for score, _ in live), default=0)
        # Materialize all weights at the common peak. No streaming state.
        aligned = [(2 ** (6 + score - peak), v) for score, v in live]
        mass = sum(w for w, _ in aligned)
        moment = sum(w * v for w, v in aligned)
        yield [s, t, mask, peak, mass, moment, 64 * len(live), 64 * sum(v for _, v in live)]


def compiler():
    def trunc(x):
        return abs(x) // 2 if x >= 0 else -(abs(x) // 2)
    for x in range(-128, 129):
        yield [x, trunc(x), x // 2, trunc(x), trunc(trunc(x) - 2), x, x]


def ring():
    # Directly enumerate the senders. The Lean runner instead exchanges packets.
    for count, stride in itertools.product(range(1, 9), range(4)):
        for k, rank in itertools.product(range(count), repeat=2):
            senders = [(rank + i * stride) % count for i in range(k + 1)]
            yield [count, stride, k, rank, 2 ** senders[-1], sum(2 ** s for s in senders)]


def autodiff():
    # Exact centered differences are exact derivatives on quadratics.
    def f(x, y):
        return x * y * (x + 1)
    for x, y in itertools.product(range(-6, 7), repeat=2):
        dx = (f(x + 1, y) - f(x - 1, y)) // 2
        dy = (f(x, y + 1) - f(x, y - 1)) // 2
        yield [x, y, 2 * x + 1, 1, f(x, y), dx, dy, 5 - 3 * dx]


def cache():
    for a, b, c, owner, spare, lane in itertools.product(*([range(3)] * 5), range(2)):
        pages = [a, b, c]
        accepted = pages.count(pages[owner]) == 1 or spare not in pages
        logical = [v for p in pages for v in (10 + 2*p, 11 + 2*p)]
        if accepted:
            logical[2 * owner + lane] = 77
        yield [a, b, c, owner, lane, spare, int(accepted)] + logical


LESSONS = {
    "MiniGPU": (gpu, {
        "different_addresses": 504, "row_major_slot": 4, "tiled_slot": 16, "row_major_wins": 1, "tiled_wins": 0
    }),
    "MiniTensor": (tensor, {
        "correct_0": 2, "correct_1": -3, "swapped_0": 2, "swapped_1": 5
    }),
    "MiniFloat": (rounding, {
        "left_ticks": 16, "right_ticks": 24, "max_grid_error_ticks": 8
    }),
    "MiniAttention": (attention, {
        "merged_numerator": -4, "merged_denominator": 5, "naive_numerator": 8, "naive_denominator": 8
    }),
    "MiniCompiler": (compiler, {
        "input": -3, "source": -1, "unchecked": -2, "checked": -1
    }),
    "MiniCollectives": (ring, {
        "correct": 15, "bad_rank_0": 10, "bad_rank_1": 20
    }),
    "MiniAutodiff": (autodiff, {
        "function_value": 12, "accumulated": 7, "overwritten": 1
    }),
    "MiniKVCache": (cache, {
        "other_before": 11, "other_blind": 99, "other_after": 11, "writer_after": 99
    }),
}


def cli(*args, status=0):
    result = subprocess.run([APP, *args], capture_output=True, text=True, cwd=ROOT)
    if result.returncode != status:
        raise AssertionError(f"{args}: {result.returncode} != {status}\n{result.stderr}")
    return result.stdout


def verify(rows, expected, name):
    for i, (row, want) in enumerate(itertools.zip_longest(rows, expected)):
        if row != want:
            raise AssertionError(f"{name} row {i}: {row} != {want}")


def main():
    lesson_rows = json.loads(cli("--samples"))
    concise = json.loads(cli("--json"))
    if [d["name"] for d in lesson_rows] != list(LESSONS):
        raise AssertionError("Unexpected lesson selection or order")
    if len(concise) != len(LESSONS):
        raise AssertionError("Missing lesson")
    total = 0
    for full, short in zip(lesson_rows, concise):
        name = full["name"]
        rows, columns = full.pop("rows"), full.pop("columns")
        if full != short or [short] != json.loads(cli(name, "--json")):
            raise AssertionError(f"{name} summaries disagree")
        if not all(len(r) == len(columns) for r in rows) or len(columns) != len(set(columns)):
            raise AssertionError(f"{name} table shape mismatch")
        generate, expected = LESSONS[name]
        verify(rows, generate(), name)
        if short["metrics"] != expected:
            raise AssertionError(f"{name} demonstration changed: {short['metrics']}")
        for flag, key in (("", "question"), ("--zh", "questionZh")):
            rendered = cli(name, flag) if flag else cli(name)
            if short[key] not in rendered:
                raise AssertionError(f"Missing {key} in {name}")
        standalone = subprocess.check_output(
            ["lake", "env", "lean", "-DwarningAsError=true", "--run",
             f"{name}/Demo.lean", "--json"], cwd=ROOT, text=True,
        )
        if json.loads(standalone) != [short]:
            raise AssertionError(f"{name} standalone example does not match")
        print(f"{name:<17} {len(rows):>4} samples OK")
        total += len(rows)
    for args in (("Unknown",), ("MiniGPU", "MiniKVCache"), ("--json", "--zh"),
                 ("--json", "--json"), ("--unknown",)):
        if cli(*args, status=2):
            raise AssertionError("unexpected output for invalid arguments")
    print(f"{total} sample rows agree with the independent calculations.")


if __name__ == "__main__":
    main()
