with Interfaces; use Interfaces;

--  Scalar specification. Byte positions are zero-based, including for
--  slices. Leave room for a register of padding at Positive'Last.

package FS_Codecs.UTF8_Model
  with Pure, SPARK_Mode, Always_Terminates
is
   type Position is range -3 .. 2**32;
   subtype Offset is Position range 0 .. Position (Natural'Last) + 16;
   subtype Octet is Unsigned_8;

   --  All ASCII characters have the same effect on validation.
   function Canon (V : Octet) return Octet
   is (if V < 128 then 0 else V);
   function At_Byte (S : String; I : Position) return Octet
   is (if I in 0 .. Position (S'Length) - 1
       then Canon (Character'Pos (S (S'First + Natural (I))))
       else 0);

   function Trail (V : Octet) return Boolean
   is (V in 16#80# .. 16#BF#);

   --  Check the pair C,D in the context of A,B. A lead at C requires
   --  its first continuation at D. An earlier lead still covering D
   --  requires *both* C and D to be continuations. Check the lead at
   --  C together with its second byte to exclude overlong sequences,
   --  surrogate code points and code points above U+10FFFF.
   function Legal (A, B, C, D : Octet) return Boolean
   is (C not in 16#C0# .. 16#C1#
       and C <= 16#F4#
       and (Trail (D) = (C >= 16#C2# or B >= 16#E0# or A >= 16#F0#))
       and (if B >= 16#E0# or A >= 16#F0# then Trail (C))
       and (if C = 16#E0# then D >= 16#A0#)
       and (if C = 16#ED# then D < 16#A0#)
       and (if C = 16#F0# then D >= 16#90#)
       and (if C = 16#F4# then D < 16#90#));

   function Valid_At (S : String; I : Offset) return Boolean
   is (Legal
         (At_Byte (S, I - 3),
          At_Byte (S, I - 2),
          At_Byte (S, I - 1),
          At_Byte (S, I)));

   function Checked (S : String; Count : Offset) return Boolean
   is (for all I in Position range 0 .. Count - 1 => Valid_At (S, I));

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
   procedure Consume (S : String; I : Offset; W : Natural)
   with
     Ghost,
     Pre  =>
       I < Position (S'Length)
       and then Boundary (S, I)
       and then W = Next (S, I)
       and then W /= 0,
     Post =>
       I + Position (W) <= Position (S'Length)
       and then Boundary (S, I + Position (W))
       and then (for all J in Offset range I .. I + Position (W) - 1 =>
                   Valid_At (S, J));

   --  Conversely, a failure at a boundary forces a local error at or
   --  before the sentinel. At most three following bytes are relevant.
   procedure Reject (S : String; I : Offset)
   with
     Ghost,
     Pre  =>
       I < Position (S'Length)
       and then Boundary (S, I)
       and then Next (S, I) = 0,
     Post => not Checked (S, Position (S'Length) + 1);

   --  Original bytes, including ASCII payloads, with NUL padding.
   function Raw (S : String; I : Position) return Octet
   is (if I in 0 .. Position (S'Length) - 1
       then Character'Pos (S (S'First + Natural (I)))
       else 0);

   --  Valid parses whole scalar values from left to right. Its proof
   --  connects that parser to the local rule above. One extra ASCII byte
   --  checks the final lead and any missing trails.
   function Valid (S : String) return Boolean
   with Ghost, Post => Valid'Result = (Checked (S, Position (S'Length) + 1));
end FS_Codecs.UTF8_Model;
