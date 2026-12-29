# MiniKVCache · Two owners of one page

[All lessons](../README.md) · [中文](README.zh-CN.md) · [Offline lab](../index.html#MiniKVCache) · [CPU captures](../examples/observations/README.md) · [Lean](Capture.lean)

Two requests share [10, 11]. Request zero replaces 11 with 99. Exactly one request should observe the change.

```sh
lake build MiniKVCache
lake env lean --run MiniKVCache/Demo.lean
```

The offline lab uses three owners, three pages and a write of 77. Switch the spare from 1 to 2 to see the effect of the third owner.

## Follow the page table

A logical owner represents a request and a page number within it. Different owners may share one physical page, as in [paged attention](https://arxiv.org/abs/2309.06180). The demo needs only two physical pages and two lanes per page.

| Operation | Physical page IDs | Owner 0 reads | Owner 1 reads |
|---|---|---|---|
| Initial | [0, 0] | [10, 11] | [10, 11] |
| Write in place | [0, 0] | [10, 99] | [10, 99] |
| Copy, write and redirect | [1, 0] | [10, 99] | [10, 11] |

```lean
import MiniKVCache
open MiniKVCache

#eval (store shared patch 0).view 1 1
#eval (store shared patch 1).view 1 1
example : (applyWrite shared {patch with spare := 0}).isNone = true := by decide
```

In [Pages.lean](Pages.lean), `Available` checks whether any *other* owner still references the proposed destination. Reuse the current page when exclusive. Otherwise copy to an available spare and update the page table. If the supplied spare is taken, reject the operation. The caller proposes a spare, so rejection does not imply global exhaustion.

`store_correct` proves equality of every logical lane after one safe write. `trace_correct` extends the result to all accepted lists of writes. The model assumes serial execution and a complete page table at the point of each operation. It covers neither concurrent updates nor DMA completion.

## Exercise

The guard is sufficient. Is it necessary? Compare a single fixed update with the stronger requirement that **every integer** can be written safely to that lane.

<details>
<summary>Hint and solution</summary>

A particular update may happen to preserve another owner's current data. To refute the all-values claim, choose that owner's old value plus one. See [available_iff](Solution.lean).
</details>
