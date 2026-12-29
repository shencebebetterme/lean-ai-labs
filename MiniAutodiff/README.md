# MiniAutodiff · One variable, three contributions

[All lessons](../README.md) · [中文](README.zh-CN.md) · [Offline lab](../index.html#MiniAutodiff)

Backpropagate from a scalar loss `x*x+x` at x = 3 with seed 1. How can an implementation visit every leaf and still return 1 for the gradient?

```sh
lake build MiniAutodiff
lake env lean --run MiniAutodiff/Demo.lean
```

The offline lab also evaluates `xy + x²y`. Vary y while holding x fixed. Which partial derivative changes, and how does a seed of −3 affect the x entry of a buffer initially set to 5?

## Inspect the backward pass

A single input index occurs at all three leaves. The multiplication sends a cotangent of 3 to each factor. Addition also sends one directly to the final x. Both implementations visit the same leaves in the same order.

| Contribution | Buffer after adding | Buffer after overwriting |
|---:|---:|---:|
| 3 | 3 | 3 |
| 3 | 6 | 3 |
| 1 | 7 | 1 |

```lean
import MiniAutodiff
open MiniAutodiff

#eval gradient (fun _ => 3) reused 0
#eval back overwrite (fun _ => 3) reused 1 (fun _ => 0) 0
example : back addAt (fun _ => 3) reused (-2) (fun _ => 5) 0 = -9 := by decide
```

## Connect the code to the math

[Reverse.lean](Reverse.lean) defines a forward evaluator for first-order coefficients and a backward evaluator with a configurable leaf update. For every input index, any seed and any initial buffer, `accumulation` gives the new buffer entry as the old entry plus the scaled forward coefficient.

Why does this coefficient describe the polynomial? For every integer t, the forward theorem derives

```text
f(x + t d) = f(x) + t · forward(x,d) + t² · r
```

for some integer r, which may depend on t. Take d to be a coordinate vector to recover the corresponding reverse gradient. The model covers exact integer polynomials in expression trees, including repeated input indices. It has no nonlinear primitives, in-place tensor aliasing or floating-point operations.

## Exercise

Could a different integer coefficient have this exact remainder property for **every** step t? Explain why just checking steps 1 and −1 would not pin it down.

<details>
<summary>Hint and solution</summary>

Subtract two expansions and divide by the nonzero step. The difference of coefficients must be divisible by t. Choosing t one larger than its absolute value forces the difference to vanish. The two unit steps on their own impose no divisibility restriction. See [unique_coefficient](Solution.lean).
</details>
