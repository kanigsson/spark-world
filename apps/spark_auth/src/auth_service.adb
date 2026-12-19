with Auth_Paths;     use Auth_Paths;
with Ada.Strings.Fixed;
with Ada.Text_IO;
with Ada.Streams.Stream_IO;
with Auth_OS;
with Auth_Inputs;    use Auth_Inputs;
with Auth_Decisions; use Auth_Decisions;
with Auth_Forms;
with Auth_Limits;
with Auth_Login;     use Auth_Login;
with Auth_Sessions;  use Auth_Sessions;

package body Auth_Service is
   use Interfaces.C;
   use Interfaces.C.Strings;
   function Trim (S : String) return String
   is (Ada.Strings.Fixed.Trim (S, Ada.Strings.Right));
   App_Name  : Name := (others => ' ');
   Host_Name : String (1 .. 255) := (others => ' ');
   Users     : Directory := (others => (others => ' '));
   Count     : Account := 0;
   Passwords : array (User_Id) of String (1 .. 97);

   Policy     : Session_Policy := Strict;
   Persistent : Boolean := False;

   procedure Load_Header (Line : String) is
      Idle, Absolute                            : Tick := 0;
      Seen_Idle, Seen_Absolute, Seen_Persistent : Boolean := False;
      First                                     : Positive := Line'First;
      Stop                                      : Positive;

      function Seconds (Value : String) return Tick is
      begin
         if Value'Length not in 1 .. 7
           or else (for some C of Value => C not in '0' .. '9')
         then
            raise Constraint_Error;
         end if;
         return Tick'Value (Value);
      end Seconds;
   begin
      if Line'Length = 0 or else Line (Line'Last) = ' ' then
         raise Constraint_Error;
      end if;
      Stop := Boundary (Line, ' ');
      declare
         Host : constant String := Line (First .. Stop - 1);
      begin
         if Host'Length not in 1 .. 255
           or else (for some C of Host =>
                      C not in 'a' .. 'z' | '0' .. '9' | '-' | '.' | ':')
         then
            raise Constraint_Error;
         end if;
         Host_Name (1 .. Host'Length) := Host;
      end;
      Idle := Strict.Idle_TTL;
      Absolute := Strict.Abs_TTL;
      while Stop <= Line'Last loop
         First := Stop + 1;
         Stop := Boundary (Line (First .. Line'Last), ' ');
         if Stop = First then
            raise Constraint_Error;
         end if;
         declare
            Sep   : constant Positive :=
              Boundary (Line (First .. Stop - 1), '=');
            Key   : constant String := Line (First .. Sep - 1);
            Value : constant String := Line (Sep + 1 .. Stop - 1);
         begin
            if Key = "idle_ttl" and not Seen_Idle then
               Idle := Seconds (Value);
               Seen_Idle := True;
            elsif Key = "abs_ttl" and not Seen_Absolute then
               Absolute := Seconds (Value);
               Seen_Absolute := True;
            elsif Key = "persistent"
              and not Seen_Persistent
              and (Value = "true" or Value = "false")
            then
               Persistent := Value = "true";
               Seen_Persistent := True;
            else
               raise Constraint_Error;
            end if;
         end;
      end loop;
      if Idle > Absolute then
         raise Constraint_Error;
      end if;
      Policy := (Idle, Absolute);
   end Load_Header;

   procedure Load (App, Path : String) is
      use Ada.Streams;
      package IO renames Ada.Streams.Stream_IO;
      File               : IO.File_Type;
      Bytes              : Stream_Element_Array (1 .. 4097);
      Last               : Stream_Element_Offset;
      S                  : String (1 .. 4097);
      First, Stop, Space : Positive;
      Id                 : Name;
   begin
      if not Valid_Id (App) then
         raise Constraint_Error;
      end if;
      App_Name (1 .. App'Length) := App;
      IO.Open (File, IO.In_File, Path);
      IO.Read (File, Bytes, Last);
      IO.Close (File);
      if Last not in 1 .. 4096 or else Bytes (Last) /= 10 then
         raise Constraint_Error;
      end if;
      for I in 1 .. Last loop
         S (Integer (I)) := Character'Val (Bytes (I));
      end loop;
      First := 1;
      while First <= Integer (Last) loop
         Stop := Boundary (S (First .. Integer (Last)), ASCII.LF);
         if Stop = First then
            raise Constraint_Error;
         end if;
         Space := Boundary (S (First .. Stop - 1), ' ');
         if Space = Stop or else not Valid_Id (S (First .. Space - 1)) then
            raise Constraint_Error;
         end if;
         Id := (others => ' ');
         Id (1 .. Space - First) := S (First .. Space - 1);
         declare
            Field : constant String := S (Space + 1 .. Stop - 1);
         begin
            if First = 1 then
               if Id /= App_Name then
                  raise Constraint_Error;
               end if;
               Load_Header (Field);
            else
               if Resolve (Users, Count, Id) /= 0
                 or else Field'Length /= 97
                 or else Auth_OS.Valid_Hash (To_C (Field)) /= 1
               then
                  raise Constraint_Error;
               end if;
               Count := Count + 1;
               Users (Count) := Id;
               Passwords (Count) := Field;
            end if;
         end;
         First := Stop + 1;
      end loop;
   end Load;

   --  Short serialized transitions. No I/O or password hashing under the lock.
   protected Gate is
      procedure Check
        (B : Browser; State : Presence; Key : Digest; D : out Decision);
      procedure Remember (Key : Digest; Target : Destination);
      procedure Show (Action : Purpose; Key : Digest; Request_Id : String);
      procedure Submit
        (Action         : Purpose;
         Form, Previous : Digest;
         Replace        : Boolean;
         User           : Account;
         Peer           : Auth_Limits.Source;
         Job            : out Attempt;
         Status         : out Admission);
      procedure Complete
        (Job              : Attempt;
         Success, Replace : Boolean;
         Previous, Fresh  : Digest;
         Result           : out Outcome);
   private
      Sessions          : Store;
      Pending, Requests : Forms;
      Limits            : Auth_Limits.Counters;
      Worker_State      : Worker;
   end Gate;

   protected body Gate is
      procedure Check
        (B : Browser; State : Presence; Key : Digest; D : out Decision) is
      begin
         Verify (Sessions, B, State, Key, Count, Auth_OS.Now, D, Policy);
      end Check;
      procedure Remember (Key : Digest; Target : Destination) is
      begin
         Offer (Requests, Login, Key, Auth_OS.Now, Target);
      end Remember;
      procedure Show (Action : Purpose; Key : Digest; Request_Id : String) is
         Request_Key : Digest;
      begin
         if Action = Login and then Is_Token (Request_Id) then
            Auth_OS.Hash (Request_Key, Request_Id);
            Bind_Login (Requests, Pending, Request_Key, Key, Auth_OS.Now);
         else
            Offer (Pending, Action, Key, Auth_OS.Now);
         end if;
      end Show;
      procedure Submit
        (Action         : Purpose;
         Form, Previous : Digest;
         Replace        : Boolean;
         User           : Account;
         Peer           : Auth_Limits.Source;
         Job            : out Attempt;
         Status         : out Admission) is
      begin
         Auth_Login.Submit
           (Worker_State,
            Limits,
            Pending,
            Sessions,
            Action,
            Form,
            Previous,
            Replace,
            User,
            Peer,
            Auth_OS.Now,
            Job,
            Status);
      end Submit;
      procedure Complete
        (Job              : Attempt;
         Success, Replace : Boolean;
         Previous, Fresh  : Digest;
         Result           : out Outcome) is
      begin
         Finish
           (Worker_State,
            Sessions,
            Job,
            Success,
            Replace,
            Previous,
            Fresh,
            Auth_OS.Now,
            Result,
            Policy);
      end Complete;
   end Gate;

   Login_Path     : constant String := "/_auth/login";
   Logout_Path    : constant String := "/_auth/logout";
   Attributes     : constant String :=
     "; Secure; HttpOnly; SameSite=Lax; Path=/";
   Session_Cookie : constant String := "__Host-spark=";
   function Page (Action : Purpose; CSRF : Token) return String
   is ("<!doctype html><html lang=en><meta charset=utf-8>"
       & "<meta name=viewport content=""width=device-width,initial-scale=1"">"
       & "<title>"
       & Trim (App_Name)
       & "</title><main><h1>"
       & Trim (App_Name)
       & "</h1>"
       & "<form method=post action="""
       & (if Action = Login then Login_Path else Logout_Path)
       & """><input type=hidden name=csrf value="""
       & CSRF
       & """>"
       & (if Action = Login
          then
            "<p><label>Username <input name=user autocomplete=username required maxlength=32></label></p>"
            & "<p><label>Password <input type=password name=password autocomplete=current-password required></label></p>"
            & "<button>Sign in</button>"
          else "<button>Sign out</button>")
       & "</form></main></html>");

   function Handle
     (Context : System.Address; UI : int; Path, Method : chars_ptr) return int
   is
      function Field (F : Auth_OS.Field) return String
      is (Value (Auth_OS.Get (Context, Auth_OS.Field'Pos (F))));
      function Reply
        (Status : Positive; User, Location, Cookie, HTML : String := "")
         return int
      is (Auth_OS.Send
            (Context,
             unsigned (Status),
             To_C (User),
             To_C (Location),
             To_C (Cookie),
             To_C (HTML)));

      function Dispatch return int is
         URI                       : constant String := Value (Path);
         Verb                      : constant String := Value (Method);
         B                         : constant Browser :=
           Classify
             (Field (Auth_OS.App),
              Field (Auth_OS.Host),
              Trim (App_Name),
              Trim (Host_Name),
              (if UI = 0 then Field (Auth_OS.Original_Method) else Verb),
              Field (Auth_OS.Origin),
              Field (Auth_OS.Site),
              Field (Auth_OS.Mode),
              Field (Auth_OS.Dest));
         Jar                       : constant Cookies :=
           Parse (Field (Auth_OS.Cookie));
         Replace                   : constant Boolean :=
           Jar.Session.State = Present;
         Previous, Fresh, Form_Key : Digest;
         D                         : Decision;
         Action                    : Purpose;
         New_Token                 : Token;
         Data                      : Auth_Forms.Submission;
         Job                       : Attempt;
         Status                    : Admission;
         OK                        : Boolean;
         Result                    : Outcome;
      begin
         case B.Context is
            when Missing_Metadata                     =>
               return
                 Reply
                   (403,
                    HTML =>
                      "Missing Fetch Metadata (Sec-Fetch-Site, Sec-Fetch-Mode or Sec-Fetch-Dest). Try a current browser or check proxy settings.");

            when Invalid_Origin                       =>
               return
                 Reply
                   (403,
                    HTML =>
                      "Missing or invalid Origin. Open this site directly over HTTPS.");

            when Cross_Origin                         =>
               return
                 Reply
                   (403,
                    HTML =>
                      "Cross-origin request denied. Open this site directly.");

            when Invalid_Context | Unsupported_Method =>
               return Reply (403, HTML => "Invalid site or request method.");

            when Accepted                             =>
               null;
         end case;
         if Jar.Session.State = Invalid then
            return
              Reply
                (403,
                 HTML =>
                   "Invalid session cookie. Clear cookies for this site and sign in again.");
         end if;
         Auth_OS.Hash (Previous, Jar.Session.Value);
         if UI = 0 then
            if Verb /= "GET"
              or URI /= "/verify"
              or Field (Auth_OS.Payload) /= ""
            then
               return Reply (403);
            end if;
            Gate.Check (B, Jar.Session.State, Previous, D);
            if D.Result = Redirect then
               declare
                  Target : constant Destination :=
                    Validated (Field (Auth_OS.Original_Path));
               begin
                  if Target = Root then
                     return Reply (303, Location => Login_Path);
                  end if;
                  Auth_OS.Generate (New_Token);
                  Auth_OS.Hash (Form_Key, New_Token);
                  Gate.Remember (Form_Key, Target);
                  return
                    Reply
                      (303, Location => Login_Path & "?request=" & New_Token);
               end;
            end if;
            return
              Reply
                (Code (D.Result),
                 User =>
                   (if D.Result = Allow then Trim (Users (D.User)) else ""));
         end if;
         if URI = Login_Path then
            Action := Login;
         elsif URI = Logout_Path then
            Action := Logout;
         else
            return Reply (404);
         end if;
         if B.Navigation then
            Auth_OS.Generate (New_Token);
            Auth_OS.Hash (Form_Key, New_Token);
            Gate.Show (Action, Form_Key, Field (Auth_OS.Request_Id));
            return
              Reply
                (200,
                 Cookie =>
                   "__Host-spark-form="
                   & New_Token
                   & Attributes
                   & "; Max-Age=300",
                 HTML   => Page (Action, New_Token));
         end if;
         if Verb = "GET" then
            return
              Reply
                (403,
                 HTML =>
                   "Open this form directly. Requires Sec-Fetch-Mode navigate and Sec-Fetch-Dest document.");
         end if;
         if Verb /= "POST"
           or else Jar.Form.State /= Present
           or else Field (Auth_OS.Content_Type)
                   /= "application/x-www-form-urlencoded"
           or else Field (Auth_OS.Peer) = ""
         then
            return
              Reply
                (403,
                 HTML =>
                   "Missing form cookie or invalid submission. Reload the form.");
         end if;
         Auth_Forms.Decode (Field (Auth_OS.Payload), Action = Login, Data);
         if not Data.Valid or else Jar.Form.Value /= Data.Challenge then
            return
              Reply (403, HTML => "Invalid form or cookie. Reload the form.");
         end if;
         Auth_OS.Hash (Form_Key, Data.Challenge);
         Gate.Submit
           (Action,
            Form_Key,
            Previous,
            Replace,
            Resolve (Users, Count, Data.Username),
            Auth_Limits.Source (Auth_OS.Bucket (To_C (Field (Auth_OS.Peer)))),
            Job,
            Status);
         if Status = Signed_Out then
            return
              Reply
                (303,
                 Location => Login_Path,
                 Cookie   => Session_Cookie & Attributes & "; Max-Age=0");
         elsif Status /= Check_Password then
            return
              Reply
                ((if Status = Expired then 403 else 429),
                 HTML =>
                   "Form expired or busy. <a href=/_auth/login>Try again</a>");
         end if;

         --  Use a real hash even for an unknown name. Account zero can
         --  never receive a session, including when this comparison succeeds.
         OK :=
           Count > 0
           and then Auth_OS.Check
                      (To_C (Passwords (Account'Max (1, Job.User))),
                       Data.Password'Address,
                       unsigned (Data.Size))
                    = 1;
         Auth_OS.Generate (New_Token);
         Auth_OS.Hash (Fresh, New_Token);
         Gate.Complete (Job, OK, Replace, Previous, Fresh, Result);
         case Result is
            when Issued   =>
               return
                 Reply
                   (303,
                    Location => Text (Job.Target),
                    Cookie   =>
                      Session_Cookie
                      & New_Token
                      & Attributes
                      & (if Persistent
                         then
                           "; Max-Age="
                           & Ada.Strings.Fixed.Trim
                               (Policy.Abs_TTL'Image, Ada.Strings.Left)
                         else ""));

            when Rejected =>
               return
                 Reply
                   (401,
                    HTML =>
                      "Sign-in failed. <a href=/_auth/login>Try again</a>");

            when Full     =>
               return
                 Reply
                   (429,
                    HTML =>
                      "Session limit reached. Sign out on another device.");
         end case;
      end Dispatch;
   begin
      return Dispatch;
   exception
      when others =>
         --  No exception may cross the HTTP library's callback boundary.
         Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "request failed");
         return 0;
   end Handle;
end Auth_Service;
