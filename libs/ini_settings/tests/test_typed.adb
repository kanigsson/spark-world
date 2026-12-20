with Ini_Settings.Typed; use Ini_Settings.Typed;
with Command_Choices;    use Command_Choices;
with Test_Checks;        use Test_Checks;

procedure Test_Typed is
   LF      : constant Character := ASCII.LF;
   Data    : constant String :=
     "[server]"
     & LF
     & "port = +1234"
     & LF
     & "color=auto"
     & LF
     & "verbose=false"
     & LF
     & "root = a//b/../c"
     & LF
     & "empty = ";
   High    :
     constant String (Positive'Last - (Data'Length - 1) .. Positive'Last) :=
       Data;
   function Get (Key : String; Kind : Value_Kind) return Reading
   is (Read (High, "server", Key, Kind));
   P       : constant Reading := Get ("root", As_Path);
   No_Path : constant Reading := Get ("cwd", As_Path);
begin
   Check (Get ("port", As_Integer) = (As_Integer, 1234));
   Check (Get ("color", As_Choice) = (As_Choice, Auto));
   Check (Get ("verbose", As_Boolean) = (As_Boolean, False));
   Check (Read ("b=true", "", "b", As_Boolean) = (As_Boolean, True));
   Check (Read ("b=TRUE", "", "b", As_Boolean) = (Invalid_Value, 2));
   Check (Read ("c=always", "", "c", As_Choice) = (As_Choice, Always));
   Check (Read ("c=never", "", "c", As_Choice) = (As_Choice, Never));
   Check (Read ("c=true", "", "c", As_Choice) = (Invalid_Value, 2));
   Check
     (Read ("p=a" & ASCII.NUL & "b", "", "p", As_Path) = (Invalid_Value, 2));
   Check
     (Read ("n=-9223372036854775808", "", "n", As_Integer)
      = (As_Integer, Long_Long_Integer'First));
   Check
     (Read ("n=9223372036854775807", "", "n", As_Integer)
      = (As_Integer, Long_Long_Integer'Last));
   Check
     (Read ("n=9223372036854775808", "", "n", As_Integer)
      = (Out_Of_Range, 20));
   Check
     (Read ("n=-9223372036854775809", "", "n", As_Integer)
      = (Out_Of_Range, 21));
   Check (Read (" n =  -2x", "", "n", As_Integer) = (Invalid_Value, 8));
   Check (Read ("n=+", "", "n", As_Integer) = (Invalid_Value, 3));
   Check (Read ("n=x" & LF & "bad", "", "n", As_Integer) = (Syntax_Error, 4));
   for K in Value_Kind loop
      Check (Get ("empty", K).Status = Invalid_Value);
      Check (Get ("missing", K).Status = Unset);
   end loop;
   Check (Value_Or (Get ("color", As_Choice), Never) = Auto);
   Check (Value_Or (Get ("absent", As_Choice), Never) = Never);
   Check (Value_Or (Get ("absent", As_Boolean), True));
   Check (not Value_Or (Get ("verbose", As_Boolean), True));
   Check (Value_Or (Get ("absent", As_Integer), 999) = 999);
   Check (Value_Or (Get ("port", As_Integer), 999) = 1234);
   Check (Path_Or (High, P, "/tmp") = "a//b/../c");
   Check (Path_Or (High, P, "/tmp", Normalize => True) = "a/c");
   Check (Path_Or (High, No_Path, "./d/") = "./d/");
   Check (Path_Or (High, No_Path, "./d/", Normalize => True) = "d");
end Test_Typed;
