with Ada.Text_IO;  use Ada.Text_IO;
with Test_Checks;  use Test_Checks;
with Unicode_Text; use Unicode_Text;
with Unicode_Text.Bounded;
with Unicode_Text.UTF_8;

procedure Bounded_String_Tests is
   use type Scalar_Value;

   package Empty_Only is new Unicode_Text.Bounded (Capacity => 0);
   package Short_Text is new Unicode_Text.Bounded (Capacity => 3);
   package Roomy_Text is new Unicode_Text.Bounded (Capacity => 5);
   package Text is new Unicode_Text.Bounded (Capacity => 32);

   use type Empty_Only.Bounded_String;
   use type Text.Bounded_String;

   type Natural_Array is array (Integer range <>) of Natural;

   function Bytes (Values : Natural_Array) return String is
      Result : String (1 .. Values'Length);
   begin
      for I in Values'Range loop
         Result (I - Values'First + 1) := Character'Val (Values (I));
      end loop;
      return Result;
   end Bytes;

   Mixed : constant String :=
     Bytes
       ([16#00#,
         16#7F#,
         16#C2#,
         16#80#,
         16#DF#,
         16#BF#,
         16#E0#,
         16#A0#,
         16#80#,
         16#ED#,
         16#9F#,
         16#BF#,
         16#EE#,
         16#80#,
         16#80#,
         16#F0#,
         16#90#,
         16#80#,
         16#80#,
         16#F4#,
         16#8F#,
         16#BF#,
         16#BF#]);

begin
   Start ("bounded_string_tests", Stop_On_Fail => True);
   declare
      Left  : Empty_Only.Bounded_String := Empty_Only.Empty;
      Right : Empty_Only.Bounded_String;
   begin
      Check (Empty_Only.Max_Byte_Length = 0, "zero capacity");
      Check (Empty_Only.Is_Empty (Left), "explicit zero-capacity empty");
      Check (Empty_Only.Is_Empty (Right), "default zero-capacity empty");
      Check (Empty_Only.To_String (Left) = "", "zero-capacity conversion");
      Check (Left = Right, "zero-capacity equality");
      Empty_Only.Replace_Slice (Left, 1, 0, "");
      Empty_Only.Append (Left, "");
      Check (Empty_Only.Is_Empty (Left), "append empty at zero capacity");
   end;

   declare
      Too_Short : Short_Text.Bounded_String;
      Has_Room  : Roomy_Text.Bounded_String;
   begin
      Check
        (Natural (Unicode_Text.UTF_8.Encoding_Width (16#10_FFFF#))
         > Short_Text.Max_Byte_Length - Short_Text.Byte_Length (Too_Short),
         "one-short capacity is observable before append");
      Roomy_Text.Append (Has_Room, Scalar_Value'(16#10_FFFF#));
      Check (Roomy_Text.Byte_Length (Has_Room) = 4, "one-extra capacity");
      Roomy_Text.Replace_Slice (Has_Room, 1, 1, "abcde");
      Check
        (Roomy_Text.To_String (Has_Room) = "abcde",
         "bounded edit reuses all removed bytes");
   end;

   declare
      Source  : String (11 .. 10 + Mixed'Length);
      Value   : Text.Bounded_String;
      Copy    : Text.Bounded_String;
      Cursor  : Text.Cursor_Type;
      Seen    : Natural := 0;
      Current : Scalar_Value;
   begin
      Source := Mixed;
      Value := Text.To_Bounded_String (Source);
      Check (Text.Byte_Length (Value) = Mixed'Length, "construction length");
      Check (Text.Code_Point_Length (Value) = 9, "code-point length");
      Check (Text.To_String (Value) = Mixed, "construction bytes");
      Check (Text.Element (Value, 1) = 0, "first element");
      Check (Text.Element (Value, 9) = 16#10_FFFF#, "last element");

      Copy := Value;
      Check (Copy = Value, "copy equality");
      Text.Clear (Copy);
      Check (Text.Is_Empty (Copy), "clear");
      Check (Copy /= Value, "unused bytes do not affect equality");

      Text.Append (Copy, Scalar_Value'(0));
      declare
         Fresh : Text.Bounded_String;
      begin
         Text.Append (Fresh, Scalar_Value'(0));
         Check (Copy = Fresh, "equality ignores different unused storage");
      end;
      Text.Append (Copy, Scalar_Value'(16#7F#));
      Text.Append (Copy, Bytes ([16#C2#, 16#80#]));
      declare
         Tail : constant Text.Bounded_String :=
           Text.To_Bounded_String
             (Bytes
                ([16#DF#,
                  16#BF#,
                  16#E0#,
                  16#A0#,
                  16#80#,
                  16#ED#,
                  16#9F#,
                  16#BF#,
                  16#EE#,
                  16#80#,
                  16#80#,
                  16#F0#,
                  16#90#,
                  16#80#,
                  16#80#,
                  16#F4#,
                  16#8F#,
                  16#BF#,
                  16#BF#]));
      begin
         Text.Append (Copy, Tail);
      end;
      Check (Copy = Value, "all append forms");

      Cursor := Text.First (Copy);
      while Text.Has_Element (Copy, Cursor) loop
         Text.Next (Copy, Cursor, Current);
         Seen := Seen + 1;
         Check (Current = Text.Element (Copy, Seen), "iteration order");
      end loop;
      Check (Seen = Text.Code_Point_Length (Copy), "iteration count");
      Check
        (Text.Byte_Offset (Cursor) = Text.Byte_Length (Copy),
         "iteration ends at byte length");

      declare
         Span       : constant Text.Byte_Span :=
           Text.To_Byte_Span (Value, 3, 3);
         Part       : constant Text.Bounded_String := Text.Slice (Value, Span);
         Indexed    : constant Text.Bounded_String := Text.Slice (Value, 3, 3);
         Empty_Part : constant Text.Bounded_String :=
           Text.Slice (Value, 10, 0);
         Needle     : constant Text.Bounded_String :=
           Text.To_Bounded_String
             (Bytes
                ([16#DF#,
                  16#BF#,
                  16#E0#,
                  16#A0#,
                  16#80#,
                  16#ED#,
                  16#9F#,
                  16#BF#]));
      begin
         Check
           (Span.First = 2 and then Span.Past_Last = 9,
            "bounded code-point span");
         Check
           (Text.Is_Valid_Byte_Span (Value, Span), "bounded span validity");
         Check (Part = Indexed, "bounded span and indexed slices agree");
         Check (Text.Code_Point_Length (Part) = 3, "bounded slice length");
         Check (Text.Is_Empty (Empty_Part), "bounded empty ending slice");
         Check
           (Text.Find (Value, Scalar_Value'(16#7F#)) = 2,
            "bounded scalar search");
         Check
           (Text.Reverse_Find (Value, Scalar_Value'(16#10_FFFF#)) = 9,
            "bounded reverse scalar search");
         Check (Text.Find (Value, Needle) = 4, "bounded needle search");
         Check
           (Text.Find (Value, Text.To_String (Needle), From => 5) = 0,
            "bounded string needle from later position");
         Check (Text.Find (Value, "") = 1, "bounded empty needle");
         Check
           (Text.Find (Value, "", From => 10) = 10,
            "bounded empty needle at end");
         Check (Text.Contains (Value, Needle), "bounded containment");
         Check
           (not Text.Contains (Needle, Value), "bounded missing containment");
      end;
   end;

   declare
      package Exact is new Unicode_Text.Bounded (Capacity => 4);
      Value : Exact.Bounded_String;
   begin
      Exact.Append (Value, Scalar_Value'(16#10_FFFF#));
      Check (Exact.Byte_Length (Value) = 4, "exact scalar capacity");
      Check
        (Exact.To_String (Value) = Bytes ([16#F4#, 16#8F#, 16#BF#, 16#BF#]),
         "exact scalar bytes");
   end;

   Report;
end Bounded_String_Tests;
