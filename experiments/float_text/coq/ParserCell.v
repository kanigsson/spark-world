Require Import Reals ZArith Lia Lra Psatz FloorSum RoundingWindow.
Open Scope Z_scope.

Definition past_mid u step i :=
  i < u/step \/ (i=u/step /\
      (step/2 < u mod step \/ (u mod step=step/2 /\ i mod 2=1))).

Definition past u h i :=
  if i <? 0 then True else
  if i <? 2*h then past_mid u 4 i else
  8*h <= u /\ past_mid (u-8*h) 8 (i-2*h).

Lemma mid_cut u step i : (step=4 \/ step=8) ->
  (past_mid u step i <->
    step*i+step/2 < u \/ (step*i+step/2 = u /\ i mod 2=1)).
Proof.
  intro S. unfold past_mid. destruct S as [S|S]; subst step;
    first [pose proof (Z.div_mod u 4 ltac:(lia));
           pose proof (Z.mod_pos_bound u 4 ltac:(lia)); change (4/2) with 2; lia |
           pose proof (Z.div_mod u 8 ltac:(lia));
           pose proof (Z.mod_pos_bound u 8 ltac:(lia)); change (8/2) with 4; lia].
Qed.

Definition crosses x k odd := (IZR k < x \/ (IZR k=x /\ odd=1%Z))%R.

Lemma cuts a b k odd : 0 < b ->
  (2*k < encoded a b \/ (2*k = encoded a b /\ odd=1) <->
   crosses (IZR a/IZR b) k odd).
Proof.
  intro B. pose proof (encoded_compare a b k B) as [LE [LT [GE GT]]].
  assert (EQ : 2*k=encoded a b <-> a=k*b) by lia.
  unfold crosses. rewrite GT, EQ.
  assert (P : (0 < IZR b)%R) by (apply IZR_lt; lia).
  assert (V : (IZR a/IZR b*IZR b=IZR a)%R) by (field; lra).
  assert (L : k*b < a <-> (IZR k < IZR a / IZR b)%R).
  { split; intro H; [apply IZR_lt in H; rewrite mult_IZR in H|apply lt_IZR; rewrite mult_IZR]; nra. }
  assert (E : a=k*b <-> (IZR k = IZR a / IZR b)%R).
  { split; intro H.
    - rewrite H,mult_IZR. field. lra.
    - apply eq_IZR. rewrite mult_IZR. nra. }
  tauto.
Qed.

Definition past_exact x h i :=
  if i <? 0 then True else
  if i <? 2*h then crosses x (2*i+1) (i mod 2)
  else crosses x (4*i-4*h+2) (i mod 2).

Lemma exact_boundary a b h i : 0 < b ->
  (past (encoded a b) h i <-> past_exact (IZR a/IZR b) h i).
Proof.
  intro B. unfold past,past_exact. destruct (i <? 0); [tauto|].
  destruct (i <? 2*h) eqn:Zone.
  - rewrite mid_cut by tauto. change (4/2) with 2.
    replace (4*i+2) with (2*(2*i+1)) by ring. apply cuts. assumption.
  - apply Z.ltb_ge in Zone. rewrite mid_cut by tauto.
    rewrite <- cuts by assumption. change (8/2) with 4.
    replace ((i-2*h) mod 2) with (i mod 2).
    + lia.
    + replace (i-2*h) with (i+(-h)*2) by ring. rewrite Z.mod_add by lia. reflexivity.
Qed.

(* The mantissa is measured in source ulps. x uses parser ulps. *)
Definition source_cell (m:Z) (sk:bool) (y:R) :=
  let left := (IZR m - (if sk then /4 else /2))%R in
  let right := (IZR m + /2)%R in
  if m mod 2 =? 0 then (left <= y <= right)%R else (left < y < right)%R.

Lemma parity h m d : h mod 2=0 ->
  (m+d*h) mod 2=m mod 2 /\ (m+d*h-1) mod 2=1-m mod 2.
Proof.
  intro H. pose proof (Z.div_mod h 2 ltac:(lia)).
  replace (m+d*h) with (m+(d*(h/2))*2) by nia.
  rewrite Z.mod_add by lia. replace (m+d*(h/2)*2-1) with ((m-1)+d*(h/2)*2) by ring.
  rewrite Z.mod_add by lia. pose proof (Z.div_mod m 2 ltac:(lia)).
  pose proof (Z.div_mod (m-1) 2 ltac:(lia)). pose proof (Z.mod_pos_bound m 2 ltac:(lia)).
  pose proof (Z.mod_pos_bound (m-1) 2 ltac:(lia)). lia.
Qed.

Ltac real_integers :=
  repeat match goal with
  | H : (?a < ?b)%Z |- _ =>
    let L := fresh in assert (L : (a+1<=b)%Z) by lia; clear H
  | H : (?a <= ?b)%Z |- _ => apply IZR_le in H
  | H : @eq Z ?a ?b |- _ => apply (f_equal IZR) in H
  end;
  repeat (rewrite plus_IZR in * || rewrite minus_IZR in * || rewrite mult_IZR in *).

(* d is the difference between the binary exponents of the two grids. *)
Lemma adjacent_fields h m sf pf d (x y:R) :
  2 <= h -> h mod 2=0 -> 1<=m<2*h -> 1<=sf -> 1<=pf ->
  (1<sf -> h<=m) -> d=sf-pf -> -1<=d<=2 ->
  source_cell m ((1 <? sf) && (m =? h)) y ->
  (0<=x<4*IZR h)%R -> (1<pf -> (IZR h<=x)%R) ->
  (if d =? -1 then (2*x=y)%R else if d =? 0 then x=y
   else if d =? 1 then (x=2*y)%R else (x=4*y)%R) ->
  past_exact (2*x)%R h (m+d*h-1) /\ ~past_exact (2*x)%R h (m+d*h) /\ (/2<=x)%R.
Proof.
  intros H Even [M Max] SF PF Normal D Range Cell [X Upper] Lower Scale.
  pose proof (parity h m d Even) as [Odd Prev]. clear Even.
  unfold past_exact, crosses. rewrite Odd, Prev.
  unfold source_cell in Cell. cbn zeta in Cell.
  assert (Cases : d = -1 \/ d = 0 \/ d = 1 \/ d = 2) by lia.
  destruct Cases as [Case|[Case|[Case|Case]]]; rewrite Case in Scale |- *; cbn [Z.eqb Pos.eqb] in Scale.
  all: destruct (1 <? sf) eqn:Ns; [apply Z.ltb_lt in Ns; specialize (Normal Ns)|apply Z.ltb_ge in Ns; clear Normal].
  all: destruct (Z_lt_ge_dec 1 pf) as [PN|PN]; [specialize (Lower PN)|clear Lower]; try solve [exfalso; lia].
  all: destruct (m =? h) eqn:Hidden; [apply Z.eqb_eq in Hidden|apply Z.eqb_neq in Hidden]; cbn [andb] in Cell.
  all: destruct (m mod 2 =? 0) eqn:Even; [apply Z.eqb_eq in Even|apply Z.eqb_neq in Even;
    assert (m mod 2=1) by (pose proof (Z.mod_pos_bound m 2 ltac:(lia)); lia); clear Even].
  all: repeat match goal with
  | |- context[if ?i <? ?j then _ else _] =>
    let T := fresh in destruct (i <? j) eqn:T; [apply Z.ltb_lt in T|apply Z.ltb_ge in T]; try solve [exfalso; lia]
  end.
  all: try (destruct (Z.lt_trichotomy m h) as [?|[?|?]]; try solve [exfalso; lia]).
  all: clear Odd Prev Range Case D SF PF Ns PN; try clear Hidden.
  all: match goal with E : ?v mod 2 = _ |- _ => try rewrite E; clear E end.
  all: real_integers; intuition (try lia; try lra).
  all: match goal with |- (?a < ?b)%R \/ _ => destruct (Rlt_dec a b); [left; assumption|right; split; [lra|lia]] end.
Qed.
