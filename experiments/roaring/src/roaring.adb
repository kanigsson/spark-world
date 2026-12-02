with Ada.Containers; use Ada.Containers;

package body Roaring
  with SPARK_Mode
is
   -- Distinct sorted 24-bit keys fit comfortably in the map index type.
   procedure Capacity (B : Bitmap)
   with Ghost, Post => Directory.Length (B.Data) < Count_Type'Last
   is
      use Directory.Formal_Model;
      S : constant K.Sequence := Keys (B.Data);
   begin
      if Directory.Length (B.Data) = Count_Type'Last then
         for I in Count_Type range 1 .. Count_Type (Block_Key'Last) + 2 loop
            if I > 1 then
               pragma Assert (K.Get (S, I - 1) < K.Get (S, I));
            end if;
            pragma Loop_Invariant (Count_Type (K.Get (S, I)) >= I - 1);
         end loop;
      end if;
   end Capacity;

   procedure Move (Target, Source : in out Bitmap) is
   begin
      Directory.Move (Target.Data, Source.Data);
   end Move;

   procedure Put (B : in out Bitmap; K : Block_Key; Bits : Block) is
   begin
      if Bits = Empty_Block then
         Directory.Exclude (B.Data, K);
      else
         Capacity (B);
         Directory.Include (B.Data, K, Bits);
      end if;
   end Put;

   procedure Set (B : in out Bitmap; V : Value; Present : Boolean := True) is
      K            : constant Block_Key := Block_Key (V / 256);
      S            : constant Slot := Slot (V mod 256);
      C            : constant Directory.Cursor := Directory.Find (B.Data, K);
      Remove_Block : Boolean;
   begin
      if Directory.Has_Element (B.Data, C) then
         declare
            Bits : constant not null access Block :=
              Directory.Reference (B.Data, C);
         begin
            Bits (S) := Present;
            Remove_Block := not Present and then Bits.all = Empty_Block;
         end;
         if Remove_Block then
            Directory.Delete (B.Data, K);
         end if;
      elsif Present then
         declare
            Bits : Block := Empty_Block;
         begin
            Bits (S) := True;
            Capacity (B);
            Directory.Insert (B.Data, K, Bits);
         end;
      end if;
   end Set;
   function Seek (B : Bitmap; From : Position) return Directory.Cursor is
      use Directory.Formal_Model;
      S : constant K.Sequence := Keys (B.Data)
      with Ghost;
      C : Directory.Cursor;
   begin
      if From = End_Key then
         return Directory.No_Element;
      end if;
      C := Directory.Ceiling (B.Data, From);
      if Directory.Has_Element (B.Data, C) then
         declare
            Key : constant Block_Key := Directory.Key (B.Data, C);
            Idx : constant Count_Type := P.Get (Positions (B.Data), C)
            with Ghost;
         begin
            pragma
              Assert
                (for all J in From .. Key - 1 =>
                   (if Find (S, J) > 0 then Find (S, J) >= Idx));
            pragma
              Assert
                (for all J in From .. Key - 1 =>
                   (if Find (S, J) > 0 then Find (S, J) < Idx));
            return C;
         end;
      end if;
      pragma Assert (for all J in From .. Block_Key'Last => Find (S, J) = 0);
      return Directory.No_Element;
   end Seek;

   function Next_Block (B : Bitmap; From : Position) return Position
   is (Key_Of (B, Seek (B, From)));

   function Following
     (B : Bitmap; C : Directory.Cursor) return Directory.Cursor
   is
      use Directory.Formal_Model;
      S     : constant K.Sequence := Keys (B.Data)
      with Ghost;
      Index : constant Count_Type := P.Get (Positions (B.Data), C)
      with Ghost;
      Next  : constant Directory.Cursor := Directory.Next (B.Data, C);
   begin
      pragma
        Assert
          (for all J in Key_Of (B, C) + 1 .. Key_Of (B, Next) - 1 =>
             (if Find (S, J) > 0 then Find (S, J) > Index));
      pragma
        Assert
          (for all J in Key_Of (B, C) + 1 .. Key_Of (B, Next) - 1 =>
             (if Find (S, J) > 0 then Find (S, J) <= Index));
      return Next;
   end Following;

   function Is_Empty (B : Bitmap) return Boolean is
      I : Position := 0;
   begin
      while I < End_Key loop
         pragma Loop_Variant (Increases => I);
         pragma
           Loop_Invariant
             (for all K in 0 .. I - 1 => Get (B, K) = Empty_Block);
         declare
            K : constant Position := Next_Block (B, I);
         begin
            exit when K = End_Key;
            if Get (B, K) /= Empty_Block then
               for S in Slot loop
                  if Get (B, K) (S) then
                     pragma Assert (Contains (B, Value (K) * 256 + Value (S)));
                     return False;
                  end if;
                  pragma
                    Loop_Invariant (for all J in 0 .. S => not Get (B, K) (J));
               end loop;
            end if;
            I := K + 1;
         end;
      end loop;
      return True;
   end Is_Empty;

   function Combine (Left, Right : Bitmap; Op : Operation) return Bitmap is
      Result : Bitmap;
      I      : Position := 0;
      LC     : Directory.Cursor := Seek (Left, 0);
      RC     : Directory.Cursor := Seek (Right, 0);
   begin
      while I < End_Key loop
         pragma
           Loop_Invariant
             (Key_Of (Left, LC) >= I and then Key_Of (Right, RC) >= I);
         pragma
           Loop_Invariant
             (for all J in I .. Key_Of (Left, LC) - 1 =>
                Get (Left, J) = Empty_Block);
         pragma
           Loop_Invariant
             (for all J in I .. Key_Of (Right, RC) - 1 =>
                Get (Right, J) = Empty_Block);
         pragma Loop_Variant (Increases => I);
         pragma
           Loop_Invariant
             (for all K in Block_Key =>
                (for all S in Slot =>
                   Get (Result, K) (S)
                   = (K < I
                      and then Apply
                                 (Op,
                                  Get (Left, K) (S),
                                  Get (Right, K) (S)))));
         declare
            K : constant Position :=
              Position'Min (Key_Of (Left, LC), Key_Of (Right, RC));
         begin
            if K = End_Key then
               I := End_Key;
            else
               declare
                  L    : constant Block :=
                    (if K = Key_Of (Left, LC)
                     then Directory.Element (Left.Data, LC)
                     else Empty_Block);
                  R    : constant Block :=
                    (if K = Key_Of (Right, RC)
                     then Directory.Element (Right.Data, RC)
                     else Empty_Block);
                  Bits : constant Block :=
                    (case Op is
                       when Union                => L or R,
                       when Intersection         => L and R,
                       when Difference           => L and not R,
                       when Symmetric_Difference => L xor R);
               begin
                  if Bits /= Empty_Block then
                     Put (Result, K, Bits);
                  end if;
               end;
               if Key_Of (Left, LC) = K then
                  LC := Following (Left, LC);
               end if;
               if Key_Of (Right, RC) = K then
                  RC := Following (Right, RC);
               end if;
               I := K + 1;
            end if;
         end;
      end loop;
      return Result;
   end Combine;
   function Model (B : Bitmap) return Sets.Set is
      S : Sets.Set := Sets.Empty_Set;
   begin
      for V in Value loop
         pragma
           Loop_Invariant
             (for all X in Value =>
                Sets.Contains (S, X) = (X < V and then Contains (B, X)));
         if Contains (B, V) then
            S := Sets.Add (S, V);
         end if;
      end loop;
      return S;
   end Model;

   function Cardinality (B : Bitmap) return Count is
      S : Sets.Set := Sets.Empty_Set
      with Ghost;
      N : Count := 0;
      I : Position := 0;
   begin
      while I < End_Key loop
         pragma Loop_Variant (Increases => I);
         pragma Loop_Invariant (N <= Count (I) * 256);
         pragma Loop_Invariant (Sets.Length (S) = Big.To_Big_Integer (N));
         pragma
           Loop_Invariant
             (for all X in Value =>
                Sets.Contains (S, X)
                = (X / 256 < Value (I) and then Contains (B, X)));
         declare
            K : constant Position := Next_Block (B, I);
         begin
            if K < End_Key then
               declare
                  Bits : constant Block := Get (B, K);
               begin
                  for J in Slot loop

                     pragma Loop_Invariant (N <= Count (K) * 256 + Count (J));
                     pragma
                       Loop_Invariant
                         (Sets.Length (S) = Big.To_Big_Integer (N));
                     pragma
                       Loop_Invariant
                         (for all X in Value =>
                            Sets.Contains (S, X)
                            = (X < Value (K) * 256 + Value (J)
                               and then Contains (B, X)));
                     if Bits (J) then
                        S := Sets.Add (S, Value (K) * 256 + Value (J));
                        N := N + 1;
                     end if;
                  end loop;
               end;
               I := K + 1;
            else
               I := End_Key;
            end if;
         end;
      end loop;
      pragma Assert (Sets."=" (S, Model (B)));
      pragma Assert (Sets.Num_Overlaps (S, Model (B)) = Sets.Length (S));
      return N;
   end Cardinality;
end Roaring;
