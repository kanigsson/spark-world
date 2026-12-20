package body Fast_Strings.Paths
  with SPARK_Mode
is
   function One_Based (S : String) return String is
      R : constant String (1 .. S'Length) := S;
   begin
      return R;
   end One_Based;

   function Trim_End (Path : String) return String is
      Last : Integer := Path'Last;
   begin
      while Last > Path'First and then Path (Last) = '/' loop
         pragma Loop_Variant (Decreases => Last);
         pragma Loop_Invariant (Last in Path'Range);
         pragma
           Loop_Invariant
             (for all I in Path'Range => (if I > Last then Path (I) = '/'));
         Last := Last - 1;
      end loop;
      return Path (Path'First .. Last);
   end Trim_End;

   procedure Same_Fold (A, B, Name : String)
   with
     Ghost => Static,
     Pre   =>
       A'First = 1
       and then B'First = 1
       and then A'Last = A'Length
       and then B'Last = A'Last
       and then A = B
       and then (if A = ""
                 then True
                 elsif A = "/"
                 then Name'Length < Natural'Last
                 else A'Length < Natural'Last - Name'Length),
     Post  => Fold (A, Name) = Fold (B, Name)
   is
      K : constant Natural := Reverse_Find (A, '/');
   begin
      pragma Assert (K = Reverse_Find (B, '/'));
      if Name = "" or else Name = "." or else A = "" or else A = "/" then
         return;
      elsif Name /= ".." then
         pragma Assert (A & '/' & Name = B & '/' & Name);
      elsif K = A'Last - 2 and then A (A'Last - 1 .. A'Last) = ".." then
         pragma Assert (B (B'Last - 1 .. B'Last) = "..");
         pragma Assert (A & "/.." = B & "/..");
      else
         pragma
           Assert (K /= B'Last - 2 or else B (B'Last - 1 .. B'Last) /= "..");
         if K > 1 then
            pragma Assert (A (1 .. K - 1) = B (1 .. K - 1));
         end if;
      end if;
   end Same_Fold;

   procedure Reduce_At (S, Stack : String; Cut, Last : Natural)
   with
     Ghost => Static,
     Pre   =>
       S'First = 1
       and then Cut <= Last
       and then Last <= S'Length
       and then Cut = Reverse_Find (S (S'First .. Last), '/')
       and then Stack'First = 1
       and then Stack'Last = Stack'Length
       and then Stack
                = (if Cut = 0
                   then ""
                   elsif Cut = 1
                   then "/"
                   else Reduced (S, Cut - 1)),
     Post  => Fold (Stack, Component (S, Cut, Last)) = Reduced (S, Last)
   is
      Prior : constant String :=
        (if Cut = 0 then "" elsif Cut = 1 then "/" else Reduced (S, Cut - 1));
      Name  : constant String := Component (S, Cut, Last);
   begin
      pragma
        Assert
          (Stack'First = Prior'First
             and Stack'Last = Prior'Last
             and Stack = Prior);
      pragma Assert (One_Based (Fold (Prior, Name)) = Reduced (S, Last));
      pragma Assert (Fold (Prior, Name) = Reduced (S, Last));
      Same_Fold (Prior, Stack, Name);
   end Reduce_At;

   function Normalize (Path : String) return String is
      S            : constant String := One_Based (Path);
      Buffer       : String (1 .. Path'Length) := [others => ' '];
      Used, Cut, I : Natural := 0;
   begin
      while I < S'Length loop
         pragma Loop_Variant (Increases => I);
         pragma Loop_Invariant (I <= S'Length);
         pragma Loop_Invariant (Cut <= I);
         pragma Loop_Invariant (if Cut > 0 then S (Cut) = '/');
         pragma
           Loop_Invariant
             (for all K in 1 .. I => (if K > Cut then S (K) /= '/'));
         pragma Loop_Invariant (Used <= Cut);
         pragma
           Loop_Invariant
             (Static =>
                Buffer (1 .. Used)
                = (if Cut = 0
                   then ""
                   elsif Cut = 1
                   then "/"
                   else Reduced (S, Cut - 1)));
         I := I + 1;
         if S (I) = '/' then
            pragma
              Assert
                (Static => Reverse_Find (S (S'First .. I - 1), '/') = Cut);
            if I = 1 then
               Buffer (1) := '/';
               Used := 1;
            else
               Reduce_At (S, Buffer (1 .. Used), Cut, I - 1);
               declare
                  Next : constant String :=
                    Fold (Buffer (1 .. Used), Component (S, Cut, I - 1));
               begin
                  pragma Assert (Static => Next = Reduced (S, I - 1));
                  Used := Next'Length;
                  Buffer (1 .. Used) := Next;
               end;
            end if;
            Cut := I;
         end if;
      end loop;
      pragma
        Assert (Static => Reverse_Find (S (S'First .. S'Length), '/') = Cut);
      Reduce_At (S, Buffer (1 .. Used), Cut, S'Length);
      declare
         R : constant String :=
           Fold (Buffer (1 .. Used), Component (S, Cut, S'Length));
      begin
         pragma Assert (Static => R = Reduced (S, S'Length));
         return (if R = "" then "." else R);
      end;
   end Normalize;
end Fast_Strings.Paths;
