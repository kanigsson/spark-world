package Auth_Inputs
  with SPARK_Mode, Pure
is
   subtype Token is String (1 .. 64);
   subtype Digest is String (1 .. 32);
   subtype User_Id is Positive range 1 .. 16;
   subtype Account is Natural range 0 .. User_Id'Last;
   subtype Tick is Long_Long_Integer range 0 .. Long_Long_Integer'Last;

   function Same (Left, Right : Digest) return Boolean
   with Global => null, Post => Same'Result = (Left = Right);
   --  The body delegates fixed-length equality to libsodium.

   function Is_Token (S : String) return Boolean
   is (S'Length = 64
       and then (for all C of S => C in '0' .. '9' | 'a' .. 'f'));

   function Valid_Id (S : String) return Boolean
   is (S'Length in 1 .. 32
       and then (for all C of S => C in 'a' .. 'z' | '0' .. '9' | '-'));

   type Presence is (Absent, Present, Invalid);
   type Credential is record
      State : Presence := Absent;
      Value : Token := (others => '0');
   end record;

   --  Fold over *all* occurrences of a credential, including repeated fields.
   procedure Include (Item : in out Credential; Raw : String)
   with
     Post =>
       (if Item'Old.State = Absent and Is_Token (Raw)
        then Item.State = Present and Item.Value = Raw
        else Item = (Invalid, Item'Old.Value));

   --  Find the next delimiter or the sentinel one past the input.
   function Boundary (S : String; Separator : Character) return Positive
   with
     Pre  => S'Length > 0 and S'Last < Positive'Last,
     Post =>
       Boundary'Result in S'First .. S'Last + 1
       and then (Boundary'Result > S'Last
                 or else S (Boundary'Result) = Separator)
       and then (for all I in S'First .. Boundary'Result - 1 =>
                   S (I) /= Separator);

   type Cookies is record
      Session, Form : Credential;
   end record;

   function Reference
     (S : String; First : Positive; Acc : Cookies) return Cookies
   with
     Ghost,
     Pre                => S'First = 1 and S'Length <= 8192,
     Subprogram_Variant => (Increases => First);
   --  A left fold over complete cookie pairs. The executable parser must
   --  equal this reference even for duplicate, malformed or unrelated fields.

   function Parse (S : String) return Cookies
   with
     Pre  => S'First = 1 and S'Length <= 8192,
     Post =>
       Parse'Result = Reference (S, 1, (others => <>))
       and (if Parse'Result.Session.State = Present
            then Is_Token (Parse'Result.Session.Value))
       and (if Parse'Result.Form.State = Present
            then Is_Token (Parse'Result.Form.Value));

   subtype Name is String (1 .. 32);
   type Directory is array (User_Id) of Name;
   function Resolve
     (Users : Directory; Count : Account; Id : Name) return Account
   with
     Post =>
       (if Resolve'Result = 0
        then (for all I in 1 .. Count => Users (I) /= Id)
        else Resolve'Result <= Count and Users (Resolve'Result) = Id);

   type Context_Result is
     (Accepted,
      Invalid_Context,
      Missing_Metadata,
      Cross_Origin,
      Invalid_Origin,
      Unsupported_Method);

   type Browser is record
      Context    : Context_Result;
      Navigation : Boolean;
   end record;

   --  Keep the admission predicate independent of the diagnostic order.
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
   with
     Pre  => Expected_Host'Length <= 255,
     Post =>
       Classify'Result.Navigation
       = (Method = "GET" and Mode = "navigate" and Dest = "document")
       and ((Classify'Result.Context = Accepted)
            = (App = Expected_App
               and Host = Expected_Host
               and (Site = "same-origin"
                    or ((Site = "none"
                         or Site = "same-site"
                         or Site = "cross-site")
                        and Method = "GET"
                        and Mode = "navigate"
                        and Dest = "document"))
               and ((Method = "GET" or Method = "HEAD")
                    or ((Method = "POST"
                         or Method = "PUT"
                         or Method = "PATCH"
                         or Method = "DELETE")
                        and Origin /= ""))
               and (Origin = "" or Origin = "https://" & Expected_Host))
            and (if App = Expected_App and Host = Expected_Host and Site = ""
                 then Classify'Result.Context = Missing_Metadata));
end Auth_Inputs;
