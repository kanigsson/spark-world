with Interfaces;

package B_Plus_Trees
  with SPARK_Mode, Always_Terminates
is
   Fanout   : constant := 16;
   Capacity : constant := Fanout**3;
   subtype Count is Natural range 0 .. Capacity;
   subtype Index is Count range 1 .. Capacity;
   subtype Key is Interfaces.Unsigned_32;
   subtype Value is Interfaces.Unsigned_32;
   use type Interfaces.Unsigned_32;

   type Pair is record
      K : Key;
      V : Value;
   end record;
   for Pair use
     record
       K at 0 range 0 .. 31;
       V at 4 range 0 .. 31;
     end record;

   --  The editable transaction is an ordered sequence with unique keys.
   type Map is private
   with Default_Initial_Condition => Sorted (Map) and Length (Map) = 0;
   function Length (M : Map) return Count;
   function Item (M : Map; I : Index) return Pair
   with Pre => I <= Length (M);
   function Sorted (M : Map) return Boolean
   is (for all I in 2 .. Length (M) => Item (M, I - 1).K < Item (M, I).K);

   --  Number of entries strictly below K. Zero and Length are valid cuts.
   function Is_Cut (M : Map; K : Key; N : Count) return Boolean
   is (N <= Length (M)
       and then (for all I in 1 .. N => Item (M, I).K < K)
       and then (for all I in N + 1 .. Length (M) => Item (M, I).K >= K))
   with Ghost;

   function At_Key (M : Map; K : Key; N : Count) return Boolean
   is (N < Length (M) and then Item (M, N + 1).K = K);

   type Outcome is (Inserted, Replaced, Full);
   procedure Put
     (M : in out Map; K : Key; V : Value; Status : out Outcome; N : out Count)
   with
     Pre  => Sorted (M),
     Post =>
       Sorted (M)
       and then Is_Cut (M'Old, K, N)
       and then Status
                = (if At_Key (M'Old, K, N)
                   then Replaced
                   elsif Length (M'Old) = Capacity
                   then Full
                   else Inserted)
       and then (if Status = Full
                 then M = M'Old
                 else
                   Length (M)
                   = Length (M'Old) + (if Status = Inserted then 1 else 0)
                   and then N < Length (M)
                   and then Item (M, N + 1) = (K, V)
                   and then (for all I in 1 .. N =>
                               Item (M, I) = Item (M'Old, I))
                   and then (for all I in N + 2 .. Length (M) =>
                               Item (M, I)
                               = Item
                                   (M'Old,
                                    (if Status = Inserted
                                     then I - 1
                                     else I))));

   procedure Delete
     (M : in out Map; K : Key; Removed : out Boolean; N : out Count)
   with
     Pre  => Sorted (M),
     Post =>
       Sorted (M)
       and then Is_Cut (M'Old, K, N)
       and then Removed = At_Key (M'Old, K, N)
       and then (if not Removed
                 then M = M'Old
                 else
                   Length (M) = Length (M'Old) - 1
                   and then N <= Length (M)
                   and then (for all I in 1 .. N =>
                               Item (M, I) = Item (M'Old, I))
                   and then (for all I in N + 1 .. Length (M) =>
                               Item (M, I) = Item (M'Old, I + 1)));

   type Tree is private
   with
     Default_Initial_Condition =>
       Valid (Tree) and Length (Contents (Tree)) = 0;
   function Contents (T : Tree) return Map;
   function Valid (T : Tree) return Boolean
   with Post => (if Valid'Result then Sorted (Contents (T)));
   procedure Pack (M : Map; T : out Tree)
   with Pre => Sorted (M), Post => Valid (T) and Contents (T) = M;

   function Lower_Bound (T : Tree; K : Key) return Count
   with Pre => Valid (T), Post => Is_Cut (Contents (T), K, Lower_Bound'Result);

   procedure Find
     (T : Tree; K : Key; Found : out Boolean; V : out Value; N : out Count)
   with
     Pre  => Valid (T),
     Post =>
       Is_Cut (Contents (T), K, N)
       and then Found = At_Key (Contents (T), K, N)
       and then (if Found then V = Item (Contents (T), N + 1).V else V = 0);

   function Height (T : Tree) return Positive
   is (if Length (Contents (T)) <= Fanout
       then 1
       elsif Length (Contents (T)) <= Fanout**2
       then 2
       else 3);
private
   type Rows is array (Index) of Pair;
   type Map is record
      Size : Count := 0;
      Data : Rows := (others => (0, 0));
   end record;
   function Length (M : Map) return Count
   is (M.Size);
   function Item (M : Map; I : Index) return Pair
   is (M.Data (I));

   subtype Page is Positive range 1 .. Capacity / Fanout;
   type Fences is array (Positive range <>) of Key;
   type Tree is record
      Leaves   : Map;
      Branches : Fences (Page) := (others => 0);
      Root     : Fences (1 .. Fanout) := (others => 0);
   end record;
   function Contents (T : Tree) return Map
   is (T.Leaves);
   function Pages (N : Count) return Count
   is ((N + Fanout - 1) / Fanout);

   --  Pages occupy consecutive slots. If the tail is less than half full,
   --  move the penultimate boundary left to give the tail half a page.
   function Boundary (N, P : Count) return Count
   is (if P = 0
       then 0
       elsif P = Pages (N)
       then N
       else Count'Min (P * Fanout, N - Fanout / 2))
   with
     Pre  => P <= Pages (N),
     Post => Boundary'Result <= N and (if P > 0 then Boundary'Result > 0);

   function Valid (T : Tree) return Boolean
   is (Sorted (T.Leaves)
       and then (for all P in 1 .. Pages (T.Leaves.Size) =>
                   T.Branches (P)
                   = T.Leaves.Data (Boundary (T.Leaves.Size, P)).K)
       and then (for all P in 1 .. Pages (Pages (T.Leaves.Size)) =>
                   T.Root (P)
                   = T.Branches (Boundary (Pages (T.Leaves.Size), P))));
end B_Plus_Trees;
