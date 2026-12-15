with Ada.Text_IO;             use Ada.Text_IO;
with Bench_Timing;            use Bench_Timing;
with Fast_Strings;            use Fast_Strings;
with Std.Byte_Ops;
with Std.Simdutf;
with System;                  use System;
with System.Storage_Elements; use System.Storage_Elements;

procedure Library_Bench is
   package Times is new Float_IO (Long_Float);
   subtype Size is Std.SizeType;

   function Sz_Rfind_Byte
     (S : Address; N : Size; Item : Address) return Address
   with Import, Convention => C;

   function Sz_Find
     (S : Address; N : Size; Pattern : Address; M : Size) return Address
   with Import, Convention => C;

   function Sz_Rfind
     (S : Address; N : Size; Pattern : Address; M : Size) return Address
   with Import, Convention => C;

   type Scenario is
     (Find_Miss,
      Find_First,
      Find_Last,
      Rfind_Miss,
      Rfind_First,
      Rfind_Last,
      Count_None,
      Count_Sparse,
      Count_Dense,
      Count_All,
      ASCII_Only,
      ASCII_Bad_First,
      ASCII_Bad_Last,
      Sub_Miss,
      Sub_Last,
      Sub_Text,
      Sub_Prefix,
      Rsub_Miss,
      Rsub_First,
      Rsub_Text,
      Rsub_Prefix,
      UTF8_ASCII,
      UTF8_Mixed,
      UTF8_Bad_Last);

   procedure Compare (N : Positive; Op : Scenario) is
      S        : String (1 .. N)
      with Alignment => 64;
      Pattern  : constant String :=
        (if Op in Sub_Prefix | Rsub_Prefix
         then "aaaaax"
         elsif Op in Sub_Text | Rsub_Text
         then "there "
         else "xyz123");
      Runs     : constant Positive :=
        (case Op is
           when Find_First | Rfind_Last | ASCII_Bad_First => 500_000,
           when others                                    => 16_777_216 / N);
      Expected : Natural := 0;

      procedure Measure (External : Boolean) is
         Data   : constant Std.Byte_Ops.Bytes := Std.Byte_Ops.Reference (S);
         Stop   : constant Address := S'Address + Storage_Offset (N);
         --  Read one argument per call, including for the pure functions.
         Item   : Character := 'x'
         with Volatile;
         Length : Positive := N
         with Volatile;
         M      : Positive := Pattern'Length
         with Volatile;
         Best   : Duration := Duration'Last;
         Start  : Stopwatch;
         Sum    : Long_Long_Integer;

         function Position (P : Address) return Natural
         is (if P = Null_Address or else P = Stop
             then 0
             else Natural (P - S'Address) + 1);

         function Once return Natural is
         begin
            case Op is
               when Find_Miss .. Find_Last       =>
                  return
                    (if External
                     then
                       Position
                         (Std.Simdutf.Find
                            (S'Address, Stop, Std.As_Byte (Item)))
                     else Find (S, Item));

               when Rfind_Miss .. Rfind_Last     =>
                  return
                    (if External
                     then
                       Position
                         (Sz_Rfind_Byte (S'Address, Size (N), Item'Address))
                     else Reverse_Find (S, Item));

               when Count_None .. Count_All      =>
                  return
                    (if External
                     then
                       Natural (Std.Byte_Ops.Count (Data, Std.As_Byte (Item)))
                     else Fast_Strings.Count (S, Item));

               when ASCII_Only .. ASCII_Bad_Last =>
                  return
                    Boolean'Pos
                      (if External
                       then
                         Std.Simdutf.Validate_ASCII (S'Address, Size (Length))
                       else Is_ASCII (S (1 .. Length)));

               when Sub_Miss .. Sub_Prefix       =>
                  return
                    (if External
                     then
                       Position
                         (Sz_Find
                            (S'Address, Size (N), Pattern'Address, Size (M)))
                     else Find (S, Pattern (1 .. M)));

               when Rsub_Miss .. Rsub_Prefix     =>
                  return
                    (if External
                     then
                       Position
                         (Sz_Rfind
                            (S'Address, Size (N), Pattern'Address, Size (M)))
                     else Reverse_Find (S, Pattern (1 .. M)));

               when UTF8_ASCII .. UTF8_Bad_Last  =>
                  return
                    Boolean'Pos
                      (if External
                       then
                         Std.Simdutf.Validate_UTF8 (S'Address, Size (Length))
                       else Is_UTF8 (S (1 .. Length)));
            end case;
         end Once;
      begin
         for Trial in 1 .. 3 loop
            Sum := 0;
            Start := Started;
            for Run in 1 .. Runs loop
               Sum := Sum + Long_Long_Integer (Once);
            end loop;
            Best := Duration'Min (Best, Elapsed (Start));
            if Sum /= Long_Long_Integer (Runs) * Long_Long_Integer (Expected)
            then
               raise Program_Error with Op'Image & " sum" & Sum'Image;
            end if;
         end loop;
         Times.Put
           (Long_Float (Best) * 1.0E9 / Long_Float (Runs),
            Fore => 9,
            Aft  => 2,
            Exp  => 0);
      end Measure;
   begin
      S := [others => 'a'];
      case Op is
         when Find_Miss
            | Rfind_Miss
            | Count_None
            | Sub_Miss
            | Rsub_Miss
            | Sub_Prefix
            | Rsub_Prefix                            =>
            null;

         when Find_First | Rfind_First               =>
            S (1) := 'x';
            Expected := 1;

         when Find_Last | Rfind_Last                 =>
            S (N) := 'x';
            Expected := N;

         when Count_Sparse | Count_Dense | Count_All =>
            declare
               Gap : constant Positive :=
                 (if Op = Count_Sparse
                  then 1024
                  elsif Op = Count_Dense
                  then 8
                  else 1);
            begin
               for I in 0 .. (N - 1) / Gap loop
                  S (1 + I * Gap) := 'x';
                  Expected := Expected + 1;
               end loop;
            end;

         when ASCII_Only | UTF8_ASCII                =>
            Expected := 1;

         when ASCII_Bad_First                        =>
            S (1) := Character'Last;

         when ASCII_Bad_Last | UTF8_Bad_Last         =>
            S (N) := Character'Last;

         when Sub_Text | Rsub_Text                   =>
            for I in 1 .. N / 16 loop
               S (16 * I - 15 .. 16 * I) := "the three trees ";
            end loop;

         when Sub_Last                               =>
            Expected := N - Pattern'Length + 1;
            S (Expected .. N) := Pattern;

         when Rsub_First                             =>
            Expected := 1;
            S (1 .. Pattern'Length) := Pattern;

         when UTF8_Mixed                             =>
            for I in 1 .. N / 8 loop
               S (8 * I - 1 .. 8 * I) :=
                 Character'Val (16#C3#) & Character'Val (16#A9#);
            end loop;
            Expected := 1;
      end case;
      Put
        (N'Image
         & (1 .. 9 - N'Image'Length => ' ')
         & Op'Image
         & (1 .. 16 - Op'Image'Length => ' '));
      Measure (False);
      Measure (True);
      New_Line;
   end Compare;

   Sizes : constant array (Positive range <>) of Positive :=
     [16, 256, 4096, 1_048_576];
begin
   Put_Line (" bytes   operation           SPARK ns   library ns");
   for N of Sizes loop
      for Op in Scenario loop
         Compare (N, Op);
      end loop;
   end loop;
end Library_Bench;
