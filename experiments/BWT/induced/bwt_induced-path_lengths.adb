package body BWT_Induced.Path_Lengths
  with SPARK_Mode
is
   function Distance
     (Rows : BWT.Table; Marks : Numbers; P : Positive) return Natural
   is (if Rows (P).Length = 1
       then 0
       elsif P = Last (Rows (P)) or else Marks (P + 1) > 0
       then 1
       else 1 + Distance (Rows, Marks, P + 1));

   procedure Step (Rows : BWT.Table; Marks : Numbers; P : Positive) is
   begin
      null;
   end Step;

   procedure At_Mark (Rows : BWT.Table; Marks : Numbers; P : Positive) is
      Length : constant Natural := Distance (Rows, Marks, P);
   begin
      if Marks (P) < Length then
         pragma Assert (Marks (P + Marks (P)) = 0);
         pragma Assert (False);
      elsif Length < Marks (P) then
         pragma Assert (Marks (P + Length) = 0);
         pragma Assert (False);
      end if;
   end At_Mark;
end BWT_Induced.Path_Lengths;
