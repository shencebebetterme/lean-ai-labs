import Std

/-!
# Two derivations of a gradient

Work over integer polynomials. An exact second-order remainder certifies
the formal directional derivative. Reverse accumulation recovers each
first-order coefficient with an arbitrary initial buffer and seed.
-/
namespace MiniAutodiff

abbrev Vec := Nat → Int
def unit (i : Nat) : Vec := fun j => if i = j then 1 else 0
def perturb (x d : Vec) (t : Int) : Vec := fun i => x i + t * d i

inductive Expr
  | leaf (i : Nat)
  | lit (c : Int)
  | plus (a b : Expr)
  | prod (a b : Expr)

def eval (x : Vec) : Expr → Int
  | .leaf i => x i
  | .lit c => c
  | .plus a b => eval x a + eval x b
  | .prod a b => eval x a * eval x b

def forward (x d : Vec) : Expr → Int
  | .leaf i => d i
  | .lit _ => 0
  | .plus a b => forward x d a + forward x d b
  | .prod a b => forward x d a * eval x b + eval x a * forward x d b

/-- For every integer step, removing the linear approximation leaves a
multiple of its square. This proof needs no derivative axioms. -/
theorem expansion (e : Expr) (x d : Vec) (t : Int) :
    ∃ r : Int, eval (perturb x d t) e = eval x e + t * forward x d e + t^2 * r := by
  induction e with
  | leaf i => exact ⟨0, by simp [eval, perturb, forward]⟩
  | lit c => exact ⟨0, by simp [eval, forward]⟩
  | plus a b ia ib =>
    obtain ⟨ra, ha⟩ := ia
    obtain ⟨rb, hb⟩ := ib
    refine ⟨ra + rb, ?_⟩
    rw [eval, ha, hb, eval, forward]
    grind
  | prod a b ia ib =>
    obtain ⟨ra, ha⟩ := ia
    obtain ⟨rb, hb⟩ := ib
    refine ⟨ra * eval (perturb x d t) b +
      forward x d a * (forward x d b + t * rb) + eval x a * rb, ?_⟩
    rw [eval, ha, hb, eval, forward]
    grind

abbrev Update := Vec → Nat → Int → Vec
def addAt : Update := fun g i s j => if j = i then g j + s else g j
def overwrite : Update := fun g i s j => if j = i then s else g j

/-- Evaluate the left branch first. A leaf can refer to an input that
has already received contributions from another occurrence. -/
def back (write : Update) (x : Vec) : Expr → Int → Vec → Vec
  | .leaf i, s, g => write g i s
  | .lit _, _, g => g
  | .plus a b, s, g => back write x b s (back write x a s g)
  | .prod a b, s, g =>
    back write x b (s * eval x a) (back write x a (s * eval x b) g)

theorem accumulation (e : Expr) (x : Vec) (i : Nat) (s : Int) (g : Vec) :
    back addAt x e s g i = g i + s * forward x (unit i) e := by
  induction e generalizing s g with
  | leaf j => simp [back, addAt, forward, unit]; split <;> simp
  | lit c => simp [back, forward]
  | plus a b ia ib =>
    rw [back, ib, ia, forward]
    grind
  | prod a b ia ib =>
    rw [back, ib, ia, forward]
    grind

def gradient (x : Vec) (e : Expr) : Vec := back addAt x e 1 (fun _ => 0)

theorem coefficient (e : Expr) (x : Vec) (i : Nat) :
    gradient x e i = forward x (unit i) e := by simp [gradient, accumulation]

theorem gradient_expansion (e : Expr) (x : Vec) (i : Nat) (t : Int) :
    ∃ r : Int, eval (perturb x (unit i) t) e = eval x e + t * gradient x e i + t^2 * r := by
  rw [coefficient]
  exact expansion _ _ _ _

def reused := Expr.plus (.prod (.leaf 0) (.leaf 0)) (.leaf 0)

theorem lost_contributions :
    gradient (fun _ => 3) reused 0 = 7 ∧
    back overwrite (fun _ => 3) reused 1 (fun _ => 0) 0 = 1 := by decide

end MiniAutodiff
