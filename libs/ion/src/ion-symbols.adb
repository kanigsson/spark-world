with Ion.Buffers;
with Ion.Binary;
with Ion.Numbers;
with Unicode_Text.UTF_8;

package body Ion.Symbols
  with SPARK_Mode
is
   function System_Text (SID : Natural) return String
   is (case SID is
         when 1      => "$ion",
         when 2      => "$ion_1_0",
         when 3      => "$ion_symbol_table",
         when 4      => "name",
         when 5      => "version",
         when 6      => "imports",
         when 7      => "symbols",
         when 8      => "max_id",
         when 9      => "$ion_shared_symbol_table",
         when others => "");
   function Text (T : Table; SID : Symbol_ID) return String is
   begin
      if SID in 1 .. 9 then
         return System_Text (SID);
      elsif not Known (T, SID) then
         return "";
      else
         return
           T.Text
             (1
              + T.Slots (SID - 9).First
              .. T.Slots (SID - 9).First + T.Slots (SID - 9).Length);
      end if;
   end Text;
   procedure Reset (T : out Table) is
   begin
      T := (others => <>);
   end Reset;
   procedure Add
     (T      : in out Table;
      Value  : String;
      Known  : Boolean;
      Status : in out Status_Type)
   is
      Start : constant Natural := T.Used;
      N     : Natural := T.Used;
   begin
      if Status /= OK then
         return;
      end if;
      if T.Count = Max_Symbols then
         Status := Resource_Limit;
         return;
      end if;
      if Known then
         Buffers.Append (T.Text, N, Value, Status);
         if Status /= OK then
            return;
         end if;
      end if;
      T.Used := N;
      T.Count := T.Count + 1;
      T.Slots (T.Count) :=
        (First => Start, Length => N - Start, Known => Known);
   end Add;
   procedure Intern
     (T      : in out Table;
      Value  : String;
      SID    : out Symbol_ID;
      Status : in out Status_Type) is
   begin
      SID := 0;
      if Status /= OK then
         return;
      end if;
      if not Unicode_Text.UTF_8.Is_Valid_UTF_8 (Value) then
         Status := Invalid_UTF8;
         return;
      end if;
      for J in 1 .. 9 + T.Count loop
         if Known (T, J) and then Text (T, J) = Value then
            SID := J;
            return;
         end if;
      end loop;
      Add (T, Value, True, Status);
      if Status = OK then
         SID := T.Count + 9;
      end if;
   end Intern;
   procedure Write_Table
     (T      : Table;
      Buffer : in out String;
      Used   : in out Natural;
      Status : in out Status_Type)
   is
      Capacity               : constant :=
        Max_Symbol_Bytes + Max_Symbols * 6 + 32;
      Strings, Fields, Value : String (1 .. Capacity) := [others => ' '];
      S, F, V                : Natural := 0;
      A                      : constant Annotation_Array :=
        [1 => 3, others => 0];
   begin
      if Status /= OK then
         return;
      end if;
      for J in 1 .. T.Count loop
         pragma Loop_Invariant (S <= Strings'Length);
         Binary.Write
           (String_Kind,
            Text (T, J + 9),
            Strings,
            S,
            Status,
            Is_Null => not Known (T, J + 9));
      end loop;
      Numbers.Write_Var_UInt (7, Fields, F, Status);
      Binary.Write (List_Kind, Slice (Strings, 0, S), Fields, F, Status);
      Binary.Write (Struct_Kind, Slice (Fields, 0, F), Value, V, Status);
      Binary.Annotate (A, 1, Slice (Value, 0, V), Buffer, Used, Status);
   end Write_Table;
end Ion.Symbols;
