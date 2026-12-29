# MiniTensor · 两个合法形状，两个相反决定

[全部课程](../README.zh-CN.md) · [English](README.md) · [离线实验](../index.html#MiniTensor/zh) · [实测记录](../examples/observations/README.md) · [Lean](Capture.lean)

查询向量为 [1, 0]，两个键为 [2, 5] 和 [−3, 4]。谁的点积更大？先在仓库根目录执行示例。

```sh
lake build MiniTensor
lake env lean --run MiniTensor/Demo.lean --zh
```

## 沿地址读取

原始缓冲区为 `[99, 2, 5, 99, −3, 4, 99]`。视图从偏移 1 开始，行步长 3，列步长 1，恰好跳过三个占位值。它表示下面的矩阵。

```text
K = [ 2   5 ]
    [-3   4 ]
```

行查询的 `q Kᵀ` 得到 [2, −3]，选择键 0。两个维度恰好都为二，`q K` 的形状也合法，却得到 [2, 5]，选择键 1。[Views.lean](Views.lean) 展示了怎样交换步长、改变读址，同时保持缓冲区不动。`View.fits` 要求每个视图都附带不越界的证明。

```lean
import MiniTensor
open MiniTensor

#eval List.ofFn (scores (basis 0) keys)  -- [2, -3]
#eval List.ofFn (mul (basis 0) keys)     -- [2, 5]
example : ¬Symmetric keys := by
  intro h
  have e := h 0 1
  exact (by decide : keys 0 1 ≠ keys 1 0) e
```

## 怎样测试能发现问题？

[AttentionScore.lean](AttentionScore.lean) 证明了只有当 K 是对称矩阵时，所有整数查询才会一起漏掉这个错误。正向证明用独热向量提取任意矩阵元素，反向证明用对称性替换每一项。只测一个查询恰好相等，不能推出矩阵对称。

这里采用精确整数运算和非负下标，步长与偏移以元素为单位。可对照 [StableHLO dot_general](https://openxla.org/stablehlo/spec#dot_general) 中的收缩轴定义。

## 练习

给定两个形状相同的长方形矩阵，只用独热向量能否判定两者对应的线性映射相同？尝试写出不依赖方阵假设的定理。

<details>
<summary>提示和解答</summary>

在任意输出位置求值，利用 `select` 取回矩阵元素。得到矩阵相等后，就能替换为任意查询。参见 [one_hot_complete](Solution.lean)。若加入非线性后处理，需要重新论证。
</details>
