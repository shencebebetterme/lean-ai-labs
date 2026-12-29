# MiniTensor · Two valid shapes, opposite decisions

[All lessons](../README.md) · [中文](README.zh-CN.md) · [Offline lab](../index.html#MiniTensor) · [CPU captures](../examples/observations/README.md) · [Lean](Capture.lean)

For the query [1, 0] and two keys [2, 5] and [−3, 4], which key wins? Try the query in the demo.

```sh
lake build MiniTensor
lake env lean --run MiniTensor/Demo.lean
```

## Follow the storage

The physical buffer is `[99, 2, 5, 99, −3, 4, 99]`. A view beginning at offset 1 with row stride 3 and column stride 1 skips all three sentinels. Its logical matrix is

```text
K = [ 2   5 ]
    [-3   4 ]
```

For a row query, `q Kᵀ` yields [2, −3] and picks key 0. Both dimensions are two, so `q K` also typechecks. It yields [2, 5] and picks key 1. Use [Views.lean](Views.lean) to see how swapping the strides changes every address without copying the buffer. `View.fits` makes bounds part of the view.

```lean
import MiniTensor
open MiniTensor

#eval List.ofFn (scores (basis 0) keys)  -- [2, -3]
#eval List.ofFn (mul (basis 0) keys)     -- [2, 5]
example : ¬Symmetric keys := by
  intro h
  have e := h 0 1
  exact (by decide : keys 0 1 ≠ keys 1 0) e
```

## Which tests can catch this?

[AttentionScore.lean](AttentionScore.lean) proves that the wrong axis goes undetected on **all** integer queries exactly when K is symmetric. The forward implication chooses a one-hot vector to recover an arbitrary matrix entry. The converse replaces each coefficient by its symmetric partner. For a single query, matching results alone prove much less.

The proof uses exact integer arithmetic and a nonnegative index model, with offsets and strides in elements. To see how contracting dimensions are specified in an actual IR, compare [StableHLO dot_general](https://openxla.org/stablehlo/spec#dot_general).

## Exercise

You have two rectangular matrices of equal shape. Can one-hot inputs suffice to certify equality of their linear maps? State this without assuming the matrices are square.

<details>
<summary>Hint and solution</summary>

Evaluate the two function results at an arbitrary output position. `select` isolates each entry. The resulting matrix equality permits arbitrary queries. See [one_hot_complete](Solution.lean). A nonlinear postprocessing step would require a new argument.
</details>
