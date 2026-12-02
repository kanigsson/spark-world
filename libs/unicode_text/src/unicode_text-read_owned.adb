with Unicode_Text.Owned.Views;
with Unicode_Text.UTF_8;

function Unicode_Text.Read_Owned (S : Owned.Owned_String) return Result_Type
with SPARK_Mode
is
   Storage : constant access constant String :=
     Owned.Views.Constant_Reference (S);
   Used    : constant Natural := Owned.Byte_Length (S);
   subtype View is String (1 .. Used);
begin
   if Used = 0 then
      return Query ("");
   else
      declare
         Bytes : String renames
           Storage (Storage'First .. (Storage'First - 1) + Used);
      begin
         UTF_8.Lemma_Concatenation (Bytes, "", View (Bytes));
         UTF_8.Lemma_Equality (View (Bytes), Owned.To_String (S));
         return Query (View (Bytes));
      end;
   end if;
end Unicode_Text.Read_Owned;
