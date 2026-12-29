import Std

/-!
# Copy-on-write for shared KV pages

Flatten each (request, logical page) to one owner index. A physical page may
be shared by arbitrary owners. A write replaces one lane for a single owner,
leaving every other logical observation unchanged.
-/
namespace MiniKVCache

variable {n m w : Nat} {α : Type}

abbrev View (n w : Nat) (α : Type) := Fin n → Fin w → α

structure Cache (n m w : Nat) (α : Type) where
  table : Fin n → Fin m
  pool : Fin m → Fin w → α

def Cache.view (c : Cache n m w α) : View n w α :=
  fun owner lane => c.pool (c.table owner) lane

structure Write (n m w : Nat) (α : Type) where
  owner : Fin n
  lane : Fin w
  value : α
  spare : Fin m

def logical (v : View n w α) (x : Write n m w α) : View n w α :=
  fun i j => if i = x.owner ∧ j = x.lane then x.value else v i j

def Available (c : Cache n m w α) (o : Fin n) (dst : Fin m) : Prop :=
  ∀ i : Fin n, i ≠ o → c.table i ≠ dst

instance (c : Cache n m w α) (o : Fin n) (dst : Fin m) : Decidable (Available c o dst) := by
  unfold Available
  infer_instance

/-- Copy the old logical page to dst and overwrite one lane. If dst is
the current page this models an in-place update. -/
def store (c : Cache n m w α) (x : Write n m w α) (dst : Fin m) : Cache n m w α where
  table i := if i = x.owner then dst else c.table i
  pool p j :=
    if p = dst then
      if j = x.lane then x.value else c.view x.owner j
    else c.pool p j

theorem store_correct (c : Cache n m w α) (x : Write n m w α) (dst : Fin m)
    (h : Available c x.owner dst) :
    (store c x dst).view = logical c.view x := by
  funext i j
  by_cases e : i = x.owner
  · simp [Cache.view, store, logical, e]
  · simp [Cache.view, store, logical, e, h i e]

def applyWrite (c : Cache n m w α) (x : Write n m w α) : Option (Cache n m w α) :=
  let page := c.table x.owner
  if Available c x.owner page then some (store c x page)
  else if Available c x.owner x.spare then some (store c x x.spare)
  else none

theorem step_correct (c c' : Cache n m w α) (x : Write n m w α) (h : applyWrite c x = some c') :
    c'.view = logical c.view x := by
  simp only [applyWrite] at h
  split at h
  · rw [← Option.some.inj h]
    exact store_correct _ _ _ (by assumption)
  · split at h
    · rw [← Option.some.inj h]
      exact store_correct _ _ _ (by assumption)
    · contradiction

def run (c : Cache n m w α) : List (Write n m w α) → Option (Cache n m w α)
  | [] => some c
  | x :: xs => (applyWrite c x).bind (fun t => run t xs)

theorem trace_correct (xs : List (Write n m w α)) (c c' : Cache n m w α)
    (h : run c xs = some c') : c'.view = xs.foldl logical c.view := by
  induction xs generalizing c with
  | nil =>
    simp [run] at h
    rw [h]
    rfl
  | cons x xs ih =>
    cases e : applyWrite c x with
    | none => simp [run, e] at h
    | some t =>
      have rest : run t xs = some c' := by simpa [run, e] using h
      rw [ih t rest, step_correct _ _ _ e]
      rfl

def shared : Cache 2 2 2 Int :=
  ⟨fun _ => 0, fun page lane => if page = 0 then 10 + (lane.val : Int) else -1⟩

def patch : Write 2 2 2 Int := ⟨0, 1, 99, 1⟩

theorem silent_alias :
    (store shared patch 0).view 1 1 = 99 ∧
    (store shared patch 1).view 1 1 = 11 ∧
    applyWrite shared {patch with spare := 0} = none := by decide

end MiniKVCache
