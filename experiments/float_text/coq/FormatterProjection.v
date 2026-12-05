Require Import ZArith Lia CacheRow FloorSum RoundingWindow FormatterGrid.
Open Scope Z_scope.

Definition inside_grid m e q skew c :=
  let low := (4*m-delta skew)*num q in let high := (4*m+2)*num q in
  let point := c*8*grid_den e q in
  if m mod 2 =? 0 then low <= point <= high else low < point < high.

Theorem formatter_projection m e q skew z s x y lcode hcode lo hi :
  0 < m -> -1074 <= e <= 971 -> q=grid_power e skew ->
  2 <= z -> 0 <= s -> 0 <= 126-e-log2_10 q -> s=z-e-log2_10 q-3 ->
  x=(4*m-delta skew)*2^(z-2) -> y=(4*m+2)*2^(z-2) ->
  lcode=encoded (x*num q) (base s*den q) ->
  hcode=encoded (y*num q) (base s*den q) ->
  lo=lower lcode (m mod 2) ->
  hi=(if hcode <? m mod 2 then 0 else upper hcode (m mod 2)) ->
  1 <= lo <= hi /\ (forall c, lo <= c <= hi -> inside_grid m e q skew c).
Proof.
  intros M E Q Zp Sp A S X Y L H Lo Hi.
  rewrite X in L. rewrite Y in H. rewrite (project_endpoint e z q s) in L,H by assumption.
  pose proof (grid_width e skew E) as Width. cbn zeta in Width. rewrite <- Q in Width.
  destruct Width as [D W]. pose proof (Z.mod_pos_bound m 2 ltac:(lia)) as O.
  assert (Delta : 1 <= delta skew <= 2) by (unfold delta; destruct skew; lia).
  pose proof (cell_has_integer m (delta skew) (num q) (grid_den e q) (m mod 2)
     ltac:(lia) Delta (proj1 (positive_num q)) D ltac:(lia) W) as Nonempty.
  cbn zeta in Nonempty. rewrite <- L, <- H, <- Lo in Nonempty.
  unfold upper in Nonempty. pose proof (div_bounds (hcode-m mod 2) 4 ltac:(lia)).
  assert (Sat : (hcode <? m mod 2) = false) by (apply Z.ltb_ge; lia).
  rewrite Sat in Hi. split; [unfold upper in Hi; lia|].
  intros c C. rewrite Lo in C. rewrite Hi in C. rewrite L,H in C.
  pose proof (proj1 (proj1 (endpoints ((4*m-delta skew)*num q) (4*grid_den e q) c
                     (m mod 2) ltac:(lia) ltac:(lia))) (proj1 C)) as A1.
  pose proof (proj1 (proj2 (endpoints ((4*m+2)*num q) (4*grid_den e q) c
                     (m mod 2) ltac:(lia) ltac:(lia))) (proj2 C)) as A2.
  unfold inside_grid. destruct (m mod 2 =? 0); split; nia.
Qed.
