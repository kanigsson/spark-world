with BWT.Key_Sort;
with BWT.Permutations;

package body BWT_Induced.Suffixes.Fast.Collections
  with SPARK_Mode
is
   use Finite;

   function Short (Stops : Boundaries) return Boolean
   is (for all P in Stops'Range =>
         Stops (P) or else (P < Stops'Last and then Stops (P + 1)));

   --  With at most one byte per document, stable byte order already breaks
   --  every tie in document order. All stop positions share the first bucket.
   function Single_Byte (S : String; Stops : Boundaries) return Positions
   with
     Pre  =>
       Supported (S, Stops) and then Stops'Length > 0 and then Short (Stops),
     Post => Is_Suffix_Array (S, Stops, Single_Byte'Result)
   is
      K     : constant BWT.Key_Sort.Keys :=
        [for P in S'Range =>
           (if Stops (P) then 0 else 1 + Character'Pos (S (P)))];
      Order : Positions (S'Range);
      Map   : constant Positions := BWT.Key_Sort.Place (K, 257)
      with Ghost;
      Inv   : constant Positions := BWT.Permutations.Inverse (Map)
      with Ghost;

      procedure Pair (A, B : Positive)
      with
        Ghost,
        Pre  =>
          Supported (S, Stops)
          and then Stops'Length > 0
          and then Short (Stops)
          and then A in S'Range
          and then B in S'Range
          and then BWT.Key_Sort.Ordered (K, A, B),
        Post => Before (S, Stops, A, B);
      procedure Pair (A, B : Positive) is
      begin
         for H in 0 .. S'Last - Positive'Max (A, B) + 1 loop
            if H >= 2 and then Common (S, Stops, A, B, H) then
               pragma Assert (not Is_Stop (Stops, A + H - 1));
               pragma Assert (Common (S, Stops, A, B, H - 1));
               pragma Assert (not Is_Stop (Stops, A + H - 2));
            end if;
            pragma
              Loop_Invariant
                (for all J in 0 .. H =>
                   (if Common (S, Stops, A, B, J)
                    then Key (S, Stops, A + J) <= Key (S, Stops, B + J)));
         end loop;
      end Pair;

      procedure Check with Ghost is
      begin
         pragma Assert (for all I in Order'Range => Order (I) = Inv (I));
         pragma Assert (BWT.Ranks.Permutation (Order));
         for I in Order'Range loop
            for J in I + 1 .. Order'Last loop
               pragma
                 Assert (Map (Order (I)) = I and then Map (Order (J)) = J);
               Pair (Order (I), Order (J));
               pragma
                 Loop_Invariant
                   (for all L in I + 1 .. J =>
                      Before (S, Stops, Order (I), Order (L)));
            end loop;
            pragma
              Loop_Invariant
                (for all L in 1 .. I =>
                   (for all J in L + 1 .. Order'Last =>
                      Before (S, Stops, Order (L), Order (J))));
         end loop;
      end Check;
   begin
      BWT.Key_Sort.Scatter (K, 257, Order);
      Check;
      return Order;
   end Single_Byte;

   procedure Shift_Order (Text, T : Numbers; A, B : Positive)
   with
     Ghost,
     Pre  =>
       Text'First = 1
       and then T'First = 1
       and then Text'Length < BWT.Max_Length
       and then T'Length = Text'Length + 1
       and then (for all I in Text'Range => Text (I) = T (I + 1))
       and then A in Text'Range
       and then B in Text'Range
       and then Finite_LE (T, A + 1, B + 1),
     Post => Finite_LE (Text, A, B);
   procedure Shift_Order (Text, T : Numbers; A, B : Positive) is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Finite_LE);
   begin
      for H in 0 .. Text'Last - Positive'Max (A, B) + 1 loop
         pragma Assert (End_Key (Text, A + H) = End_Key (T, A + 1 + H));
         pragma Assert (End_Key (Text, B + H) = End_Key (T, B + 1 + H));
         pragma
           Loop_Invariant
             (Finite_Common (Text, A, B, H)
                = Finite_Common (T, A + 1, B + 1, H));
         pragma
           Loop_Invariant
             (for all J in 0 .. H =>
                (if Finite_Common (Text, A, B, J)
                 then End_Key (Text, A + J) <= End_Key (Text, B + J)));
      end loop;
   end Shift_Order;

   --  The induced circular sorter needs only two alphabet-sized bucket
   --  tables. A unique leading zero reduces finite suffixes to one cycle.
   function Marked
     (S : String; Stops : Boundaries; Docs : Positive) return Positions
   with
     Pre  =>
       Supported (S, Stops)
       and then Stops'Length > 0
       and then Docs = Ends_Through (Stops, Stops'Length),
     Post => Is_Suffix_Array (S, Stops, Marked'Result)
   is
      T    : Numbers (1 .. S'Length + 1)
      with Relaxed_Initialization;
      Rows : Numbers (T'Range);
      D    : Natural := 0;
   begin
      T (1) := 0;
      for P in S'Range loop
         Count_Order (Stops, P, Stops'Last);
         if Stops (P) then
            D := D + 1;
            T (P + 1) := D;
         else
            T (P + 1) := Docs + 1 + Character'Pos (S (P));
         end if;
         pragma Loop_Invariant (D = Ends_Through (Stops, P));
         pragma Loop_Invariant (T (1)'Initialized and then T (1) = 0);
         pragma
           Loop_Invariant
             (for all I in 1 .. P =>
                T (I + 1)'Initialized
                and then T (I + 1) in 1 .. Docs + 256
                and then T (I + 1) = Compact (S, Stops, Docs, I));
      end loop;
      Sort_Marked (T, Docs + 257, Rows);
      declare
         Result : constant Positions := [for I in S'Range => Rows (I + 1) - 1];
         SA     : constant Slots := [for I in Result'Range => Result (I)]
         with Ghost;
         Text   : constant Numbers := [for I in S'Range => T (I + 1)]
         with Ghost;

         procedure Check with Ghost is
         begin
            for I in SA'Range loop
               for J in I + 1 .. SA'Last loop
                  Shift_Order (Text, T, SA (I), SA (J));
                  pragma
                    Loop_Invariant
                      (for all L in I + 1 .. J =>
                         SA (I) /= SA (L)
                         and then Finite_LE (Text, SA (I), SA (L)));
               end loop;
               pragma
                 Loop_Invariant
                   (for all L in 1 .. I =>
                      (for all J in L + 1 .. SA'Last =>
                         SA (L) /= SA (J)
                         and then Finite_LE (Text, SA (L), SA (J))));
            end loop;
         end Check;
      begin
         Check;
         Decode (S, Stops, Docs, Text, SA, Result);
         return Result;
      end;
   end Marked;

   function Construct
     (S : String; Stops : Boundaries; Docs : Positive) return Positions is
   begin
      if (for all P in Stops'Range => Stops (P)) then
         return [for P in S'Range => P];
      elsif Short (Stops) then
         return Single_Byte (S, Stops);
      else
         return Marked (S, Stops, Docs);
      end if;
   end Construct;
end BWT_Induced.Suffixes.Fast.Collections;
