Require Import ZArith Lia List Bool FloorSum CacheRow RoundingWindow.
Open Scope Z_scope.

Definition grid_power e skew :=
  - (if skew : bool then (e*631305-261663)/2097152 else e*78913/262144).
Definition delta skew : Z := if skew : bool then 1 else 2.
Definition grid_den e q := 2^(126-e-log2_10 q) * den q.
Definition width_ok e skew :=
  let q := grid_power e skew in let d := grid_den e q in
  (0 <? d) && ((8*d <? (delta skew+2)*num q) ||
               ((delta skew =? 2) && (num q =? 2*d))).

Lemma all_widths : forallb
  (fun i => let e := Z.of_nat i-1074 in width_ok e false && width_ok e true)
  (seq 0 2046) = true.
Proof. vm_compute. reflexivity. Qed.

Local Strategy opaque [num den grid_den grid_power].
Lemma grid_width e sk : -1074 <= e <= 971 ->
  let q := grid_power e sk in let d := grid_den e q in
  0 < d /\ (8*d < (delta sk+2)*num q \/ (delta sk=2 /\ num q=2*d)).
Proof.
  intro E. cbn zeta. pose proof all_widths as H. rewrite forallb_forall in H.
  specialize (H (Z.to_nat (e+1074)) ltac:(apply in_seq; lia)).
  rewrite Z2Nat.id in H by lia. replace (e+1074-1074) with e in H by ring.
  apply andb_true_iff in H. assert (W : width_ok e sk = true) by (destruct sk; tauto).
  unfold width_ok in W. apply andb_true_iff in W. destruct W as [D Cases]. apply Z.ltb_lt in D.
  apply orb_true_iff in Cases. destruct Cases as [L|R].
  - apply Z.ltb_lt in L. tauto.
  - apply andb_true_iff in R. destruct R as [S R]. apply Z.eqb_eq in S. apply Z.eqb_eq in R. tauto.
Qed.

Local Transparent grid_den.

Lemma encoded_scale a d k : 0 < d -> 0 < k -> encoded (a*k) (d*k) = encoded a d.
Proof.
  intros D K. unfold encoded, ceiling. rewrite Z.div_mul_cancel_r by lia.
  pose proof (div_bounds (a+d-1) d D). apply f_equal.
  apply div_at; [nia|]. nia.
Qed.

Lemma project_endpoint e z q s endpoint :
  2 <= z -> 0 <= s -> 0 <= 126-e-log2_10 q -> s = z-e-log2_10 q-3 ->
  encoded ((endpoint*2^(z-2))*num q) (base s*den q) =
  encoded (endpoint*num q) (4*grid_den e q).
Proof.
  intros Zp Spos E S. assert (D : 0 < den q) by apply positive_num.
  assert (K : 0 < 2^(z-2)) by (apply Z.pow_pos_nonneg; lia).
  assert (A : 0 < 2^(126-e-log2_10 q)) by (apply Z.pow_pos_nonneg; lia).
  assert (T : base s = 2^(129+s)).
  { unfold base, B. rewrite <- Z.pow_add_r by lia. f_equal. lia. }
  rewrite T. replace (129+s) with ((126-e-log2_10 q)+2+(z-2)) by lia.
  rewrite !Z.pow_add_r by lia.
  replace (endpoint*2^(z-2)*num q) with (endpoint*num q*2^(z-2)) by ring.
  unfold grid_den. change (2^2) with 4.
  replace (2^(126-e-log2_10 q)*4*2^(z-2)*den q)
    with ((4*(2^(126-e-log2_10 q)*den q))*2^(z-2)) by ring.
  apply encoded_scale; nia.
Qed.
