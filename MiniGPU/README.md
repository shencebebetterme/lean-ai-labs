# MiniGPU · Find a wrong scale address

[All lessons](../README.md) · [中文](README.zh-CN.md) · [Offline lab](../index.html#MiniGPU) · [CPU captures](../examples/observations/README.md) · [Lean](Capture.lean)

What if a 512-cell test misses **504** misplaced scale factors? Run this from the package root.

```sh
lake build MiniGPU
lake env lean --run MiniGPU/Demo.lean
```

## Trace one read

A scale tile has 128 rows and 4 columns. Its coordinates index scale factors. In the [NVIDIA 128 × 4 layout](https://nvidia.github.io/cudnn-frontend/mxfp8-scale-factor-128x4-layout/), each group of four adjacent scales comes from rows in the order 0, 32, 64, 96, 1, 33, … . For row `r` and column `c`, count addresses in bytes.

| Coordinates | Row-major | Tiled |
|---|---:|---:|
| (0, 0) | 0 | 0 |
| (1, 0) | 4 | 16 |
| (32, 0) | 128 | 4 |

In [Tile.lean](Tile.lean) the two expressions are `4r+c` and `16(r mod 32)+4⌊r/32⌋+c`. Setting them equal leaves only rows 0 and 127, so exactly eight cells match. An all-ones test returns the same value at both addresses. Probe bit 2 instead. Address 4 then holds E8M0 code 128, representing 2, while slot 16 holds 127, representing 1. Against 1.5 the winner flips.

```lean
import MiniGPU
open MiniGPU

#eval (rowMajor (1, 0), tiled (1, 0))  -- (4, 16)
#eval (observe rowMajor (probe 2) (1, 0), observe tiled (probe 2) (1, 0))
example : wins rowMajor ≠ wins tiled := by decide
```

## Why nine tests?

Give each slot its nine-bit address as a label, then read one bit plane per run. `nine_iff` reconstructs each cell's address from exactly these observations. Could another set of patterns work with eight runs? [LowerBound.lean](LowerBound.lean) counts the distinct observation strings available in any fixed binary test suite. Even constant address maps must be distinguished, so 256 strings cannot cover 512 slots.

The proof assumes fixed routing and direct observations of every cell. Data-dependent reads and a single sum after a matrix multiply have different observables. This is a memory-layout exercise and makes no claim about instruction execution.

## Exercise

Given a row-major source and one *destination* slot, should the packer pull from `tiled` or `unpack` first? Write the one-line packer and prove equality for **any** element type.

<details>
<summary>Hint and solution</summary>

Start at the physical destination, recover its logical coordinates, then evaluate the source address. Function extensionality reduces the proof to `read_write`. See [pack_correct](Solution.lean).
</details>
