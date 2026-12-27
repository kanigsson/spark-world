import Search

-- Match the enumeration order of tests/search_traces.adb.
def main : IO Unit := do
  for i in [:11] do
    for j in [i:11] do
      for k in [i:j+1] do
        for t in [i:j+3] do
          let key := (t : Int) - 6
          for lower in [true, false] do
            let p := fun (x : Int) => if lower then decide (x < key) else decide (x ≤ key)
            let r := BinarySearch.search p (i-5 : Int) (j-4 : Int) (k-5 : Int) (j == 10)
            let answer := if lower then r.cut else r.cut - 1
            IO.println s!"{String.intercalate " " (r.trace.map toString)} = {answer}"
