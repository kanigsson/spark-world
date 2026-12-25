with Pattern_Output;
with Interfaces.C;
with Regpat_Quoting;
with Regpat_Syntax;
with Spark_Regpat.Codec;
with Spark_Regpat.Compiler;
with Spark_Regpat.Equivalence;
with Spark_Regpat.Quoted_Text;
with Spark_Regpat.Scan;
with Spark_Regpat.Selection;

package body Spark_Regpat
  with SPARK_Mode
is
   package body Model
     with Annotate => (GNATprove, Unhide_Info, "Package_Body")
   is
      function Legal (Expression : String; Flags : Regexp_Flags) return Boolean
      is (Regpat_Syntax.Complete (Compiler.Final (Expression, Flags)));

      function Needed
        (Expression : String; Flags : Regexp_Flags) return Program_Size
      is (Program_Size
            (Regpat_Syntax.Required (Compiler.Final (Expression, Flags))));

      function Groups
        (Expression : String; Flags : Regexp_Flags) return Match_Count
      is (Compiler.Final (Expression, Flags).Count);

      function Captures (Self : Pattern_Matcher) return Match_Count
      is (Self.Count);

      function Describes
        (Self : Pattern_Matcher; Expression : String; Flags : Regexp_Flags)
         return Boolean
      is (Enabled (Self) and then Compiler.Compiled (Self, Expression, Flags));

      function Translation
        (Expression : String; Flags : Regexp_Flags; Capacity : Program_Size)
         return Pattern_Matcher
      is (Compiler.Build (Expression, Flags, Capacity));

      function Answer
        (Self       : Pattern_Matcher;
         Data       : String;
         Data_First : Integer;
         Data_Last  : Positive) return All_Matches
      is (Selection.Answer (Self, Data, Data_First, Data_Last));

      function At_Index
        (Self       : Pattern_Matcher;
         Data       : String;
         Data_First : Integer;
         Data_Last  : Positive;
         Index      : Positive) return All_Matches
      is (Selection.At_Index (Self, Data, Data_First, Data_Last, Index));

      procedure Lemma_Selection
        (Self       : Pattern_Matcher;
         Data       : String;
         Data_First : Integer;
         Data_Last  : Positive) is
      begin
         Selection.Prove (Self, Data, Data_First, Data_Last);
      end Lemma_Selection;

      function Search
        (Expression, Data : String;
         Flags            : Regexp_Flags;
         Data_First       : Integer;
         Data_Last        : Positive) return All_Matches
      is (Answer
            (Compiler.Script (Expression, Flags),
             Data,
             Data_First,
             Data_Last));

      procedure Lemma_Search
        (Self             : Pattern_Matcher;
         Expression, Data : String;
         Flags            : Regexp_Flags;
         Data_First       : Integer;
         Data_Last        : Positive)
      is
         Exact : constant Pattern_Matcher :=
           Compiler.Script (Expression, Flags);
      begin
         Compiler.Lemma_Script (Self, Expression, Flags);
         Equivalence.Lemma_Answer (Self, Exact, Data, Data_First, Data_Last);
      end Lemma_Search;

      function Quote_Length (Str : String) return Long_Long_Integer
      is (Regpat_Quoting.Length (Str, Str'Length));

      function Escaped (Str : String) return String
      is (Regpat_Quoting.Escape (Str, Natural (Quote_Length (Str))));

      function Same_String (L, R : String) return Boolean
      is (L'First = R'First and L'Last = R'Last and L = R)
      with Annotate => (GNATprove, Logical_Equal);

      function Literal_Size (Str : String) return Long_Long_Integer
      is (Regpat_Quoting.Footprint (Str, Str'Length));

      procedure Lemma_Quote (Str, Expression, Data : String) is
      begin
         pragma Assert (Same_String (Expression, Escaped (Str)));
         Regpat_Quoting.Lemma_Read (Str, Expression);
         if Legal (Expression, No_Flags) then
            declare
               P : constant Pattern_Matcher :=
                 Translation
                   (Expression, No_Flags, Needed (Expression, No_Flags));
            begin
               Quoted_Text.Prove (P, Str, Expression, Data);
               Lemma_Search (P, Expression, Data, No_Flags, -1, Positive'Last);
            end;
         end if;
      end Lemma_Quote;
   end Model;

   function Compile
     (Expression : String; Flags : Regexp_Flags := No_Flags)
      return Pattern_Matcher
   is
      P : constant Pattern_Matcher := Compiler.Prepare (Expression, Flags);
   begin
      if not P.Valid then
         raise Expression_Error;
      end if;
      return P;
   end Compile;

   procedure Compile
     (Matcher              : out Pattern_Matcher;
      Expression           : String;
      Final_Code_Size      : out Program_Size;
      Flags                : Regexp_Flags := No_Flags;
      Error_When_Too_Small : Boolean := True) is
   begin
      Matcher := Compiler.Build (Expression, Flags, Matcher.Size);
      if not Matcher.Valid then
         raise Expression_Error;
      end if;
      Final_Code_Size := Program_Size (Positive'Max (1, Matcher.Used));
      if Error_When_Too_Small
        and Matcher.Size > 0
        and Matcher.Size < Final_Code_Size
      then
         raise Storage_Error;
      end if;
   end Compile;

   procedure Compile
     (Matcher    : out Pattern_Matcher;
      Expression : String;
      Flags      : Regexp_Flags := No_Flags) is
   begin
      Matcher := Compiler.Build (Expression, Flags, Matcher.Size);
      if not Matcher.Valid then
         raise Expression_Error;
      elsif not Enabled (Matcher) then
         raise Storage_Error;
      end if;
   end Compile;

   function Paren_Count (Regexp : Pattern_Matcher) return Match_Count
   is (Regexp.Count);

   function Quote (Str : String) return String is
      Size : constant Long_Long_Integer := Regpat_Quoting.Measure (Str);
   begin
      if Size > Long_Long_Integer (Natural'Last) then
         raise Constraint_Error;
      end if;
      return Regpat_Quoting.Escape (Str, Natural (Size));
   end Quote;

   procedure Match
     (Expression, Data : String;
      Matches          : out Match_Array;
      Size             : Program_Size := Auto_Size;
      Data_First       : Integer := -1;
      Data_Last        : Positive := Positive'Last)
   is
      P : constant Pattern_Matcher :=
        Compiler.Prepare (Expression, No_Flags, Size);
   begin
      if not P.Valid then
         raise Expression_Error;
      elsif not Enabled (P) then
         raise Storage_Error;
      end if;
      Model.Lemma_Search
        (P, Expression, Data, No_Flags, Data_First, Data_Last);
      Scan.Run (P, Data, Matches, Data_First, Data_Last);
   end Match;

   function Match
     (Expression, Data : String;
      Size             : Program_Size := Auto_Size;
      Data_First       : Integer := -1;
      Data_Last        : Positive := Positive'Last) return Natural
   is
      M : Match_Array (0 .. 0);
   begin
      Match (Expression, Data, M, Size, Data_First, Data_Last);
      return
        (if M (0) = No_Match
         then Positive'Max (1, Data'First) - 1
         else M (0).First);
   end Match;

   function Match
     (Expression, Data : String;
      Size             : Program_Size := Auto_Size;
      Data_First       : Integer := -1;
      Data_Last        : Positive := Positive'Last) return Boolean
   is
      M : Match_Array (0 .. 0);
   begin
      Match (Expression, Data, M, Size, Data_First, Data_Last);
      return M (0) /= No_Match;
   end Match;

   function Match
     (Self       : Pattern_Matcher;
      Data       : String;
      Data_First : Integer := -1;
      Data_Last  : Positive := Positive'Last) return Natural
   is
      M : Match_Array (0 .. 0);
   begin
      Scan.Run (Self, Data, M, Data_First, Data_Last);
      return
        (if M (0) = No_Match
         then Positive'Max (1, Data'First) - 1
         else M (0).First);
   end Match;

   function Match
     (Self       : Pattern_Matcher;
      Data       : String;
      Data_First : Integer := -1;
      Data_Last  : Positive := Positive'Last) return Boolean
   is
      M : Match_Array (0 .. 0);
   begin
      Scan.Run (Self, Data, M, Data_First, Data_Last);
      return M (0) /= No_Match;
   end Match;

   procedure Match
     (Self       : Pattern_Matcher;
      Data       : String;
      Matches    : out Match_Array;
      Data_First : Integer := -1;
      Data_Last  : Positive := Positive'Last) is
   begin
      Scan.Run (Self, Data, Matches, Data_First, Data_Last);
   end Match;

   procedure Put (S : String; New_Line : Boolean := True)
   with Global => (In_Out => Pattern_Output.Stream)
   is
      use type Interfaces.C.int;
      Status : Interfaces.C.int;
   begin
      declare
         Line_Status : Interfaces.C.int;
         pragma Unreferenced (Line_Status);
      begin
         for C of S loop
            Status := Pattern_Output.Putchar (Character'Pos (C));
            if Status < 0 then
               return;
            end if;
         end loop;
         if New_Line then
            Line_Status := Pattern_Output.Putchar (Character'Pos (ASCII.LF));
         end if;
      end;
   end Put;

   function Operand
     (Code : Tape; PC : Address; H : Regpat_Syntax.Instruction) return String
   is
      use Regpat_Syntax;
      Hex  : constant String := "0123456789ABCDEF";
      Bits : String (1 .. 64) := [others => '0'];
   begin
      case H.Op is
         when Literal   =>
            return " " & H.Arg'Image;

         when Open      =>
            return
              (if H.Arg = ASCII.NUL
               then " noncapturing"
               else " capture" & Character'Pos (H.Arg)'Image);

         when Reference =>
            return " group" & Character'Pos (H.Arg)'Image;

         when Class     =>
            --  Bitmap in ascending byte order. The low bit of the first
            --  byte represents NUL, the high bit of the last represents 255.
            for J in 0 .. 31 loop
               declare
                  Byte : constant Natural :=
                    Natural (Codec.Read (Code, PC + Header_Size (H) + 1 + J));
               begin
                  Bits (2 * J + 1) := Hex (Byte / 16 + 1);
                  Bits (2 * J + 2) := Hex (Byte mod 16 + 1);
               end;
            end loop;
            return " bitmap " & Bits;

         when others    =>
            return "";
      end case;
   end Operand;

   procedure Dump (Self : Pattern_Matcher) is
      PC : Address := 0;
   begin
      if not Enabled (Self) then
         Put ("Never_Match");
         return;
      end if;
      Put
        ("Flags"
         & Self.Flags'Image
         & "  Captures"
         & Self.Count'Image
         & "  Bytes"
         & Self.Used'Image
         & " of"
         & Self.Size'Image);
      while PC < Self.Used loop
         pragma Loop_Variant (Increases => PC);
         declare
            H : constant Regpat_Syntax.Instruction :=
              Codec.Decode (Self.Code, PC);
         begin
            Put (PC'Image & "  " & H.Op'Image, New_Line => False);
            Put (Operand (Self.Code, PC, H), New_Line => False);
            Put
              ("  min"
               & H.Repeat.Low'Image
               & " max"
               & (if H.Repeat.High = Regpat_Syntax.Unlimited
                  then " unlimited"
                  else H.Repeat.High'Image)
               & (if H.Repeat.Lazy then " lazy" else ""));
            PC := Natural'Min (Self.Used, PC + Regpat_Syntax.Cost (H));
         end;
      end loop;
   end Dump;
end Spark_Regpat;
