with Search_Calls; use Search_Calls;
with Native_Probe;

procedure Storage_Search is
   package Probe is new Native_Probe (Object_Bytes, Hits);

   procedure Check (Name : String; Run : Probe.Callback; Expected : Natural) is
   begin
      Probe.Measure (Name, Run);
      if Hits /= Expected then
         raise Program_Error with Name;
      end if;
   end Check;
begin
   Initialize;
   Check ("empty", Empty'Access, 0);
   Check ("small", Small'Access, 10);
   Check ("large", Large'Access, 250_000);
   Check ("right", Right'Access, 176);
   Check ("index", Mapped'Access, 177);
   Check ("names", Words'Access, 3_141);
end Storage_Search;
