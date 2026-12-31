with Vectors;    use Vectors;
with UTF8_Model; use UTF8_Model;

package UTF8_Blocks
  with SPARK_Mode, Always_Terminates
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

   procedure Skip_ASCII (S : String; F, After : Offset)
   with
     Ghost,
     Pre  =>
       F <= After
       and then (for all I in Position range F - 3 .. After - 1 =>
                   At_Byte (S, I) = 0),
     Post =>
       (Checked (S, After) = Checked (S, F)) and History (S, After, Zero);
end UTF8_Blocks;
