import MiniAutodiff.Reverse

/-!
# Replaying a scalar FX graph

Inputs occupy the first slots. Each binary instruction reads two existing slots,
then appends its result. Reusing a slot keeps both occurrences in the denotation.
-/
namespace MiniAutodiff.Capture

inductive Op where
  | add (a b : Nat)
  | mul (a b : Nat)

def run (slots : List Expr) : List Op → Option (List Expr)
  | [] => some slots
  | op :: rest => do
    let (f, a, b) := match op with
      | .add a b => (Expr.plus, a, b)
      | .mul a b => (Expr.prod, a, b)
    let left ← slots[a]?
    let right ← slots[b]?
    run (slots ++ [f left right]) rest

structure Record where
  inputs : List Int
  ops : List Op
  output : Nat
  seed : Int
  initial : List Int
  value : Int
  observed : List Int

def Record.expression (c : Record) : Option Expr := do
  let slots ← run ((List.range c.inputs.length).map Expr.leaf) c.ops
  slots[c.output]?

def vec (xs : List Int) : Vec := fun i => xs[i]?.getD 0

def check (c : Record) : Bool :=
  match c.expression with
  | none => false
  | some e =>
    c.initial.length == c.inputs.length &&
    c.observed == (List.range c.inputs.length).map
      (back addAt (vec c.inputs) e c.seed (vec c.initial)) &&
    c.value == eval (vec c.inputs) e

/-- Every returned gradient minus its previous buffer is the linear term
of the seeded polynomial at that input. This property doesn't mention
the reverse sweep, its update order, or the forward derivative algorithm. -/
def Accurate (c : Record) : Prop :=
  ∃ e, c.expression = some e ∧
    c.value = eval (vec c.inputs) e ∧
    c.initial.length = c.inputs.length ∧ c.observed.length = c.inputs.length ∧
    ∀ i, i < c.inputs.length → ∃ g b, c.observed[i]? = some g ∧
      c.initial[i]? = some b ∧ ∀ t : Int, ∃ r : Int,
      c.seed * eval (perturb (vec c.inputs) (unit i) t) e =
        c.seed * c.value + t * (g - b) + t^2 * r

theorem accurate (c : Record) (h : check c = true) : Accurate c := by
  unfold check at h
  split at h
  · contradiction
  next e he =>
    simp only [Bool.and_eq_true, beq_iff_eq] at h
    obtain ⟨⟨hi, hg⟩, hv⟩ := h
    refine ⟨e, he, hv, hi, by rw [hg]; simp, ?_⟩
    intro i hil
    have hinit : i < c.initial.length := hi.symm ▸ hil
    refine ⟨back addAt (vec c.inputs) e c.seed (vec c.initial) i,
      vec c.initial i, ?_, ?_, ?_⟩
    · rw [hg, List.getElem?_map, List.getElem?_eq_getElem (by simpa)]
      simp
    · simp [vec, hinit]
    · intro t
      obtain ⟨r, hr⟩ := expansion e (vec c.inputs) (unit i) t
      refine ⟨c.seed * r, ?_⟩
      rw [accumulation, hv, hr]
      grind

/-- Two exact expansions of the same integer polynomial determine the same
coefficient even at a zero seed. -/
private theorem unique (f : Int → Int) (v a b : Int)
    (ha : ∀ t : Int, ∃ r : Int, f t = v + t * a + t^2 * r)
    (hb : ∀ t : Int, ∃ r : Int, f t = v + t * b + t^2 * r) : a = b := by
  let t : Int := (a - b).natAbs + 1
  have hn : t ≠ 0 := by unfold t; omega
  obtain ⟨r, hr⟩ := ha t
  obtain ⟨s, hs⟩ := hb t
  have divides : t ∣ a - b := by
    apply Int.dvd_of_mul_dvd_mul_left hn
    exact ⟨s - r, by grind⟩
  by_cases h : a = b
  · exact h
  · have large := Nat.le_of_dvd (by omega) (Int.natAbs_dvd_natAbs.mpr divides)
    unfold t at large
    omega

theorem check_iff (c : Record) : check c = true ↔ Accurate c := by
  refine ⟨accurate c, ?_⟩
  rintro ⟨e, he, hv, hi, hg, obs⟩
  simp only [check, he, Bool.and_eq_true, beq_iff_eq]
  refine ⟨⟨hi, ?_⟩, hv⟩
  apply List.ext_getElem
  · simp [hg]
  intro i h₁ h₂
  obtain ⟨g, b, ho, hb, hex⟩ := obs i (by omega)
  have hcoeff := unique (fun t => c.seed * eval (perturb (vec c.inputs) (unit i) t) e)
    (c.seed * c.value) (g - b) (c.seed * forward (vec c.inputs) (unit i) e) hex (by
      intro t
      obtain ⟨r, hr⟩ := expansion e (vec c.inputs) (unit i) t
      refine ⟨c.seed * r, ?_⟩
      rw [hv, hr]
      grind)
  rw [List.getElem?_eq_getElem h₁] at ho
  simp only [List.getElem_map, List.getElem_range, accumulation, Option.some.injEq] at ho ⊢
  have hinit : vec c.initial i = b := by simp [vec, hb]
  omega

end MiniAutodiff.Capture
