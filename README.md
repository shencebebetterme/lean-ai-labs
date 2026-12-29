# Lean AI Labs

[中文导读](README.zh-CN.md) · [LeanFactory](https://github.com/shencebebetterme/LeanFactory)

Eight Lean 4 labs connect CPU observations to proofs about tensor indexing, numerical formats, automatic differentiation, compilation, communication, attention and caching. Each lab includes an executable counterexample, an exercise and a checked solution. The proof modules use only the Lean 4.35.0 standard library and run offline.

[Replay a proof](https://github.com/shencebebetterme/LeanFactory/blob/main/PROJECTS.md#lean-ai-labs)

## Run

Install [Elan](https://lean-lang.org/install/), then run from this checkout.

```sh
lake build
lake exe academy
lake exe academy MiniAttention --zh
lake exe academy MiniAutodiff --json
lake exe academy MiniGPU --samples
```

For one chapter in isolation, build its library and run its interpreter entry point.

```sh
lake build MiniTensor
lake env lean --run MiniTensor/Demo.lean
```

## Choose an experiment

| Library | Failure to explain | Main proof |
|---|---|---|
| [MiniGPU](MiniGPU/README.md) | 504 displaced scale addresses evade a constant input | [Nine two-value tests suffice](MiniGPU/Tile.lean) |
| [MiniTensor](MiniTensor/README.md) | A valid 2 × 2 multiply selects the opposite key | [Exact condition for a silent axis swap](MiniTensor/AttentionScore.lean) |
| [MiniFloat](MiniFloat/README.md) | Starting at 2, adding 0.5 twice still gives 2 | [Nearest-even rounding over the E2M1 magnitude grid](MiniFloat/E2M1.lean) |
| [MiniAttention](MiniAttention/README.md) | Combining two chunks turns −4/5 into +1 | [Exact rescaling over arbitrary reduction trees](MiniAttention/Online.lean) |
| [MiniCompiler](MiniCompiler/README.md) | Replacing division by a shift turns −1 into −2 | [Correct lowering under checked sign and parity assumptions](MiniCompiler/Half.lean) |
| [MiniCollectives](MiniCollectives/README.md) | Stride two counts half the ranks twice | [Ring all-reduce for every positive rank count](MiniCollectives/Ring.lean) |
| [MiniAutodiff](MiniAutodiff/README.md) | An overwrite drops the gradient of a reused input from 7 to 1 | [Reverse accumulation and the exact linear term](MiniAutodiff/Reverse.lean) |
| [MiniKVCache](MiniKVCache/README.md) | One request changes another request’s cached value | [Copy-on-write refinement for every accepted history](MiniKVCache/Pages.lean) |

## Identify a tiled read address

**Explore first.** Open [index.html](index.html) locally to try all eight experiments in a browser. In the GPU experiment, keep row 1 and column 0 fixed and move from bit 2 to bit 0. Which address disagreement disappears from view? The page reads recorded Lean results and runs offline without installing any tools.

**Can 504 wrong addresses pass a 512-cell test?** A constant test tile cannot distinguish any two fixed address maps. With ordinary row-major writes and a tiled reader, 504 out of 512 addresses disagree. Nine binary patterns identify every read, and no smaller fixed suite of binary patterns can do that for arbitrary maps. Start with [the construction](MiniGPU/Tile.lean) and [the lower bound](MiniGPU/LowerBound.lean).

## Replay the other seven CPU experiments

[Seven pairs of observations](examples/observations/README.md) cover PyTorch tensors and four-process Gloo, ml_dtypes conversion and a C function compiled with Clang. Both communication runs end with 8 on every rank. The wrong stride still changes 18 intermediate values. These commands generate and verify a rejection proof, both with exit 1. A match returns 0 and malformed data, mismatched certificates or tool failures return 2.

```sh
out=$(mktemp -d)
casefile=examples/observations/MiniCollectives-bad.json
python3 -S scripts/experiments.py "$casefile" --write "$out/Ring.lean"
python3 -S scripts/experiments.py "$casefile" --verify "$out/Ring.lean"
```

## Replay an FX capture

[The reference run](examples/autodiff.json) and [the faulty run](examples/bad-gradient.json) share a scalar PyTorch FX graph, input (3, −2), seed −3 and initial gradients (5, 7). The value is −24 in both runs. An injected backward hook zeroes the first contribution, so the recorded gradient becomes (5, −29) instead of (47, −29).

```sh
lake build
out=$(mktemp -d)
python3 scripts/autodiff.py examples/autodiff.json --write "$out/Gradient.lean"
python3 scripts/autodiff.py examples/autodiff.json --verify "$out/Gradient.lean"
python3 scripts/autodiff.py examples/bad-gradient.json  # exit 1
```

[The theorem](MiniAutodiff/Capture.lean) characterizes acceptance in both directions. Each observed increment must be the unique linear coefficient of the seeded output for perturbations of that input, with an exact quadratic remainder. Lean reconstructs the expression from slot references. [The CLI](scripts/autodiff.py) checks a concrete acceptance (0) or rejection (1) in the kernel. Malformed input, a stale certificate and tool errors return 2. The verifier compares regenerated proof bytes including the input SHA-256 and runs only its own generated source.

The model covers scalar integer addition and multiplication, up to four inputs, 16 instructions and 63 expanded nodes. It trusts extraction, JSON decoding and provenance. Exact integers model these small CPU float64 runs. The proof gives no floating-point rounding guarantee. With PyTorch installed (tested on 2.8.0 CPU), run `python3 tests/capture_torch.py` to recapture both files and compare 338 backward passes to Lean over a 13 × 13 grid.

## Follow BatchNorm state through backward

All 14 training outputs agree on the Q16 grid in the [direct run](examples/batchnorm/direct.json) and the [checkpointed run](examples/batchnorm/checkpoint.json). During backward, PyTorch recomputes the checkpointed BatchNorm1d layer. Four logical batches now leave the counter at eight. All four evaluation outputs change.

```sh
out=$(mktemp -d)
python3 -S scripts/batchnorm.py examples/batchnorm/direct.json --write "$out/Batch.lean"
python3 -S scripts/batchnorm.py examples/batchnorm/direct.json --verify "$out/Batch.lean"
python3 -S scripts/batchnorm.py examples/batchnorm/cumulative.json
python3 -S scripts/batchnorm.py examples/batchnorm/checkpoint.json  # exit 1
```

[The MiniAutodiff extension](MiniAutodiff/README.md#batchnorm) checks one CPU channel, one state update per logical batch, exact Q16 running buffers and strict half-tick output bounds. [Lean rebuilds every prefix](MiniAutodiff/BatchNorm.lean) from the initial state and ordered inputs. Both certificate options return 0 for agreement, 1 for a proved discrepancy and 2 for malformed input, a mismatched proof or a tool error. The offline tests also reject 99 single-field changes and accept 45 alternative ways to split the same batches.

## Check the evidence

```sh
./scripts/check.sh
```

The check needs Bash and Python 3.10+ in addition to the Lean toolchain. It builds with warnings as errors, [audits theorem dependencies](tests/Audit.lean), runs `leanchecker` on the libraries and CLI, exercises every individual demo and [recomputes 2,647 sample rows](tests/reference.py) with standard Python. The audit allows only `propext`, `Classical.choice` and `Quot.sound`.

Both JSON modes return an array with one object per selected chapter. `--samples` adds column names and integer rows. Single-chapter commands also return an array, with one element. Run `lake exe academy --help` for the lesson list.

The [offline lab](index.html) displays the saved rows using [small JavaScript visualizations](web/lab.js). Sliders select recorded inputs. The browser never runs the proof checker. Rebuild with `lake build && python3 scripts/render.py` after editing the sample definitions or `web/`. The local checks compare the saved page with a fresh rendering. To also run [browser tests](tests/browser.py), use `CHROME_BIN=/path/to/chromium python3 tests/browser.py` in an environment with Playwright for Python.

These models make assumptions explicit. They use finite views, integer arithmetic, exact dyadic weights or a sequential store. The proofs concern those models. The examples do not execute vendor kernels, certify a compiler build, measure latency or analyze concurrent transactions.
