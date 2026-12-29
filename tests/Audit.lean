import Main
import Lean

/-! Check the actual exported theorem names, including the solution modules.
A zero-count or missing import must not make the audit pass. -/
open Lean in
run_cmd do
  let env ← getEnv
  let projects := [`MiniGPU, `MiniTensor, `MiniFloat, `MiniAttention, `MiniCompiler, `MiniCollectives, `MiniAutodiff, `MiniKVCache]
  let required := [
    ``MiniGPU.Capture.sound, ``MiniGPU.nine_iff, ``MiniGPU.need_nine, ``MiniGPU.pack_correct,
    ``MiniTensor.Capture.sound, ``MiniTensor.transpose_view, ``MiniTensor.silent_iff, ``MiniTensor.one_hot_complete,
    ``MiniFloat.Capture.sound, ``MiniFloat.table_correct, ``MiniFloat.nearest_even, ``MiniFloat.delayed_rounding,
    ``MiniAttention.Capture.sound, ``MiniAttention.merge_scale, ``MiniAttention.run_correct, ``MiniAttention.defined_iff,
    ``MiniCompiler.Capture.sound, ``MiniCompiler.lower_correct, ``MiniCompiler.same_value,
    ``MiniCollectives.Capture.sound, ``MiniCollectives.all_reduce, ``MiniCollectives.uniform_blind,
    ``MiniAutodiff.gradient_expansion, ``MiniAutodiff.unique_coefficient, ``MiniAutodiff.Capture.check_iff,
    ``MiniAutodiff.BatchNorm.merge_flatten, ``MiniAutodiff.BatchNorm.centered_identity,
    ``MiniAutodiff.BatchNorm.InCell.unique, ``MiniAutodiff.BatchNorm.prefix_correct,
    ``MiniAutodiff.BatchNorm.sound, ``MiniAutodiff.BatchNorm.matches_iff, ``MiniAutodiff.BatchNorm.same_inputs,
    ``MiniKVCache.Capture.sound, ``MiniKVCache.trace_correct, ``MiniKVCache.available_iff]
  for n in required do
    unless (← getConstInfo n).isTheorem do throwError "Expected a theorem {n}"
  let mut count : Nat := 0
  let mut modules : Nat := 0
  for mod in env.header.moduleNames, data in env.header.moduleData do
    if projects.contains mod.getRoot || mod == `Gallery || mod == `Main then
      modules := modules + 1
      for c in data.constants do
        if c.isAxiom then throwError "Unproved constant {c.name}"
        if c.isTheorem then
          count := count + 1
          for dep in ← collectAxioms c.name do
            unless [``propext, ``Classical.choice, ``Quot.sound].contains dep do
              throwError "Unexpected axiom {dep} in {c.name}"
  if count < required.length then throwError "Missing theorems"
  logInfo m!"Axiom audit passed on {modules} modules and {count} theorems, including generated lemmas."
