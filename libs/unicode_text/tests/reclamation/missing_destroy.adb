with Unicode_Text.Owned;

procedure Missing_Destroy (Early : Boolean; Count : out Natural)
with SPARK_Mode
is
   package Owned renames Unicode_Text.Owned;
   Early_Owner  : Owned.Owned_String;  --  Expect a leak on early return.
   Normal_Owner : Owned.Owned_String; --  Expect a leak on normal return.
begin
   Owned.Create (Early_Owner, 3);
   Count := Owned.Capacity (Early_Owner);
   if Early then
      return;
   end if;
   Owned.Destroy (Early_Owner);
   pragma Assert (Owned.Is_Reclaimed (Early_Owner));
   Owned.Create (Normal_Owner, 4);
   Count := Owned.Capacity (Normal_Owner);
end Missing_Destroy;
