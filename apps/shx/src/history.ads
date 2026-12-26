with Editing; use Editing;

package History
  with SPARK_Mode, Always_Terminates
is
   subtype Revision_Id is Long_Long_Integer range 0 .. Long_Long_Integer'Last;
   type Document is record
      B  : Text := [others => ' '];
      N  : Length := 0;
      S  : Selection;
      Id : Revision_Id := 0;
   end record;
   function Valid (D : Document) return Boolean
   is (Last (D.S) <= D.N + 1);

   Capacity : constant := 16 * Max;
   subtype Depth is Natural range 0 .. 128;
   subtype Offset is Natural range 0 .. Capacity;
   type Marker is record
      Stop : Offset := 0;
      S    : Selection;
      Id   : Revision_Id := 0;
   end record;
   type Index is array (Depth) of Marker;
   type Stack is record
      Data  : Wide_Wide_String (1 .. Capacity) :=
        [others => Wide_Wide_Character'Val (0)];
      Marks : Index;
      Size  : Depth := 0;
   end record;

   function Valid (H : Stack; Serial : Revision_Id) return Boolean
   is (H.Marks (0).Stop = 0
       and then (for all I in 1 .. H.Size =>
                   H.Marks (I).Stop - H.Marks (I - 1).Stop in 0 .. Max
                   and Last (H.Marks (I).S)
                       <= H.Marks (I).Stop - H.Marks (I - 1).Stop + 1
                   and H.Marks (I).Id <= Serial));

   function Matches (H : Stack; D : Document) return Boolean
   is (H.Size > 0
       and then H.Marks (H.Size).S = D.S
       and then H.Marks (H.Size).Id = D.Id
       and then H.Marks (H.Size).Stop - H.Marks (H.Size - 1).Stop = D.N
       and then H.Data (H.Marks (H.Size - 1).Stop + 1 .. H.Marks (H.Size).Stop)
                = D.B (1 .. D.N));

   --  The surviving prefix is exactly the longest suffix of the old
   --  stack that leaves room under both budgets. Marker zero is a sentinel.
   function Pushed (Before, H : Stack; D : Document) return Boolean
   is (H.Size in 1 .. Before.Size + 1
       and then Matches (H, D)
       and then (declare
                   Drop : constant Depth := Before.Size + 1 - H.Size;
                   Cut  : constant Offset := Before.Marks (Drop).Stop;
                 begin
                   (Drop = 0
                    or else H.Size = Depth'Last
                    or else Before.Marks (Before.Size).Stop
                            - Before.Marks (Drop - 1).Stop
                            + D.N
                            > Capacity)
                   and then H.Data (1 .. H.Marks (H.Size - 1).Stop)
                            = Before.Data
                                (Cut + 1 .. Before.Marks (Before.Size).Stop)
                   and then (for all I in 1 .. H.Size - 1 =>
                               H.Marks (I).Stop
                               = Before.Marks (I + Drop).Stop - Cut
                               and H.Marks (I).S = Before.Marks (I + Drop).S
                               and H.Marks (I).Id
                                   = Before.Marks (I + Drop).Id)))
   with Ghost => Static;

   procedure Push (H : in out Stack; D : Document; Serial : Revision_Id)
   with
     Pre  => Valid (H, Serial) and Valid (D) and D.Id <= Serial,
     Post =>
       (Runtime => Valid (H, Serial) and then Matches (H, D),
        Static  => Pushed (H'Old, H, D));

   procedure Travel
     (Src, Dst : in out Stack; D : in out Document; Serial : Revision_Id)
   with
     Pre  =>
       Valid (Src, Serial)
       and Valid (Dst, Serial)
       and Valid (D)
       and D.Id <= Serial
       and Src.Size > 0,
     Post =>
       (Runtime =>
          Valid (Src, Serial)
          and Valid (Dst, Serial)
          and Valid (D)
          and D.Id <= Serial,
        Static  =>
          Src.Size = Src.Size'Old - 1
          and Src.Data = Src.Data'Old
          and Src.Marks = Src.Marks'Old
          and Matches (Src'Old, D)
          and Pushed (Dst'Old, Dst, D'Old));
end History;
