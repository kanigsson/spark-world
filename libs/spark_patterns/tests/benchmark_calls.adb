with Ada.Command_Line; use Ada.Command_Line;
with Ada.Text_IO;
with GNAT.Regpat;
with GNAT.Regexp;
with Spark_Regpat;
with Spark_Regexp;
with System;

package body Benchmark_Calls is
   package G renames GNAT.Regpat;
   package S renames Spark_Regpat;
   package GR renames GNAT.Regexp;
   package SR renames Spark_Regexp;

   type Engine is (Runtime, Spark);
   type Dialect is (Regular, Glob, Ordered, Captures);
   Which   : constant Engine := Engine'Value (Argument (1));
   Mode    : constant Dialect := Dialect'Value (Argument (2));
   Pattern : constant String := Argument (3);
   Source  : String (1 .. 2_000_000);
   type Interval is record
      Lo, Hi : Natural;
   end record;
   Lines   : array (1 .. 50_000) of Interval;
   Last, N : Natural := 0;
   Sink    : Natural := 0
   with Volatile;
   type GP_Access is access constant G.Pattern_Matcher;
   type SP_Access is access constant S.Pattern_Matcher;
   GP      : GP_Access;
   SP      : SP_Access;
   GRX     : GR.Regexp;
   SRX     : SR.Regexp;

   function Records return Natural
   is (N);
   function Bytes return Natural
   is (Last);
   function Hits return Natural
   is (Sink);

   procedure Initialize is
   begin
      while not Ada.Text_IO.End_Of_File loop
         declare
            Line : constant String := Ada.Text_IO.Get_Line;
         begin
            N := N + 1;
            Lines (N) := (Last + 1, Last + Line'Length);
            Source (Last + 1 .. Last + Line'Length) := Line;
            Last := Last + Line'Length;
         end;
      end loop;
   end Initialize;

   --  Ensure each record gives identical results before timing a pair.
   procedure Check is
   begin
      case Mode is
         when Regular | Glob     =>
            GRX := GR.Compile (Pattern, Mode = Glob);
            SRX := SR.Compile (Pattern, Mode = Glob);

         when Ordered | Captures =>
            GP := new G.Pattern_Matcher'(G.Compile (Pattern));
            SP := new S.Pattern_Matcher'(S.Compile (Pattern));
      end case;
      for I in 1 .. N loop
         declare
            Line  : String renames Source (Lines (I).Lo .. Lines (I).Hi);
            Equal : Boolean;
         begin
            case Mode is
               when Regular | Glob =>
                  Equal := GR.Match (Line, GRX) = SR.Match (Line, SRX);

               when Ordered        =>
                  Equal :=
                    Boolean'(G.Match (GP.all, Line)) = S.Match (SP.all, Line);

               when Captures       =>
                  declare
                     A : G.Match_Array (0 .. 3);
                     B : S.Match_Array (0 .. 3);
                  begin
                     G.Match (GP.all, Line, A);
                     S.Match (SP.all, Line, B);
                     Equal :=
                       (for all K in A'Range =>
                          A (K).First = B (K).First
                          and A (K).Last = B (K).Last);
                     if not Equal then
                        Ada.Text_IO.Put_Line
                          (Ada.Text_IO.Standard_Error,
                           "GNAT " & A'Image & " SPARK " & B'Image);
                     end if;
                  end;
            end case;
            if not Equal then
               raise Program_Error
                 with Pattern & " on record" & I'Image & " " & Line;
            end if;
         end;
      end loop;
   end Check;

   procedure Install is
   begin
      if Mode in Regular | Glob then
         if Which = Runtime then
            GRX := GR.Compile (Pattern, Mode = Glob);
         else
            SRX := SR.Compile (Pattern, Mode = Glob);
         end if;
      elsif Which = Runtime then
         GP := new G.Pattern_Matcher'(G.Compile (Pattern));
      else
         SP := new S.Pattern_Matcher'(S.Compile (Pattern));
      end if;
   end Install;

   function Object_Bytes return Natural
   is ((if Mode in Regular | Glob
        then (if Which = Runtime then GRX'Size else SRX'Size)
        elsif Which = Runtime
        then GP.all'Size
        else SP.all'Size)
       / System.Storage_Unit);

   procedure Compile is
   begin
      if Mode in Regular | Glob then
         if Which = Runtime then
            declare
               R : constant GR.Regexp := GR.Compile (Pattern, Mode = Glob);
            begin
               Sink := R'Size;
            end;
         else
            declare
               R : constant SR.Regexp := SR.Compile (Pattern, Mode = Glob);
            begin
               Sink := R'Size;
            end;
         end if;
      elsif Which = Runtime then
         declare
            P : constant G.Pattern_Matcher := G.Compile (Pattern);
         begin
            Sink := Natural (P.Size);
         end;
      else
         declare
            P : constant S.Pattern_Matcher := S.Compile (Pattern);
         begin
            Sink := Natural (P.Size);
         end;
      end if;
   end Compile;

   procedure Search is
      K : Natural := 0;
   begin
      for I in 1 .. N loop
         declare
            Line  : String renames Source (Lines (I).Lo .. Lines (I).Hi);
            Found : Boolean;
         begin
            case Mode is
               when Regular | Glob =>
                  Found :=
                    (if Which = Runtime
                     then GR.Match (Line, GRX)
                     else SR.Match (Line, SRX));

               when Ordered        =>
                  Found :=
                    (if Which = Runtime
                     then G.Match (GP.all, Line)
                     else S.Match (SP.all, Line));

               when Captures       =>
                  if Which = Runtime then
                     declare
                        A : G.Match_Array (0 .. 3);
                     begin
                        G.Match (GP.all, Line, A);
                        Found := A (0).First /= 0;
                     end;
                  else
                     declare
                        A : S.Match_Array (0 .. 3);
                     begin
                        S.Match (SP.all, Line, A);
                        Found := A (0).First /= 0;
                     end;
                  end if;
            end case;
            if Found then
               K := K + 1;
            end if;
         end;
      end loop;
      Sink := K;
   end Search;
end Benchmark_Calls;
