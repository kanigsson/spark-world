import Grid
import History

namespace Ada.Edit_Grid
open Correspondence

variable (g : Ada.Edit_Grid.Grid)

-- Connect the exported lookup to the comparison at the same one-based
-- offsets in the original sequences. Missing matches read as false.
theorem equal_at (i j : Nat) (hi : i < g.Data'.length) (hj : j < g.Columns') :
    Equal_At g (i+1) (j+1) = g.Data'[i].Matches'[j]?.getD false := by
  rw [Equal_At, dite_eq_left (by simp; omega)]
  change In_Row (g.Data'[((↑(i+1 : Nat) : Int) - 1).toNat]'(by omega)) _ = _
  simp only [show ((↑(i+1 : Nat) : Int) - 1).toNat = i by omega, In_Row]
  split
  · rename_i h
    simp at h
    rw [List.getElem?_eq_getElem (by omega)]
    change g.Data'[i].Matches'[((↑(j+1 : Nat) : Int) - 1).toNat]'(by omega) = _
    simp
  · rename_i h
    simp at h
    rw [List.getElem?_eq_none (by omega)]
    rfl

theorem cell_eq (a b c : Nat) (same : Bool) : Cell a b c same = cell a b c same := by
  change (min (1 + min (a : Int) b) ((if same then (0 : Int) else 2) + c)).toNat = _
  unfold cell
  cases same <;> simp <;> omega

theorem prefix_grid : Prefix (Equal_At g) (Optimum g) where
  zeroX j := by rw [Optimum]; simp
  zeroY i := by rw [Optimum]; split <;> simp_all
  step i j := by
    rw [Optimum, dite_eq_right (by simp; omega), dite_eq_right (by simp; omega), cell_eq]
    change cell (Optimum g ((↑(i+1 : Nat) - 1 : Int).toNat) (j+1))
      (Optimum g (i+1) ((↑(j+1 : Nat) - 1 : Int).toNat))
      (Optimum g ((↑(i+1 : Nat) - 1 : Int).toNat) ((↑(j+1 : Nat) - 1 : Int).toNat)) _ = _
    simp

theorem suffix_grid : Suffix (Equal_At g) (Remaining g) g.Data'.length g.Columns' where
  endX j _ := by
    rw [Remaining, dite_eq_left (by simp)]
    change (max ((g.Columns' : Int) - j) 0).toNat = _
    omega
  endY i hi := by
    rw [Remaining]
    split
    · rename_i h
      simp at h
      change (max ((g.Columns' : Int) - g.Columns') 0).toNat = _
      omega
    · rw [dite_eq_left (by simp)]
      change ((g.Data'.length : Int) - i).toNat = _
      omega
  step i j hi hj := by
    rw [Remaining, dite_eq_right (by simp; omega), dite_eq_right (by simp; omega), cell_eq]

def layer : History.Layer :=
  ⟨g.Data'.length, g.Columns', Equal_At g, Optimum g, Remaining g, prefix_grid g, suffix_grid g⟩

theorem through_eq (x j : Nat) (k : Bool) :
    Through g x j k = Correspondence.Through (Optimum g) (Remaining g) x j k := by
  change ((Optimum g (max ((x : Int) - 1) 0).toNat
    (if k then (max ((j : Int) - 1) 0).toNat else j) : Int) +
    (if k then (0 : Int) else 1) + Remaining g x j).toNat = _
  unfold Correspondence.Through
  rw [show (max ((x : Int) - 1) 0).toNat = x - 1 by omega,
      show (max ((j : Int) - 1) 0).toNat = j - 1 by omega]
  cases k <;> simp <;> omega

theorem flag_eq (x j : Nat) (k : Bool) :
    Flag g x j (Optimum g g.Data'.length g.Columns') k = true ↔
    (layer g).flag x j k := by
  unfold History.Layer.flag layer Flag
  rw [through_eq]
  cases k <;> simp [Eligible, Correspondence.Eligible, and_assoc] <;> omega

theorem flag_witness (x j : Nat) (k : Bool) :
    Flag g x j (Optimum g g.Data'.length g.Columns') k = true ↔
    (layer g).witness x j k :=
  (flag_eq g x j k).trans ((layer g).exact x j k)

-- Analyze supplies a lower bound for each eligible step and attains it.
-- This also covers ties between deletion and keeping an equal element.
theorem cut (x d : Nat) (hx : 0 < x) (hm : x ≤ g.Data'.length)
    (lower : ∀ j k, Eligible g x j k = true → d ≤ Through g x j k)
    (attained : ∃ j k, Flag g x j d k = true) :
    d = Optimum g g.Data'.length g.Columns' ∧
    ∀ j k, Flag g x j d k = true ↔ (layer g).witness x j k := by
  have eligible (j k) : Eligible g x j k = true ↔
      Correspondence.Eligible (Equal_At g) g.Columns' x j k := by
    cases k <;> simp [Eligible, Correspondence.Eligible, hx, hm]
  have best : Minimum (Equal_At g) (Optimum g) (Remaining g) g.Columns' x d := by
    constructor
    · intro j k h
      rw [← through_eq]
      exact lower j k ((eligible j k).mpr h)
    · obtain ⟨j,k,h⟩ := attained
      simp only [Flag, Bool.and_eq_true, decide_eq_true_eq] at h
      refine ⟨j,k,(eligible j k).mp h.1, ?_⟩
      rw [← through_eq]
      exact_mod_cast h.2
  have eq := distance (prefix_grid g) (suffix_grid g) hx hm best
  exact ⟨eq, by rw [eq]; exact flag_witness g x⟩

-- Comparing "aa" to "a": both ways to consume the first source element
-- are possible in optimal scripts, at different target offsets.
private def tie : Ada.Edit_Grid.Grid := ⟨[⟨[true]⟩, ⟨[true]⟩], 1⟩
#guard Optimum tie 2 1 == 1
#guard Flag tie 1 0 1 false && Flag tie 1 1 1 true
#guard !Flag tie 1 0 1 true && !Flag tie 1 1 1 false
#guard Remaining ⟨[], 3⟩ 0 0 == 3
#guard Optimum ⟨[⟨[]⟩], 0⟩ 1 0 == 1

#print axioms equal_at
#print axioms flag_witness
#print axioms cut
end Ada.Edit_Grid
