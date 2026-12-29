# MiniCollectives · Four ranks, two rings

[All lessons](../README.md) · [中文](README.zh-CN.md) · [Offline lab](../index.html#MiniCollectives) · [CPU captures](../examples/observations/README.md) · [Lean](Capture.lean)

Give four ranks the integers 1, 2, 4 and 8. After three rounds, every rank must report 15. Change the neighbor stride to two. Now no rank reports 15.

```sh
lake build MiniCollectives
lake env lean --run MiniCollectives/Demo.lean
```

## Trace rank zero

An [all-reduce](https://docs.nvidia.com/deeplearning/nccl/user-guide/docs/usage/collectives.html#allreduce) returns a common reduction to every participant. In this scalar algorithm each rank keeps a local total and forwards one incoming token per round. The token advances around the ring while the total stays with the rank.

| Round | Stride one token | Total | Stride two token | Total |
|---:|---:|---:|---:|---:|
| 0 | 1 | 1 | 1 | 1 |
| 1 | 2 | 3 | 4 | 5 |
| 2 | 4 | 7 | 1 | 6 |
| 3 | 8 | 15 | 4 | 10 |

The other stride-two cycle carries 2 and 8 twice each, yielding 20. Powers of two make this illustration easy to read, but once a term can appear twice, carries make a bit pattern alone insufficient to certify provenance.

```lean
import MiniCollectives
open MiniCollectives

#eval List.ofFn (run 1 flags 3).total
#eval List.ofFn (run 2 flags 3).total
example : (run 1 flags 3).total 0 = (List.ofFn flags).sum := all_reduce _ _
```

## Why every positive ring size works

[Ring.lean](Ring.lean) proves the packet origin for arbitrary stride. `running_sum` then gives a sum over a walk. At stride one, moving a full-period window forward by one rank drops and adds the same value. That telescoping identity relates each rank to rank zero, where the window is the original input list.

The math assumes exact integer addition and reliable synchronous rounds. This scalar demonstration omits floating-point effects and chunked communication protocols.

## Exercise

Can a test sending the same number on every rank ever detect a wrong stride in this model?

<details>
<summary>Hint and solution</summary>

The walk contains exactly as many terms regardless of stride. Every term has the same value, so the totals agree even if the wrong packets travelled. See [uniform_blind](Solution.lean).
</details>
