package body Array_Search
  with SPARK_Mode
is
   package body Bounds is
      --  Search the half-open offset interval [Lo, Hi).
      function Cut
        (Data : Vector; Target : Key; Last_Included : Relation) return Natural
      with
        Pre  => (Static => Ordered (Data, Target)),
        Post =>
          (Static =>
             Cut'Result <= Data'Length
             and then (for all I in Data'Range =>
                         (I - Data'First < Cut'Result)
                         = (Compare (Data (I), Target) <= Last_Included)))
      is
         Lo : Natural := 0;
         Hi : Natural := Data'Length;
      begin
         while Lo < Hi loop
            pragma Loop_Variant (Decreases => Hi - Lo);
            pragma Loop_Invariant (Lo <= Hi and Hi <= Data'Length);
            pragma
              Loop_Invariant
                (Static =>
                   (for all I in Data'Range =>
                      (if I - Data'First < Lo
                       then Compare (Data (I), Target) <= Last_Included
                       elsif I - Data'First >= Hi
                       then Compare (Data (I), Target) > Last_Included)));
            declare
               Mid : constant Natural := Lo + (Hi - Lo) / 2;
            begin
               if Compare (Data (Data'First + Mid), Target) <= Last_Included
               then
                  Lo := Mid + 1;
               else
                  Hi := Mid;
               end if;
            end;
         end loop;
         return Lo;
      end Cut;

      function Lower_Bound (Data : Vector; Target : Key) return Natural
      is (Cut (Data, Target, Before));

      function Upper_Bound (Data : Vector; Target : Key) return Natural
      is (Cut (Data, Target, Match));
   end Bounds;
end Array_Search;
