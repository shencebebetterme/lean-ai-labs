# MiniKVCache · 同一页，两个所有者

[全部课程](../README.zh-CN.md) · [English](README.md) · [离线实验](../index.html#MiniKVCache/zh) · [实测记录](../examples/observations/README.md) · [Lean](Capture.lean)

两条请求共享 [10, 11]。请求零把 11 改为 99，只有它自己应该看见变化。

```sh
lake build MiniKVCache
lake env lean --run MiniKVCache/Demo.lean --zh
```

离线实验使用三个所有者、三个页面，写入值为 77。把备用页从 1 改为 2，试试第三位所有者如何影响能否写入。

## 跟着页表走

把请求编号与请求内的逻辑页号组合成一个所有者编号。不同的所有者可以共享同一物理页，可参考[分页注意力](https://arxiv.org/abs/2309.06180)。本例只需两个物理页，每页有两个位置。

| 操作 | 物理页号 | 所有者 0 读到 | 所有者 1 读到 |
|---|---|---|---|
| 初始 | [0, 0] | [10, 11] | [10, 11] |
| 原地写 | [0, 0] | [10, 99] | [10, 99] |
| 复制、写入、更新页表 | [1, 0] | [10, 99] | [10, 11] |

```lean
import MiniKVCache
open MiniKVCache

#eval (store shared patch 0).view 1 1
#eval (store shared patch 1).view 1 1
example : (applyWrite shared {patch with spare := 0}).isNone = true := by decide
```

[Pages.lean](Pages.lean) 的 `Available` 检查是否有**其他**所有者仍引用目标页。独占者可原地更新，共享者需要先复制页面再改页表。若候选备用页已被占用，本次操作被拒绝。候选由调用者提供，因此拒绝不能说明所有物理页都已用完。

`store_correct` 证明一次安全写入后所有逻辑位置的值符合预期。`trace_correct` 将结论推广到任意通过检查的写入序列。每次操作假定页表完整、顺序执行，没有覆盖并发更新或 DMA 完成条件。

## 练习

我们已经知道检查条件足够。它也必要吗？比较一次特定写入与更强的要求，即在该位置写入**任意整数**都正确。

<details>
<summary>提示和解答</summary>

一次写入可能恰好让其他所有者仍然读到原值。要否定所有取值都正确，选择那个所有者的旧值加一即可。参见 [available_iff](Solution.lean)。
</details>
