with Fast_Strings;         use Fast_Strings;
with Fast_Strings.Buffers; use Fast_Strings.Buffers;
with Ore.Decimals;
use type Ore.Decimals.Read_Status;
with Ore.Integers;
--  Positional templates on byte strings. Arguments are formatted once,
--  including any padding, and are never interpreted as template text.

package Text_Templates
  with Pure, SPARK_Mode, Always_Terminates
is
   subtype Field_Size is Natural range 0 .. 1024;
   type Argument (Size : Field_Size := 0) is record
      Value : String (1 .. Size);
   end record;
   type Arguments is array (Positive range <>) of Argument;
   function Arg (S : String) return Argument
   is ((S'Length, S))
   with Pre => S'Length <= Field_Size'Last;
   function Arg (N : Ore.Integers.Number) return Argument
   is (Arg (Ore.Integers.Image (N)));
   function Arg (Flag : Boolean) return Argument
   is (if Flag then Arg ("true") else Arg ("false"));

   type Alignment is (Left, Right);
   function Pad
     (Item : Argument; Width : Field_Size; Side : Alignment := Right)
      return Argument
   is (if Width <= Item.Size
       then Item
       else
         (declare
            Spaces : constant String := String'(1 .. Width - Item.Size => ' ');
          begin
            (if Side = Left
             then Arg (Item.Value & Spaces)
             else Arg (Spaces & Item.Value))))
   with Post => Pad'Result.Size = Field_Size'Max (Item.Size, Width);

   --  Length zero means malformed syntax. Index zero emits a literal
   --  byte, including either brace when doubled.
   type Token is record
      Length, Index : Natural;
   end record;
   Invalid : constant Token := (0, 0);
   function Scan (Form : String; Offset : Natural) return Token
   is (declare
         I : constant Positive := Form'First + Offset;
       begin
         (if Form (I) not in '{' | '}'
          then (1, 0)
          elsif I = Form'Last
          then Invalid
          elsif Form (I + 1) = Form (I)
          then (2, 0)
          elsif Form (I) = '}'
          then Invalid
          else
            (declare
               J : constant Natural := Find (Form (I + 1 .. Form'Last), '}');
             begin
               (if J = 0
                then Invalid
                else
                  (declare
                     R : constant Ore.Decimals.Read_Result :=
                       Ore.Decimals.Read (Form (I + 1 .. J - 1));
                   begin
                     (if R.Status = Ore.Decimals.Ok and then R.Value > 0
                      then (J - I + 1, R.Value)
                      else Invalid))))))
   with
     Pre  => Offset < Form'Length,
     Post => Scan'Result.Length <= Form'Length - Offset;

   function Expand
     (Form : String; Values : Arguments; Offset : Natural) return String
   is (declare
         T : constant Token := Scan (Form, Offset);
       begin
         (if T.Index = 0
          then Slice (Form, Offset, 1)
          else Values (Values'First + (T.Index - 1)).Value))
   with
     Ghost => Static,
     Pre   =>
       Offset < Form'Length
       and then Scan (Form, Offset).Length > 0
       and then Scan (Form, Offset).Index <= Values'Length;

   type Status is (Ok, Bad_Syntax, Missing_Argument, No_Space);
   function Check_Next
     (Form : String; Values : Arguments; Offset, Available : Natural)
      return Status
   is (if Offset = Form'Length
       then Ok
       elsif Scan (Form, Offset).Length = 0
       then Bad_Syntax
       elsif Scan (Form, Offset).Index > Values'Length
       then Missing_Argument
       elsif Expand (Form, Values, Offset)'Length > Available
       then No_Space
       else Ok)
   with Ghost => Static, Pre => Offset <= Form'Length;

   --  From A to B each complete token contributes exactly its expansion.
   function Renders
     (Form : String; Values : Arguments; Output : String; A, B : Cursor)
      return Boolean
   is (if A.Consumed >= B.Consumed
       then A = B
       elsif Scan (Form, A.Consumed).Length = 0
         or else Scan (Form, A.Consumed).Index > Values'Length
       then False
       else
         (declare
            Part : constant String := Expand (Form, Values, A.Consumed);
          begin
            (A.Written <= B.Written
             and then Part'Length <= B.Written - A.Written
             and then Slice (Output, A.Written, Part'Length) = Part
             and then Renders
                        (Form,
                         Values,
                         Output,
                         (A.Consumed + Scan (Form, A.Consumed).Length,
                          A.Written + Part'Length),
                         B))))
   with
     Ghost              => Static,
     Pre                =>
       Within (A, Form, Output) and then Within (B, Form, Output),
     Subprogram_Variant => (Increases => A.Consumed);

   procedure Format
     (Form   : String;
      Values : Arguments;
      Output : in out String;
      Stop   : out Cursor;
      Result : out Status)
   with
     Post =>
       (Static =>
          Within (Stop, Form, Output)
          and then Renders (Form, Values, Output, Origin, Stop)
          and then Result
                   = Check_Next
                       (Form,
                        Values,
                        Stop.Consumed,
                        Output'Length - Stop.Written)
          and then (Result = Ok) = (Stop.Consumed = Form'Length)
          and then (for all K in Output'Range =>
                      (if K - Output'First >= Stop.Written
                       then Output (K) = Output'Old (K))));
end Text_Templates;
