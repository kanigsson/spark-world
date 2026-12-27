package body Rewrite_Prefixes with SPARK_Mode is
   function Period (P : Bytes; N : Count) return Count is
   begin
      for Shift in 1 .. N loop
         pragma Loop_Invariant
           (Static => (for all K in N - Shift + 1 .. N - 1 => not Border (P,N,K)));
         if Shift = N or else P (1 .. N - Shift) = P (Shift + 1 .. N) then
            return Shift;
         end if;
      end loop;
      return 0;
   end Period;

   --  Shorter suffixes can be tested on any matching suffix.
   procedure Nested (P : Bytes; N,J,K : Count)
   with Ghost => Static,
        Pre => Has_Prefix (P,N) and then Border (P,N,J) and then K <= J,
        Post => Border (P,N,K) = Border (P,J,K)
   is
   begin
      pragma Assert (for all I in 1 .. K => P (J - K + I) = P (N - K + I));
   end Nested;

   procedure Fall_Back (P : Bytes; N,J : Count; X : Stream_Element)
   with Ghost => Static,
        Pre => Has_Prefix (P,N) and then N < P'Last
          and then J > 0 and then Border (P,N,J) and then P (J+1) /= X,
        Post => Border (P,N,J - Period (P,J))
          and then (for all K in J - Period (P,J) + 2 .. J+1 => not Fits (P,N,X,K))
   is
      L : constant Count := J - Period (P,J);
   begin
      Nested (P,N,J,L);
      for K in L + 2 .. J loop
         Nested (P,N,J,K-1);
         pragma Loop_Invariant (for all I in L + 2 .. K => not Fits (P,N,X,I));
      end loop;
   end Fall_Back;

   --  Build the next entry using the same operation as a search.
   procedure Next_Period (P : Bytes; I, Prev, Next : Count)
   with Ghost => Static,
        Pre => Has_Prefix (P,I) and then I > 1
          and then Prev = I - 1 - Period (P,I-1)
          and then Longest (P,Prev,P(I),Next),
        Post => I - Next = Period (P,I)
   is
      L : constant Count := I - Period (P,I);
   begin
      if Next > L then
         Nested (P,I-1,Prev,Next-1);
         pragma Assert (Border (P,I,Next));
      elsif L > Next then
         pragma Assert (Border (P,I-1,L-1));
         pragma Assert (L-1 <= Prev);
         Nested (P,I-1,Prev,L-1);
         pragma Assert (Fits (P,Prev,P(I),L));
      end if;
   end Next_Period;

   --  Period (P,I) is nondecreasing in I. Thus the strictly increasing
   --  markers I + Period (P,I) fit in 2*N bits. Store the absolute shift
   --  every 16 positions. Between anchors count set bits, skipping at
   --  most Period (P,I) zeros. These skipped bytes are consumed on the
   --  corresponding mismatch.
   function Group_Of (I : Count) return Positive is (Positive ((I-1)/16 + 1))
     with Pre => (Static => I > 0);
   function Room (T : Table; N : Count) return Boolean is
     (T'First = 1 and then N <= 16 * Offset (T'Last))
     with Ghost => Static;
   function Marked (T : Table; Bit : Offset) return Boolean is
     (T (Positive ((Bit-1)/32 + 1)).Mark ((Bit-1) mod 32))
     with Inline, Pre => (Static => T'First = 1 and then Bit in 1 .. 32 * Offset (T'Last));
   function Code (P : Bytes; I : Count) return Offset is (I + Period (P,I))
     with Ghost => Static, Pre => Has_Prefix (P,I);
   function Row (P : Bytes; T : Table; I : Count) return Boolean is
     ((if I mod 16 = 1 then Offset (T (Group_Of (I)).Anchor) = Period (P,I))
        and then Code (P,I-1) < Code (P,I)
        and then Marked (T,Code (P,I))
        and then (for all B in Code (P,I-1)+1 .. Code (P,I)-1 => not Marked (T,B)))
     with Ghost => Static,
          Pre => I > 0 and then Has_Prefix (P,I) and then Room (T,I);
   function Encoded (P : Bytes; T : Table; N : Count) return Boolean is
     (Has_Prefix (P,N) and then
      (if T'Length = 0 then N < 8
       else Room (T,N) and then (for all I in 1 .. N => Row (P,T,I))))
     with Ghost => Static;
   function Valid (P : Bytes; T : Table) return Boolean is
     (Has_Prefix (P,0) and then T'First = 1 and then T'Length = Blocks (P'Last)
      and then Encoded (P,T,Count'Max (0,P'Last-1)));

   function Get (P : Bytes; T : Table; N : Count) return Count
   with Pre => (Static => N > 0 and then Encoded (P,T,N)),
        Post => (Static => Get'Result = Period (P,N))
   is
      Base : constant Count := N - (N-1) mod 16;
      Pos : Offset;
   begin
      if T'Length = 0 then
         return Period (P,N);
      end if;
      pragma Assert (Static => Row (P,T,Base));
      Pos := Base + Offset (T (Group_Of (Base)).Anchor);
      for K in Base+1 .. N loop
         pragma Loop_Invariant (Static => Pos = Code (P,K-1));
         pragma Assert (Static => Row (P,T,K));
         Pos := Pos + 1;
         while not Marked (T,Pos) loop
            pragma Loop_Invariant (Static => Pos in Code (P,K-1)+1 .. Code (P,K));
            pragma Loop_Variant (Increases => Pos);
            Pos := Pos + 1;
         end loop;
         pragma Assert (Static => Pos = Code (P,K));
      end loop;
      return Pos - N;
   end Get;

   function Clear_After (T : Table; Pos : Offset) return Boolean is
     (for all Bit in Pos+1 .. 32*Offset (T'Last) => not Marked (T,Bit))
   with Ghost => Static, Pre => T'First = 1 and then Pos in 0 .. 32*Offset (T'Last);

   procedure Store (P : Bytes; T : in out Table; I,D : Count)
   with Pre => (Static =>
       I > 0 and then Has_Prefix (P,I) and then Room (T,I)
       and then Encoded (P,T,I-1)
       and then Clear_After (T,Code (P,I-1))
       and then D = Period (P,I) and then Code (P,I-1) < Code (P,I)),
        Post => (Static => Encoded (P,T,I) and then Clear_After (T,Code (P,I)))
   is
      Bit : constant Offset := I + D;
   begin
      if I mod 16 = 1 then
         T (Group_Of (I)).Anchor := Natural (D);
      end if;
      T (Positive ((Bit-1)/32 + 1)).Mark ((Bit-1) mod 32) := True;
   end Store;

   function Advance (P : Bytes; T : Table; N : Count; X : Stream_Element) return Count
     with Pre => (Static => Has_Prefix (P,N) and then N < P'Last and then Encoded (P,T,N)),
          Post => (Static => Advance'Result <= N+1 and then Longest (P,N,X,Advance'Result))
   is
      J : Count := N;
   begin
      while J > 0 and then P (J+1) /= X loop
         pragma Loop_Invariant (Static => Border (P,N,J));
         pragma Loop_Invariant (Static => (for all I in J+2 .. N+1 => not Fits (P,N,X,I)));
         pragma Loop_Variant (Decreases => J);
         Fall_Back (P,N,J,X);
         J := J - Get (P,T,J);
      end loop;
      return (if P (J+1) = X then J+1 else 0);
   end Advance;
   procedure Build (P : Bytes; T : out Table) is
      J : Count := 0;
   begin
      T := [others => (0, [others => False])];
      if T'Length = 0 then
         return;
      end if;
      for I in 1 .. P'Last-1 loop
         pragma Loop_Invariant (Static => Encoded (P,T,I-1));
         pragma Loop_Invariant (Static => Clear_After (T,Code (P,I-1)));
         pragma Loop_Invariant (Static => J = I-1 - Period (P,I-1));
         if I > 1 then
            declare
               Prev : constant Count := J with Ghost => Static;
            begin
               J := Advance (P,T,J,P(I));
               Next_Period (P,I,Prev,J);
            end;
         end if;
         Store (P,T,I,I-J);
      end loop;
   end Build;

   function Extend (P : Bytes; T : Table; N : Count; X : Stream_Element) return Count is
   begin
      return Advance (P,T,N,X);
   end Extend;
end Rewrite_Prefixes;
