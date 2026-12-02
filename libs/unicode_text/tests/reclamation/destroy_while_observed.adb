with Unicode_Text.Owned.Views;

procedure Destroy_While_Observed (Byte : out Character) with SPARK_Mode is
   package Owned renames Unicode_Text.Owned;
   S : Owned.Owned_String;
begin
   Owned.Create (S, 1);
   declare
      Bytes : constant access constant String :=
        Owned.Views.Constant_Reference (S);
   begin
      Owned.Destroy (S);
      Byte := Bytes (Bytes'First);
   end;
end Destroy_While_Observed;
