# Seven CPU experiments · 七组 CPU 实验

Run from the repository root after `lake build`. The saved records require only Python 3.10+ and Lean. Each pair comes from [the same driver](../../tests/capture_experiments.py) with one variation in execution.

在项目根目录执行 `lake build` 后，复验已有记录只需 Python 3.10+ 和 Lean。每组记录由[同一个采集器](../../tests/capture_experiments.py)运行两次得到，每次只改变一个执行条件。

```sh
dir=$(mktemp -d)
good=examples/observations/MiniCollectives.json
bad=examples/observations/MiniCollectives-bad.json
python3 -S scripts/experiments.py "$good" --write "$dir/Ring.lean"
python3 -S scripts/experiments.py "$good" --verify "$dir/Ring.lean"
python3 -S scripts/experiments.py "$bad" --write "$dir/Wrong.lean" || test "$?" = 1
python3 -S scripts/experiments.py "$bad" --verify "$dir/Wrong.lean" || test "$?" = 1
python3 -S tests/experiments.py
```

## What the observations establish · 观测能证明什么

| Lean | Observation and check · 观测和检查 | Intervention · 变化 | Differences · 差异 |
|---|---|---|---|
| [MiniGPU](../../MiniGPU/Capture.lean) | Nine CPU tensor views. Each plane packs 512 outputs as bits, 127 → 0 and 128 → 1, low index first. The unique consistent **fixed** address map is tiled. 九轮探针确定固定读地址函数。 | [Omit transpose](MiniGPU-bad.json) · 遗漏转置 | 504/512 addresses |
| [MiniTensor](../../MiniTensor/Capture.lean) | Two one-hot queries against a 2 × 2 strided view with offset 1, strides (3, 1). The observed matrix acts correctly on all integer queries. 实测基向量的线性延拓给出所有整数查询的得分。 | [Swap axes](MiniTensor-bad.json) · 方阵轴互换 | 2/4 outputs |
| [MiniFloat](../../MiniFloat/Capture.lean) | ml_dtypes E2M1 for both signs of i/8, 0 ≤ i ≤ 48. Check nearest-even codes including both zeros. 检查含正负零的最近偶数舍入。 | [Perturb magnitudes](MiniFloat-bad.json) one float32 step upward before the cast · 转换前幅值上移一个浮点间隔 | 8/98 nibbles |
| [MiniCompiler](../../MiniCompiler/Capture.lean) | All signed byte inputs through a Clang-compiled C function on host integers. The table agrees with truncation toward zero. 对全部有符号字节逐项验证向零截断。 | [Replace division](MiniCompiler-bad.json) with signed right shift · 将除法改为带符号右移 | 64/256 outputs |
| [MiniAttention](../../MiniAttention/Capture.lean) | Two masked chunks with exact powers of two. The observed merge equals the unchunked state even with zero mass. Ratio is meaningful only with positive mass. 验证峰值、质量和一阶矩，质量为零时不作除法。 | [Skip rescaling](MiniAttention-bad.json) · 合并时漏掉重缩放 | 2/9 fields |
| [MiniCollectives](../../MiniCollectives/Capture.lean) | Four local Gloo processes exchange scalar int64 messages and separately run all-reduce. Verify tokens, partial sums and reference. Both runs end with four eights. 两次最终和完全相同，中间值揭示错误。 | [Stride two](MiniCollectives-bad.json) · 步长从一改为二 | 18/36 values |
| [MiniKVCache](../../MiniKVCache/Capture.lean) | Two requests share one page. Check availability, both page IDs and every lane after a write. The non-writer's view is preserved. 检查目标可用性、两项页表和全页内容，推导另一请求视图不变。 | [Mutate shared storage](MiniKVCache-bad.json) · 直接改写共享页 | 4/7 checks |

The `lean-ai-labs/cpu-v1` format takes an exact lab name and its typed `data` from the matching example. See [the input checks](../../scripts/experiments.py) for dimensions and bounds. Captures are UTF-8 JSON up to 16 KiB, with unique keys and no extra fields. The comparison counts and first differences are Python diagnostics. Lean independently checks the record. Success proves `Matches sample` and derives `Spec sample` from the library. Failure proves `¬ Matches sample`. A mismatched observation can still satisfy some weaker conclusion, as the final ring sum illustrates.

输入为不超过 16 KiB 的 UTF-8 JSON，格式为 `lean-ai-labs/cpu-v1`，由固定章节名和对应示例的 `data` 构成。[解析器](../../scripts/experiments.py)检查字段唯一性、大小和范围。差异计数与首个差异由 Python 提供。Lean 独立复验整条记录，通过时由库定理推出 `Spec sample`，失败时证明 `¬ Matches sample`。失败记录仍可能满足较弱的结论，例如最终总和相等。

Exit 0 means agreement. Exit 1 means a verified discrepancy, including when verifying a rejection proof. Exit 2 covers malformed input, proof mismatch or tool error. The verifier regenerates source including the SHA-256 of the input bytes, checks byte equality and submits only regenerated source to Lean. This trusts acquisition, JSON decoding and translation. It does not authenticate the environment. Observing values cannot identify equal-valued senders, verify timing, or establish CUDA, compiler or cache correctness on unmeasured runs.

退出 0 表示一致，1 表示差异已复验，包含核验反例证书的情况。2 表示格式、证书错配或工具故障。验证器从输入字节重新生成含 SHA-256 的源码，逐字节比对，仅提交重新生成的源码。采集、解码、翻译和运行环境来源仍需信任。数值相同的发送方无法仅靠数值辨认。结论不覆盖时序、CUDA、编译器整体或未观测的缓存执行。

## Recapture · 重新采集

On Linux x86-64 with a C linker, Lean's bundled Clang, loopback networking and Python 3.13, run the following commands. The optional libraries are used only for new captures.

实测环境为 Linux x86-64、宿主 C 链接工具、Lean 自带的 Clang、本机回环网络和 Python 3.13。重新采集时才需要安装以下依赖。

```sh
env=$(mktemp -d)
python3.13 -m venv "$env"
"$env/bin/python" -m pip install -r requirements-cpu.txt
"$env/bin/python" tests/capture_torch.py
"$env/bin/python" tests/capture_experiments.py
```

Both drivers compare with the saved bytes by default. Add `--out DIR` to export observations into an empty directory. 两个命令默认比对已保存的字节，增加 `--out DIR` 可导出到空目录。
