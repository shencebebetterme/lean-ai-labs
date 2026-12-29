# MiniFloat · Add half a unit a hundred times

[All lessons](../README.md) · [中文](README.zh-CN.md) · [Offline lab](../index.html#MiniFloat) · [CPU captures](../examples/observations/README.md) · [Lean](Capture.lean)

Start at 2. Will one hundred increments of 0.5 move the accumulator even once?

```sh
lake build MiniFloat
lake env lean --run MiniFloat/Demo.lean
```

## Count eighths

Use one sign bit, two exponent bits and one trailing significand bit. Compute in units of 1/8 to make all examples exact, including ties. The [OCP MX specification](https://www.opencompute.org/documents/ocp-microxcaling-mx-specification-v1-1-0/) describes the E2M1 element format. This lesson fixes the scale to one.

| Magnitude code | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Value | 0 | 0.5 | 1 | 1.5 | 2 | 3 | 4 | 6 |
| Ticks | 0 | 4 | 8 | 12 | 16 | 24 | 32 | 48 |

The halfway point between 2 and 3 has 20 ticks. Code 4 has a zero low bit, so it wins the tie. Starting with 2 and rounding after every addition gives 2 twice. Group the two increments first, and the result is exactly 3.

```lean
import MiniFloat
open MiniFloat

#eval ((repeatHalf 100).ticks, (once 100).ticks)  -- (16, 48)
example : (convert true 0).encode = 8 := by decide
example : (quantize 20).code = 4 := by decide
```

[E2M1.lean](E2M1.lean) proves that the seven threshold comparisons choose a nearest magnitude for every natural tick count, breaking ties toward an even low bit. In the representable range the absolute error is at most eight ticks. The upper bound is attained at 40 ticks. Larger inputs saturate at magnitude 6, and their error need not satisfy this bound. Conversion carries a separate sign even at zero. The addition examples use nonnegative magnitudes.

## Exercise

At what update count does a rounded accumulator first differ from rounding just once? Can the two ever agree again?

<details>
<summary>Hint and solution</summary>

The repeated accumulator stays at 2 by induction. The one-shot result matches it for counts zero and one only. See [delayed_rounding](Solution.lean). This is an explicit teaching policy, independent of any hardware accumulator width.
</details>
