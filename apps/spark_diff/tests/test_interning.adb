with Text_Lines;  use Text_Lines;
with Line_Interning;
with Spark_Diffs; use Spark_Diffs;
with Test_Checks; use Test_Checks;

procedure Test_Interning is
   procedure Check_Pair (Old, New_Text : String) is
      A  : Boundaries (0 .. Line_Count (Old));
      B  : Boundaries (0 .. Line_Count (New_Text));
      Id : Sequence (1 .. A'Last + B'Last);
   begin
      Split (Old, A);
      Split (New_Text, B);
      --  Force every line into one bucket: hash collisions cannot merge keys.
      Line_Interning.Intern (Old, New_Text, A, B, Id, Bucket_Limit => 1);
      for I in Id'Range loop
         for J in Id'Range loop
            Check
              ((Id (I) = Id (J))
               = (Line_Interning.Key (Old, New_Text, A, B, I)
                  = Line_Interning.Key (Old, New_Text, A, B, J)),
               "byte equality iff same ID");
         end loop;
      end loop;
   end Check_Pair;
   function Decode (Code, N : Natural) return String is
      R        : String (1 .. N);
      V        : Natural := Code;
      Alphabet : constant String := "a" & ASCII.LF & ASCII.CR;
   begin
      for I in R'Range loop
         R (I) := Alphabet (V mod 3 + 1);
         V := V / 3;
      end loop;
      return R;
   end Decode;
begin
   Start ("test_interning");
   Check_Pair ("", "");
   Check_Pair ("a" & ASCII.LF, "a");
   Check_Pair ("a" & ASCII.CR & ASCII.LF, "a" & ASCII.LF);
   Check_Pair (Character'Val (255) & ASCII.LF, Character'Val (255) & ASCII.LF);
   for N in 0 .. 4 loop
      for M in 0 .. 3 loop
         for I in 0 .. 3**N - 1 loop
            for J in 0 .. 3**M - 1 loop
               Check_Pair (Decode (I, N), Decode (J, M));
            end loop;
         end loop;
      end loop;
   end loop;
   Report;
end Test_Interning;
