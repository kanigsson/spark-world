package Auth_Paths
  with SPARK_Mode, Pure
is
   Max_Length : constant := 1024;
   --  Literal path segments only. Reject dot-prefixed segments, empty
   --  interior segments, escapes and the case-insensitive auth namespace.
   function Safe (S : String) return Boolean
   is (S'First = 1
       and then S'Length in 1 .. Max_Length
       and then S (1) = '/'
       and then (for all I in 2 .. S'Last =>
                   S (I)
                   in 'a' .. 'z'
                    | 'A' .. 'Z'
                    | '0' .. '9'
                    | '-'
                    | '_'
                    | '~'
                    | '.'
                    | '/'
                   and (if S (I - 1) = '/' then S (I) not in '/' | '.'))
       and then not (S'Last >= 6
                     and then S (2) = '_'
                     and then S (3) in 'A' | 'a'
                     and then S (4) in 'U' | 'u'
                     and then S (5) in 'T' | 't'
                     and then S (6) in 'H' | 'h'
                     and then (S'Last = 6 or else S (7) = '/')));

   type Destination is private;
   Root : constant Destination;
   function Text (D : Destination) return String
   with Post => Safe (Text'Result) and (if D = Root then Text'Result = "/");

   function Validated (S : String) return Destination
   with
     Post =>
       (if Safe (S)
        then Text (Validated'Result) = S
        else Validated'Result = Root);
private
   type Destination is record
      Last : Positive range 1 .. Max_Length := 1;
      Data : String (1 .. Max_Length) := (others => '/');
   end record
   with Type_Invariant => Safe (Destination.Data (1 .. Destination.Last));
   Root : constant Destination := (others => <>);
end Auth_Paths;
