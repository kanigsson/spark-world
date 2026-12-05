Require Import ZArith Lia List Bool FloorSum.
Open Scope Z_scope.
Local Opaque sum_to.

(* The normalized tenth has exact numerator 2^130/5. The cache stores
   its ceiling as radix*high - correction. *)
Definition radix : Z := 18446744073709551616.
Definition high : Z := 14757395258967641293.
Definition correction : Z := 3689348814741910323.
Definition p := radix * high - correction.
Definition unit (s : Z) := 2^s.
Definition boundary s := 2 * radix * unit s.
Definition den s := radix * boundary s.
Definition exact_den s := 5 * unit s.

Definition same_sum n m a b m' a' b' :=
  match eval 32 n m a b, eval 32 n m' a' b' with
  | Some v, Some w => v =? w
  | _, _ => false
  end.

Lemma same_sum_sound n m a b m' a' b' :
  0 <= n -> 0 < m -> 0 < m' -> same_sum n m a b m' a' b' = true ->
  floors n m a b = floors n m' a' b'.
Proof.
  intros N M M'. unfold same_sum.
  destruct (eval 32 n m a b) as [v|] eqn:E; try discriminate.
  destruct (eval 32 n m' a' b') as [w|] eqn:F; try discriminate.
  intro H. apply Z.eqb_eq in H. subst w.
  now rewrite (eval_sound _ _ _ _ _ _ N M E), (eval_sound _ _ _ _ _ _ N M' F).
Qed.

Lemma checked_floor n m a b m' a' b' :
  0 <= n -> 0 < m -> 0 < m' -> same_sum n m a b m' a' b' = true ->
  ((forall i, 0 <= i < n -> (a*i+b)/m <= (a'*i+b')/m') \/
   (forall i, 0 <= i < n -> (a'*i+b')/m' <= (a*i+b)/m)) ->
  forall x, 0 <= x < n -> (a*x+b)/m = (a'*x+b')/m'.
Proof.
  intros N M M' C O x X. pose proof (same_sum_sound _ _ _ _ _ _ _ N M M' C) as E.
  destruct O as [L|L].
  - exact (equal_sums_pointwise _ _ _ N L E x X).
  - symmetry. exact (equal_sums_pointwise _ _ _ N L (eq_sym E) x X).
Qed.

(* The low floor is pointwise above its exact counterpart, and the sticky
   floor is below its counterpart. Equal sums in each pair imply equality
   for every x. Only the shift range is enumerated. *)
Definition certificate s :=
  same_sum radix (den s) p (radix-1) (exact_den s) 2 0 &&
  same_sum radix (den s) p (den s-radix-1) (exact_den s) 2 (exact_den s-1).

Lemma checked_shifts : forallb (fun s => certificate (Z.of_nat s)) (seq 0 64) = true.
Proof. vm_compute. reflexivity. Qed.

Lemma certificate_valid s : 0 <= s <= 63 -> certificate s = true.
Proof.
  intro S. pose proof checked_shifts as H. rewrite forallb_forall in H.
  specialize (H (Z.to_nat s) ltac:(apply in_seq; lia)).
  now rewrite Z2Nat.id in H by lia.
Qed.

(* Keep conversion from expanding a sum with 2^64 terms during Qed. *)
Local Strategy opaque [same_sum eval floors sum_to].

Lemma row_floors x s : 0 <= x < radix -> 0 <= s <= 63 ->
  (x*p+radix-1)/den s = (2*x)/exact_den s /\
  (x*p+den s-radix-1)/den s = (2*x+exact_den s-1)/exact_den s.
Proof.
  intros X S.
  assert (U : 0 < unit s) by (apply Z.pow_pos_nonneg; lia).
  assert (D : 0 < den s) by (unfold den, boundary, radix; lia).
  assert (E : 0 < exact_den s) by (unfold exact_den; lia).
  assert (Low : forall i, 0 <= i < radix ->
       (2*i+0)/exact_den s <= (p*i+(radix-1))/den s).
  { intros i I. apply Z.div_le_lower_bound; [exact D|].
    pose proof (div_bounds (2*i+0) (exact_den s) E).
    unfold den, boundary, exact_den, p, radix, high, correction in *. nia. }
  assert (Up : forall i, 0 <= i < radix ->
       (p*i+(den s-radix-1))/den s <= (2*i+(exact_den s-1))/exact_den s).
  { intros i I. pose proof (div_bounds (2*i+(exact_den s-1)) (exact_den s) E).
    assert ((p*i+(den s-radix-1))/den s < (2*i+(exact_den s-1))/exact_den s + 1).
    { apply Z.div_lt_upper_bound; [exact D|].
      unfold den, boundary, exact_den, p, radix, high, correction in *. nia. }
    lia. }
  pose proof (certificate_valid s S) as C. unfold certificate in C.
  apply Bool.andb_true_iff in C. destruct C as [H F].
  assert (N : 0 <= radix) by (unfold radix; lia).
  pose proof (checked_floor _ _ _ _ _ _ _ N D E H (or_intror Low) x X) as L.
  pose proof (checked_floor _ _ _ _ _ _ _ N D E F (or_introl Up) x X) as R.
  clear H F Low Up.
  replace (x*p+radix-1) with (p*x+(radix-1)) by ring.
  replace (x*p+den s-radix-1) with (p*x+(den s-radix-1)) by ring.
  replace (2*x+exact_den s-1) with (2*x+(exact_den s-1)) by ring.
  cbv beta in L,R. rewrite Z.add_0_r in L. split; [exact L|exact R].
Qed.

Theorem tenth_code x s k q r : 0 <= x < radix -> 0 <= s <= 63 ->
  k = x*high - x*correction/radix ->
  q = k / boundary s -> r = k - q*boundary s ->
  2*q + (if 1 <? r then 1 else 0) =
    (2*x)/exact_den s + (2*x+exact_den s-1)/exact_den s.
Proof.
  intros X S K Q R.
  assert (U : 0 < unit s) by (apply Z.pow_pos_nonneg; lia).
  assert (B : 0 < boundary s) by (unfold boundary, radix; lia).
  assert (D : 0 < den s) by (unfold den, radix; lia).
  pose proof (div_bounds k (boundary s) B). rewrite <- Q in H.
  assert (2 <= boundary s) by (unfold boundary, radix; lia).
  assert (Rng : 0 <= r < boundary s) by nia.
  pose proof (div_bounds (x*correction) radix ltac:(unfold radix; lia)) as C.
  destruct (row_floors x s X S) as [L F]. rewrite <- L, <- F.
  assert (LQ : (x*p+radix-1)/den s = q).
  { apply div_at; [exact D|]. unfold den, p, radix, high, correction in *. nia. }
  rewrite LQ. destruct (1 <? r) eqn:Cmp.
  - apply Z.ltb_lt in Cmp.
    rewrite (div_at (x*p+den s-radix-1) (den s) (q+1)); [ring|exact D|].
    unfold den, p, radix, high, correction in *. nia.
  - apply Z.ltb_ge in Cmp.
    rewrite (div_at (x*p+den s-radix-1) (den s) q); [ring|exact D|].
    unfold den, p, radix, high, correction in *. nia.
Qed.
