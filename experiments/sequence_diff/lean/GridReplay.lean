import Grid
import Trace
open Ada.Edit_Grid

-- Execute the translated equations on the same small inputs as Replay.
def main : IO Unit := replay fun a b =>
  let g : Grid := ⟨a.toList.map (fun x => ⟨b.toList.map (x == ·)⟩), b.length⟩
  let cost := Optimum g a.length b.length
  (cost, fun x j => Flag g x j cost)
