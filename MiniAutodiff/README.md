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

## BatchNorm

**Can every training output agree while evaluation changes?** In the [direct](../examples/batchnorm/direct.json) and [checkpointed](../examples/batchnorm/checkpoint.json) PyTorch CPU runs, the inputs, initial state and all 14 training output ticks agree. A non-reentrant activation checkpoint around the entire layer repeats its running updates during backward. Our contract permits one update per logical training batch. The repeated updates violate that contract. The failure is specific to where the experiment placed the checkpoint.

| After backward on four batches | Direct | Checkpoint around the layer |
|---|---:|---:|
| `num_batches_tracked` | 4 | 8 |
| Running mean in Q16 ticks | 118784 | 148224 |
| Running variance in Q16 ticks | 258048 | 135424 |
| Evaluation tick for input 2 | 6193 | −11932 |

The [third recording](../examples/batchnorm/cumulative.json) starts after one warm-up batch. The three new batches have 5, 2 and 3 rows. With `momentum=None`, each **batch** gets one vote.

### Rebuild the buffers

The recorder concatenates input chunks before calling one `BatchNorm1d` channel. [Lean merges their raw moments](BatchMoments.lean). For n rows with sum S and sum of squares Q, the resulting energy is `E = nQ − S²`. The theorems `pair_identity` and `centered_identity` relate E to the sum of squared differences over all unordered pairs and to n times the sum of squared deviations from the mean.

| Quantity | Exact model |
|---|---|
| Mean | S / n |
| Variance for the training output | E / n² |
| Variance entering the running update | E / (n · (n − 1)) |
| Each running update | (1 − w) · old + w · batch statistic |

The weight w is fixed or equals `1 / (old counter + 1)`. The [reference recurrence](BatchNorm.lean) uses the flattened inputs, all pairwise differences and a common denominator. It never reads an intermediate observation. Evaluation uses the final running mean and variance and must preserve the buffers. For either mode the normalized value is `(x − mean) / sqrt(variance + 1/100000)`. The kernel checks sign and squared bounds for the nearest output tick. The error must be strictly below half a tick. Ties fail.

For admissible records, `matches_iff` proves that the local checks succeed exactly when every recorded state agrees with the rebuilt prefix and all output ticks are uniquely determined by the reference, with the correct final count and frozen state. The `same_inputs` theorem lets two accepted runs use different chunk boundaries inside each logical batch. Their observed states and outputs still agree.

### Try changing only the first running variance

The first batch has mean 1 and E = 144. With weight 1/2 and initial variance 1, using 144/16 gives 5 in the buffer. The sample variance 144/12 gives 6.5. On the Q16 grid those become 327680 and 425984. Changing just this snapshot can preserve every recorded output and the final state. The first prefix still fails.

```lean
import MiniAutodiff
open MiniAutodiff.BatchNorm

def firstFrame (v : Int) : Frame :=
  ⟨[[-2], [-2], [4, 4]], [-65536, -65536, 65536, 65536], ⟨1, 32768, v⟩⟩

example : StepOK (some 32768) ⟨0, 0, 65536⟩ (firstFrame 425984) := by decide +kernel
example : ¬ StepOK (some 32768) ⟨0, 0, 65536⟩ (firstFrame 327680) := by decide +kernel
```

### Record and verify

Run from the project root after `lake build`. The [offline CLI](../scripts/batchnorm.py) uses the standard Python library. Both commands below return JSON and exit 1. The generated proof establishes rejection and refutes the semantic result for this record. A successful recording returns 0. Bad inputs, certificate mismatches and tool failures return 2. Verification compares regenerated bytes, including the SHA-256 of the complete input, and sends only fresh source to Lean with `--trust=0`.

```sh
out=$(mktemp -d)
bad=examples/batchnorm/checkpoint.json
python3 -S scripts/batchnorm.py "$bad" --write "$out/Repeated.lean"
python3 -S scripts/batchnorm.py "$bad" --verify "$out/Repeated.lean"
```

For live capture use Python 3.13 and the [pinned CPU packages](../requirements-cpu.txt). The [recorder](../tests/capture_batchnorm.py) reads actual buffers after each backward pass. The [sweep](../tests/compare_batchnorm.py) runs 72 workloads in each of three placements. Checkpointing only the stateless square preserves all 72 direct records. Checkpointing the layer doubles all 72 counters, including 36 cases where the evaluation ticks still agree at weights 0, 1 or in a one-batch cumulative run. Across 216 recorded runs the kernel checks 144 cases, sharing one proof for each identical direct and stateless-tail pair.

```sh
work=$(mktemp -d)
python3.13 -m venv "$work/env"
"$work/env/bin/python" -m pip install -r requirements-cpu.txt
"$work/env/bin/python" tests/capture_batchnorm.py "$work/fresh"
diff -ru examples/batchnorm "$work/fresh"
"$work/env/bin/python" tests/compare_batchnorm.py
```

### Scope and input format

The schema `batchnorm1d-f64-cpu-q16-v1` covers a single tracked CPU float64 channel with `affine=False`. Each Q16 tick represents 1/65536. The recorder requires exact grid values for running buffers and rounds outputs to this grid. The proof does not model arbitrary IEEE rounding, gradients, multi-channel interactions or synchronization between workers. It trusts the logical batch boundaries, initial buffer, extraction, JSON decoding and byte binding. The checkpoint placement is established by the capture code. A record alone cannot identify the cause of a mismatch.

- A UTF-8 object up to 16 KiB contains `schema`, `momentum` (null or 0–65536 ticks), `initial`, `steps`, `probe`, `evaluation` and `frozen`. Duplicate and unknown fields are rejected.
- Each of 1–6 steps has nonempty `chunks` of integers totaling 2–16 rows, a matching `training` output vector and an `after` snapshot. The 1–16 `probe` integers each have one `evaluation` tick. Inputs have magnitude at most 8192.
- Each snapshot has `num_batches_tracked` in 0–2³¹−1, `running_mean` and nonnegative `running_var`. All buffer and output ticks are integers of magnitude at most 2⁵³. JSON booleans and floats are invalid in integer fields.
