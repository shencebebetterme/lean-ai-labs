# MiniCompiler · 漏掉的修正量

[全部课程](../README.zh-CN.md) · [English](README.md) · [离线实验](../index.html#MiniCompiler/zh) · [实测记录](../examples/observations/README.md) · [Lean](Capture.lean)

把 −3 除以二，朝零截断得到 −1，算术右移得到 −2。编译器需要先判断两种操作什么时候一致。

```sh
lake build MiniCompiler
lake env lean --run MiniCompiler/Demo.lean --zh
```

## 看边界

| 输入 x | 源程序除法 | 右移 | 修正再右移 |
|---:|---:|---:|---:|
| −4 | −2 | −2 | −2 |
| −3 | −1 | −2 | −1 |
| −1 | 0 | −1 | 0 |
| 3 | 1 | 1 | 1 |

[Half.lean](Half.lean) 从 Lean 有符号右移和 `Int.tdiv` 的语义推出 `shift_exact`。只有当 `x ≥ 0` 或 x 为偶数时，两者才相等。两项都无法保证时，先给负数加一再右移。实际动机可参考 [LLVM 有符号除法语义](https://llvm.org/docs/LangRef.html#sdiv-instruction)。

```lean
import MiniCompiler
open MiniCompiler

#eval (shift (-1), biased (-1))
example : (shift (-7) ≠ (-7 : Int).tdiv 2) := by decide
example : shift (-6) = (-6 : Int).tdiv 2 := by decide
```

## 优化需要哪些已知条件？

每个节点有非负和偶数两个标记。标记为假只说明暂时不知道。`sound` 假定调用方提供的输入条件为真，再归纳证明各节点的推断成立。`lower_correct` 在此基础上证明所有嵌套除法都能正确改写。

源和目标都使用数学整数。这里不建模固定位宽溢出、无效值、调度或真实 LLVM 优化。示例 `optimistic` 故意给负输入提供错误的前提。

## 练习

`x+x` 和 `twice x` 数学上都是偶数。分析器能同时看出来吗？证明两个表达式再除以二的编译结果都为 x。

<details>
<summary>提示和解答</summary>

分析器单独看加法的两个参数，因此给 `x+x` 保留了多余的修正步骤。对于 `twice x` 则能去掉修正。用两次 `lower_correct` 就无需重新分析生成的代码。参见 [same_value](Solution.lean)。
</details>
