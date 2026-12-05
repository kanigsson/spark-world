Require Import ZArith Lia FloorSum CacheRow.
Open Scope Z_scope.
Local Strategy opaque [search check cached_num num den].

(* Coarser shifts only ask about a subset of the same integer boundaries. *)
Lemma separation_at_shift q step s0 s i j :
  0 <= s0 <= s -> 0 < step -> 0 <= i <= B/step-1 ->
  row_check q step s0 = true ->
  separates (step*i*num q - j*(base s*den q))
            (step*i*cached_num q - j*base s) B.
Proof.
  intros S St I C.
  pose proof (positive_num q) as [N D].
  assert (E : base s = base s0 * 2^(s-s0)).
  { unfold base. replace (65+s) with ((65+s0)+(s-s0)) by ring.
    rewrite Z.pow_add_r by lia. ring. }
  assert (Large : 0 <= B < base s0).
  { unfold base.
    rewrite Z.pow_add_r by lia. pose proof (Z.pow_pos_nonneg 2 s0 ltac:(lia) ltac:(lia)).
    unfold B. change (0 <= 18446744073709551616 < 18446744073709551616*(36893488147419103232*2^s0)). lia. }
  unfold row_check in C.
  assert (Vpos : 0 < base s0 * den q) by (apply Z.mul_pos_pos; lia).
  pose proof (check_sound _ _ _ _ _ _ _ i (j*2^(s-s0)) Large
    Vpos I C) as H.
  rewrite E. replace (step*i*num q-j*(base s0*2^(s-s0)*den q))
    with (i*(step*num q)-(j*2^(s-s0))*(base s0*den q)) by ring.
  replace (step*i*cached_num q-j*(base s0*2^(s-s0)))
    with (i*(step*cached_num q)-(j*2^(s-s0))*base s0) by ring.
  exact H.
Qed.

Lemma encoded_from_boundaries b t k m a d :
  0 < b -> 0 < t -> 0 < d -> 0 <= b*k-m < b ->
  (forall j, separates (a-j*d) (m-j*(b*t)) b) ->
  let q := k/t in let r := k-q*t in
  2*q + (if 1 <? r then 1 else 0) = a/d + ceiling a d.
Proof.
  intros Bp T D Err H q r.
  pose proof (div_bounds k t T) as K. fold q in K.
  assert (R : 0 <= r < t) by (unfold r; nia).
  set (e := b*k-m) in *.
  assert (M : m-q*(b*t) = b*r-e) by (unfold e,r; ring).
  assert (M1 : m-(q+1)*(b*t) = b*(r-t)-e) by (unfold e,r; ring).
  specialize (H (q+1)) as Upper. specialize (H q) as Lower.
  rewrite M1 in Upper. rewrite M in Lower. unfold separates in Upper, Lower.
  assert (F : d*q <= a < d*(q+1)).
  { destruct Upper as [_ [Uz Up]]. destruct Lower as [Ln _].
    set (w := b*r) in *. assert (0 <= w) by (unfold w; nia).
    assert (b*(r-t) < 0) by nia. nia. }
  rewrite (div_at a d q D F). unfold ceiling.
  destruct (1 <? r) eqn:Flag.
  - apply Z.ltb_lt in Flag. destruct Lower as [_ [Lz _]].
    assert (q*d < a) by (assert (b*r-e>b) by nia; nia).
    rewrite (div_at (a+d-1) d (q+1)) by nia. ring.
  - apply Z.ltb_ge in Flag. destruct Lower as [_ [_ Lp]].
    assert (a=q*d) by (assert (b*r-e<=b) by nia; nia).
    rewrite (div_at (a+d-1) d q) by nia. ring.
Qed.

(* This is the arithmetic performed by Scaling.Corrected and Boundary_Code.
   high and correction are supplied by the cache, with B*high-correction
   equal to the ceiling of the normalized power. *)
Theorem scaled_code q step s0 s x high correction :
  0 <= s0 <= s -> 0 < step -> B mod step = 0 -> 0 <= x < B -> x mod step = 0 ->
  row_check q step s0 = true -> B*high-correction = cached_num q ->
  let t := 2^(65+s) in let k := x*high-x*correction/B in
  let w := k/t in let r := k-w*t in
  2*w + (if 1 <? r then 1 else 0) =
  (x*num q)/(base s*den q) + ceiling (x*num q) (base s*den q).
Proof.
  intros S St AlignB X Al C P t k. cbn zeta.
  assert (Bpos : 0 < B) by (unfold B; reflexivity).
  assert (Tp : 0 < t) by (unfold t; apply Z.pow_pos_nonneg; lia).
  pose proof (positive_num q) as [N D].
  apply (encoded_from_boundaries B t k (x*cached_num q)).
  - exact Bpos.
  - exact Tp.
  - unfold base. fold t. apply Z.mul_pos_pos; [apply Z.mul_pos_pos|]; lia.
  - pose proof (div_bounds (x*correction) B Bpos).
    rewrite <- P. unfold k. nia.
  - intro j. set (i := x/step).
    assert (E : x=step*i) by (pose proof (Z.div_mod x step ltac:(lia)); unfold i; lia).
    assert (I : 0 <= i <= B/step-1).
    { assert (0 <= i) by (unfold i; apply Z.div_pos; lia).
      (* Both alignments divide the word radix. *)
      pose proof (Z.div_mod B step ltac:(lia)). rewrite AlignB in H0. nia. }
    rewrite E. exact (separation_at_shift q step s0 s i j S St I C).
Qed.
