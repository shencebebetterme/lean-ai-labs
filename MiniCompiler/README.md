# MiniCompiler · The missing bias

[All lessons](../README.md) · [中文](README.zh-CN.md) · [Offline lab](../index.html#MiniCompiler) · [CPU captures](../examples/observations/README.md) · [Lean](Capture.lean)

Consider signed division by two on −3. Truncation toward zero gives −1. The arithmetic right shift gives −2. A compiler needs to know when these two operations agree.

```sh
lake build MiniCompiler
lake env lean --run MiniCompiler/Demo.lean
```

## Try the boundary

| Input x | Source x / 2 | Shift | Bias then shift |
|---:|---:|---:|---:|
| −4 | −2 | −2 | −2 |
| −3 | −1 | −2 | −1 |
| −1 | 0 | −1 | 0 |
| 3 | 1 | 1 | 1 |

[Half.lean](Half.lean) derives `shift_exact` from Lean's specifications of signed shift and `Int.tdiv`. They agree exactly if `x ≥ 0` or x is even. When neither is known, add one to negative inputs before shifting. See the [LLVM signed division semantics](https://llvm.org/docs/LangRef.html#sdiv-instruction) for the practical motivation.

```lean
import MiniCompiler
open MiniCompiler

#eval (shift (-1), biased (-1))
example : (shift (-7) ≠ (-7 : Int).tdiv 2) := by decide
example : shift (-6) = (-6 : Int).tdiv 2 := by decide
```

## Where do compiler facts come from?

Each node carries two one-sided facts about nonnegativity and evenness. A false flag means unknown. `sound` establishes the facts inductively, assuming the user-supplied facts about input variables are true. `lower_correct` then replaces every division, including nested divisions, with a proven target expression.

The source and target use mathematical integers. No fixed-width overflow, poison values, scheduling or actual LLVM pass is modeled. The `optimistic` demo deliberately gives the wrong precondition for a negative variable.

## Exercise

Both `x+x` and `twice x` are even. Does the inference algorithm detect both? Prove both compiled half-expressions still evaluate to x.

<details>
<summary>Hint and solution</summary>

The analyzer treats the arguments to addition independently and retains an unnecessary bias for `x+x`. It removes it for `twice x`. Use `lower_correct` twice to avoid analyzing the generated syntax again. See [same_value](Solution.lean).
</details>
