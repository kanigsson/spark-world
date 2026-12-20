--  Byte counts and bounded writes for transformations on ordinary strings.

package Fast_Strings.Buffers
  with Pure, SPARK_Mode, Always_Terminates
is
   type Cursor is record
      Consumed, Written : Natural;
   end record;
   Origin : constant Cursor := (0, 0);

   function Slice (S : String; Offset, Size : Natural) return String
   is (if Size = 0
       then ""
       else S (S'First + Offset .. S'First + (Offset + Size - 1)))
   with
     Pre  => Offset <= S'Length and then Size <= S'Length - Offset,
     Post => Slice'Result'Length = Size;

   function Within (P : Cursor; Input, Output : String) return Boolean
   is (P.Consumed <= Input'Length and then P.Written <= Output'Length);

   procedure Put (Output : in out String; Offset : Natural; Part : String)
   with
     Pre  =>
       Offset <= Output'Length and then Part'Length <= Output'Length - Offset,
     Post =>
       (Static =>
          Slice (Output, Offset, Part'Length) = Part
          and then (for all K in Output'Range =>
                      (if K - Output'First < Offset
                         or else K - Output'First >= Offset + Part'Length
                       then Output (K) = Output'Old (K))));
end Fast_Strings.Buffers;
