Require Import ZArith Bool Lia FloorSum CacheRow.
Open Scope Z_scope.

Lemma pack_limbs m t exact : 0 <= m -> 0 <= t ->
  Z.quot (m*B+t+(if exact : bool then 7 else 8)) 8 =
  m*2305843009213693952+t/8+
    (if negb (t mod 8 =? 0) || negb exact then 1 else 0).
Proof.
  intros M T. unfold B. change (2^64) with 18446744073709551616.
  pose proof (Z.div_mod t 8 ltac:(lia)). pose proof (Z.mod_pos_bound t 8 ltac:(lia)).
  destruct (t mod 8 =? 0) eqn:E; [apply Z.eqb_eq in E|apply Z.eqb_neq in E];
    destruct exact; cbn [negb orb];
    rewrite Z.quot_div_nonneg by lia; apply div_at; lia.
Qed.

Lemma split_limbs n : 0 <= n <= B*(B-1) ->
  0 <= n/B+(if n mod B =? 0 then 0 else 1) < B /\
  (n/B+(if n mod B =? 0 then 0 else 1))*B - (- (n mod B)) mod B = n.
Proof.
  intro N. assert (Bp : 0 < B) by reflexivity.
  pose proof (Z.div_mod n B ltac:(lia)) as E. pose proof (Z.mod_pos_bound n B Bp).
  destruct (n mod B =? 0) eqn:R.
  - apply Z.eqb_eq in R. rewrite R, Z.opp_0, Z.mod_0_l by lia. unfold B in *; lia.
  - apply Z.eqb_neq in R.
    replace ((-(n mod B)) mod B) with (B-n mod B).
    + unfold B in *. lia.
    + apply Z.mod_unique with (q := -1); [left; lia|ring].
Qed.
