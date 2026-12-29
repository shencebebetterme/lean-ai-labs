# MiniAttention · 合并局部归一化结果

[全部课程](../README.zh-CN.md) · [English](README.md) · [离线实验](../index.html#MiniAttention/zh) · [实测记录](../examples/observations/README.md) · [Lean](Capture.lean)

两个有效词元的分数为 0、2，标量值为 4、−2。权重取 2⁰ 和 2²，加权平均明显为负。为什么直接合并两个分块的实现却得到了正值？

```sh
lake build MiniAttention
lake env lean --run MiniAttention/Demo.lean --zh
```

离线实验允许分数取到 6，所以设置 `cap = 6`。上例中，分子和分母都放大到原来的 16 倍。检查两种方法各自的均值是否保持不变。

## 先统一单位

分数 `s` 对应的有效词元贡献权重 `2^s` 和加权值 `2^s · v`。每块记录局部峰值 `p`，把两种和都乘以 `2^(cap − p)`。这相当于指数先减去局部峰值，再用一个公共定点因子放大。取 `cap = 2`，局部状态如下。

| 分块 | 峰值 | 权重和 | 加权值之和 | 向峰值 2 对齐 |
|---|---:|---:|---:|---|
| 左 | 0 | 4 | 16 | 两项都除以 4 |
| 右 | 2 | 4 | −8 | 保留 |

直接相加得到 +8/8。对齐后得到 −4/5。这就是[在线 softmax 归一化](https://arxiv.org/abs/1805.02867)中的尺度对齐步骤，本课限定为以二为底、整数分数和精确求和。

```lean
import MiniAttention
open MiniAttention

#eval ((merge left right).moment, (join left right).moment)
example : raw [⟨99, 7, false⟩] = empty := by decide
```

## 怎样读证明

[Online.lean](Online.lean) 的 `rescale` 先证明整数除法不会丢位。`merge_scale` 把两个已存状态对齐到新峰值再合并。`run_correct` 递归使用该等式，覆盖保持词元顺序的任意分块二叉树。所有有效分数都必须有上界 `cap`，被掩码的词元可以超出该范围。

权重和为零时，归一化结果没有定义。定理不覆盖浮点下溢、指数近似或编译后内核。

## 练习

一个被掩码的极高分数会影响分母或峰值吗？准确刻画何时可以用权重和作除数。

<details>
<summary>提示和解答</summary>

被掩码的词元贡献空状态。先归纳证明删除它不影响结果，再证明权重和为正当且仅当至少还有一个有效词元。参见 [mask_ignored 和 defined_iff](Solution.lean)。
</details>
