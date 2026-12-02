package body Roaring.Reference
  with SPARK_Mode
is
   function Updated
     (S : Sets.Set; V : Value; Present : Boolean) return Sets.Set is
   begin
      if Sets.Contains (S, V) = Present then
         return S;
      elsif Present then
         return Sets.Add (S, V);
      else
         return Sets.Remove (S, V);
      end if;
   end Updated;

   function Minus (Left, Right : Sets.Set) return Sets.Set
   with
     Post =>
       (for all V in Value =>
          Sets.Contains (Minus'Result, V)
          = (Sets.Contains (Left, V) and then not Sets.Contains (Right, V)))
   is
      Remaining : Sets.Set := Left;
      Result    : Sets.Set := Sets.Empty_Set;
   begin
      while not Sets.Is_Empty (Remaining) loop
         pragma Loop_Variant (Decreases => Sets.Length (Remaining));
         pragma Loop_Invariant (Sets."<=" (Remaining, Left));
         pragma
           Loop_Invariant
             (for all V in Value =>
                Sets.Contains (Result, V)
                = (Sets.Contains (Left, V)
                   and then not Sets.Contains (Remaining, V)
                   and then not Sets.Contains (Right, V)));
         declare
            V : constant Value := Sets.Choose (Remaining);
         begin
            Remaining := Sets.Remove (Remaining, V);
            if not Sets.Contains (Right, V) then
               Result := Sets.Add (Result, V);
            end if;
         end;
      end loop;
      return Result;
   end Minus;

   function Combine (Left, Right : Sets.Set; Op : Operation) return Sets.Set is
   begin
      case Op is
         when Union                =>
            return Sets.Union (Left, Right);

         when Intersection         =>
            return Sets.Intersection (Left, Right);

         when Difference           =>
            return Minus (Left, Right);

         when Symmetric_Difference =>
            return Sets.Union (Minus (Left, Right), Minus (Right, Left));
      end case;
   end Combine;
end Roaring.Reference;
