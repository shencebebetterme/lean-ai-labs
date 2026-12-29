# MiniAutodiff · 一个变量，三份贡献

[全部课程](../README.zh-CN.md) · [English](README.md) · [离线实验](../index.html#MiniAutodiff/zh)

对标量损失 `x*x+x` 反向传播，取 x = 3，初始种子为 1。即使每个叶节点都访问到了，为什么计算出的梯度可能只有 1？

```sh
lake build MiniAutodiff
lake env lean --run MiniAutodiff/Demo.lean --zh
```

离线实验还计算 `xy + x²y`。固定 x，改变 y，哪一项偏导数会变化？把种子设为 −3 时，初值为 5 的 x 梯度怎样更新？

## 追踪反向传播

三个叶节点都引用同一个输入下标。乘法给两个因子分别传回 3，加法还把 1 直接传给最后一个 x。两种实现的遍历次序完全一样。

| 当前贡献 | 累加后的缓冲值 | 覆盖后的缓冲值 |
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

## 从代码到数学定义

[Reverse.lean](Reverse.lean) 分别定义一次项系数的正向求值器和可替换叶节点更新方式的反向求值器。对任意输入下标、初始种子和已有缓冲区，`accumulation` 证明新缓冲值等于旧值加上种子乘正向系数。

为什么这个系数有数学意义？对每个整数步长 t，都能推出下式。

```text
f(x + t d) = f(x) + t · forward(x,d) + t² · r
```

余项系数 r 是一个可依赖 t 的整数。方向 d 取为坐标向量，就得到相应的反向梯度分量。模型覆盖精确整数多项式表达式树，允许重复引用输入下标。这里没有加入其他非线性原语、张量原地写入或浮点误差。

## 练习

另一个整数系数有没有可能对**每个**步长 t 都满足这个余项性质？为什么只取 1 和 −1 不够？

<details>
<summary>提示和解答</summary>

两次展开相减并除去非零步长，两个系数之差就必须是 t 的整数倍。取 t 为该差绝对值加一，只能得到差为零。正负单位步长本身没有整除约束。参见 [unique_coefficient](Solution.lean)。
</details>
