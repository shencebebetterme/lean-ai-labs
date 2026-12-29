# MiniFloat · 连加一百次 0.5

[全部课程](../README.zh-CN.md) · [English](README.md) · [离线实验](../index.html#MiniFloat/zh) · [实测记录](../examples/observations/README.md) · [Lean](Capture.lean)

从 2 开始。每次加 0.5 后都舍入到四位浮点格式，重复一百次，结果会动一下吗？

```sh
lake build MiniFloat
lake env lean --run MiniFloat/Demo.lean --zh
```

## 用八分之一作单位

一位符号、两位指数和一位尾数构成 E2M1。用 1/8 作单位，中点也能精确表示。参见 [OCP MX 规范](https://www.opencompute.org/documents/ocp-microxcaling-mx-specification-v1-1-0/) 的 E2M1 元素格式。本课固定缩放因子为 1。

| 幅值编码 | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 数值 | 0 | 0.5 | 1 | 1.5 | 2 | 3 | 4 | 6 |
| 单位数 | 0 | 4 | 8 | 12 | 16 | 24 | 32 | 48 |

2 和 3 的中点占 20 个单位。编码 4 的最低位为零，恰好平局时选择它。从 2 开始逐次舍入，两次加法都得到 2。先合并两份增量，再加到 2 上，就能精确得到 3。

```lean
import MiniFloat
open MiniFloat

#eval ((repeatHalf 100).ticks, (once 100).ticks)  -- (16, 48)
example : (convert true 0).encode = 8 := by decide
example : (quantize 20).code = 4 := by decide
```

[E2M1.lean](E2M1.lean) 证明了七个阈值比较对任意自然数单位的输入都选择距离最近的幅值，平局时选最低位为零的编码。在表示范围内，绝对误差最多八个单位，输入为 40 时取到上界。再大的输入会饱和到幅值 6，此上界不再保证成立。符号单独保存，零也有正负。加法示例只涉及非负数。

## 练习

从第几次增量起，逐步舍入和最后只舍入一次的结果会不同？之后还会重新相等吗？

<details>
<summary>提示和解答</summary>

归纳证明逐步舍入的值一直停在 2。只舍入一次的值仅在增量次数为 0 和 1 时与之相等。参见 [delayed_rounding](Solution.lean)。这里假定每次运算都按指定格式舍入，没有假设任何硬件累加器位宽。
</details>
