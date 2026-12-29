# Lean AI Labs

[中文导读](README.zh-CN.md) · [Lean Portfolio](https://github.com/shencebebetterme/lean-portfolio)

**Explore first.** Open [index.html](index.html) locally to try all eight experiments in a browser. In the GPU experiment, keep row 1 and column 0 fixed and move from bit 2 to bit 0. Which address disagreement disappears from view? The page reads recorded Lean results and runs offline without installing any tools.

**Can 504 wrong addresses pass a 512-cell test?** A constant test tile cannot distinguish any two fixed address maps. With ordinary row-major writes and a tiled reader, 504 out of 512 addresses disagree. Nine binary patterns identify every read, and no smaller fixed suite of binary patterns can do that for arbitrary maps. Start with [the construction](MiniGPU/Tile.lean) and [the lower bound](MiniGPU/LowerBound.lean).

Eight independent Lean 4 libraries pair a general theorem with a small executable failure. Each chapter includes a guided exercise and a checked solution. Their proof modules import only the standard library distributed with Lean. Each runs offline once Lean 4.35.0 is installed. No accelerator, numerical package or model download is required.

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

## Check the evidence

```sh
./scripts/check.sh
```

The check needs Bash and Python 3.10+ in addition to the Lean toolchain. It builds with warnings as errors, [audits theorem dependencies](tests/Audit.lean), runs `leanchecker` on the libraries and CLI, exercises every individual demo and [recomputes 2,647 sample rows](tests/reference.py) with standard Python. The audit allows only `propext`, `Classical.choice` and `Quot.sound`.

Both JSON modes return an array with one object per selected chapter. `--samples` adds column names and integer rows. Single-chapter commands also return an array, with one element. Run `lake exe academy --help` for the lesson list.

The [offline lab](index.html) displays the saved rows using [small JavaScript visualizations](web/lab.js). Sliders select recorded inputs. The browser never runs the proof checker. Rebuild with `lake build && python3 scripts/render.py` after editing the sample definitions or `web/`. The local checks compare the saved page with a fresh rendering. To also run [browser tests](tests/browser.py), use `CHROME_BIN=/path/to/chromium python3 tests/browser.py` in an environment with Playwright for Python.

These models make assumptions explicit. They use finite views, integer arithmetic, exact dyadic weights or a sequential store. The proofs concern those models. The examples do not execute vendor kernels, certify a compiler build, measure latency or analyze concurrent transactions.
