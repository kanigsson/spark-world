Require Import ZArith Lia FloorSum CacheRow.
Open Scope Z_scope.

Definition encoded a d := a/d + ceiling a d.

(* All integer comparisons with the underlying rational can be made on
   its floor-plus-ceiling code. These include equality at exact midpoints. *)
Lemma encoded_compare a d k : 0 < d ->
  (encoded a d <= 2*k <-> a <= k*d) /\
  (encoded a d < 2*k <-> a < k*d) /\
  (2*k <= encoded a d <-> k*d <= a) /\
  (2*k < encoded a d <-> k*d < a).
Proof.
  intro D. unfold encoded, ceiling.
  pose proof (div_bounds a d D) as A. pose proof (div_bounds (a+d-1) d D) as C.
  set (f := a/d) in *. set (c := (a+d-1)/d) in *. clearbody f c.
  destruct (Z.lt_trichotomy a (k*d)) as [Lt|[Eq|Gt]].
  - assert (f < k) by nia. assert (c <= k) by nia. intuition nia.
  - assert (f = k) by nia. assert (c = k) by nia. intuition nia.
  - assert (f >= k) by nia. assert (c > k) by nia. intuition nia.
Qed.

Definition lower u odd := (u+3+odd)/4.
Definition upper u odd := (u-odd)/4.
Lemma endpoints a d c odd : 0 < d -> 0 <= odd <= 1 ->
  (lower (encoded a d) odd <= c <->
   (if odd =? 0 then a <= 2*c*d else a < 2*c*d)) /\
  (c <= upper (encoded a d) odd <->
   (if odd =? 0 then 2*c*d <= a else 2*c*d < a)).
Proof.
  intros D O. pose proof (encoded_compare a d (2*c) D) as [LE [LT [GE GT]]].
  unfold lower, upper. set (v := encoded a d) in *. clearbody v.
  pose proof (div_bounds (v+3+odd) 4 ltac:(lia)).
  pose proof (div_bounds (v-odd) 4 ltac:(lia)).
  destruct (Z.eq_dec odd 0) as [->|Hodd]; [|replace odd with 1 in * by lia]; cbn [Z.eqb]; intuition lia.
Qed.

(* A cell wider than one grid spacing always contains the first integer
   strictly above its lower endpoint. At exactly unit width the integral
   center supplies the witness, also for an odd source significand. *)
Theorem cell_has_integer m delta a d odd :
  1 <= m -> 1 <= delta <= 2 -> 0 < a -> 0 < d -> 0 <= odd <= 1 ->
  (8*d < (delta+2)*a \/ (delta=2 /\ a=2*d)) ->
  let l := (4*m-delta)*a in let h := (4*m+2)*a in let z := 4*d in
  1 <= lower (encoded l z) odd <= upper (encoded h z) odd.
Proof.
  intros M C A D O Width l h z.
  assert (Zp : 0 < z) by (unfold z; lia).
  assert (Lp : 0 < l) by (unfold l; nia).
  assert (First : 1 <= lower (encoded l z) odd).
  { pose proof (proj1 (endpoints l z 0 odd Zp O)) as H.
    destruct (odd =? 0); lia. }
  split; [exact First|].
  assert (Witness : exists c, l < 2*c*z /\ 2*c*z < h).
  { destruct Width as [W|[Delta Unit]].
    - exists (l/(2*z)+1). pose proof (div_bounds l (2*z) ltac:(lia)).
      assert (h-l > 2*z) by (unfold h,l,z; nia).
      nia.
    - exists m. unfold h,l,z. rewrite Delta, Unit. nia. }
  destruct Witness as [c [Lo Hi]]. apply Z.le_trans with (m:=c).
  - apply (proj2 (proj1 (endpoints l z c odd Zp O))). destruct (odd =? 0); lia.
  - apply (proj2 (proj2 (endpoints h z c odd Zp O))). destruct (odd =? 0); lia.
Qed.
