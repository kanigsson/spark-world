with Interfaces;  use Interfaces;
with Kernels;     use Kernels;
with Test_Checks; use Test_Checks;

procedure Check_Kernels is
   -- One word per node of a binary tree, including the empty root.
   function Word (I : Positive) return String
   is (if I = 1
       then ""
       else Word (I / 2) & (if I mod 2 = 0 then 'a' else 'b'));

   -- Independent oracle using the full matrix.
   function Matrix (A, B : String) return Natural is
      D : array (0 .. A'Length, 0 .. B'Length) of Natural;
   begin
      for I in 0 .. A'Length loop
         D (I, 0) := I;
      end loop;
      for J in 1 .. B'Length loop
         D (0, J) := J;
         for I in 1 .. A'Length loop
            D (I, J) :=
              Natural'Min
                (D (I - 1, J - 1) + Boolean'Pos (A (I) /= B (J)),
                 Natural'Min (D (I - 1, J), D (I, J - 1)) + 1);
         end loop;
      end loop;
      return D (A'Length, B'Length);
   end Matrix;

   procedure Check_Suffixes (S : String) is
   begin
      for I in S'Range loop
         for J in S'Range loop
            declare
               N : Natural := S'Last - Positive'Max (I, J) + 1;
            begin
               while S (I .. I - 1 + N) /= S (J .. J - 1 + N) loop
                  N := N - 1;
               end loop;
               Check (LCP (S, I, J) = N);
            end;
         end loop;
      end loop;
   end Check_Suffixes;

   procedure Check_Length (V : Unsigned_64) is
   begin
      Check (Places (V) = V'Image'Length - 1);
   end Check_Length;
   Edge : constant String (Positive'Last - 5 .. Positive'Last) := "banana";
begin
   Start ("frontier cases");
   for I in 1 .. 63 loop
      Check_Suffixes (Word (I));
      for J in 1 .. 63 loop
         Check (Distance (Word (I), Word (J)) = Matrix (Word (I), Word (J)));
      end loop;
   end loop;
   Check (Distance ("kitten", "sitting") = 3);
   Check (Distance ("", String'(1 .. Size'Last => 'x')) = Size'Last);
   Check_Suffixes (Edge);
   for I in 0 .. 19 loop
      Check_Length (10**I - 1);
      Check_Length (10**I);
      Check_Length (10**I + 1);
   end loop;
   Check_Length (Unsigned_64'Last);
   Report;
end Check_Kernels;
