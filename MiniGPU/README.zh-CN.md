# MiniGPU · 找到读错的缩放因子

[全部课程](../README.zh-CN.md) · [English](README.md) · [离线实验](../index.html#MiniGPU/zh) · [实测记录](../examples/observations/README.md) · [Lean](Capture.lean)

512 个位置里有 **504 个地址错位**，为什么测试还能通过？请在仓库根目录运行。

```sh
lake build MiniGPU
lake env lean --run MiniGPU/Demo.lean --zh
```

## 追踪一次读取

每块缩放表有 128 行、4 列。这里的行列指向缩放因子。[NVIDIA 的 128 × 4 布局](https://nvidia.github.io/cudnn-frontend/mxfp8-scale-factor-128x4-layout/)把每行四个值放在一起，行顺序依次为 0、32、64、96、1、33……。下表的偏移以字节为单位。

| 坐标 | 普通行优先 | 分块地址 |
|---|---:|---:|
| (0, 0) | 0 | 0 |
| (1, 0) | 4 | 16 |
| (32, 0) | 128 | 4 |

在 [Tile.lean](Tile.lean) 中，两个公式分别是 `4r+c` 和 `16(r mod 32)+4⌊r/32⌋+c`。令它们相等，只有第 0 和 127 行满足，因此仅八个位置一致。缩放值全为 1 时，读错也察觉不到。试试读取地址的第 2 位。此时地址 4 存 E8M0 编码 128，表示 2，而地址 16 存码 127，表示 1。拿这两个值与 1.5 比较，结果就会翻转。

```lean
import MiniGPU
open MiniGPU

#eval (rowMajor (1, 0), tiled (1, 0))  -- (4, 16)
#eval (observe rowMajor (probe 2) (1, 0), observe tiled (probe 2) (1, 0))
example : wins rowMajor ≠ wins tiled := by decide
```

## 为什么九次刚好够？

把九位二进制地址作为标签，每次测试读取一个位平面。`nine_iff` 从这九次观测恢复每个位置的读址。换一套更聪明的二值测试，八次够吗？[LowerBound.lean](LowerBound.lean) 对任意预先固定的方案计数。即使只考虑所有单元都读同一位置的映射，也要能区分 512 个地址，而八次最多只有 256 种观测串。

定理假设读址不随输入内容变化，而且能逐位置观察数值。只观察矩阵乘法的最终总和就不满足条件。这里验证的是内存布局，没有执行 GPU 指令。

## 练习

源缓冲区按行存储。给定一个**目标**物理位置，先用 `tiled` 还是 `unpack` 找回源地址？写一个单行打包函数，再证明它对任意元素类型都正确。

<details>
<summary>提示和解答</summary>

先从目标位置恢复逻辑坐标，再求源地址。对函数等式使用外延性，就能用上 `read_write`。参见 [pack_correct](Solution.lean)。
</details>
