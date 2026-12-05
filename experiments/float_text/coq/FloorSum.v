(* A logarithmic evaluator for sums of affine floors, with an explicit fuel
   bound. Exhausting the bound returns None and cannot certify a row. *)
Require Import ZArith Lia.
Open Scope Z_scope.

Fixpoint sum_nat (n : nat) (f : Z -> Z) : Z :=
  match n with
  | O => 0
  | S k => sum_nat k f + f (Z.of_nat k)
  end.

Definition sum_to (n : Z) (f : Z -> Z) := sum_nat (Z.to_nat n) f.
Definition floors n m a b := sum_to n (fun i => (a*i+b)/m).

Lemma sum_succ n f : 0 <= n ->
  sum_to (n+1) f = sum_to n f + f n.
Proof.
  intro H. unfold sum_to. change (n+1) with (Z.succ n).
  rewrite Z2Nat.inj_succ by lia. simpl. now rewrite Z2Nat.id by lia.
Qed.

Lemma div_bounds a m : 0 < m -> m*(a/m) <= a < m*(a/m+1).
Proof.
  intro H. pose proof (Z.div_mod a m ltac:(lia)).
  pose proof (Z.mod_pos_bound a m H). nia.
Qed.

Lemma div_at a m q : 0 < m -> m*q <= a < m*(q+1) -> a/m = q.
Proof. intros. symmetry. apply Z.div_unique with (r := a-m*q); [left; nia|ring]. Qed.

Definition triangle n := n*(n-1)/2.
Lemma triangle_step n : triangle (n+1) = triangle n + n.
Proof.
  unfold triangle. replace ((n+1)*(n+1-1)) with (n*(n-1)+n*2) by ring.
  apply Z.div_add. lia.
Qed.

Lemma nonneg_ind (P : Z -> Prop) : P 0 ->
  (forall k, 0 <= k -> P k -> P (k+1)) -> forall n, 0 <= n -> P n.
Proof.
  intros B S n N. rewrite <- (Z2Nat.id n N).
  induction (Z.to_nat n) as [|k IH]. exact B.
  rewrite Nat2Z.inj_succ. change (P (Z.of_nat k+1)). apply S; [lia|exact IH].
Qed.

Lemma strip_terms n m a b : 0 <= n -> 0 < m ->
  floors n m a b = triangle n*(a/m) + n*(b/m) + floors n m (a mod m) (b mod m).
Proof.
  intros N M. pattern n. apply nonneg_ind; [clear n N|clear n N; intros x N IH|exact N].
  - unfold floors, sum_to, triangle. simpl. ring.
  - unfold floors in *. change (Z.succ x) with (x+1).
    rewrite !sum_succ by lia. rewrite triangle_step, IH.
    pose proof (Z.div_mod a m ltac:(lia)).
    pose proof (Z.div_mod b m ltac:(lia)).
    replace (a*x+b) with
      ((a mod m*x+b mod m) + ((a/m)*x+b/m)*m) by nia.
    rewrite Z.div_add by lia. ring.
Qed.

(* Transpose the lattice points. When n grows by one, y either stays put
   or grows by one. In the latter case the new column starts at n+1. *)
Lemma transpose n m a b : 0 <= n -> 0 < a < m -> 0 <= b < m ->
  let y := (a*n+b)/m in
  floors n m a b = n*y - floors y a m (m+a-1-b).
Proof.
  intros N A B. pattern n. apply nonneg_ind; [clear n N|clear n N; intros k K IH|exact N].
  - cbn zeta. rewrite Z.mul_0_r, Z.add_0_l, Z.div_small by lia. reflexivity.
  - cbn zeta in *. change (Z.succ k) with (k+1).
    set (y := (a*k+b)/m) in *. set (z := (a*(k+1)+b)/m).
    assert (Y := div_bounds (a*k+b) m ltac:(lia)).
    assert (Zb := div_bounds (a*(k+1)+b) m ltac:(lia)).
    fold y in Y. fold z in Zb.
    assert (0 <= y) by (unfold y; apply Z.div_pos; nia).
    assert (z=y \/ z=y+1) by nia.
    unfold floors at 1. rewrite sum_succ by lia.
    fold (floors k m a b). fold y. rewrite IH.
    destruct H0 as [E|E]; rewrite E; try ring.
    unfold floors at 2. rewrite sum_succ by lia. fold (floors y a m (m+a-1-b)).
    rewrite (div_at (m*y+(m+a-1-b)) a (k+1)) by nia. ring.
Qed.

Fixpoint eval (fuel : nat) (n m a b : Z) : option Z :=
  match fuel with
  | O => None
  | S k =>
    let r := a mod m in
    let y := (r*n + b mod m)/m in
    let base := triangle n*(a/m) + n*(b/m) in
    if r =? 0 then Some base
    else option_map (fun v => base+n*y-v) (eval k y r m (m+r-1-b mod m))
  end.

Lemma eval_sound fuel : forall n m a b v, 0 <= n -> 0 < m ->
  eval fuel n m a b = Some v -> floors n m a b = v.
Proof.
  induction fuel as [|k IH]; intros n m a b v N M E; simpl in E; try discriminate.
  rewrite strip_terms by lia.
  pose proof (Z.mod_pos_bound a m M). pose proof (Z.mod_pos_bound b m M).
  destruct (a mod m =? 0) eqn:R.
  - apply Z.eqb_eq in R. inversion E; subst. rewrite R.
    assert (F: forall j, floors (Z.of_nat j) m 0 (b mod m) = 0).
    { induction j. reflexivity. rewrite Nat2Z.inj_succ. change (Z.succ (Z.of_nat j)) with (Z.of_nat j+1).
      unfold floors. rewrite sum_succ by lia. fold (floors (Z.of_nat j) m 0 (b mod m)).
      rewrite IHj, Z.mul_0_l, Z.add_0_l, Z.div_small by lia. ring. }
    specialize (F (Z.to_nat n)). rewrite Z2Nat.id in F by lia. lia.
  - apply Z.eqb_neq in R. rewrite transpose by lia.
    destruct (eval k _ _ _ _) eqn:T; simpl in E; try discriminate.
    inversion E; subst. assert (Y : 0 <= (a mod m * n + b mod m) / m) by (apply Z.div_pos; nia).
    assert (Rm : 0 < a mod m) by lia. rewrite (IH _ _ _ _ _ Y Rm T). ring.
Qed.

Lemma sum_mono n f g : 0 <= n ->
  (forall i, 0 <= i < n -> f i <= g i) -> sum_to n f <= sum_to n g.
Proof.
  intro N. pattern n. apply nonneg_ind; [clear n N|clear n N; intros k K IH|exact N].
  - easy.
  - intro H. rewrite !sum_succ by lia.
    specialize (IH ltac:(intros; apply H; lia)).
    specialize (H k ltac:(lia)). lia.
Qed.

Lemma equal_sums_pointwise n f g : 0 <= n ->
  (forall i, 0 <= i < n -> f i <= g i) -> sum_to n f = sum_to n g ->
  forall i, 0 <= i < n -> f i = g i.
Proof.
  intro N. pattern n. apply nonneg_ind; [clear n N|clear n N; intros k K IH|exact N].
  - intros; lia.
  - intros H E i I. rewrite !sum_succ in E by lia.
    assert (Hk : forall j, 0 <= j < k -> f j <= g j) by (intros; apply H; lia).
    pose proof (sum_mono k f g K Hk). specialize (H k ltac:(lia)).
    destruct (Z.eq_dec i k) as [->|Ne]; [lia|apply IH; auto; lia].
Qed.
