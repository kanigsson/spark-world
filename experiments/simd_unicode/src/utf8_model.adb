package body UTF8_Model
  with SPARK_Mode
is
   --  Return the width of the next complete scalar, or zero for an
   --  invalid sequence. No byte past the end can be a continuation.
   function Width (A, B, C, D : Octet) return Natural
   is (case A is
         when 0 .. 16#7F#      => 1,
         when 16#C2# .. 16#DF# => (if Trail (B) then 2 else 0),
         when 16#E0# .. 16#EF# =>
           (if Trail (C)
              and (case A is
                     when 16#E0# => B in 16#A0# .. 16#BF#,
                     when 16#ED# => B in 16#80# .. 16#9F#,
                     when others => Trail (B))
            then 3
            else 0),
         when 16#F0# .. 16#F4# =>
           (if Trail (C)
              and Trail (D)
              and (case A is
                     when 16#F0# => B in 16#90# .. 16#BF#,
                     when 16#F4# => B in 16#80# .. 16#8F#,
                     when others => Trail (B))
            then 4
            else 0),
         when others           => 0);

   function Next (S : String; I : Offset) return Natural
   is (Width
         (At_Byte (S, I),
          At_Byte (S, I + 1),
          At_Byte (S, I + 2),
          At_Byte (S, I + 3)));

   --  No previous character requires a continuation at this position.
   function Boundary (S : String; I : Offset) return Boolean
   is (At_Byte (S, I - 3) < 16#F0#
       and At_Byte (S, I - 2) < 16#E0#
       and At_Byte (S, I - 1) < 16#C0#);

   --  Consuming one complete scalar preserves a character boundary
   --  and discharges each local check in the consumed range.
   procedure Step (S : String; I : Offset; W : Natural)
   with
     Pre  =>
       I < Position (S'Length)
       and then Boundary (S, I)
       and then W = Next (S, I)
       and then W /= 0,
     Post =>
       I + Position (W) <= Position (S'Length)
       and then Boundary (S, I + Position (W))
       and then (for all J in Offset range I .. I + Position (W) - 1 =>
                   Valid_At (S, J))
   is
   begin
      null;
   end Step;

   --  Conversely, a failure at a boundary forces a local error at or
   --  before the sentinel. At most three following bytes are relevant.
   procedure Reject (S : String; I : Offset)
   with
     Pre  =>
       I < Position (S'Length)
       and then Boundary (S, I)
       and then Next (S, I) = 0,
     Post => not Checked (S, Position (S'Length) + 1)
   is
      N : constant Offset := Position (S'Length);
   begin
      if Checked (S, N + 1) then
         pragma Assert (Valid_At (S, I) and Valid_At (S, I + 1));
         pragma Assert (if I + 2 <= N then Valid_At (S, I + 2));
         pragma Assert (if I + 3 <= N then Valid_At (S, I + 3));
         pragma Assert (Next (S, I) > 0);
      end if;
   end Reject;

   function Valid (S : String) return Boolean is
      I : Offset := 0;
      W : Natural;
   begin
      while I < Position (S'Length) loop
         pragma
           Loop_Invariant
             (I <= Position (S'Length) and Checked (S, I) and Boundary (S, I));
         pragma Loop_Variant (Increases => I);
         W := Next (S, I);
         if W = 0 then
            Reject (S, I);
            return False;
         end if;
         Step (S, I, W);
         I := I + Position (W);
      end loop;
      pragma Assert (Valid_At (S, I));
      return True;
   end Valid;
end UTF8_Model;
