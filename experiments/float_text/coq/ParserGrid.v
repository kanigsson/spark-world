Require Import ZArith Bool List Reals Lia Lra Psatz FloorSum CacheRow FormatterProjection RoundingWindow ParserCell DecimalUnits.
Open Scope Z_scope.

Definition ratio_in_range k :=
  (2^127*den k <=? num k) && (num k <? 2^128*den k).
Lemma all_ratios : forallb (fun i => ratio_in_range (Z.of_nat i-341)) (seq 0 667) = true.
Proof. vm_compute. reflexivity. Qed.

Local Strategy opaque [num den].
Lemma ratio_range k : -341<=k<=325 ->
  2^127*den k <= num k < 2^128*den k.
Proof.
  intro K. pose proof all_ratios as R. rewrite forallb_forall in R.
  specialize (R (Z.to_nat (k+341)) ltac:(apply in_seq; lia)).
  rewrite Z2Nat.id in R by lia. replace (k+341-341) with k in R by ring.
  apply andb_true_iff in R. destruct R as [L H]. apply Z.leb_le in L. apply Z.ltb_lt in H. auto.
Qed.

(* The exponent selected by Parser_Grid is either its precision-dependent
   normal shift or the shift for subnormals. Keep the extended shift here
   so the code path which returns zero is covered by the same bounds. *)
Lemma parser_domain k v s frac :
  -341<=k<=325 -> 2^63<=v<2^64 -> (frac=23 \/ frac=52) -> 60-frac<=s ->
  let a := v*num k in let b := base s*den k in
  0 < b /\ 0<=a<8*(2^frac)*b /\
  (s=60-frac -> 2*(2^frac)*b<=a) /\ (64<=s -> a<b).
Proof.
  intros K V F S a b. pose proof (ratio_range k K) as [L H].
  pose proof (positive_num k) as [N D].
  assert (Sp : 0<=s) by (destruct F; lia).
  assert (P : base s = 2^(129+s)).
  { unfold base,B. rewrite <- Z.pow_add_r by lia. f_equal. lia. }
  assert (J : 2^(129+(60-frac))<=2^(129+s)) by (apply Z.pow_le_mono_r; lia).
  assert (Above : 64<=s -> 2^193<=2^(129+s)) by (intro; apply Z.pow_le_mono_r; lia).
  unfold a,b. rewrite P. destruct F as [F|F]; subst frac.
  all: split; [nia|]; split; [split; nia|]; split;
    [intro Eq; subst s; nia|intro Large; specialize (Above Large); nia].
Qed.

Open Scope R_scope.
Theorem parser_recovers h m sf pf frac c k z s ep e q sk r :
  (2 <= h)%Z -> (h mod 2=0)%Z -> h=(2^frac)%Z -> (frac=23 \/ frac=52)%Z ->
  (1<=m<2*h)%Z -> (1<=sf)%Z -> (1<=pf)%Z -> ((1<sf)%Z -> (h<=m)%Z) ->
  sk=andb (1 <? sf)%Z (m =? h)%Z -> (ep+e=sf-pf)%Z ->
  (0<=126-e-log2_10 q)%Z -> (0<=r)%Z -> k=(r-q)%Z ->
  inside_grid m e q sk (c*10^r) ->
  (-341<=k<=325)%Z -> (0<=z)%Z -> (2^63<=c*2^z<2^64)%Z ->
  (s=z-ep-log2_10 k-3)%Z -> (60-frac<=s)%Z -> ((1<pf)%Z -> s=(60-frac)%Z) ->
  let a := (c*2^z*num k)%Z in let b := (base s*den k)%Z in
  let i := (m+(sf-pf)*h)%Z in
  (s<64)%Z /\ past (encoded a b) h (i-1) /\ ~past (encoded a b) h i.
Proof.
  intros H Even HF F M SF PF Normal Skew Difference Expo R K In Q Zp V S Min WhenNormal a b i.
  assert (Sp : (0<=s)%Z) by (destruct F; lia).
  pose proof (parser_domain k (c*2^z) s frac Q V F Min) as [D [[A Top] [Bot Zero]]].
  fold a b in D,A,Top,Bot,Zero. rewrite <- HF in Top,Bot.
  set (x := IZR a/IZR b/2).
  assert (Bp : 0<IZR b) by (apply IZR_lt; lia).
  assert (X : 2*x*IZR b=IZR a) by (unfold x; field; lra).
  assert (Domain : 0<=x<4*IZR h).
  { apply IZR_le in A. apply IZR_lt in Top. rewrite !mult_IZR in Top. split; nra. }
  assert (Lower : (1<pf)%Z -> IZR h<=x).
  { intro N. specialize (Bot (WhenNormal N)). apply IZR_le in Bot. rewrite !mult_IZR in Bot. nra. }
  set (y := source_units c k e).
  assert (Y : source_cell m (andb (1 <? sf)%Z (m =? h)%Z) y).
  { unfold y. rewrite <- Skew, K. apply (source_projection _ _ q); assumption. }
  assert (Scale : x=powerRZ 2 (sf-pf)*y).
  { unfold x,a,b. rewrite (parser_units c k z ep s) by assumption. rewrite <- Difference.
    unfold y. rewrite <- relative_units. ring_simplify. lra. }
  pose proof (finite_fields h m sf pf x y H M SF PF Normal Y Domain Lower Scale) as Range.
  assert (Cases : (sf-pf = -1 \/ sf-pf=0 \/ sf-pf=1 \/ sf-pf=2)%Z) by lia.
  assert (Rel : if (sf-pf =? -1)%Z then 2*x=y else if (sf-pf =? 0)%Z then x=y
           else if (sf-pf =? 1)%Z then x=2*y else x=4*y).
  { destruct Cases as [E|[E|[E|E]]]; rewrite E in Scale |- *; cbn [Z.eqb Pos.eqb] in *;
    change (powerRZ 2 (-1)) with (/(2*1)) in *; change (powerRZ 2 0) with 1 in *;
    change (powerRZ 2 1) with (2*1) in *; change (powerRZ 2 2) with (2*(2*1)) in *; lra. }
  pose proof (adjacent_fields h m sf pf (sf-pf) x y H Even M SF PF Normal eq_refl Range Y Domain Lower Rel) as [Left [Right Positive]].
  fold i in Left,Right. split.
  - destruct (Z_lt_ge_dec s 64); auto. assert (Ge : (64<=s)%Z) by lia.
    specialize (Zero Ge). apply IZR_lt in Zero. exfalso. nra.
  - rewrite !exact_boundary by assumption. replace (IZR a/IZR b) with (2*x) by (unfold x; lra).
    tauto.
Qed.
