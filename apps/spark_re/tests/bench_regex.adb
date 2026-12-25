--  Match the same records in memory, with compilation and I/O outside the
--  search timings. Regexp takes a whole-string pattern. The two Regpat
--  regressions use the equivalent greedy form for that engine.
with Ada.Command_Line;
with Ada.Long_Float_Text_IO;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;           use Ada.Text_IO;
with Bench_Timing;
with GNAT.Regexp;
with GNAT.Regpat;
with Regex;
with Regex_Workloads;
with System;

procedure Bench_Regex is
   use type Regex.Compile_Status;
   package G renames GNAT.Regpat;
   package R renames GNAT.Regexp;

   type Trial is
     (Spark_Reuse,
      Spark_Once,
      Regpat,
      Regexp,
      Build_Sized,
      Build_Known,
      Build_Default,
      Build_Regpat,
      Build_Regexp);
   subtype Search_Trial is Trial range Spark_Reuse .. Regexp;
   type Span is record
      First : Positive;
      Last  : Natural;
   end record;
   type Times is array (Trial) of Long_Float;
   Sink            : Natural
   with Volatile;
   Default_Program : Regex.Program;

   procedure Compare
     (Name, Pattern, Whole_Pattern, Data : String; Regpat_Pattern : String)
   is
      GP      : constant String :=
        (if Regpat_Pattern = "" then Pattern else Regpat_Pattern);
      Budget  : constant Regex.Program_Size := Regex.Capacity_For (Pattern);
      subtype Sized_Program is Regex.Program (Budget.States, Budget.Classes);
      function Compile return Sized_Program is
         Code   : Sized_Program;
         Status : Regex.Compile_Status;
      begin
         Regex.Compile (Pattern, Code, Status);
         if Status /= Regex.Success
           or else Regex.State_Count (Code) /= Code.Capacity
         then
            raise Program_Error with Name & " " & Status'Image;
         end if;
         return Code;
      end Compile;
      Code    : constant Sized_Program := Compile;
      Known   : Sized_Program;
      Work    : Regex.Matcher (Regex.Workspace_Size (Code));
      Status  : Regex.Compile_Status;
      Pat     : constant G.Pattern_Matcher := G.Compile (GP);
      DFA     : constant R.Regexp := R.Compile (Whole_Pattern);
      Lines   :
        array (1 .. 1 + Ada.Strings.Fixed.Count (Data, "" & ASCII.LF)) of Span;
      Used    : Natural := 0;
      First   : Positive := Data'First;
      Hits    : Natural := 0;
      Results : Times;

      function Matches (Which : Search_Trial; Text : String) return Boolean
      with Inline
      is
         Found : Boolean;
      begin
         case Which is
            when Spark_Reuse =>
               Regex.Search_With (Code, Text, Work, Found);
               return Found;

            when Spark_Once  =>
               return Regex.Search (Code, Text);

            when Regpat      =>
               return G.Match (Pat, Text);

            when Regexp      =>
               return R.Match (Text, DFA);
         end case;
      end Matches;

      procedure Sample (Which : Trial) is
         Total : Natural := 0;
      begin
         case Which is
            when Search_Trial  =>
               for I in 1 .. Used loop
                  if Matches (Which, Data (Lines (I).First .. Lines (I).Last))
                  then
                     Total := Total + 1;
                  end if;
               end loop;
               Sink := Total;

            when Build_Sized   =>
               declare
                  Size : constant Regex.Program_Size :=
                    Regex.Capacity_For (Pattern);
                  P    : Regex.Program (Size.States, Size.Classes);
               begin
                  Regex.Compile (Pattern, P, Status);
                  Sink := Regex.State_Count (P);
               end;

            when Build_Known   =>
               Regex.Compile (Pattern, Known, Status);
               Sink := Regex.State_Count (Known);

            when Build_Default =>
               Regex.Compile (Pattern, Default_Program, Status);
               Sink := Regex.State_Count (Default_Program);

            when Build_Regpat  =>
               declare
                  P : constant G.Pattern_Matcher := G.Compile (GP);
               begin
                  Sink := Natural (P.Size);
               end;

            when Build_Regexp  =>
               declare
                  P : constant R.Regexp := R.Compile (Whole_Pattern);
               begin
                  Sink := P'Size;
               end;
         end case;
      end Sample;

      function Median (Which : Trial) return Long_Float is
         Samples : array (1 .. 5) of Duration := [others => 0.0];
         N       : Positive := 1;

         function Time_Batch return Duration is
            Start : constant Bench_Timing.Stopwatch := Bench_Timing.Started;
         begin
            for K in 1 .. N loop
               Sample (Which);
            end loop;
            return Bench_Timing.Elapsed (Start);
         end Time_Batch;
      begin
         while Time_Batch < 0.010 loop
            N := N * 2;
         end loop;
         for I in Samples'Range loop
            declare
               T : constant Duration := Time_Batch;
               J : Positive := I;
            begin
               while J > 1 and then Samples (J - 1) > T loop
                  Samples (J) := Samples (J - 1);
                  J := J - 1;
               end loop;
               Samples (J) := T;
            end;
         end loop;
         return 1.0E6 * Long_Float (Samples (3)) / Long_Float (N);
      end Median;
   begin
      Regex.Initialize (Work);
      for K in Data'Range loop
         if Data (K) = ASCII.LF then
            Used := Used + 1;
            Lines (Used) := (First, K - 1);
            First := K + 1;
         end if;
      end loop;
      if First <= Data'Last then
         Used := Used + 1;
         Lines (Used) := (First, Data'Last);
      end if;
      for I in 1 .. Used loop
         declare
            Text     : String renames Data (Lines (I).First .. Lines (I).Last);
            Expected : constant Boolean := Regex.Search (Code, Text);
         begin
            Hits := Hits + Boolean'Pos (Expected);
            for Which in Search_Trial loop
               if Matches (Which, Text) /= Expected then
                  raise Program_Error
                    with Name & " record" & I'Image & " " & Which'Image;
               end if;
            end loop;
         end;
      end loop;
      for Which in Trial loop
         Results (Which) := Median (Which);
      end loop;
      Put (Name & Used'Image & Hits'Image & Code.Capacity'Image);
      for T of Results loop
         Put (" ");
         Ada.Long_Float_Text_IO.Put (T, Fore => 6, Aft => 3, Exp => 0);
      end loop;
      Put_Line
        (Integer'Image (Code'Size / System.Storage_Unit)
         & Integer'Image (Work'Size / System.Storage_Unit)
         & Integer'Image (Pat'Size / System.Storage_Unit)
         & Integer'Image (DFA'Size / System.Storage_Unit));
   end Compare;

   Source : Unbounded_String;
begin
   for I in 1 .. Ada.Command_Line.Argument_Count loop
      declare
         File : File_Type;
      begin
         Open (File, In_File, Ada.Command_Line.Argument (I));
         while not End_Of_File (File) loop
            Append (Source, Get_Line (File));
            Append (Source, ASCII.LF);
         end loop;
         Close (File);
      end;
   end loop;
   Put_Line
     ("Default SPARK program bytes"
      & Integer'Image (Default_Program'Size / System.Storage_Unit));
   Put_Line
     ("Median microseconds per batch or compilation. Object sizes in bytes exclude heap and stack scratch.");
   Put_Line
     ("case records hits states   reuse      once    Regpat    Regexp  build-sized   known     default    Regpat    Regexp   code work pat dfa-handle");
   Regex_Workloads (To_String (Source), Compare'Access);
end Bench_Regex;
