import History
open Correspondence

def word (n code : Nat) : String :=
  String.ofList ((List.range n).map fun i => if code / 2^i % 2 == 0 then 'a' else 'b')

-- Keep the same enumeration order as tests/test_correspondence.adb.
-- Use the global optimum here, independently of Ada's minimum over cuts.
def main : IO Unit := do
  for m in [:5] do
    for n in [:5] do
      for i in [:2^m] do
        for j in [:2^n] do
          let a := word m i
          let b := word n j
          let eq : EqualAt := fun x y => a.toList[x-1]? == b.toList[y-1]?
          let p := optimum eq
          let s := remaining eq m n
          let cost := p m n
          if m ≤ 3 && n ≤ 3 then
            for mask in [:2^m] do
              let active := (List.range m).filter (fun x => mask / 2^x % 2 == 1)
              let starts := active.any fun x => (List.range (n+1)).any fun y =>
                Through p s (x+1) y false == cost
              let mut row := s!"set {a}/{b} {mask}"
              if starts then row := row ++ " new"
              for y in [1:n+1] do
                if active.any (fun x => eq (x+1) y && Through p s (x+1) y true == cost) then
                  row := row ++ s!" {y}"
              IO.println row
          for x in [1:m+1] do
            let mut line := s!"{a}/{b} {x} {cost}"
            for t in [:n+1] do
              let del := Through p s x t false == cost
              let keep := t > 0 && eq x t && Through p s x t true == cost
              line := line ++ (if del then "D" else "-") ++ (if keep then "K" else "-")
            IO.println line
