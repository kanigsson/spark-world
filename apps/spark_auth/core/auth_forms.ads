with Auth_Inputs; use Auth_Inputs;

package Auth_Forms
  with SPARK_Mode
is
   type Submission is record
      Valid     : Boolean := False;
      Challenge : Token := (others => ' ');
      Username  : Name := (others => ' ');
      Password  : String (1 .. 256) := (others => ' ');
      Size      : Natural range 0 .. 256 := 0;
   end record;

   --  Accept only the field order emitted by our own forms. Only the
   --  password can contain bytes needing URL encoding.
   procedure Decode (Data : String; Login : Boolean; Value : out Submission)
   with
     Pre  => Data'First = 1 and Data'Length <= 4096,
     Post =>
       (if Value.Valid
        then
          Is_Token (Value.Challenge)
          and (if Login
               then Value.Size > 0 and Value.Username (1) /= ' '
               else Value.Size = 0));
end Auth_Forms;
