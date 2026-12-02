package body Unicode_Text.Owned.Views
  with SPARK_Mode
is
   function Constant_Reference (S : Owned_String) return access constant String
   is (S.Data);
end Unicode_Text.Owned.Views;
