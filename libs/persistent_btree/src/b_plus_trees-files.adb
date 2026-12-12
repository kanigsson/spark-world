package body B_Plus_Trees.Files
  with SPARK_Mode, Refined_State => (State => D)
is
   type Bank_Array is array (Boolean) of Tree;
   type Device is record
      FD     : Integer := -1;
      Active : Boolean := False;
      Banks  : Bank_Array;
      Synced : Boolean := False;
   end record;
   D : Device;

   function Is_Open return Boolean
   is (D.FD >= 0);
   function Snapshot return Tree
   is (D.Banks (D.Active));

   function Write_Frame (After, Before : Device; Bank : Boolean) return Boolean
   is (After.Active = Before.Active
       and After.Banks (not Bank) = Before.Banks (not Bank))
   with Ghost;

   function Same_Banks (After, Before : Device) return Boolean
   is (After.Banks = Before.Banks)
   with Ghost;

   --  Each field consists of full-width words. Keep the row count as a
   --  word until the format version and bounds have been checked.
   Magic : constant Key := 16#4250_3101#;
   type Header is record
      Version  : Key;
      Size     : Interfaces.Integer_32;
      Branches : Fences (Page);
      Root     : Fences (1 .. Fanout);
   end record;

   function Recognized (H : Header) return Boolean
   is (H.Version = Magic and H.Size in 0 .. Capacity);

   function Decode (H : Header; Data : Rows) return Tree
   is (Leaves   => (Count (H.Size), Data),
       Branches => H.Branches,
       Root     => H.Root)
   with Pre => Recognized (H);

   function Encode (T : Tree) return Header
   is (Magic, Interfaces.Integer_32 (T.Leaves.Size), T.Branches, T.Root)
   with
     Post =>
       Recognized (Encode'Result)
       and then Decode (Encode'Result, T.Leaves.Data) = T;

   --  Trusted device boundary. A bulk write can tear anywhere inside the
   --  addressed bank. Only the selector write must be failure-atomic.
   package IO is
      procedure Connect (Path : String; New_File : Boolean; OK : out Boolean)
      with
        Global => (In_Out => D),
        Pre    => not Is_Open,
        Post   =>
          Is_Open = OK
          and then (if OK and New_File then Snapshot = Tree'(others => <>));

      procedure Disconnect
      with
        Global => (In_Out => D),
        Pre    => Is_Open,
        Post   =>
          not Is_Open and D.Active = D.Active'Old and D.Banks = D.Banks'Old;

      procedure Write_Leaves (Bank : Boolean; Data : Rows; OK : out Boolean)
      with
        Global       => (In_Out => D),
        Pre          => Is_Open,
        Post         =>
          Is_Open = OK
          and D.Active = D.Active'Old
          and D.Banks (not Bank) = D.Banks'Old (not Bank)
          and (if OK then not D.Synced and D.Banks (Bank).Leaves.Data = Data),
        Program_Exit => Write_Frame (D, D'Old, Bank);

      procedure Write_Index (Bank : Boolean; T : Tree; OK : out Boolean)
      with
        Global       => (In_Out => D),
        Pre          => Is_Open,
        Post         =>
          Is_Open = OK
          and D.Active = D.Active'Old
          and D.Banks (not Bank) = D.Banks'Old (not Bank)
          and (if OK
               then
                 not D.Synced
                 and D.Banks (Bank).Leaves.Data
                     = D.Banks'Old (Bank).Leaves.Data
                 and D.Banks (Bank).Leaves.Size = T.Leaves.Size
                 and D.Banks (Bank).Branches = T.Branches
                 and D.Banks (Bank).Root = T.Root),
        Program_Exit => Write_Frame (D, D'Old, Bank);

      procedure Flush (OK : out Boolean)
      with
        Global       => (In_Out => D),
        Pre          => Is_Open,
        Post         =>
          Is_Open = OK
          and (if OK then D.Synced)
          and D.Active = D.Active'Old
          and D.Banks = D.Banks'Old,
        Program_Exit => D.Active = D.Active'Old and Snapshot = Snapshot'Old;

      procedure Publish (Bank : Boolean; OK : out Boolean)
      with
        Global       => (In_Out => D),
        Pre          => Is_Open and D.Synced,
        Post         =>
          Is_Open = OK
          and D.Banks = D.Banks'Old
          and (if OK then D.Active = Bank),
        Program_Exit => Same_Banks (D, D'Old);
   end IO;

   package body IO is separate;

   procedure Create (Path : String; OK : out Boolean) is
   begin
      IO.Connect (Path, True, OK);
   end Create;

   procedure Open (Path : String; OK : out Boolean) is
   begin
      IO.Connect (Path, False, OK);
      if OK and then not Valid (Snapshot) then
         IO.Disconnect;
         OK := False;
      end if;
   end Open;

   procedure Close is
   begin
      IO.Disconnect;
   end Close;

   --  The shadow protocol preserves whole images, independently of their
   --  key ordering and separator invariants.
   procedure Install (T : Tree; OK : out Boolean)
   with
     Pre          => Is_Open,
     Post         =>
       (Is_Open = OK)
       and (Snapshot = T or (not OK and Snapshot = Snapshot'Old)),
     Program_Exit => Snapshot = Snapshot'Old or Snapshot = T
   is
      Target : constant Boolean := not D.Active;
   begin
      IO.Write_Leaves (Target, T.Leaves.Data, OK);
      if OK then
         IO.Write_Index (Target, T, OK);
      end if;
      if OK then
         pragma Assert (D.Banks (Target) = T);
         IO.Flush (OK);
      end if;
      if OK then
         IO.Publish (Target, OK);
      end if;
   end Install;

   procedure Commit (M : Map; OK : out Boolean) is
      T : Tree;
   begin
      Pack (M, T);
      Install (T, OK);
   end Commit;

   procedure Find (K : Key; Found : out Boolean; V : out Value; N : out Count)
   is
   begin
      B_Plus_Trees.Find (D.Banks (D.Active), K, Found, V, N);
   end Find;
end B_Plus_Trees.Files;
