package Sliding
  with SPARK_Mode, Pure, Always_Terminates
is
   Width : constant := 32;
   subtype Block is String (1 .. Width);

   -- Test pairs at a fixed distance, starting anywhere in one block.
   function Has_Pair
     (S : String; From : Positive; Gap : Natural; A, B : Character)
      return Boolean
   with
     Pre  => From in S'Range and then Gap <= S'Last - From - (Width - 1),
     Post =>
       Has_Pair'Result
       = (for some J in From .. From + (Width - 1) =>
            S (J) = A and S (J + Gap) = B);

   -- Validate a fixed-width field inside a larger record.
   function All_Digits (S : String; From : Positive) return Boolean
   with
     Pre  => From in S'Range and then S'Last - From >= Width - 1,
     Post =>
       All_Digits'Result
       = (for all J in From .. From + (Width - 1) => S (J) in '0' .. '9');
end Sliding;
