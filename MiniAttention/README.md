# MiniAttention · Merging two normalized chunks

[All lessons](../README.md) · [中文](README.zh-CN.md) · [Offline lab](../index.html#MiniAttention) · [CPU captures](../examples/observations/README.md) · [Lean](Capture.lean)

Two live tokens have scores 0, 2 and scalar values 4, −2. Use weights 2⁰ and 2². Their weighted average is negative. Why does the naive blocked code predict a positive result?

```sh
lake build MiniAttention
lake env lean --run MiniAttention/Demo.lean
```

The offline lab permits scores up to 6. It uses `cap = 6`, multiplying both columns of stored sums in this example by 16. Check that both means stay unchanged.

## Align the units

For score `s`, a live token contributes mass `2^s` and moment `2^s · v`. Each chunk records its local peak `p` and scales both sums by `2^(cap − p)`. This is equivalent to subtracting the peak in the exponent and multiplying by a common fixed-point scale. With `cap = 2` we obtain the following states.

| Chunk | Peak | Stored mass | Stored moment | Shift to peak 2 |
|---|---:|---:|---:|---:|
| Left | 0 | 4 | 16 | Divide both by 4 |
| Right | 2 | 4 | −8 | None |

Adding without aligning gives +8/8. After alignment we get −4/5. This is the key rescaling step behind [online softmax normalization](https://arxiv.org/abs/1805.02867), here with integral base-two scores and exact sums.

```lean
import MiniAttention
open MiniAttention

#eval ((merge left right).moment, (join left right).moment)
example : raw [⟨99, 7, false⟩] = empty := by decide
```

## Read the proof

In [Online.lean](Online.lean), `rescale` first proves that integer division loses no bits. `merge_scale` combines two stored states using their new common peak. `run_correct` applies that identity recursively to any binary tree of chunks preserving the token sequence. The score cap must bound every live token. Masked tokens can exceed it.

A zero mass means the normalized output is undefined. The model gives no promise about floating-point underflow, approximate exponentials or compiled kernels.

## Exercise

Can a high score on a masked token change the denominator, or even the peak? Characterize exactly when division by the mass is possible.

<details>
<summary>Hint and solution</summary>

A masked contribution is the empty state. Delete it by induction. Then show that the mass is positive if and only if at least one token remains live. See [mask_ignored and defined_iff](Solution.lean).
</details>
