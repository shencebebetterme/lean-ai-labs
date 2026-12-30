# Lean AI Labs · AI 系统实验室

通过八个 Lean 4 实验，从 CPU 实测出发，验证张量布局、梯度、注意力和分布式执行。

[English](README.md) · [八个实验](#从反例选课) · [离线实验页](index.html) · [LeanFactory](https://github.com/shencebebetterme/LeanFactory/blob/main/README.zh-CN.md)

> **4 个批次，BatchNorm 更新了 8 次。在 Q16 网格上，14 个训练输出都对得上，4 个评估输出却全部改变。**

给模型加激活检查点时，先看反向传播后的运行统计量。这组 [PyTorch CPU 实验](tests/capture_batchnorm.py)把整个 `BatchNorm1d` 层放进检查点，反向重算让均值、方差和批次计数都多更新了一次。

## 跟踪反向传播中的 BatchNorm 状态

安装[指定的 Lean 工具链](lean-toolchain)和 Python 3.10+ 后，在仓库根目录离线复验这两份记录。只需 Python 标准库。

```sh
lake build MiniAutodiff.BatchNorm
python3 -S scripts/batchnorm.py examples/batchnorm/direct.json

# 反例，预期退出码 1
python3 -S scripts/batchnorm.py examples/batchnorm/checkpoint.json
```

| [复验结果](scripts/batchnorm.py)与实测输出 | [直接执行](examples/batchnorm/direct.json) | [整层重算](examples/batchnorm/checkpoint.json) |
|---|---:|---:|
| `observed_batches` | 4 | 8 |
| `errors.training` | 0 | 0 |
| `errors.evaluation` | 0 | 4 |
| 输入 2 时的评估输出（Q16 刻度） | 6,193 | −11,932 |
| 退出码 | 0 | 1 |

每个刻度代表 1/65,536。第一批结束后，`num_batches_tracked` 就已经是 2，预期为 1。要避免重复更新，可以把检查点移到层后的无状态平方运算上。[72 组对照实验](tests/compare_batchnorm.py)中，这样做均与直接执行的记录一致。

[Lean](MiniAutodiff/BatchNorm.lean)从初态和有序输入逐批重建状态，要求每个逻辑批次更新一次。证明依赖可信的批次边界与采集，覆盖单个 CPU 通道、精确落在 Q16 网格上的运行统计量和误差严格小于半个刻度的输出。退出码 1 表示内核确认记录违反了约定，2 表示输入、证书或工具错误。

使用同一组退出码[签发与核验证书](MiniAutodiff/README.zh-CN.md#batchnorm)，还可以复验[累积平均](examples/batchnorm/cumulative.json)的记录。离线测试拒绝 99 个单字段改动，接受同一批次的 45 种其他分块方式。

```sh
out=$(mktemp -d)
python3 -S scripts/batchnorm.py examples/batchnorm/direct.json --write "$out/Batch.lean"
python3 -S scripts/batchnorm.py examples/batchnorm/direct.json --verify "$out/Batch.lean"
python3 -S scripts/batchnorm.py examples/batchnorm/cumulative.json
```

## 运行

八个 Lean 4 实验把 CPU 实测记录与形式化证明联系起来，涵盖张量寻址、数值格式、自动微分、编译、通信、注意力和缓存。每个实验都提供可执行反例、练习和经过核验的解答。证明模块只依赖 Lean 4.35.0 标准库，可离线运行。

[复验命令与证明](https://github.com/shencebebetterme/LeanFactory/blob/main/PROJECTS.md#lean-ai-labs)

安装 [Elan](https://lean-lang.org/install/) 后，从仓库根目录执行。

```sh
lake build
lake exe academy --zh
lake exe academy MiniAttention --zh
lake exe academy MiniAutodiff --json
lake exe academy MiniGPU --samples
```

也可以只构建一课，再用 Lean 解释器运行对应的入口。

```sh
lake build MiniTensor
lake env lean --run MiniTensor/Demo.lean --zh
```

## 从反例选课

| 项目 | 现象 | 一般结论 |
|---|---|---|
| [MiniGPU](MiniGPU/README.zh-CN.md) | 504 个地址错位仍通过常数测试 | [九组二值测试足以识别每个地址](MiniGPU/Tile.lean) |
| [MiniTensor](MiniTensor/README.zh-CN.md) | 形状正确的 2 × 2 矩阵乘法选错了键 | [所有查询都发现不了转置错误的充要条件](MiniTensor/AttentionScore.lean) |
| [MiniFloat](MiniFloat/README.zh-CN.md) | 2 连加两次 0.5 仍得 2 | [E2M1 数值网格上的最近偶数舍入](MiniFloat/E2M1.lean) |
| [MiniAttention](MiniAttention/README.zh-CN.md) | 两个分块合并后，−4/5 变成 +1 | [任意二叉归约树上的精确尺度对齐](MiniAttention/Online.lean) |
| [MiniCompiler](MiniCompiler/README.zh-CN.md) | 把除法替换为右移后，−1 变成 −2 | [按非负性与奇偶性生成正确的目标代码](MiniCompiler/Half.lean) |
| [MiniCollectives](MiniCollectives/README.zh-CN.md) | 步长二让一半节点被重复计数 | [任意正数个节点的环形全归约](MiniCollectives/Ring.lean) |
| [MiniAutodiff](MiniAutodiff/README.zh-CN.md) | 输入被复用，梯度从 7 变成 1 | [反向累加结果等于精确的一次项系数](MiniAutodiff/Reverse.lean) |
| [MiniKVCache](MiniKVCache/README.zh-CN.md) | 一个请求改写了另一个请求的缓存 | [任意通过检查的写入序列保持逻辑语义](MiniKVCache/Pages.lean) |

## 识别分块读取地址

**先动手。** 在本地浏览器中打开 [index.html](index.html)，切换至中文，就能自选输入重放八组实验。试着把 GPU 实验的行列固定在 (1, 0)，测试位从 2 改到 0，检查哪处地址错位突然看不见了。页面使用预先记录的 Lean 求值结果，无需联网或安装其他工具。

**512 个地址中有 504 个错位，为什么一次测试还能全过？** 按普通行优先顺序写入，再按 GPU 分块布局读取，只要所有位置都存同一个数，错排就看不出来。给每个地址贴上九位二进制标签，分九次读取，就能恢复全部来源。只用两种测试值、预先固定输入、要求能分辨任意固定读址映射时，九次也是下界。可以先读[构造](MiniGPU/Tile.lean)和[计数证明](MiniGPU/LowerBound.lean)。

## 复验另外七组 CPU 实验

[七组真实观测和反例](examples/observations/README.md)覆盖 PyTorch 张量与四进程 Gloo、ml_dtypes 低精度转换和 Clang 编译的 C 函数。通信实验中，两次执行的四个进程最终都得到 8。步长错误的执行仍有 18 个中间值不符。以下命令可生成和核验对应的反例证书，两次都应退出 1。正常记录退出 0，格式、证书或工具错误退出 2。

```sh
out=$(mktemp -d)
casefile=examples/observations/MiniCollectives-bad.json
python3 -S scripts/experiments.py "$casefile" --write "$out/Ring.lean"
python3 -S scripts/experiments.py "$casefile" --verify "$out/Ring.lean"
```

## 复验 FX 计算图

PyTorch 的[正常记录](examples/autodiff.json)和[故障记录](examples/bad-gradient.json)使用相同的标量计算图、输入 (3, −2)、种子 −3 和初始梯度 (5, 7)。两次输出都是 −24。第二次通过反向传播钩子把第一项增量清零，梯度由 (47, −29) 变为 (5, −29)。

```sh
lake build
out=$(mktemp -d)
python3 scripts/autodiff.py examples/autodiff.json --write "$out/Gradient.lean"
python3 scripts/autodiff.py examples/autodiff.json --verify "$out/Gradient.lean"
python3 scripts/autodiff.py examples/bad-gradient.json  # 退出 1
```

[双向定理](MiniAutodiff/Capture.lean)刻画了接受记录的充要条件。Lean 根据槽位引用重建表达式。逐个扰动输入时，各项实测梯度增量必须是带种子输出展开中唯一的一次项系数，余项可被步长的平方整除。[命令行](scripts/autodiff.py)用内核复验通过（0）或拒绝（1）。输入格式错误、证书与输入错配、工具故障均退出 2。验证器重新生成含输入 SHA-256 的证书，逐字节比较，仅执行自己生成的源码。

模型处理标量整数加法和乘法，最多 4 个输入、16 条指令、展开后 63 个节点。记录来源、计算图导出和 JSON 解析属于信任边界。这些 CPU float64 小样例可用精确整数描述，定理不保证任意浮点舍入。安装 PyTorch 后运行 `python3 tests/capture_torch.py`，即可重新采集两份记录并核对 13 × 13 网格上的 338 次反向传播。实测版本为 2.8.0 CPU。

## 复核

```sh
./scripts/check.sh
```

除 Lean 工具链外，完整检查还需要 Bash 和 Python 3.10 以上。脚本将构建警告视为错误，执行[公理审计](tests/Audit.lean)，用 `leanchecker` 重放库及命令行模块，逐个运行八个入口，并用 [Python 标准库独立重算 2,647 行样本](tests/reference.py)。定理依赖只允许 `propext`、`Classical.choice` 和 `Quot.sound`。

两种 JSON 输出都是数组，每课占一个元素。单课命令输出长度为一的数组。`--samples` 还会列出字段名及整行整数。用 `lake exe academy --help` 查看课程清单。

[离线实验页](index.html)用 [JavaScript](web/lab.js) 展示样本，滑块选择已记录的输入。浏览器不会运行证明检查器。修改样本定义或 `web/` 后，运行 `lake build && python3 scripts/render.py` 重新生成页面。常规检查会对照最新求值结果复核页面。要额外运行[浏览器测试](tests/browser.py)，请在安装了 Python Playwright 的环境中执行 `CHROME_BIN=/path/to/chromium python3 tests/browser.py`。

每个定理都有明确的模型范围，例如有限视图、整数、精确二进制有理权重或顺序存储。本项目不运行厂商 GPU 内核，不验证完整编译产物，也不对执行速度和并发事务作保证。
