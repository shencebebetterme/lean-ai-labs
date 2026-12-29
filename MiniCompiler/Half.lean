import Std

/-! Division in the source truncates toward zero. Lean's signed right shift
rounds toward negative infinity. Both use unbounded integers here. -/
namespace MiniCompiler

def shift (x : Int) := x >>> 1
def biased (x : Int) := shift (if x < 0 then x + 1 else x)

theorem shift_exact (x : Int) : shift x = x.tdiv 2 ↔ 0 ≤ x ∨ x % 2 = 0 := by
  rw [shift, Int.shiftRight_eq_div_pow, Int.tdiv_eq_ediv]
  simp only [Int.dvd_iff_emod_eq_zero, Nat.pow_one, show (2 : Int).sign = 1 by decide]
  split <;> omega

theorem biased_exact (x : Int) : biased x = x.tdiv 2 := by
  rw [biased, shift, Int.shiftRight_eq_div_pow, Int.tdiv_eq_ediv]
  simp only [Int.dvd_iff_emod_eq_zero, Nat.pow_one, show (2 : Int).sign = 1 by decide]
  repeat' split
  all_goals omega

structure Facts where
  nonneg : Bool
  even : Bool

def Facts.Holds (f : Facts) (x : Int) : Prop :=
  (f.nonneg → 0 ≤ x) ∧ (f.even → x % 2 = 0)

def Facts.fast (f : Facts) := f.nonneg || f.even

abbrev Env := Nat → Int
abbrev Analysis := Nat → Facts

inductive Term
  | arg (index : Nat)
  | lit (value : Int)
  | add (a b : Term)
  | twice (a : Term)
  | half (a : Term)

def eval (env : Env) : Term → Int
  | .arg i => env i
  | .lit x => x
  | .add a b => eval env a + eval env b
  | .twice a => 2 * eval env a
  | .half a => (eval env a).tdiv 2

/-- A false flag means unknown. In particular halving can lose evenness. -/
def infer (info : Analysis) : Term → Facts
  | .arg i => info i
  | .lit x => ⟨decide (0 ≤ x), decide (x % 2 = 0)⟩
  | .add a b => ⟨(infer info a).nonneg && (infer info b).nonneg,
      (infer info a).even && (infer info b).even⟩
  | .twice a => ⟨(infer info a).nonneg, true⟩
  | .half a => ⟨(infer info a).nonneg, false⟩

variable {env : Env} {info : Analysis}

theorem sound (h : ∀ i, (info i).Holds (env i)) (t : Term) :
    (infer info t).Holds (eval env t) := by
  induction t with
  | arg i => exact h i
  | lit x => simp [infer, Facts.Holds, eval]
  | twice a ih =>
    constructor
    · intro hn
      have := ih.1 hn
      rw [eval]
      omega
    · intro _
      rw [eval]
      omega
  | add a b ia ib =>
    simp only [infer, Facts.Holds, Bool.and_eq_true, eval]
    constructor
    · exact fun ⟨ha, hb⟩ => Int.add_nonneg (ia.1 ha) (ib.1 hb)
    · rintro ⟨ha, hb⟩
      have := ia.2 ha
      have := ib.2 hb
      omega
  | half a ih =>
    constructor
    · exact fun hn => Int.tdiv_nonneg (ih.1 hn) (by decide)
    · simp [infer]

/-- A small target language has no division instruction. -/
inductive Target
  | arg (index : Nat)
  | lit (value : Int)
  | add (a b : Target)
  | twice (a : Target)
  | shr (a : Target)
  | biasNeg (a : Target)
  deriving DecidableEq

def execute (env : Env) : Target → Int
  | .arg i => env i
  | .lit x => x
  | .add a b => execute env a + execute env b
  | .twice a => 2 * execute env a
  | .shr a => shift (execute env a)
  | .biasNeg a => let v := execute env a; if v < 0 then v + 1 else v

def lower (info : Analysis) : Term → Target
  | .arg i => .arg i
  | .lit x => .lit x
  | .add a b => .add (lower info a) (lower info b)
  | .twice a => .twice (lower info a)
  | .half a => .shr (if (infer info a).fast then lower info a else .biasNeg (lower info a))

theorem lower_correct (h : ∀ i, (info i).Holds (env i)) (t : Term) :
    execute env (lower info t) = eval env t := by
  induction t with
  | arg | lit => rfl
  | twice a ih => simp [lower, execute, eval, ih]
  | add a b ia ib => simp [lower, execute, eval, ia, ib]
  | half a ih =>
    rw [lower, execute, eval]
    split
    · rename_i fast
      rw [ih, shift_exact]
      have hf := sound h a
      exact (Bool.or_eq_true_iff.mp fast).imp hf.1 hf.2
    · rw [execute, ih]
      exact biased_exact _

def unknown : Analysis := fun _ => ⟨false, false⟩
def optimistic : Analysis := fun _ => ⟨true, false⟩
def divide := Term.half (.arg 0)

theorem false_contract :
    execute (fun _ => -3) (lower optimistic divide) = -2 ∧
    execute (fun _ => -3) (lower unknown divide) = -1 := by decide

end MiniCompiler
