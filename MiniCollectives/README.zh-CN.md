# MiniCollectives · 四个节点，两个环

[全部课程](../README.zh-CN.md) · [English](README.md) · [离线实验](../index.html#MiniCollectives/zh) · [实测记录](../examples/observations/README.md) · [Lean](Capture.lean)

四个节点各持有 1、2、4、8。经过三轮，所有节点都应得到 15。把邻居步长改为二，没有任何节点得到 15。

```sh
lake build MiniCollectives
lake env lean --run MiniCollectives/Demo.lean --zh
```

## 追踪第零号节点

[全归约](https://docs.nvidia.com/deeplearning/nccl/user-guide/docs/usage/collectives.html#allreduce)要求所有参与者拿到同一个归约结果。在这里的标量算法中，每个节点保留本地总和，每轮转发一个收到的数据项。沿环移动的是这个数据项的来源编号，总和一直留在原地。

| 轮次 | 步长一的数据 | 总和 | 步长二的数据 | 总和 |
|---:|---:|---:|---:|---:|
| 0 | 1 | 1 | 1 | 1 |
| 1 | 2 | 3 | 4 | 5 |
| 2 | 4 | 7 | 1 | 6 |
| 3 | 8 | 15 | 4 | 10 |

步长二时的另一个环把 2 和 8 各传递两次，得到 20。这里用二的幂让路径直观易读。但允许同一项重复时会产生进位，不能只看总和的位模式来证明每项来源。

```lean
import MiniCollectives
open MiniCollectives

#eval List.ofFn (run 1 flags 3).total
#eval List.ofFn (run 2 flags 3).total
example : (run 1 flags 3).total 0 = (List.ofFn flags).sum := all_reduce _ _
```

## 为什么对任意正数个节点都成立？

[Ring.lean](Ring.lean) 先证明任意步长时的来源下标，`running_sum` 再把累加值表示为沿路径的和。步长一时，一个完整周期的窗口向前移一位，移出项和移入项完全相同。因此任意节点的总和都等于第零号节点的总和，而后者恰好遍历整个输入。

数学模型使用精确整数加法，假定同步传递且消息可靠。这里没有验证浮点效应或分块通信协议。

## 练习

每个节点都发送同一个数，这种测试能否在上述模型中发现步长错误？

<details>
<summary>提示和解答</summary>

无论步长如何，路径中的项数都一样。每项取值相同，即使传错数据也得到同样的和。参见 [uniform_blind](Solution.lean)。
</details>
