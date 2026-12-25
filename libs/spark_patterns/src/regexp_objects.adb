package body Regexp_Objects
  with SPARK_Mode
is
   package Model renames Storage.Formal_Model;
   function Identical (X, Y : Program) return Boolean
   is (Model.Element_Logic_Equal (X, Y));

   function Present (H : Holder) return Boolean
   is (not Storage.Is_Empty (H.Box));

   function Well_Formed (H : Holder) return Boolean
   is (Storage.Is_Empty (H.Box)
       or else Safe (Model.Element (Model.Model (H.Box), 1)));

   function Value (H : Holder) return Program
   is (Model.Element (Model.Model (H.Box), 1));

   procedure Store (H : in out Holder; P : Program) is
   begin
      Storage.Append (H.Box, P);
   end Store;

   function Run (H : Holder; S : String) return Boolean is
      P : constant access constant Program :=
        Storage.Constant_Reference (H.Box, 1);
   begin
      return Regexp_Tables.Run (P.all, S);
   end Run;
end Regexp_Objects;
