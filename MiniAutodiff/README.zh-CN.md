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

## BatchNorm

**训练输出全部一致，评估结果还会变吗？** PyTorch CPU 的[直接执行记录](../examples/batchnorm/direct.json)和[激活检查点记录](../examples/batchnorm/checkpoint.json)使用相同输入和初态，14 个训练输出的刻度全部相同。把整层放入非重入激活检查点后，反向传播重算该层，运行统计量也随之重复更新。本实验要求每个逻辑训练批次只更新一次。这里的偏差来自实验选择的检查点位置。

| 四批反向传播后 | 直接执行 | 整层启用检查点 |
|---|---:|---:|
| `num_batches_tracked` | 4 | 8 |
| 运行均值的 Q16 刻度 | 118784 | 148224 |
| 运行方差的 Q16 刻度 | 258048 | 135424 |
| 输入 2 时的评估输出刻度 | 6193 | −11932 |

[第三份记录](../examples/batchnorm/cumulative.json)先用一批数据预热，随后三批分别有 5、2、3 行。取 `momentum=None` 时，每个**批次**在累计平均值中占相同权重。

### 重建运行缓冲区

采集程序先拼接分块，再调用单通道 `BatchNorm1d`。[Lean 合并各块的原始矩](BatchMoments.lean)。设 n 行数据的和为 S，平方和为 Q，合并后得到 `E = nQ − S²`。定理 `pair_identity` 和 `centered_identity` 证明 E 等于所有无序样本对的差值平方和，也等于离均差平方和的 n 倍。

| 量 | 精确模型 |
|---|---|
| 均值 | S / n |
| 训练输出使用的方差 | E / n² |
| 进入运行更新的方差 | E / (n · (n − 1)) |
| 每次运行更新 | (1 − w) · 旧值 + w · 当前批次统计量 |

权重 w 可以固定，也可以取 `1 / (旧计数 + 1)`。[参考递推](BatchNorm.lean)使用拼接后的输入、两两差值和公共分母，不读取任何中间观测。评估使用最终运行均值与方差，缓冲区必须保持不变。两种模式下的归一化结果均为 `(x − 均值) / sqrt(方差 + 1/100000)`。内核检查符号和平方后的上下界，确认输出刻度最接近目标，误差必须严格小于半个刻度。恰好在中点时拒绝。

在模型定义域内，定理 `matches_iff` 给出局部检查通过的充要条件。每一步状态都应等于该前缀的重建结果，训练和评估输出刻度均由参考模型唯一确定，终态计数正确，评估时状态保持不变。定理 `same_inputs` 允许两个通过检查的运行在同一逻辑批次内部采用不同分块方式，证明它们的各步状态和输出仍然相同。

### 只修改第一步运行方差

首批均值为 1，E = 144。权重取 1/2，初始方差为 1，若将 144/16 用于运行更新，会得到 5。使用样本方差 144/12，则得到 6.5。换算为 Q16 刻度，分别是 327680 和 425984。只改这一份快照可以保留全部输出和最终状态，但首个前缀无法通过检查。

```lean
import MiniAutodiff
open MiniAutodiff.BatchNorm

def firstFrame (v : Int) : Frame :=
  ⟨[[-2], [-2], [4, 4]], [-65536, -65536, 65536, 65536], ⟨1, 32768, v⟩⟩

example : StepOK (some 32768) ⟨0, 0, 65536⟩ (firstFrame 425984) := by decide +kernel
example : ¬ StepOK (some 32768) ⟨0, 0, 65536⟩ (firstFrame 327680) := by decide +kernel
```

### 采集与核验

在仓库根目录运行 `lake build` 后，[离线命令行](../scripts/batchnorm.py)只需 Python 标准库。以下两条命令都返回 JSON，退出 1。生成的证明说明检查器拒绝这份记录，并证明对应的语义结论不成立。一致的记录退出 0，格式错误、证书错配或工具故障退出 2。核验时逐字节对照重新生成的证书，内含完整输入的 SHA-256，只将新生成的源码送入 Lean，以 `--trust=0` 检查。

```sh
out=$(mktemp -d)
bad=examples/batchnorm/checkpoint.json
python3 -S scripts/batchnorm.py "$bad" --write "$out/Repeated.lean"
python3 -S scripts/batchnorm.py "$bad" --verify "$out/Repeated.lean"
```

实测环境使用 Python 3.13 和[锁定的 CPU 依赖](../requirements-cpu.txt)。[采集程序](../tests/capture_batchnorm.py)在每次反向传播后读取实际缓冲区。[差分测试](../tests/compare_batchnorm.py)分别采用三种检查点设置，运行同一组 72 个用例。只对无状态平方运算启用检查点时，全部 72 份记录与直接执行一致。整层启用时，72 次计数均翻倍，其中 36 次评估刻度依然相同，分别是权重为 0、1 和单批累计平均的情形。216 次实测中，直接执行与只重算平方操作的相同记录共用一份证明，内核共核验 144 份。

```sh
work=$(mktemp -d)
python3.13 -m venv "$work/env"
"$work/env/bin/python" -m pip install -r requirements-cpu.txt
"$work/env/bin/python" tests/capture_batchnorm.py "$work/fresh"
diff -ru examples/batchnorm "$work/fresh"
"$work/env/bin/python" tests/compare_batchnorm.py
```

### 模型范围与输入格式

格式 `batchnorm1d-f64-cpu-q16-v1` 覆盖单个跟踪运行状态的 CPU float64 通道，取 `affine=False`。每个 Q16 刻度表示 1/65536。运行缓冲区必须精确落在网格上，输出则舍入到网格。证明不覆盖任意 IEEE 舍入、梯度、多通道相互作用或进程间同步。逻辑批次边界、初始缓冲区、观测提取、JSON 解析和字节绑定属于信任边界。检查点位置由采集代码给出，单凭记录无法判断偏差的原因。

- UTF-8 对象不超过 16 KiB，字段为 `schema`、`momentum`（null 或 0 至 65536 个刻度）、`initial`、`steps`、`probe`、`evaluation` 和 `frozen`。拒绝重复或未知字段。
- 训练共 1 至 6 步，每步含总计 2 至 16 行的非空整数分块 `chunks`、等长输出向量 `training` 和快照 `after`。评估输入 `probe` 含 1 至 16 个整数，各对应一个 `evaluation` 刻度。输入绝对值最多为 8192。
- 每份快照含 0 至 2³¹−1 范围内的 `num_batches_tracked`、`running_mean` 和非负的 `running_var`。缓冲区和输出刻度均为绝对值不超过 2⁵³ 的整数。整数位置不接受 JSON 布尔值和浮点数。
