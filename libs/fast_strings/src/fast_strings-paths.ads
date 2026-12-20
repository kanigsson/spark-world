--  Unix byte paths. No filesystem access or implicit normalization.

package Fast_Strings.Paths
  with Pure, SPARK_Mode, Always_Terminates
is
   function Absolute (Path : String) return Boolean
   is (Path'Length > 0 and then Path (Path'First) = '/');

   function Trim_End (Path : String) return String
   with
     Post =>
       Trim_End'Result'First = Path'First
       and then Trim_End'Result'Length <= Path'Length
       and then (Trim_End'Result'Length = 0) = (Path'Length = 0)
       and then Trim_End'Result = Path (Path'First .. Trim_End'Result'Last)
       and then (Trim_End'Result'Length <= 1
                 or else Path (Trim_End'Result'Last) /= '/')
       and then (for all I in Path'Range =>
                   (if I > Trim_End'Result'Last then Path (I) = '/'));

   --  Split at the final slash after trimming. Root has no basename.
   function Basename (Path : String) return String
   is (declare
         P : constant String := Trim_End (Path);
         I : constant Natural := Reverse_Find (P, '/');
       begin
         (if I = 0 then P elsif I = P'Last then "" else P (I + 1 .. P'Last)))
   with Post => Basename'Result'Length <= Path'Length;

   function Dirname (Path : String) return String
   is (declare
         P : constant String := Trim_End (Path);
         I : constant Natural := Reverse_Find (P, '/');
       begin
         (if I = 0
          then ""
          elsif I = P'First
          then "/"
          else Trim_End (P (P'First .. I - 1))))
   with Post => Dirname'Result'Length <= Path'Length;

   --  A leading dot alone does not introduce an extension.
   function Extension (Path : String) return String
   is (declare
         B : constant String := Basename (Path);
         I : constant Natural := Reverse_Find (B, '.');
       begin
         (if I <= B'First or else I = B'Last
          then ""
          else B (I + 1 .. B'Last)));

   function Needs_Slash (Parent, Child : String) return Boolean
   is (Parent'Length > 0
       and then Child'Length > 0
       and then not Absolute (Child)
       and then Parent (Parent'Last) /= '/');

   function Fits (Parent, Child : String) return Boolean
   is (Absolute (Child)
       or else Parent'Length
               <= Natural'Last
                  - Child'Length
                  - Boolean'Pos (Needs_Slash (Parent, Child)));

   function One_Based (S : String) return String
   with
     Post =>
       One_Based'Result'First = 1
       and then One_Based'Result'Last = S'Length
       and then One_Based'Result = S;

   --  An absolute child replaces its parent. Empty operands are identities.
   function Join (Parent, Child : String) return String
   is (if Absolute (Child) or else Parent'Length = 0
       then Child
       elsif Child'Length = 0
       then Parent
       else
         (declare
            P : constant String := One_Based (Parent);
          begin
            (if Needs_Slash (Parent, Child)
             then P & '/' & Child
             else P & Child)))
   with
     Pre  => Fits (Parent, Child),
     Post =>
       (if not Absolute (Child)
        then
          Join'Result'Length
          = Parent'Length
            + Child'Length
            + Boolean'Pos (Needs_Slash (Parent, Child)));

   --  The stack is empty, the root, or a path without trailing slashes.
   function Fold (Stack, Name : String) return String
   is (if Name = "" or else Name = "."
       then Stack
       elsif Stack = ""
       then Name
       elsif Stack = "/"
       then (if Name = ".." then Stack else "/" & Name)
       elsif Name /= ".."
       then Stack & '/' & Name
       else
         (declare
            K : constant Natural := Reverse_Find (Stack, '/');
          begin
            (if K = Stack'Last - 2
               and then Stack (Stack'Last - 1 .. Stack'Last) = ".."
             then Stack & "/.."
             elsif K = 0
             then ""
             elsif K = 1
             then "/"
             else Stack (Stack'First .. K - 1))))
   with
     Pre  =>
       Stack'First = 1
       and then Stack'Last = Stack'Length
       and then (if Stack = ""
                 then True
                 elsif Stack = "/"
                 then Name'Length < Natural'Last
                 else Stack'Length < Natural'Last - Name'Length),
     Post =>
       Fold'Result'Length
       <= (if Stack = ""
           then Name'Length
           elsif Stack = "/"
           then 1 + Name'Length
           else Stack'Length + 1 + Name'Length);

   function Component (S : String; Cut, Last : Natural) return String
   is (if Cut = Last then "" else S (Cut + 1 .. Last))
   with
     Pre  => S'First = 1 and then Cut <= Last and then Last <= S'Length,
     Post => Component'Result'Length = Last - Cut;

   --  The model peels off the last component. The implementation walks
   --  forwards with one buffer whose capacity is the input length.
   function Reduced (S : String; Last : Natural) return String
   is (declare
         Cut   : constant Natural := Reverse_Find (S (S'First .. Last), '/');
         Prior : constant String :=
           (if Cut = 0
            then ""
            elsif Cut = 1
            then "/"
            else Reduced (S, Cut - 1));
       begin
         One_Based (Fold (Prior, Component (S, Cut, Last))))
   with
     Ghost              => Static,
     Pre                => S'First = 1 and then Last <= S'Length,
     Post               =>
       Reduced'Result'First = 1
       and then Reduced'Result'Last = Reduced'Result'Length
       and then Reduced'Result'Length <= Last,
     Subprogram_Variant => (Decreases => Last);

   function Normalize (Path : String) return String
   with
     Post =>
       (Static =>
          (declare
             R : constant String := Reduced (One_Based (Path), Path'Length);
           begin
             Normalize'Result = (if R = "" then "." else R)));
end Fast_Strings.Paths;
