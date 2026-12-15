--  Byte operations on strings and slices. All character values, including
--  NUL, are data. Search returns an index in S, or zero for no match.

package Fast_Strings
  with SPARK_Mode, Pure, Always_Terminates
is

   function Find (S : String; Item : Character) return Natural
   with
     Post =>
       (if Find'Result = 0
        then (for all C of S => C /= Item)
        else
          Find'Result in S'Range
          and then S (Find'Result) = Item
          and then (for all J in S'First .. Find'Result - 1 => S (J) /= Item));

   function Reverse_Find (S : String; Item : Character) return Natural
   with
     Post =>
       (if Reverse_Find'Result = 0
        then (for all C of S => C /= Item)
        else
          Reverse_Find'Result in S'Range
          and then S (Reverse_Find'Result) = Item
          and then (for all J in S'Range =>
                      (if J > Reverse_Find'Result then S (J) /= Item)));

   --  Reference count on the first N characters
   function Prefix_Count
     (S : String; Item : Character; N : Natural) return Natural
   is (if N = 0
       then 0
       else
         Prefix_Count (S, Item, N - 1)
         + Boolean'Pos (S (S'First + (N - 1)) = Item))
   with
     Ghost,
     Pre                => N <= S'Length,
     Post               => Prefix_Count'Result <= N,
     Subprogram_Variant => (Decreases => N);

   function Count (S : String; Item : Character) return Natural
   with
     Post =>
       Count'Result <= S'Length
       and then Count'Result = Prefix_Count (S, Item, S'Length);

   procedure Replace (S : in out String; From, To : Character)
   with
     Post =>
       (for all I in S'Range =>
          S (I) = (if S'Old (I) = From then To else S'Old (I)));

   function Is_ASCII (S : String) return Boolean
   with Post => Is_ASCII'Result = (for all C of S => C <= ASCII.DEL);

   --  Change only ASCII letters. Bytes above 127 are preserved.
   procedure To_Lower_ASCII (S : in out String)
   with
     Post =>
       (for all I in S'Range =>
          S (I)
          = (if S'Old (I) in 'A' .. 'Z'
             then Character'Val (Character'Pos (S'Old (I)) + 32)
             else S'Old (I)));

   procedure To_Upper_ASCII (S : in out String)
   with
     Post =>
       (for all I in S'Range =>
          S (I)
          = (if S'Old (I) in 'a' .. 'z'
             then Character'Val (Character'Pos (S'Old (I)) - 32)
             else S'Old (I)));

end Fast_Strings;
