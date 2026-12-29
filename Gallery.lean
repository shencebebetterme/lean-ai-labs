import Lean.Data.Json

/-! Small shared presentation layer. The proofs in each chapter import only Std. -/

namespace Gallery

structure Lesson where
  name : String
  question : String
  questionZh : String
  explanation : String
  explanationZh : String
  metrics : List (String × Int)
  columns : List String
  rows : Unit → List (List Int)

private def toJson (d : Lesson) (samples : Bool) : Lean.Json :=
  let fields := [
    ("name", Lean.toJson d.name),
    ("question", Lean.toJson d.question),
    ("questionZh", Lean.toJson d.questionZh),
    ("explanation", Lean.toJson d.explanation),
    ("explanationZh", Lean.toJson d.explanationZh),
    ("metrics", Lean.Json.mkObj (d.metrics.map fun (k, v) => (k, Lean.toJson v)))]
  let data := if samples then
    [("columns", Lean.toJson d.columns), ("rows", Lean.toJson (d.rows ()))]
    else []
  Lean.Json.mkObj (fields ++ data)

private def display (d : Lesson) (zh : Bool) : IO Unit := do
  IO.println s!"[{d.name}] {if zh then d.questionZh else d.question}"
  for (label, value) in d.metrics do
    IO.println s!"  {label} = {value}"
  IO.println s!"  {if zh then d.explanationZh else d.explanation}"

def run (lessons : List Lesson) (args : List String) : IO UInt32 := do
  let options := ["--zh", "--json", "--samples"]
  let names := args.filter fun a => !(options.contains a)
  let modes := args.filter options.contains
  if args == ["--help"] then
    IO.println "academy [LESSON] [--zh | --json | --samples]"
    IO.println (String.intercalate ", " (lessons.map (·.name)))
    return 0
  let ds := lessons.filter fun d => names.isEmpty || names == [d.name]
  if ds.isEmpty || modes.length > 1 then
    IO.eprintln "Unknown lesson or incompatible options. Run with --help."
    return 2
  if args.contains "--json" || args.contains "--samples" then
    IO.println (Lean.Json.arr (ds.toArray.map fun d => toJson d (args.contains "--samples"))).compress
  else
    for d in ds do display d (args.contains "--zh")
  return 0

end Gallery
