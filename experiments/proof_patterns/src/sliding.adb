package body Sliding
  with SPARK_Mode
is
   function Has_Pair
     (S : String; From : Positive; Gap : Natural; A, B : Character)
      return Boolean
   is
      Last : constant Positive := From + (Width - 1);
      function Scan (Left, Right : Block) return Boolean
      with
        Pre  =>
          From in S'Range
          and then Last = From + (Width - 1)
          and then Last <= S'Last
          and then Gap <= S'Last - Last
          and then Left = S (From .. Last)
          and then Right = S (From + Gap .. Last + Gap),
        Post =>
          Scan'Result
          = (for some J in From .. Last => S (J) = A and S (J + Gap) = B)
      is
         Found : Boolean := False;
      begin
         for I in Block'Range loop
            Found := Found or (Left (I) = A and Right (I) = B);
            pragma
              Loop_Invariant
                (Found
                   = (for some J in From .. From - 1 + I =>
                        S (J) = A and S (J + Gap) = B));
         end loop;
         return Found;
      end Scan;
   begin
      return Scan (S (From .. Last), S (From + Gap .. Last + Gap));
   end Has_Pair;

   function All_Digits (S : String; From : Positive) return Boolean is
      Last : constant Positive := From + (Width - 1);
      function Check (Field : Block) return Boolean
      with
        Pre  =>
          From in S'Range
          and then Last = From + (Width - 1)
          and then Last <= S'Last
          and then Field = S (From .. Last),
        Post =>
          Check'Result = (for all J in From .. Last => S (J) in '0' .. '9')
      is
         Valid : Boolean := True;
      begin
         for I in Block'Range loop
            Valid := Valid and Field (I) in '0' .. '9';
            pragma
              Loop_Invariant
                (Valid
                   = (for all J in From .. From - 1 + I =>
                        S (J) in '0' .. '9'));
         end loop;
         return Valid;
      end Check;
   begin
      return Check (S (From .. Last));
   end All_Digits;
end Sliding;
