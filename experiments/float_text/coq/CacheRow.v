(* A short certificate for the two directed inequalities needed by the
   unrounded scaling kernel. The approximation is tested against every
   possible integer boundary, including exact ties. *)
Require Import ZArith Lia Bool List FloorSum.
Open Scope Z_scope.

Definition B : Z := 2^64.
Definition log2_10 q := q * 108853 / 32768.
(* 10^q * 2^(127 - log2_10 q), expressed as a positive ratio. *)
Definition bin_exponent q := q + 127 - log2_10 q.
Definition num q := 5^(Z.max q 0) * 2^(Z.max (bin_exponent q) 0).
Definition den q := 5^(Z.max (-q) 0) * 2^(Z.max (-bin_exponent q) 0).
Definition ceiling a d := (a+d-1)/d.
Definition cached_num q := ceiling (num q) (den q).

Definition separates (exact machine tolerance : Z) :=
  (exact < 0 -> machine <= -tolerance) /\
  (exact = 0 -> 0 <= machine <= tolerance) /\
  (exact > 0 -> machine > tolerance).

(* An integer vector is an integer combination of two Farey neighbors.
   No positive denominator below b+d can lie strictly between them. *)
Lemma neighbors i j a b c d : 0 < i < b+d -> 0 < b -> 0 < d ->
  b*c-a*d=1 ->
  let e := c*i-d*j in let f := b*j-a*i in
  (0 < e /\ f <= 0) \/ (e <= 0 /\ 0 < f).
Proof.
  intros I Hb Hd Det e f.
  assert (E : i = b*e+d*f).
  { unfold e,f. replace (b*(c*i-d*j)+d*(b*j-a*i)) with ((b*c-a*d)*i) by ring.
    rewrite Det. ring. }
  clearbody e f. clear Det a c j.
  destruct (Z_lt_ge_dec 0 e), (Z_lt_ge_dec 0 f); intuition nia.
Qed.

Lemma opposite_signs e f l h k : 0 < e -> f <= 0 -> k <= l -> 0 <= l ->
  0 <= h -> k <= e*l-f*h.
Proof. intros. nia. Qed.

Lemma gap_between i j a b c d u v p m t :
  0 < i < b+d -> 0 < b -> 0 < d -> b*c-a*d=1 -> 0 <= t ->
  0 < b*u-a*v -> 0 < c*v-d*u ->
  t < b*p-a*m -> t <= c*m-d*p ->
  separates (i*u-j*v) (i*p-j*m) t.
Proof.
  intros I Hb Hd Det T EL EH ML MH.
  set (e := c*i-d*j). set (f := b*j-a*i).
  assert (decomp : forall k l, i*k-j*l = e*(b*k-a*l)-f*(c*l-d*k)).
  { intros k l. unfold e,f. replace ((c*i-d*j)*(b*k-a*l)-(b*j-a*i)*(c*l-d*k))
    with ((b*c-a*d)*(i*k-j*l)) by ring. rewrite Det. ring. }
  unfold separates. rewrite (decomp u v), (decomp p m).
  destruct (neighbors i j a b c d I Hb Hd Det) as [[E F]|[E F]]; fold e f in E,F.
  -
    pose proof (opposite_signs e f (b*u-a*v) (c*v-d*u) 1 E F ltac:(lia) ltac:(lia) ltac:(lia)).
    pose proof (opposite_signs e f (b*p-a*m) (c*m-d*p) (t+1) E F ltac:(lia) ltac:(lia) ltac:(lia)). lia.
  - pose proof (opposite_signs f e (c*v-d*u) (b*u-a*v) 1 F E ltac:(lia) ltac:(lia) ltac:(lia)).
    pose proof (opposite_signs f e (c*m-d*p) (b*p-a*m) t F E ltac:(lia) ltac:(lia) ltac:(lia)). lia.
Qed.

(* When the exact slope has a short denominator b, all nonzero
   differences from an integer have magnitude at least 1/b. *)
Lemma gap_exact i j a b u v p m t :
  0 < b -> 0 < v -> 0 <= t -> b*u=a*v -> b*(2*t+1) <= m ->
  0 <= i*(b*p-a*m) <= b*t ->
  separates (i*u-j*v) (i*p-j*m) t.
Proof.
  intros Hb Hv T Eq M Err.
  set (z := i*a-j*b).
  assert (E : b*(i*u-j*v) = z*v).
  { unfold z. replace (b*(i*u-j*v)) with (i*(b*u)-j*b*v) by ring.
    rewrite Eq. ring. }
  assert (P : b*(i*p-j*m) = z*m + i*(b*p-a*m)) by (unfold z; ring).
  set (ex := i*u-j*v) in *. set (ap := i*p-j*m) in *.
  set (err := i*(b*p-a*m)) in *. clearbody ex ap err z. clear Eq i j a u p.
  unfold separates. destruct (Z.lt_trichotomy z 0) as [L|[L|L]]; nia.
Qed.

Inductive witness :=
  | Exact (a b : Z)
  | Between (a b c d : Z).

(* Return candidate neighbors. Soundness only uses the independently
   checked inequalities below; exhausting fuel cannot forge a proof. *)
Fixpoint search (fuel : nat) (n u v a b c d : Z) : witness :=
  match fuel with
  | O => Exact 0 0
  | S available =>
      if v =? 0 then Exact c d else
      let k := u / v in
      if b+k*d <=? n then search available n v (u mod v) c d (a+k*c) (b+k*d)
      else let k' := (n-b)/d in
           let a' := a+k'*c in let b' := b+k'*d in
           if a'*d <? b'*c then Between a' b' c d else Between c d a' b'
  end.

Definition check n u v p m t w :=
  match w with
  | Exact a b => (0 <? b) && (b*u =? a*v) && (b*(2*t+1) <=? m) &&
                 (0 <=? b*p-a*m) && (n*(b*p-a*m) <=? b*t)
  | Between a b c d =>
      (0 <? b) && (0 <? d) && (n <? b+d) && (b*c-a*d =? 1) &&
      (0 <? b*u-a*v) && (0 <? c*v-d*u) &&
      (t <? b*p-a*m) && (t <=? c*m-d*p)
  end.

Lemma check_sound n u v p m t w i j :
  0 <= t < m -> 0 < v -> 0 <= i <= n ->
  check n u v p m t w = true -> separates (i*u-j*v) (i*p-j*m) t.
Proof.
  intros T V I C. destruct (Z.eq_dec i 0) as [->|I0].
  { unfold separates. destruct (Z.lt_trichotomy j 0) as [L|[L|L]]; nia. }
  destruct w as [a b|a b c d]; cbn [check] in C;
    repeat rewrite Bool.andb_true_iff in C;
    repeat rewrite Z.ltb_lt in C; repeat rewrite Z.leb_le in C;
    repeat rewrite Z.eqb_eq in C; repeat match goal with H : _ /\ _ |- _ => destruct H end.
  - apply (gap_exact i j a b); try lia.
    set (v0 := b*p-a*m) in *. clearbody v0. nia.
  - apply (gap_between i j a b c d); lia.
Qed.

Definition base s := B*(2^(65+s)).
Definition row_check q step s :=
  let n := B/step-1 in let m := base s in let u := step*num q in
  let v := m*den q in let p := step*cached_num q in
  check n u v p m B (search 128 n u v 0 1 1 0).

Lemma positive_num q : 0 < num q /\ 0 < den q.
Proof.
  unfold num, den. split; apply Z.mul_pos_pos; apply Z.pow_pos_nonneg; lia.
Qed.
