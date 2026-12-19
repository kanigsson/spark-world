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

   type Step is record
      Next   : Positive;
      Result : Cookies;
   end record;

   function Valid (C : Cookies) return Boolean
   is ((if C.Session.State = Present then Is_Token (C.Session.Value))
       and (if C.Form.State = Present then Is_Token (C.Form.Value)))
   with Ghost;

   function With_Value (C : Credential; V : String) return Credential
   is (if C.State = Absent and then Is_Token (V)
       then (Present, V)
       else (Invalid, C.Value))
   with Ghost;

   function Expected_Pair
     (S : String; First : Positive; Acc : Cookies) return Step
   is (if S (First) in ' ' | ASCII.HT | ';'
       then (First + 1, Acc)
       else
         (declare
            Stop  : constant Positive := Boundary (S (First .. S'Last), ';');
            Eq    : constant Positive := Boundary (S (First .. Stop - 1), '=');
            Label : constant String := S (First .. Eq - 1);
          begin
            (if Eq = First
               or else Eq = Stop
               or else S (Eq - 1) in ' ' | ASCII.HT
             then
               (S'Last + 1,
                ((Invalid, Acc.Session.Value), (Invalid, Acc.Form.Value)))
             elsif Label = "__Host-spark"
             then
               (Stop + 1,
                (With_Value (Acc.Session, S (Eq + 1 .. Stop - 1)), Acc.Form))
             elsif Label = "__Host-spark-form"
             then
               (Stop + 1,
                (Acc.Session, With_Value (Acc.Form, S (Eq + 1 .. Stop - 1))))
             else (Stop + 1, Acc))))
   with
     Ghost,
     Pre  => S'First = 1 and S'Length <= 8192 and First <= S'Last,
     Post => Expected_Pair'Result.Next > First;

   function Read_Pair (S : String; First : Positive; Acc : Cookies) return Step
   with
     Pre  => S'First = 1 and S'Length <= 8192 and First <= S'Last,
     Post =>
       Read_Pair'Result = Expected_Pair (S, First, Acc)
       and Read_Pair'Result.Next > First
       and (if Valid (Acc) then Valid (Read_Pair'Result.Result))
   is
      Result   : Cookies := Acc;
      Stop, Eq : Positive;
   begin
      if S (First) in ' ' | ASCII.HT | ';' then
         return (First + 1, Acc);
      end if;
      Stop := Boundary (S (First .. S'Last), ';');
      pragma Assert (Stop > First);
      Eq := Boundary (S (First .. Stop - 1), '=');
      if Eq = Stop or else Eq = First or else S (Eq - 1) in ' ' | ASCII.HT then
         Result.Session.State := Invalid;
         Result.Form.State := Invalid;
         return (S'Last + 1, Result);
      elsif S (First .. Eq - 1) = "__Host-spark" then
         Include (Result.Session, S (Eq + 1 .. Stop - 1));
      elsif S (First .. Eq - 1) = "__Host-spark-form" then
         Include (Result.Form, S (Eq + 1 .. Stop - 1));
      end if;
      return (Stop + 1, Result);
   end Read_Pair;

   function Reference
     (S : String; First : Positive; Acc : Cookies) return Cookies
   is (if First > S'Last
       then Acc
       else
         (declare
            One : constant Step := Read_Pair (S, First, Acc);
          begin
            Reference (S, One.Next, One.Result)));

   function Parse (S : String) return Cookies is
      Cursor : Step := (1, (others => <>));
   begin
      while Cursor.Next <= S'Last loop
         pragma Loop_Invariant (Valid (Cursor.Result));
         pragma
           Loop_Invariant
             (Reference (S, Cursor.Next, Cursor.Result)
                = Reference (S, 1, (others => <>)));
         pragma Loop_Variant (Increases => Cursor.Next);
         Cursor := Read_Pair (S, Cursor.Next, Cursor.Result);
      end loop;
      return Cursor.Result;
   end Parse;
   function Classify
     (App,
      Host,
      Expected_App,
      Expected_Host,
      Method,
      Origin,
      Site,
      Mode,
      Dest : String) return Browser
   is
      Navigation : constant Boolean :=
        Method = "GET" and Mode = "navigate" and Dest = "document";
      Context    : Context_Result;
   begin
      if App /= Expected_App or Host /= Expected_Host then
         Context := Invalid_Context;
      elsif Site = ""
        or else (Site /= "same-origin"
                 and Method = "GET"
                 and (Mode = "" or Dest = ""))
      then
         Context := Missing_Metadata;
      elsif Site /= "same-origin"
        and not (Navigation
                 and (Site = "none"
                      or Site = "same-site"
                      or Site = "cross-site"))
      then
         Context := Cross_Origin;
      elsif Method /= "GET"
        and Method /= "HEAD"
        and Method /= "POST"
        and Method /= "PUT"
        and Method /= "PATCH"
        and Method /= "DELETE"
      then
         Context := Unsupported_Method;
      elsif (Origin = "" and Method /= "GET" and Method /= "HEAD")
        or (Origin /= "" and Origin /= "https://" & Expected_Host)
      then
         Context := Invalid_Origin;
      else
         Context := Accepted;
      end if;
      return (Context, Navigation);
   end Classify;
end Auth_Inputs;
