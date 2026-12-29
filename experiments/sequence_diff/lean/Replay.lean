import History
import Trace
open Correspondence

-- Use the global optimum independently of Ada's minimum over cuts.
def main : IO Unit := replay fun a b =>
  let eq : EqualAt := fun x y => a.toList[x-1]? == b.toList[y-1]?
  let p := optimum eq
  let s := remaining eq a.length b.length
  let cost := p a.length b.length
  (cost, fun x j keep =>
    (!keep || (j > 0 && eq x j)) && Through p s x j keep == cost)
