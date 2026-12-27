package body Spark_Binary_Search
  with SPARK_Mode
is
   generic
      type Position is (<>);
      type Key (<>) is private;
      with function In_Prefix (I : Position; K : Key) return Boolean;
      Lower : Boolean;
   function Cut (First, Last, Start : Position; K : Key) return Position'Base
   with
     Pre  =>
       (Static =>
          (if First <= Last
           then
             Start in First .. Last
             and then (if Lower
                       then
                         Last < Position'Base'Last
                         or else not In_Prefix (Last, K)
                       else
                         First > Position'Base'First
                         or else In_Prefix (First, K))
             and then (for all I in First .. Last =>
                         (for all J in I .. Last =>
                            (if In_Prefix (J, K) then In_Prefix (I, K)))))),
     Post =>
       (Static =>
          (if First > Last
           then Cut'Result = (if Lower then First else Last)
           elsif Lower
           then
             Cut'Result >= First
             and then (Cut'Result <= Last
                       or else Position'Pred (Cut'Result) = Last)
             and then (for all I in First .. Last =>
                         In_Prefix (I, K) = (I < Cut'Result))
           else
             Cut'Result <= Last
             and then (Cut'Result >= First
                       or else Position'Succ (Cut'Result) = First)
             and then (for all I in First .. Last =>
                         In_Prefix (I, K) = (I <= Cut'Result))));

   function Cut (First, Last, Start : Position; K : Key) return Position'Base
   is
      function Mid (L, R : Position) return Position
      with
        Inline,
        Pre  => L < R,
        Post => Mid'Result >= L and then Mid'Result < R
      is
         type Word is mod 2**Standard'Max_Integer_Size;
         subtype Wide is Long_Long_Long_Integer;
         function Floor_Half (Sum : Wide) return Wide
         is (Sum / 2 + Wide'Min (0, Sum rem 2));
      begin
         --  On the widest integer types, subtraction can overflow even
         --  though the midpoint itself is representable. For opposite
         --  signs add instead, rounding towards the lower index.
         return
           (if Position'Base'Size = Standard'Max_Integer_Size
              and then Position'Pos (Position'Base'First) >= 0
            then
              Position'Val
                (Word (Position'Pos (L))
                 + (Word (Position'Pos (R)) - Word (Position'Pos (L))) / 2)
            elsif Position'Base'Size = Standard'Max_Integer_Size
              and then Position'Pos (L) < 0
              and then Position'Pos (R) >= 0
            then
              Position'Val (Floor_Half (Position'Pos (L) + Position'Pos (R)))
            else
              Position'Val
                (Position'Pos (L)
                 + (Position'Pos (R) - Position'Pos (L)) / 2));
      end Mid;

      L : Position := First;
      R : Position := Last;
      M : Position := Start;
   begin
      if First > Last then
         return (if Lower then First else Last);
      end if;
      --  Normally search [First, Succ (Last)). If there is no room
      --  for that bound in Position, search [First, Last) and settle
      --  Last separately, probing Start first in either case.
      if Last < Position'Last then
         R := Position'Succ (Last);
      elsif Start = Last then
         if In_Prefix (Start, K) then
            return (if Lower then Position'Succ (Start) else Start);
         elsif First = Last then
            return (if Lower then First else Position'Pred (First));
         end if;
         M := Mid (First, Last);
      end if;
      loop
         pragma
           Loop_Invariant
             (First <= L
                and L <= M
                and M < R
                and M <= Last
                and (R <= Last or else Position'Pred (R) = Last));
         pragma
           Loop_Invariant
             (Static =>
                (for all I in First .. Last =>
                   (if I < L
                    then In_Prefix (I, K)
                    elsif I >= R
                      and then (R < Last
                                or else Start = Last
                                or else Last < Position'Last)
                    then not In_Prefix (I, K))));
         pragma Loop_Variant (Increases => L, Decreases => R);
         if In_Prefix (M, K) then
            L := Position'Succ (M);
         else
            R := M;
         end if;
         exit when L >= R;
         M := Mid (L, R);
      end loop;
      --  Here L = R. Only the reserved, as yet unprobed endpoint
      --  could still extend the prefix.
      if Last = Position'Last
        and then L = Last
        and then Start /= Last
        and then In_Prefix (L, K)
      then
         return (if Lower then Position'Succ (L) else L);
      end if;
      return (if Lower then L else Position'Pred (R));
   end Cut;

   function Leftmost
     (First, Last, Start : Index_Type; Element : Element_Type)
      return Index_Type'Base
   is
      function Find is new Cut (Index_Type, Element_Type, Before, True);
   begin
      return Find (First, Last, Start, Element);
   end Leftmost;

   function Rightmost
     (First, Last, Start : Index_Type; Element : Element_Type)
      return Index_Type'Base
   is
      function Belongs (I : Index_Type; K : Element_Type) return Boolean
      is (not Before (K, I));
      function Find is new Cut (Index_Type, Element_Type, Belongs, False);
   begin
      return Find (First, Last, Start, Element);
   end Rightmost;

   function Index
     (First, Last, Start : Index_Type; Element : Element_Type)
      return Index_Type'Base
   is
      function Belongs (I : Index_Type; K : Element_Type) return Boolean
      is (if Leftmost then Before (Get (I), K) else not Before (K, Get (I)));
      function Find is new Cut (Index_Type, Element_Type, Belongs, Leftmost);
   begin
      return Find (First, Last, Start, Element);
   end Index;
end Spark_Binary_Search;
