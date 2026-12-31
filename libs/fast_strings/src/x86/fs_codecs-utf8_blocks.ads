with FS_Codecs.UTF8_Lookup; use FS_Codecs.UTF8_Lookup;
with FS_Codecs.Vectors;     use FS_Codecs.Vectors;
with FS_Codecs.UTF8_Model;  use FS_Codecs.UTF8_Model;

package FS_Codecs.UTF8_Blocks
  with Pure, SPARK_Mode, Always_Terminates
is
   use type Octet;
   --  At offset F the register retains the last three byte classes.
   --  Bad is zero exactly when all positions before F have passed.
   function History (S : String; F : Offset; Prev : Bytes) return Boolean
   is (for all J in Integer range -3 .. -1 =>
         Canon (Prev (16 + J)) = At_Byte (S, F + Position (J)))
   with Ghost;

   function Matches (S : String; F : Offset; X : Bytes) return Boolean
   is (for all I in Lane => Canon (X (I)) = At_Byte (S, F + Position (I)))
   with Ghost;

   function State (S : String; F : Offset; Prev, Bad : Bytes) return Boolean
   is (History (S, F, Prev) and ((Bad = Zero) = Checked (S, F)))
   with Ghost;

   function Read (S : String; F : Natural) return Bytes
   with
     Inline_Always,
     Pre  => S'Length - F >= 16,
     Post => Matches (S, Position (F), Read'Result);

   --  Relate lane numbers to source positions in both directions.
   --  The first three lanes may depend on bytes in the preceding block.
   procedure Lemma_Block (S : String; F : Offset; Prev, X : Bytes)
   with
     Ghost,
     Pre  =>
       F <= Position (S'Length)
       and then History (S, F, Prev)
       and then Matches (S, F, X),
     Post =>
       (Checked (S, F + 16) = (Checked (S, F) and Valid_Lanes (Prev, X)))
       and History (S, F + 16, X);

   --  F may be the start of the final, NUL-padded register.
   procedure Add (S : String; F : Natural; Prev, X : Bytes; Bad : in out Bytes)
   with
     Inline_Always,
     Pre  =>
       F <= S'Length
       and then Matches (S, Position (F), X)
       and then State (S, Position (F), Prev, Bad),
     Post => State (S, Position (F) + 16, X, Bad);

   procedure Inspect
     (S : String; F : Natural; Last, Bad : in out Bytes; Plain : out Boolean)
   with
     Inline_Always,
     Pre  => S'Length - F >= 64 and then State (S, Position (F), Last, Bad),
     Post =>
       State (S, Position (F) + 64, Last, Bad)
       and (if Plain
            then
              (for all I in Offset range Position (F) .. Position (F) + 63 =>
                 At_Byte (S, I) = 0));

   function ASCII_Only (X : Bytes) return Boolean
   is (for all I in Lane => Canon (X (I)) = 0)
   with Ghost;

   procedure ASCII_Register (S : String; P : Offset; X : Bytes)
   with
     Ghost,
     Pre  =>
       P <= Position (S'Length)
       and then Matches (S, P, X)
       and then ASCII_Only (X),
     Post => (for all J in Offset range P .. P + 15 => At_Byte (S, J) = 0);

   procedure Skip_ASCII (S : String; F, After : Offset)
   with
     Ghost,
     Pre  =>
       F <= After
       and then (for all I in Position range F - 3 .. After - 1 =>
                   At_Byte (S, I) = 0),
     Post =>
       (Checked (S, After) = Checked (S, F)) and History (S, After, Zero);
end FS_Codecs.UTF8_Blocks;
