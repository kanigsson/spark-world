package body Manipulation
  with SPARK_Mode
is
   use type Ion.Status_Type;
   procedure Error
     (P : in out Program; Message : String; Status : in out Ion.Status_Type)
   is
      N : constant Natural :=
        Natural'Min (Message'Length, Stream_Types.Label_Capacity);
   begin
      if Status = Ion.OK then
         P.Error := Stream_Types.L (Ion.Slice (Message, 0, N));
         Status := Ion.Invalid_Data;
      end if;
   end Error;
   procedure Append
     (P      : in out Program;
      N      : Expr_Node;
      ID     : out Expr_ID;
      Status : in out Ion.Status_Type) is
   begin
      ID := 0;
      if Status /= Ion.OK then
         return;
      end if;
      if P.Count = Max_Expressions then
         Error (P, "expression node limit", Status);
         Status := Ion.Resource_Limit;
         return;
      end if;
      P.Count := P.Count + 1;
      ID := P.Count;
      P.Nodes (ID) := N;
   end Append;
end Manipulation;
