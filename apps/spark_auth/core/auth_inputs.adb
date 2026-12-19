with Interfaces.C;
with System;

package body Auth_Inputs
  with SPARK_Mode
is
   function Same (Left, Right : Digest) return Boolean with SPARK_Mode => Off
   is
      use type Interfaces.C.int;
      function Compare
        (A, B : System.Address; N : Interfaces.C.size_t)
         return Interfaces.C.int
      with Import, Convention => C, External_Name => "sodium_memcmp";
   begin
      return Compare (Left'Address, Right'Address, Digest'Length) = 0;
   end Same;

   procedure Include (Item : in out Credential; Raw : String) is
   begin
      if Item.State = Absent and then Is_Token (Raw) then
         Item := (Present, Raw);
      else
         Item.State := Invalid;
      end if;
   end Include;

   function Boundary (S : String; Separator : Character) return Positive is
   begin
      for I in S'Range loop
         if S (I) = Separator then
            return I;
         end if;
         pragma
           Loop_Invariant (for all J in S'First .. I => S (J) /= Separator);
      end loop;
      return S'Last + 1;
   end Boundary;
   function Resolve
     (Users : Directory; Count : Account; Id : Name) return Account is
   begin
      for I in 1 .. Count loop
         if Users (I) = Id then
            return I;
         end if;
         pragma Loop_Invariant (for all J in 1 .. I => Users (J) /= Id);
      end loop;
      return 0;
   end Resolve;

   function Parse (S : String) return Cookies is
      Result   : Cookies;
      First    : Positive := 1;
      Stop, Eq : Positive;
   begin
      while First <= S'Last loop
         pragma
           Loop_Invariant
             (if Result.Session.State = Present
                then Is_Token (Result.Session.Value));
         pragma
           Loop_Invariant
             (if Result.Form.State = Present
                then Is_Token (Result.Form.Value));
         pragma Loop_Variant (Increases => First);
         if S (First) in ' ' | ASCII.HT | ';' then
            First := First + 1;
         else
            Stop := Boundary (S (First .. S'Last), ';');
            pragma Assert (Stop > First);
            Eq := Boundary (S (First .. Stop - 1), '=');
            if Eq = Stop
              or else Eq = First
              or else S (Eq - 1) in ' ' | ASCII.HT
            then
               Result.Session.State := Invalid;
               Result.Form.State := Invalid;
               return Result;
            elsif S (First .. Eq - 1) = "__Host-spark" then
               Include (Result.Session, S (Eq + 1 .. Stop - 1));
            elsif S (First .. Eq - 1) = "__Host-spark-form" then
               Include (Result.Form, S (Eq + 1 .. Stop - 1));
            end if;
            First := Stop + 1;
         end if;
      end loop;
      return Result;
   end Parse;
end Auth_Inputs;
