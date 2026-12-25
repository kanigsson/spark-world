--  Batch worker for differential.py. Compile each pattern once per
--  implementation. Exchange hexadecimal bytes so NUL, LF and high-bit
--  subjects are ordinary input data.
with Ada.Command_Line; use Ada.Command_Line;
with Ada.Text_IO;      use Ada.Text_IO;
with Ada.Containers.Indefinite_Vectors;
with GNAT.Regexp;
with GNAT.Regpat;
with Spark_Regexp;
with Regexp_Syntax;
with Regexp_Positions;
with Spark_Regpat;

procedure Check_Patterns is
   package Strings is new Ada.Containers.Indefinite_Vectors (Positive, String);
   Subjects : Strings.Vector;
   --  Optional shifted string bound and search window for windows.py.
   Origin   : constant Positive :=
     (if Argument_Count = 3 then Positive'Value (Argument (1)) else 1);
   Lower    : constant Integer :=
     (if Argument_Count = 3 then Integer'Value (Argument (2)) else -1);
   Upper    : constant Positive :=
     (if Argument_Count = 3
      then Positive'Value (Argument (3))
      else Positive'Last);
   function Decode (Hex : String) return String is
      function Digit (C : Character) return Natural
      is (if C in 'a' .. 'f'
          then Character'Pos (C) - Character'Pos ('a') + 10
          else Character'Pos (C) - Character'Pos ('0'));
      J : Positive := Hex'First;
   begin
      return S : String (1 .. Hex'Length / 2) do
         for C of S loop
            C := Character'Val (16 * Digit (Hex (J)) + Digit (Hex (J + 1)));
            J := J + 2;
         end loop;
      end return;
   end Decode;

   procedure Whole (Expression : String; Glob, Sensitive : Boolean) is
      Reading : constant Regexp_Syntax.Sentence :=
        Regexp_Syntax.Parse (Expression, Glob, Sensitive);
      L       : Spark_Regexp.Regexp;
      R       : GNAT.Regexp.Regexp;
      A, B    : Boolean := True;
   begin
      begin
         L := Spark_Regexp.Compile (Expression, Glob, Sensitive);
      exception
         when Spark_Regexp.Error_In_Regexp =>
            A := False;
      end;
      begin
         R := GNAT.Regexp.Compile (Expression, Glob, Sensitive);
      exception
         when others =>
            B := False;
      end;
      for S of Subjects loop
         --  Exercise the fallback even when the compiler cached a DFA.
         if not A then
            Put ('E');
         else
            declare
               Found : constant Boolean := Spark_Regexp.Match (S, L);
            begin
               if not Reading.Valid
                 or else Found
                         /= Regexp_Positions.Simulate
                              (Reading.Code (1 .. Reading.Length), S)
               then
                  raise Program_Error
                    with "position simulator disagrees with table";
               end if;
               Put (Character'(if Found then 'Y' else 'N'));
            end;
         end if;
         Put ('|');
         begin
            Put_Line
              (if not B
               then "E"
               elsif GNAT.Regexp.Match (S, R)
               then "Y"
               else "N");
         exception
            when others =>
               Put_Line ("X");
         end;
      end loop;
   end Whole;

   procedure Ordered (Expression : String; F : Natural; Compare : Boolean) is
      L    : Spark_Regpat.Pattern_Matcher (8_192);
      R    : GNAT.Regpat.Pattern_Matcher (8_192);
      A, B : Boolean := True;
      LM   : Spark_Regpat.Match_Array (0 .. 4);
      RM   : GNAT.Regpat.Match_Array (0 .. 4);
   begin
      begin
         Spark_Regpat.Compile (L, Expression, Spark_Regpat.Regexp_Flags (F));
      exception
         when Spark_Regpat.Expression_Error =>
            A := False;
      end;
      if Compare then
         begin
            GNAT.Regpat.Compile (R, Expression, GNAT.Regpat.Regexp_Flags (F));
         exception
            when others =>
               B := False;
         end;
      end if;
      for Text of Subjects loop
         declare
            S : constant String (Origin .. Origin - 1 + Text'Length) := Text;
         begin
            if A then
               Spark_Regpat.Match (L, S, LM, Lower, Upper);
               if (for all M of LM => M.First = 0 and M.Last = 0) then
                  Put ('N');
               else
                  Put (Character'(if LM (0).First = 0 then 'N' else 'Y'));
                  for M of LM loop
                     Put (M.First'Image & M.Last'Image);
                  end loop;
               end if;
            else
               Put ('E');
            end if;
            Put ('|');
            if not Compare then
               Put ("-");
            elsif B then
               begin
                  GNAT.Regpat.Match (R, S, RM, Lower, Upper);
                  if (for all M of RM => M.First = 0 and M.Last = 0) then
                     Put ('N');
                  else
                     Put (Character'(if RM (0).First = 0 then 'N' else 'Y'));
                     for M of RM loop
                        Put (M.First'Image & M.Last'Image);
                     end loop;
                  end if;
               exception
                  when others =>
                     Put ('X');
               end;
            else
               Put ('E');
            end if;
            New_Line;
         end;
      end loop;
   end Ordered;
begin
   for I in 1 .. Natural'Value (Get_Line) loop
      Subjects.Append (Decode (Get_Line));
   end loop;
   while not End_Of_File loop
      declare
         Line : constant String := Get_Line;
         E    : constant String := Decode (Line (3 .. Line'Last));
         F    : constant Natural := Natural'Value (Line (2 .. 2));
      begin
         case Line (1) is
            when 'P' | 'S' =>
               Ordered (E, F, Compare => Line (1) = 'P');

            when 'R' | 'G' =>
               Whole (E, Line (1) = 'G', F = 0);

            when others    =>
               raise Program_Error;
         end case;
      end;
   end loop;
end Check_Patterns;
