package body Spark_Regpat.Independent
  with SPARK_Mode
is
   function No_References (P : Pattern_Matcher) return Boolean is
   begin
      for I in P.Code'Range loop
         if P.Code (I) = Opcode'Pos (Reference) then
            return False;
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. I => P.Code (J) /= Opcode'Pos (Reference));
      end loop;
      Codec.No_References (P.Code);
      return True;
   end No_References;

   function Compatible (L, R : State) return Boolean
   is (Ready (L)
       and then Ready (R)
       and then L.Here = R.Here
       and then L.Depth = R.Depth
       and then L.Top = R.Top
       and then (for all I in 1 .. L.Top => L.Frames (I) = R.Frames (I)))
   with Ghost => Static;

   procedure Both (P : Pattern_Matcher; Data : String; W : Span; L, R : State)
   with
     Ghost => Static,
     Pre   =>
       No_References (P)
       and then Compatible (L, R)
       and then Within (Data, W, L.Here.Pos),
     Post  =>
       (declare
          A : constant Edges := Expand (P, Data, W, L);
          B : constant Edges := Expand (P, Data, W, R);
        begin
          A.Kind = B.Kind
          and then (if A.Kind in Single | Fork then A.First = B.First)
          and then (if A.Kind = Fork then A.Second = B.Second))
   is
      A : constant Edges := Expand (P, Data, W, L);
      B : constant Edges := Expand (P, Data, W, R);
   begin
      if L.Here.Kind = Chain then
         if L.Here.PC >= L.Here.Stop then
            if L.Top > 0 then
               pragma Assert (Head (L) = Head (R));
            end if;
            pragma Assert (Finish_Rule (W, L, A) and Finish_Rule (W, R, B));
         else
            pragma Assert (Codec.Decode (P.Code, L.Here.PC).Op /= Reference);
         end if;
      end if;
   end Both;

   procedure Preserve (L, R : State; J : Jump)
   with
     Ghost => Static,
     Pre   =>
       Compatible (L, R) and then Progress (L, J) and then Progress (R, J),
     Post  => Compatible (Child (L, J), Child (R, J))
   is
      A : constant State := Child (L, J);
      B : constant State := Child (R, J);
   begin
      for I in 1 .. A.Top loop
         if I <= L.Top then
            pragma Assert (L.Frames (I) = R.Frames (I));
         else
            pragma Assert (J.Edit = Push and I = L.Top + 1);
         end if;
         pragma
           Loop_Invariant (for all K in 1 .. I => A.Frames (K) = B.Frames (K));
      end loop;
   end Preserve;

   procedure Existence
     (P : Pattern_Matcher; Data : String; W : Span; L, R : State)
   with
     Ghost              => Static,
     Pre                =>
       No_References (P)
       and then Compatible (L, R)
       and then Within (Data, W, L.Here.Pos),
     Post               =>
       Solve (P, Data, W, L).Found = Solve (P, Data, W, R).Found,
     Subprogram_Variant => (Decreases => Rank (L))
   is
      A : constant Edges := Expand (P, Data, W, L);
   begin
      Both (P, Data, W, L, R);
      if A.Kind in Single | Fork then
         Preserve (L, R, A.First);
         Existence (P, Data, W, Child (L, A.First), Child (R, A.First));
         if A.Kind = Fork then
            Preserve (L, R, A.Second);
            Existence (P, Data, W, Child (L, A.Second), Child (R, A.Second));
         end if;
      end if;
   end Existence;

   procedure Transfer
     (P : Pattern_Matcher; Data : String; W : Span; L, R : State)
   is
      A : constant Edges := Expand (P, Data, W, L);
   begin
      Both (P, Data, W, L, R);
      Preserve (L, R, A.First);
      Existence (P, Data, W, Child (L, A.First), Child (R, A.First));
   end Transfer;
end Spark_Regpat.Independent;
