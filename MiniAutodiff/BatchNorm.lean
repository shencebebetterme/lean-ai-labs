import MiniAutodiff.BatchMoments

/-!
# One tracked channel through training, backward recomputation and evaluation

Each frame describes one logical training batch. Its snapshot is read after
backward. A checkpoint that reruns a stateful operation can preserve every
training output and still change the observations in this record.
-/
namespace MiniAutodiff.BatchNorm

structure State where
  batches : Nat
  mean : Int
  variance : Int
  deriving DecidableEq

structure Frame where
  chunks : List (List Int)
  training : List Int
  after : State

def Frame.inputs (f : Frame) := f.chunks.flatten

structure Record where
  momentum : Option Nat
  initial : State
  steps : List Frame
  probe : List Int
  evaluation : List Int
  frozen : State

/-- Old state and new batch weights. An absent momentum means cumulative
averaging by batch count, even if the batches contain different row counts. -/
def weights (m : Option Nat) (batches : Nat) : Int × Int :=
  match m with
  | none => (batches, 1)
  | some p => (ticks - p, p)

theorem weights_positive (m : Option Nat) (k : Nat) :
    0 < (weights m k).1 + (weights m k).2 := by
  cases m <;> simp [weights, ticks] <;> omega

/-- Local replay uses merged raw moments. The two denominators for variance
are n*(n-1) in the running buffer and n*n for training normalization. -/
def StepOK (m : Option Nat) (s : State) (f : Frame) : Prop :=
  let p := merge f.chunks
  let w := weights m s.batches
  let q := w.1 + w.2
  2 ≤ p.n ∧ f.after.batches = s.batches + 1 ∧
  f.after.mean * (q * p.n) = w.1 * s.mean * p.n + w.2 * ticks * p.total ∧
  f.after.variance * (q * p.n * (p.n - 1)) =
    w.1 * s.variance * p.n * (p.n - 1) + w.2 * ticks * p.energy ∧
  Fits (fun x => p.n * x - p.total) (epsilonDen * p.energy + p.n * p.n)
    f.inputs f.training

instance (m : Option Nat) (s : State) (f : Frame) : Decidable (StepOK m s f) := by
  unfold StepOK
  infer_instance

def checkSteps (m : Option Nat) : State → List Frame → Bool
  | _, [] => true
  | s, f :: fs => decide (StepOK m s f) && checkSteps m f.after fs

def observed (s : State) (fs : List Frame) : State :=
  fs.foldl (fun _ f => f.after) s

def Matches (r : Record) : Prop :=
  0 < r.steps.length ∧ 0 < r.probe.length ∧ r.momentum.getD 0 ≤ ticks.toNat ∧
  0 ≤ r.initial.variance ∧ checkSteps r.momentum r.initial r.steps = true ∧
  r.frozen = observed r.initial r.steps ∧
  Fits (fun x => ticks * x - r.frozen.mean)
    (ticks * (epsilonDen * r.frozen.variance + ticks)) r.probe r.evaluation

instance (r : Record) : Decidable (Matches r) := by
  unfold Matches
  infer_instance

/-- Independent, unrounded reference. The two numerators stand for Q16
values divided by a common positive denominator. No observed frame state,
training output or evaluation output enters the recurrence. -/
structure Reference where
  batches : Nat
  denominator : Int
  meanNum : Int
  varNum : Int

def start (s : State) : Reference := ⟨s.batches, 1, s.mean, s.variance⟩

def advance (m : Option Nat) (z : Reference) (xs : List Int) : Reference :=
  let n : Int := xs.length
  let w := weights m z.batches
  ⟨z.batches + 1,
    (w.1 + w.2) * n * (n - 1) * z.denominator,
    (n - 1) * (w.1 * n * z.meanNum + w.2 * ticks * xs.sum * z.denominator),
    w.1 * n * (n - 1) * z.varNum + w.2 * ticks * pairSum xs * z.denominator⟩

def rebuild (m : Option Nat) (z : Reference) (fs : List Frame) : Reference :=
  (fs.map Frame.inputs).foldl (advance m) z

structure Represents (s : State) (z : Reference) : Prop where
  batches : s.batches = z.batches
  positive : 0 < z.denominator
  mean : s.mean * z.denominator = z.meanNum
  variance : s.variance * z.denominator = z.varNum

theorem start_correct (s : State) : Represents s (start s) :=
  ⟨rfl, by simp [start], Int.mul_one _, Int.mul_one _⟩

theorem step_correct {m : Option Nat} {s : State} {f : Frame} {z : Reference}
    (hs : Represents s z) (h : StepOK m s f) :
    Represents f.after (advance m z f.inputs) := by
  unfold StepOK at h
  rw [merge_flatten] at h
  obtain ⟨hn, hc, hm, hv, _⟩ := h
  change 2 ≤ (f.inputs.length : Int) at hn
  unfold advance
  refine ⟨hc.trans (congrArg Nat.succ hs.batches), ?_, ?_, ?_⟩
  · exact Int.mul_pos (Int.mul_pos (Int.mul_pos (weights_positive m z.batches)
      (by omega)) (by omega)) hs.positive
  · rw [← hs.batches, ← hs.mean]
    have t := congrArg (fun v => v * ((f.inputs.length : Int) - 1) * z.denominator) hm
    simp only [moments, Frame.inputs] at t ⊢
    grind
  · rw [← hs.batches, ← hs.variance, pair_identity]
    have t := congrArg (fun v => v * z.denominator) hv
    simp only [moments, Frame.inputs] at t ⊢
    grind

/-- Every prefix agrees with replay from the initial buffer and flattened
batches, including the empty prefix and indices past the last frame. -/
theorem prefix_correct {m : Option Nat} {s : State} {fs : List Frame} {z : Reference}
    (hs : Represents s z) (h : checkSteps m s fs = true) (i : Nat) :
    Represents (observed s (fs.take i)) (rebuild m z (fs.take i)) := by
  induction fs generalizing i s z with
  | nil => simpa [observed, rebuild]
  | cons f fs ih =>
    cases i with
    | zero => exact hs
    | succ i =>
      simp only [checkSteps, Bool.and_eq_true, decide_eq_true_eq] at h
      exact ih (step_correct hs h.1) h.2 i

theorem rebuild_count (m : Option Nat) (z : Reference) (fs : List Frame) :
    (rebuild m z fs).batches = z.batches + fs.length := by
  induction fs generalizing z with
  | nil => rfl
  | cons f fs ih =>
    change (rebuild m (advance m z f.inputs) fs).batches = _
    rw [ih]
    simp only [advance, List.length_cons]
    omega

def Training (f : Frame) : Prop :=
  let xs := f.inputs
  let n : Int := xs.length
  UniqueOutputs (fun x => n * x - xs.sum) (epsilonDen * pairSum xs + n * n) xs f.training

theorem training_correct {m : Option Nat} {s : State} {fs : List Frame}
    (h : checkSteps m s fs = true) : ∀ f ∈ fs, Training f := by
  induction fs generalizing s with
  | nil => simp
  | cons f fs ih =>
    simp only [checkSteps, Bool.and_eq_true, decide_eq_true_eq] at h
    refine List.forall_mem_cons.mpr ⟨?_, ih h.2⟩
    have localCheck := h.1
    unfold StepOK at localCheck
    rw [merge_flatten] at localCheck
    unfold Training
    simp only [pair_identity]
    exact localCheck.2.2.2.2.unique

/-- Evaluation uses only the rebuilt reference. Clearing its denominator
scales the centering numerator by w and the squared divisor by w². -/
def Evaluation (z : Reference) (xs ys : List Int) : Prop :=
  let w := z.denominator
  UniqueOutputs (fun x => ticks * x * w - z.meanNum)
    (ticks * (epsilonDen * z.varNum + ticks * w) * w) xs ys

theorem evaluation_iff {s : State} {z : Reference} {xs ys : List Int}
    (hs : Represents s z) : Evaluation z xs ys ↔
      Fits (fun x => ticks * x - s.mean)
        (ticks * (epsilonDen * s.variance + ticks)) xs ys := by
  unfold Evaluation
  have unique {u : Int → Int} {d : Int} :
      UniqueOutputs u d xs ys ↔ Fits u d xs ys := ⟨And.left, Fits.unique⟩
  rw [unique, ← hs.mean, ← hs.variance,
    show ticks * (epsilonDen * (s.variance * z.denominator) + ticks * z.denominator) *
      z.denominator = ticks * (epsilonDen * s.variance + ticks) *
        (z.denominator * z.denominator) by grind]
  simp only [Fits, ← Int.sub_mul, InCell.scale_iff hs.positive]

def Record.reference (r : Record) (fs : List Frame) :=
  rebuild r.momentum (start r.initial) fs

structure Result (r : Record) : Prop where
  every (i : Nat) : Represents (observed r.initial (r.steps.take i))
    (r.reference (r.steps.take i))
  training : ∀ f ∈ r.steps, Training f
  stable : r.frozen = observed r.initial r.steps
  count : r.frozen.batches = r.initial.batches + r.steps.length
  finalState : Represents r.frozen (r.reference r.steps)
  evaluation : Evaluation (r.reference r.steps) r.probe r.evaluation

/-- A locally checked record recovers every prefix of the independent
pairwise reference, as well as the unique training and evaluation ticks. -/
theorem sound {r : Record} (h : Matches r) : Result r := by
  obtain ⟨_, _, _, _, steps, frozen, outputs⟩ := h
  have every := prefix_correct (start_correct r.initial) steps
  have finalState : Represents r.frozen (r.reference r.steps) := by
    rw [frozen]
    simpa [Record.reference] using every r.steps.length
  refine ⟨every, training_correct steps, frozen, ?_, finalState,
    (evaluation_iff finalState).mpr outputs⟩
  rw [finalState.batches, Record.reference, rebuild_count]
  rfl

/-- Preconditions for completeness. In particular, a singleton batch has
no sample variance. A refusal can use these conditions to refute Result. -/
def Admissible (r : Record) : Prop :=
  0 < r.steps.length ∧ 0 < r.probe.length ∧ r.momentum.getD 0 ≤ ticks.toNat ∧
  0 ≤ r.initial.variance ∧ ∀ f ∈ r.steps, 2 ≤ f.inputs.length

instance (r : Record) : Decidable (Admissible r) := by
  unfold Admissible
  infer_instance

private theorem step_complete {m : Option Nat} {s : State} {f : Frame} {z : Reference}
    (hs : Represents s z) (hn : 2 ≤ f.inputs.length)
    (ha : Represents f.after (advance m z f.inputs)) (ht : Training f) :
    StepOK m s f := by
  unfold StepOK
  rw [merge_flatten]
  have hb := ha.batches
  have hm := ha.mean
  have hv := ha.variance
  simp only [advance, ← hs.batches, ← hs.mean, ← hs.variance, pair_identity] at hb hm hv
  refine ⟨?_, hb, ?_, ?_, ?_⟩
  · change 2 ≤ (f.inputs.length : Int)
    omega
  · have hp : 0 < ((f.inputs.length : Int) - 1) * z.denominator :=
      Int.mul_pos (by omega) hs.positive
    apply (Int.mul_eq_mul_right_iff (Int.ne_of_gt hp)).mp
    simp only [moments, Frame.inputs] at hm ⊢
    grind
  · apply (Int.mul_eq_mul_right_iff (Int.ne_of_gt hs.positive)).mp
    simp only [moments, Frame.inputs] at hv ⊢
    grind
  · unfold Training at ht
    simp only [pair_identity] at ht
    exact ht.1

private theorem history_complete {m : Option Nat} {s : State} {fs : List Frame}
    {z : Reference}
    (legal : ∀ f ∈ fs, 2 ≤ f.inputs.length)
    (allSteps : ∀ i, Represents (observed s (fs.take i)) (rebuild m z (fs.take i)))
    (train : ∀ f ∈ fs, Training f) : checkSteps m s fs = true := by
  induction fs generalizing s z with
  | nil => rfl
  | cons f fs ih =>
    simp only [List.forall_mem_cons] at legal train
    simp only [checkSteps, Bool.and_eq_true, decide_eq_true_eq]
    refine ⟨step_complete (z := z) (allSteps 0) legal.1 (allSteps 1) train.1, ?_⟩
    exact ih (z := advance m z f.inputs) legal.2 (fun i => allSteps (i + 1)) train.2

/-- On admissible records every refusal also refutes the semantic result.
For evaluation one must cancel a strictly positive denominator. -/
theorem complete {r : Record} (domain : Admissible r) (ok : Result r) : Matches r := by
  obtain ⟨hs, hp, hm, hv, legal⟩ := domain
  refine ⟨hs, hp, hm, hv,
    history_complete (z := start r.initial) legal ok.every ok.training, ok.stable, ?_⟩
  exact (evaluation_iff ok.finalState).mp ok.evaluation

theorem matches_iff {r : Record} (domain : Admissible r) : Matches r ↔ Result r :=
  ⟨sound, complete domain⟩

theorem Represents.unique {s t : State} {z : Reference}
    (a : Represents s z) (b : Represents t z) : s = t := by
  cases s
  cases t
  rw [State.mk.injEq]
  exact ⟨a.batches.trans b.batches.symm,
    (Int.mul_eq_mul_right_iff (Int.ne_of_gt a.positive)).mp (a.mean.trans b.mean.symm),
    (Int.mul_eq_mul_right_iff (Int.ne_of_gt a.positive)).mp (a.variance.trans b.variance.symm)⟩

private theorem training_unique {fs gs : List Frame}
    (a : ∀ f ∈ fs, Training f) (b : ∀ f ∈ gs, Training f)
    (same : fs.map Frame.inputs = gs.map Frame.inputs) :
    fs.map Frame.training = gs.map Frame.training := by
  induction fs generalizing gs with
  | nil => cases gs <;> simp_all
  | cons f fs ih =>
    cases gs with
    | nil => simp at same
    | cons g gs =>
      simp only [List.map_cons, List.cons.injEq] at same ⊢
      simp only [List.forall_mem_cons] at a b
      have hg := b.1
      unfold Training at hg
      rw [← same.1] at hg
      exact ⟨(a.1.2 _ hg.1).symm, ih a.2 b.2 same.2⟩

/-- The chunk boundaries may differ. Ordered rows, logical batch boundaries,
the initial state, momentum and queries determine all accepted observations. -/
theorem same_inputs {r t : Record} (hr : Matches r) (ht : Matches t)
    (hm : r.momentum = t.momentum) (hi : r.initial = t.initial)
    (hx : r.steps.map Frame.inputs = t.steps.map Frame.inputs) (hp : r.probe = t.probe) :
    (∀ i, observed r.initial (r.steps.take i) = observed t.initial (t.steps.take i)) ∧
    r.steps.map Frame.training = t.steps.map Frame.training ∧
    r.frozen = t.frozen ∧ r.evaluation = t.evaluation := by
  have a := sound hr
  have b := sound ht
  have same : r.reference r.steps = t.reference t.steps := by
    simp only [Record.reference, rebuild, hm, hi, hx]
  refine ⟨?_, training_unique a.training b.training hx, ?_, ?_⟩
  · intro i
    have eq : r.reference (r.steps.take i) = t.reference (t.steps.take i) := by
      simp only [Record.reference, rebuild, List.map_take, hm, hi, hx]
    exact Represents.unique (eq ▸ a.every i) (b.every i)
  · exact Represents.unique (same ▸ a.finalState) b.finalState
  · have eval := a.evaluation
    rw [same, hp] at eval
    exact b.evaluation.2 _ eval.1

end MiniAutodiff.BatchNorm
