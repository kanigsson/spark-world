package B_Plus_Trees.Files
  with
    SPARK_Mode,
    Abstract_State    => State,
    Initializes       => State,
    Initial_Condition => not Is_Open
is
   function Is_Open return Boolean
   with Global => State;

   --  The snapshot is meaningful while open and as a recovery observation
   --  in the Commit contract. Make edits on a private copy of its contents.
   function Snapshot return Tree
   with Global => State;

   procedure Create (Path : String; OK : out Boolean)
   with
     Global => (In_Out => State),
     Pre    => not Is_Open,
     Post   =>
       Is_Open = OK
       and then (if OK
                 then Valid (Snapshot) and Length (Contents (Snapshot)) = 0);

   procedure Open (Path : String; OK : out Boolean)
   with
     Global => (In_Out => State),
     Pre    => not Is_Open,
     Post   => Is_Open = OK and then (if OK then Valid (Snapshot));

   procedure Close
   with
     Global => (In_Out => State),
     Pre    => Is_Open,
     Post   => not Is_Open and Snapshot = Snapshot'Old;

   --  An I/O failure closes the file. Reopen to resolve a possible failure
   --  during publication. Abandoning an uncommitted Map needs no writes.
   procedure Commit (M : Map; OK : out Boolean)
   with
     Global       => (In_Out => State),
     Pre          => Is_Open and Valid (Snapshot) and Sorted (M),
     Post         =>
       (Is_Open = OK)
       and ((not OK and Snapshot = Snapshot'Old)
            or else (Contents (Snapshot) = M and Valid (Snapshot))),
     Program_Exit =>
       Snapshot = Snapshot'Old
       or else (Contents (Snapshot) = M and Valid (Snapshot));

   procedure Find (K : Key; Found : out Boolean; V : out Value; N : out Count)
   with
     Global => State,
     Pre    => Is_Open and Valid (Snapshot),
     Post   =>
       Is_Cut (Contents (Snapshot), K, N)
       and then Found = At_Key (Contents (Snapshot), K, N)
       and then (if Found
                 then V = Item (Contents (Snapshot), N + 1).V
                 else V = 0);
end B_Plus_Trees.Files;
