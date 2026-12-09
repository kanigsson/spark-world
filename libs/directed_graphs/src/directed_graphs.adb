package body Directed_Graphs
  with SPARK_Mode
is
   procedure Prepend
     (Arcs  : Edge_Array;
      Lists : in out Adjacency;
      Way   : Direction;
      Id    : Edge_Id)
   with
     Pre  =>
       Arcs'First = 1
       and then Arcs'Length = Lists.Edges
       and then Id <= Lists.Edges
       and then Origin (Arcs (Id), Way) <= Lists.Vertices
       and then Sound_Lists (Arcs, Lists, Way, Id - 1),
     Post => Sound_Lists (Arcs, Lists, Way, Id)
   is
      V : constant Vertex_Id := Origin (Arcs (Id), Way);
   begin
      Lists.Next (Id) := Lists.Head (V);
      Lists.Head (V) := Id;
   end Prepend;

   function Edge_At (G : Graph; Id : Edge_Id) return Edge
   is (G.Arcs (Id));

   procedure Build (G : out Graph; Input : Edge_Array) is
   begin
      G.Arcs := Input;
      G.Forward.Head := (others => 0);
      G.Forward.Next := (others => 0);
      G.Backward.Head := (others => 0);
      G.Backward.Next := (others => 0);
      for E in Input'Range loop
         Prepend (G.Arcs, G.Forward, Outgoing, E);
         Prepend (G.Arcs, G.Backward, Incoming, E);
         pragma Loop_Invariant (G.Arcs = Input);
         pragma Loop_Invariant (Sound_Lists (G.Arcs, G.Forward, Outgoing, E));
         pragma Loop_Invariant (Sound_Lists (G.Arcs, G.Backward, Incoming, E));
      end loop;
   end Build;

   --  A vertex's position determines whether it is queued. The inverse
   --  mapping lets Enqueue move an unvisited vertex into the occupied prefix
   --  and gives a local proof that the next slot fits.
   function Is_Permutation (Queue, Position : Numbers) return Boolean
   is (Queue'First = 1
       and then Position'First = 1
       and then Queue'Last = Position'Last
       and then (for all K in Queue'Range =>
                   Queue (K) in Queue'Range and then Position (Queue (K)) = K)
       and then (for all V in Position'Range =>
                   Position (V) in Position'Range
                   and then Queue (Position (V)) = V))
   with Ghost;

   procedure Reset_Queue (Queue, Position : out Numbers)
   with
     Pre  =>
       Queue'First = 1 and Position'First = 1 and Queue'Last = Position'Last,
     Post => Is_Permutation (Queue, Position)
   is
   begin
      Queue := (others => 0);
      Position := (others => 0);
      for V in Queue'Range loop
         Queue (V) := V;
         Position (V) := V;
         pragma
           Loop_Invariant
             (for all K in 1 .. V => Queue (K) = K and Position (K) = K);
      end loop;
   end Reset_Queue;

   procedure Enqueue
     (Queue, Position : in out Numbers; Count : in out Size; V : Vertex_Id)
   with
     Pre  =>
       Is_Permutation (Queue, Position)
       and then V <= Queue'Last
       and then Count < Position (V),
     Post =>
       Is_Permutation (Queue, Position)
       and then Count = Count'Old + 1
       and then Position (V) = Count
       and then (for all K in 1 .. Count'Old => Queue (K) = Queue'Old (K))
       and then (for all W in Position'Range =>
                   (if Position'Old (W) <= Count'Old
                    then Position (W) = Position'Old (W)
                    elsif W /= V
                    then Position (W) > Count))
   is
      Old_Position : constant Vertex_Id := Position (V);
      Displaced    : constant Vertex_Id := Queue (Count + 1);
   begin
      Count := Count + 1;
      Queue (Old_Position) := Displaced;
      Position (Displaced) := Old_Position;
      Queue (Count) := V;
      Position (V) := Count;
   end Enqueue;

   function Occupied
     (Found : Marks; Position : Numbers; Count : Size) return Boolean
   is (Found'First = 1
       and then Position'First = 1
       and then Found'Last = Position'Last
       and then (for all V in Found'Range =>
                   ((Found (V).Group /= 0) = (Position (V) <= Count))
                   and (if Found (V).Group /= 0
                        then Found (V).Rank = Position (V))))
   with Ghost;

   function Breadth_Node
     (G : Graph; Way : Direction; Found : Marks; V, Root : Vertex_Id)
      return Boolean
   is (Tree_Node (G, Way, Found, V, Root)
       and then Found (V).Depth in 1 .. Found (V).Rank
       and then (if V = Root
                 then Found (V).Depth = 1
                 else
                   Found (V).Depth
                   = Found (Origin (G.Arcs (Found (V).Link), Way)).Depth + 1))
   with
     Ghost,
     Pre =>
       Well_Formed (G)
       and then Found'First = 1
       and then Found'Length = G.Vertices
       and then V <= G.Vertices
       and then Root <= G.Vertices;

   --  Pending vertices are queued in order of depth. They occupy the
   --  current layer and, once a child is discovered, the next layer.
   function Breadth_Layers
     (Found : Marks;
      Queue : Numbers;
      First : Vertex_Id;
      Read  : Natural;
      Count : Size) return Boolean
   is (if Read <= Count
       then
         (for all K in First .. Count =>
            Found (Queue (K)).Depth <= Found (Queue (Read)).Depth + 1)
         and then (for all K in Read .. Count - 1 =>
                     Found (Queue (K)).Depth <= Found (Queue (K + 1)).Depth))
   with
     Ghost,
     Pre =>
       Found'First = 1
       and then Found'Last = Queue'Last
       and then Read >= First
       and then Count <= Queue'Last
       and then Queue'First = 1
       and then (for all K in First .. Count => Queue (K) in Found'Range);

   procedure Append_Child
     (Found                 : in out Marks;
      Queue, Position       : in out Numbers;
      Count                 : in out Size;
      First, Read, V, Group : Vertex_Id;
      Via                   : Edge_Id)
   with
     Pre  =>
       Is_Permutation (Queue, Position)
       and then Occupied (Found, Position, Count)
       and then First <= Read
       and then Read <= Count
       and then Count <= Queue'Last
       and then V <= Queue'Last
       and then Found (V).Group = 0
       and then Found (Queue (Read)).Depth <= Count
       and then Breadth_Layers (Found, Queue, First, Read, Count),
     Post =>
       Is_Permutation (Queue, Position)
       and then Occupied (Found, Position, Count)
       and then Count = Count'Old + 1
       and then Count <= Queue'Last
       and then Queue (Count) = V
       and then (for all K in 1 .. Count'Old => Queue (K) = Queue'Old (K))
       and then (for all W in Found'Range =>
                   (if W /= V then Found (W) = Found'Old (W)))
       and then Found (V)
                = (Group, Count, Via, Found'Old (Queue'Old (Read)).Depth + 1)
       and then Breadth_Layers (Found, Queue, First, Read, Count)
   is
      Old_Queue : constant Numbers := Queue
      with Ghost;
      Old_Found : constant Marks := Found
      with Ghost;
      Depth     : constant Size := Found (Queue (Read)).Depth + 1;
   begin
      Enqueue (Queue, Position, Count, V);
      Found (V) := (Group, Count, Via, Depth);
      pragma Assert (for all K in 1 .. Count - 1 => Queue (K) /= V);
      pragma
        Assert
          (for all K in 1 .. Count - 1 =>
             Found (Queue (K)).Depth = Old_Found (Old_Queue (K)).Depth);
      pragma Assert (Depth = Found (Queue (Read)).Depth + 1);
      pragma
        Assert
          (for all K in First .. Count => Found (Queue (K)).Depth <= Depth);
      pragma
        Assert
          (for all K in Read .. Count - 1 =>
             Found (Queue (K)).Depth <= Found (Queue (K + 1)).Depth);
   end Append_Child;

   function Breadth_Edge
     (Found : Marks; Way : Direction; E : Edge; Group : Vertex_Id)
      return Boolean
   is (Found (Destination (E, Way)).Group /= 0
       and then (if Found (Destination (E, Way)).Group = Group
                 then
                   Found (Destination (E, Way)).Depth
                   <= Found (Origin (E, Way)).Depth + 1))
   with Ghost, Pre => E.Source in Found'Range and E.Target in Found'Range;

   function Processed_Breadth_Edges
     (G     : Graph;
      Way   : Direction;
      Found : Marks;
      Group : Vertex_Id;
      Read  : Natural) return Boolean
   is (for all A of G.Arcs =>
         (if Found (Origin (A, Way)).Group = Group
            and then Found (Origin (A, Way)).Rank < Read
          then Breadth_Edge (Found, Way, A, Group)))
   with
     Ghost,
     Pre =>
       Well_Formed (G)
       and then Found'First = 1
       and then Found'Length = G.Vertices;

   --  A processed edge already has two marked endpoints. Giving an unmarked
   --  vertex its first depth cannot change the bound on that edge.
   procedure Preserve_Processed_Edges
     (G              : Graph;
      Way            : Direction;
      Before, After  : Marks;
      V, Group, Read : Vertex_Id)
   with
     Ghost,
     Pre  =>
       Well_Formed (G)
       and then Before'First = 1
       and then Before'Length = G.Vertices
       and then After'First = 1
       and then After'Length = G.Vertices
       and then V <= G.Vertices
       and then Before (V).Group = 0
       and then After (V).Rank >= Read
       and then (for all U in Before'Range =>
                   (if U /= V then Before (U) = After (U)))
       and then Processed_Breadth_Edges (G, Way, Before, Group, Read),
     Post => Processed_Breadth_Edges (G, Way, After, Group, Read)
   is
   begin
      for E in 1 .. G.Edges loop
         declare
            U : constant Vertex_Id := Origin (G.Arcs (E), Way);
            W : constant Vertex_Id := Destination (G.Arcs (E), Way);
         begin
            if After (U).Group = Group and then After (U).Rank < Read then
               pragma Assert (U /= V and then After (U) = Before (U));
               pragma Assert (Breadth_Edge (Before, Way, G.Arcs (E), Group));
               pragma Assert (W /= V and then After (W) = Before (W));
               pragma Assert (Breadth_Edge (After, Way, G.Arcs (E), Group));
            end if;
         end;
         pragma
           Loop_Invariant
             (for all I in 1 .. E =>
                (if After (Origin (G.Arcs (I), Way)).Group = Group
                   and then After (Origin (G.Arcs (I), Way)).Rank < Read
                 then Breadth_Edge (After, Way, G.Arcs (I), Group)));
      end loop;
   end Preserve_Processed_Edges;

   procedure Traverse
     (G               : Graph;
      Lists           : Adjacency;
      Way             : Direction;
      Root            : Vertex_Id;
      Group           : Vertex_Id;
      Found           : in out Marks;
      Queue, Position : in out Numbers;
      Count           : in out Size)
   with
     Pre  =>
       Well_Formed (G)
       and then Root <= G.Vertices
       and then Lists.Vertices = G.Vertices
       and then Lists.Edges = G.Edges
       and then Found'First = 1
       and then Found'Length = G.Vertices
       and then Queue'First = 1
       and then Queue'Length = G.Vertices
       and then Sound_Lists (G.Arcs, Lists, Way, G.Edges)
       and then Is_Permutation (Queue, Position)
       and then Occupied (Found, Position, Count)
       and then Found (Root).Group = 0
       and then (for all F of Found => F.Group /= Group),
     Post =>
       Is_Permutation (Queue, Position)
       and then Occupied (Found, Position, Count)
       and then Count in Count'Old + 1 .. G.Vertices
       and then Queue (Count'Old + 1) = Root
       and then (for all V in 1 .. G.Vertices =>
                   (if Found'Old (V).Group /= 0 or Found (V).Group = 0
                    then Found (V) = Found'Old (V)
                    else Found (V).Group = Group))
       and then (for all V in 1 .. G.Vertices =>
                   (if Found (V).Group = Group
                    then
                      Breadth_Node (G, Way, Found, V, Root)
                      and then Found (V).Rank in Count'Old + 1 .. Count
                      and then Found (V).Depth
                               in 1 .. Found (V).Rank - Count'Old))
       and then (for all K in Count'Old + 1 .. Count =>
                   Found (Queue (K)).Group = Group)
       and then (for all E of G.Arcs =>
                   (if Found (Origin (E, Way)).Group = Group
                    then Breadth_Edge (Found, Way, E, Group)))
   is
      Before : constant Marks := Found
      with Ghost;
      First  : constant Vertex_Id := Count + 1;
      Read   : Natural := First;
      E      : Size;
   begin
      Enqueue (Queue, Position, Count, Root);
      Found (Root) := (Group, Count, 0, 1);

      while Read <= Count loop
         pragma
           Loop_Invariant
             (Read in First .. Count + 1 and Count in First .. G.Vertices);
         pragma Loop_Invariant (Is_Permutation (Queue, Position));
         pragma Loop_Invariant (Occupied (Found, Position, Count));
         pragma Loop_Invariant (Queue (First) = Root);
         pragma
           Loop_Invariant
             (for all V in 1 .. G.Vertices =>
                (if Before (V).Group /= 0 or Found (V).Group = 0
                 then Found (V) = Before (V)
                 else Found (V).Group = Group));
         pragma
           Loop_Invariant
             (for all V in 1 .. G.Vertices =>
                (if Found (V).Group = Group
                 then
                   Breadth_Node (G, Way, Found, V, Root)
                   and Found (V).Rank in First .. Count
                   and Found (V).Depth in 1 .. Found (V).Rank - First + 1));
         pragma
           Loop_Invariant
             (for all K in First .. Count => Found (Queue (K)).Group = Group);
         pragma
           Loop_Invariant (Breadth_Layers (Found, Queue, First, Read, Count));
         pragma
           Loop_Invariant
             (Processed_Breadth_Edges (G, Way, Found, Group, Read));
         pragma Loop_Variant (Increases => Read);

         declare
            U : constant Vertex_Id := Queue (Read);
         begin
            E := Lists.Head (U);
            while E /= 0 loop
               pragma Loop_Invariant (E <= G.Edges);
               pragma
                 Loop_Invariant (E = 0 or else Origin (G.Arcs (E), Way) = U);
               pragma
                 Loop_Invariant (Queue (Read) = U and Queue (First) = Root);
               pragma Loop_Invariant (Read <= Count and Count <= G.Vertices);
               pragma Loop_Invariant (Is_Permutation (Queue, Position));
               pragma Loop_Invariant (Occupied (Found, Position, Count));
               pragma
                 Loop_Invariant
                   (for all V in 1 .. G.Vertices =>
                      (if Before (V).Group /= 0 or Found (V).Group = 0
                       then Found (V) = Before (V)
                       else Found (V).Group = Group));
               pragma
                 Loop_Invariant
                   (for all V in 1 .. G.Vertices =>
                      (if Found (V).Group = Group
                       then
                         Breadth_Node (G, Way, Found, V, Root)
                         and Found (V).Rank in First .. Count
                         and Found (V).Depth
                             in 1 .. Found (V).Rank - First + 1));
               pragma
                 Loop_Invariant
                   (for all K in First .. Count =>
                      Found (Queue (K)).Group = Group);
               pragma
                 Loop_Invariant
                   (Breadth_Layers (Found, Queue, First, Read, Count));
               pragma
                 Loop_Invariant
                   (for all A in E + 1 .. G.Edges =>
                      (if Origin (G.Arcs (A), Way) = U
                       then Breadth_Edge (Found, Way, G.Arcs (A), Group)));
               pragma
                 Loop_Invariant
                   (Processed_Breadth_Edges (G, Way, Found, Group, Read));
               pragma Loop_Variant (Decreases => E);

               declare
                  V : constant Vertex_Id := Destination (G.Arcs (E), Way);
               begin
                  if Found (V).Group = 0 then
                     declare
                        Before_Append : constant Marks := Found
                        with Ghost;
                     begin
                        Append_Child
                          (Found,
                           Queue,
                           Position,
                           Count,
                           First,
                           Read,
                           V,
                           Group,
                           E);
                        Preserve_Processed_Edges
                          (G, Way, Before_Append, Found, V, Group, Read);
                     end;
                  end if;
               end;
               pragma Assert (Breadth_Edge (Found, Way, G.Arcs (E), Group));
               E := Lists.Next (E);
               pragma
                 Assert (Processed_Breadth_Edges (G, Way, Found, Group, Read));
            end loop;
         end;
         Read := Read + 1;
      end loop;
   end Traverse;

   procedure Swap_Slots (Order, Position : in out Numbers; A, B : Vertex_Id)
   with
     Pre  =>
       Is_Permutation (Order, Position)
       and then A <= Order'Last
       and then B <= Order'Last,
     Post =>
       Is_Permutation (Order, Position)
       and then Order (A) = Order'Old (B)
       and then Order (B) = Order'Old (A)
       and then (for all I in Order'Range =>
                   (if I /= A and I /= B then Order (I) = Order'Old (I)))
       and then Position (Order'Old (A)) = B
       and then Position (Order'Old (B)) = A
       and then (for all V in Position'Range =>
                   (if V /= Order'Old (A) and V /= Order'Old (B)
                    then Position (V) = Position'Old (V)))
   is
      X : constant Vertex_Id := Order (A);
      Y : constant Vertex_Id := Order (B);
   begin
      Order (A) := Y;
      Order (B) := X;
      Position (X) := B;
      Position (Y) := A;
   end Swap_Slots;

   function Parent_Slot
     (G : Graph; S : Search_State; V : Vertex_Id) return Size
   is (if S.Nodes (V).Link in 1 .. G.Edges
       then S.Position (G.Arcs (S.Nodes (V).Link).Target)
       else 0)
   with
     Ghost,
     Pre => Well_Formed (G) and S.Vertices = G.Vertices and V <= G.Vertices;

   function DFS_Base (G : Graph; S : Search_State) return Boolean
   is (S.Closed <= G.Vertices
       and then S.Top in S.Closed + 1 .. G.Vertices + 1
       and then Is_Permutation (S.Order, S.Position)
       and then (for all V in 1 .. G.Vertices =>
                   (if S.Position (V) <= S.Closed or S.Position (V) >= S.Top
                    then
                      S.Nodes (V).First in 1 .. S.Closed + 1
                      and then (if S.Nodes (V).Link /= 0
                                then
                                  S.Nodes (V).Link <= G.Edges
                                  and then G.Arcs (S.Nodes (V).Link).Source
                                           = V)
                    else S.Nodes (V).First = 0))
       and then (for all K in 1 .. S.Closed =>
                   S.Nodes (S.Order (K)).First <= K)
       and then (for all K in S.Top .. G.Vertices =>
                   (if K = G.Vertices
                    then S.Nodes (S.Order (K)).Link = 0
                    else Parent_Slot (G, S, S.Order (K)) = K + 1))
       and then (for all K in S.Top .. G.Vertices =>
                   (for all J in K .. G.Vertices =>
                      S.Nodes (S.Order (K)).First
                      >= S.Nodes (S.Order (J)).First)))
   with Ghost, Pre => Well_Formed (G) and S.Vertices = G.Vertices;

   function DFS_Trees (G : Graph; S : Search_State) return Boolean
   is ((for all R in 1 .. S.Closed =>
          (for all K in S.Nodes (S.Order (R)).First .. R - 1 =>
             S.Nodes (S.Order (K)).First >= S.Nodes (S.Order (R)).First
             and then Parent_Slot (G, S, S.Order (K)) in K + 1 .. R))
       and then (for all R in S.Top .. G.Vertices =>
                   (for all K in S.Nodes (S.Order (R)).First .. S.Closed =>
                      S.Nodes (S.Order (K)).First
                      >= S.Nodes (S.Order (R)).First
                      and then (declare
                                  P : constant Size :=
                                    Parent_Slot (G, S, S.Order (K));
                                begin
                                  P in K + 1 .. S.Closed or P in S.Top .. R))))
   with
     Ghost,
     Pre =>
       Well_Formed (G)
       and then S.Vertices = G.Vertices
       and then DFS_Base (G, S);

   function DFS_Scanned (G : Graph; S : Search_State) return Boolean
   is ((for all V in 1 .. G.Vertices =>
          (if S.Position (V) >= S.Top
           then
             S.Nodes (V).Cursor <= G.Edges
             and then (S.Nodes (V).Cursor = 0
                       or else G.Arcs (S.Nodes (V).Cursor).Target = V)))
       and then (for all E in 1 .. G.Edges =>
                   (declare
                      U : constant Vertex_Id := G.Arcs (E).Source;
                      V : constant Vertex_Id := G.Arcs (E).Target;
                    begin
                      (if S.Position (V) <= S.Closed
                       then S.Nodes (U).First in 1 .. S.Position (V)
                       elsif S.Position (V) >= S.Top
                         and then E > S.Nodes (V).Cursor
                       then S.Nodes (U).First /= 0))))
   with
     Ghost,
     Pre =>
       Well_Formed (G)
       and then S.Vertices = G.Vertices
       and then DFS_Base (G, S);

   function DFS_Valid (G : Graph; S : Search_State) return Boolean
   is (DFS_Base (G, S) and then DFS_Trees (G, S) and then DFS_Scanned (G, S))
   with Ghost, Pre => Well_Formed (G) and S.Vertices = G.Vertices;

   procedure Push
     (G : Graph; S : in out Search_State; V : Vertex_Id; Via : Size)
   with
     Pre  =>
       Well_Formed (G)
       and then S.Vertices = G.Vertices
       and then DFS_Valid (G, S)
       and then V <= G.Vertices
       and then S.Nodes (V).First = 0
       and then (if S.Top > G.Vertices
                 then Via = 0
                 else
                   Via in 1 .. G.Edges
                   and then G.Arcs (Via) = (V, S.Order (S.Top))),
     Post =>
       DFS_Valid (G, S)
       and then S.Top = S.Top'Old - 1
       and then S.Closed = S.Closed'Old
       and then S.Order (S.Top) = V
       and then S.Nodes (V) = (S.Closed + 1, Via, G.Backward.Head (V))
       and then (for all U in 1 .. G.Vertices =>
                   (if U /= V then S.Nodes (U) = S.Nodes'Old (U)))
       and then (for all K in S.Top'Old .. G.Vertices =>
                   S.Order (K) = S.Order'Old (K))
   is
      Before : constant Search_State := S
      with Ghost;
   begin
      Swap_Slots (S.Order, S.Position, S.Top - 1, S.Position (V));
      S.Top := S.Top - 1;
      S.Nodes (V) := (S.Closed + 1, Via, G.Backward.Head (V));
      pragma
        Assert
          (for all U in 1 .. G.Vertices =>
             (if Before.Nodes (U).First /= 0
              then S.Position (U) = Before.Position (U)));
      pragma Assert (DFS_Base (G, S));
      pragma
        Assert
          (for all K in 1 .. S.Closed =>
             (declare
                U : constant Vertex_Id := S.Order (K);
                P : constant Size := Parent_Slot (G, Before, U);
              begin
                (if P in 1 .. Before.Closed or P in Before.Top .. G.Vertices
                 then Parent_Slot (G, S, U) = P)));
      pragma
        Assert
          (for all R in Before.Top .. G.Vertices =>
             S.Order (R) = Before.Order (R)
             and S.Nodes (S.Order (R)).First
                 = Before.Nodes (Before.Order (R)).First);
      pragma Assert (DFS_Trees (G, S));
   end Push;

   procedure Advance (G : Graph; S : in out Search_State; V : Vertex_Id)
   with
     Pre  =>
       Well_Formed (G)
       and then S.Vertices = G.Vertices
       and then DFS_Valid (G, S)
       and then V <= G.Vertices
       and then S.Position (V) >= S.Top
       and then S.Nodes (V).Cursor /= 0
       and then S.Nodes (G.Arcs (S.Nodes (V).Cursor).Source).First /= 0,
     Post =>
       DFS_Valid (G, S)
       and then S.Top = S.Top'Old
       and then S.Closed = S.Closed'Old
       and then S.Order = S.Order'Old
       and then S.Position = S.Position'Old
       and then (for all U in 1 .. G.Vertices =>
                   S.Nodes (U).First = S.Nodes'Old (U).First
                   and S.Nodes (U).Link = S.Nodes'Old (U).Link
                   and S.Nodes (U).Cursor
                       = (if U = V
                          then G.Backward.Next (S.Nodes'Old (U).Cursor)
                          else S.Nodes'Old (U).Cursor))
   is
      Before : constant Search_State := S
      with Ghost;
   begin
      S.Nodes (V).Cursor := G.Backward.Next (S.Nodes (V).Cursor);
      pragma
        Assert
          (for all U in 1 .. G.Vertices =>
             S.Nodes (U).First = Before.Nodes (U).First
             and S.Nodes (U).Link = Before.Nodes (U).Link);
      pragma Assert (DFS_Base (G, S));
      pragma Assert (DFS_Trees (G, S));
   end Advance;

   procedure Pop (G : Graph; S : in out Search_State)
   with
     Pre  =>
       Well_Formed (G)
       and then S.Vertices = G.Vertices
       and then DFS_Valid (G, S)
       and then S.Top <= G.Vertices
       and then S.Nodes (S.Order (S.Top)).Cursor = 0,
     Post =>
       DFS_Valid (G, S)
       and then S.Top = S.Top'Old + 1
       and then S.Closed = S.Closed'Old + 1
       and then S.Nodes = S.Nodes'Old
   is
      Before : constant Search_State := S
      with Ghost;
      V      : constant Vertex_Id := S.Order (S.Top);
   begin
      Swap_Slots (S.Order, S.Position, S.Closed + 1, S.Top);
      S.Closed := S.Closed + 1;
      S.Top := S.Top + 1;
      pragma Assert (S.Order (S.Closed) = V);
      pragma
        Assert
          (for all U in 1 .. G.Vertices =>
             (if U /= V and Before.Nodes (U).First /= 0
              then S.Position (U) = Before.Position (U)));
      pragma Assert (DFS_Base (G, S));
      pragma
        Assert
          (for all K in S.Nodes (V).First .. S.Closed - 1 =>
             S.Nodes (S.Order (K)).First >= S.Nodes (V).First
             and then Parent_Slot (G, S, S.Order (K)) in K + 1 .. S.Closed);
      pragma
        Assert
          (for all R in S.Top .. G.Vertices =>
             (for all K in S.Nodes (S.Order (R)).First .. S.Closed =>
                S.Nodes (S.Order (K)).First >= S.Nodes (S.Order (R)).First
                and then (declare
                            P : constant Size :=
                              Parent_Slot (G, S, S.Order (K));
                          begin
                            P in K + 1 .. S.Closed or P in S.Top .. R)));
      pragma Assert (DFS_Trees (G, S));
   end Pop;

   procedure No_Unseen_Vertex (S : Search_State)
   with
     Ghost,
     Pre  =>
       Is_Permutation (S.Order, S.Position)
       and then S.Closed <= S.Vertices
       and then (for all V in 1 .. S.Vertices => S.Nodes (V).First /= 0)
       and then (for all K in S.Closed + 1 .. S.Vertices =>
                   S.Nodes (S.Order (K)).First = 0),
     Post => S.Closed = S.Vertices
   is
   begin
      if S.Closed < S.Vertices then
         declare
            K : constant Vertex_Id := S.Closed + 1;
            V : constant Vertex_Id := S.Order (K);
         begin
            pragma Assert (S.Nodes (V).First = 0);
            pragma Assert (S.Nodes (V).First /= 0);
         end;
      end if;
   end No_Unseen_Vertex;

   procedure Reverse_Postorder (G : Graph; S : out Search_State)
   with
     Pre  => Well_Formed (G) and S.Vertices = G.Vertices,
     Post => DFS_Valid (G, S) and then S.Closed = G.Vertices
   is
   begin
      S.Nodes := (others => (others => 0));
      Reset_Queue (S.Order, S.Position);
      S.Closed := 0;
      S.Top := G.Vertices + 1;

      for Root in 1 .. G.Vertices loop
         if S.Nodes (Root).First = 0 then
            Push (G, S, Root, 0);
            while S.Top <= G.Vertices loop
               pragma Loop_Invariant (DFS_Valid (G, S));
               pragma
                 Loop_Invariant
                   (for all V in 1 .. Root => S.Nodes (V).First /= 0);
               pragma
                 Loop_Variant
                   (Increases => S.Closed,
                    Decreases => S.Top,
                    Decreases => S.Nodes (S.Order (S.Top)).Cursor);
               declare
                  V : constant Vertex_Id := S.Order (S.Top);
                  E : constant Size := S.Nodes (V).Cursor;
               begin
                  if E = 0 then
                     Pop (G, S);
                  else
                     declare
                        U : constant Vertex_Id := G.Arcs (E).Source;
                     begin
                        if S.Nodes (U).First = 0 then
                           Push (G, S, U, E);
                        end if;
                        Advance (G, S, V);
                     end;
                  end if;
               end;
            end loop;
         end if;
         pragma Loop_Invariant (DFS_Valid (G, S) and S.Top = G.Vertices + 1);
         pragma
           Loop_Invariant (for all V in 1 .. Root => S.Nodes (V).First /= 0);
      end loop;
      pragma Assert (for all V in 1 .. G.Vertices => S.Nodes (V).First /= 0);
      pragma
        Assert
          (for all K in S.Closed + 1 .. G.Vertices =>
             S.Nodes (S.Order (K)).First = 0);
      No_Unseen_Vertex (S);
   end Reverse_Postorder;

   procedure Extract_Cycle
     (G     : Graph;
      S     : Search_State;
      Pivot : Edge_Id;
      Cycle : in out Edge_Path;
      Used  : out Size)
   with
     Pre  =>
       Well_Formed (G)
       and then S.Vertices = G.Vertices
       and then DFS_Valid (G, S)
       and then S.Closed = G.Vertices
       and then Pivot <= G.Edges
       and then S.Position (G.Arcs (Pivot).Target)
                <= S.Position (G.Arcs (Pivot).Source)
       and then Cycle'First = 1
       and then Cycle'Length >= G.Vertices,
     Post =>
       Used in 1 .. G.Vertices and then Is_Closed_Walk (G, Cycle (1 .. Used))
   is
      Root : constant Vertex_Id := G.Arcs (Pivot).Source;
      Last : constant Vertex_Id := S.Position (Root);
      V    : Vertex_Id := G.Arcs (Pivot).Target;
   begin
      Used := 1;
      Cycle (1) := Pivot;
      while V /= Root loop
         pragma Loop_Invariant (V <= G.Vertices);
         pragma
           Loop_Invariant (S.Position (V) in S.Nodes (Root).First .. Last);
         pragma Loop_Invariant (Used in 1 .. S.Position (V));
         pragma Loop_Invariant (Cycle (1) = Pivot);
         pragma Loop_Invariant (Is_Walk (G, Cycle (1 .. Used), Root, V));
         pragma Loop_Variant (Increases => S.Position (V));
         declare
            E : constant Edge_Id := S.Nodes (V).Link;
            P : constant Vertex_Id := G.Arcs (E).Target;
         begin
            pragma Assert (S.Position (V) < Last);
            pragma Assert (S.Position (P) in S.Position (V) + 1 .. Last);
            Used := Used + 1;
            Cycle (Used) := E;
            V := P;
         end;
      end loop;
   end Extract_Cycle;

   function Contains_Vertex
     (Order : Vertex_Order; V : Vertex_Id) return Boolean is
   begin
      return (for some K in Order'Range => Order (K) = V);
   end Contains_Vertex;

   procedure Prove_Dependency_Order
     (G : Graph; S : Search_State; Order : Vertex_Order)
   with
     Ghost,
     Pre  =>
       Well_Formed (G)
       and then S.Vertices = G.Vertices
       and then Is_Permutation (S.Order, S.Position)
       and then Order'First = 1
       and then Order'Length = G.Vertices
       and then (for all K in Order'Range =>
                   Order (K) = S.Order (G.Vertices - K + 1))
       and then (for all E of G.Arcs =>
                   S.Position (E.Target) > S.Position (E.Source)),
     Post => Is_Dependency_Order (G, Order)
   is
   begin
      for V in 1 .. G.Vertices loop
         declare
            K : constant Vertex_Id := G.Vertices - S.Position (V) + 1;
         begin
            pragma Assert (K in Order'Range and then Order (K) = V);
            pragma Assert (Contains_Vertex (Order, V));
         end;
         pragma
           Loop_Invariant (for all U in 1 .. V => Contains_Vertex (Order, U));
      end loop;
      pragma
        Assert
          (for all K in Order'Range =>
             S.Position (Order (K)) = G.Vertices - K + 1);
   end Prove_Dependency_Order;

   procedure Topological_Sort
     (G     : Graph;
      Work  : in out Workspace;
      Order : out Vertex_Order;
      Cycle : in out Edge_Path;
      Used  : out Size) is
   begin
      Reverse_Postorder (G, Work.DFS);
      Order := (others => 1);
      for K in Order'Range loop
         Order (K) := Work.DFS.Order (G.Vertices - K + 1);
         pragma
           Loop_Invariant
             (for all I in 1 .. K =>
                Order (I) = Work.DFS.Order (G.Vertices - I + 1));
      end loop;
      for E in 1 .. G.Edges loop
         if Work.DFS.Position (G.Arcs (E).Target)
           <= Work.DFS.Position (G.Arcs (E).Source)
         then
            Extract_Cycle (G, Work.DFS, E, Cycle, Used);
            return;
         end if;
         pragma
           Loop_Invariant
             (for all I in 1 .. E =>
                Work.DFS.Position (G.Arcs (I).Target)
                > Work.DFS.Position (G.Arcs (I).Source));
      end loop;
      Used := 0;
      Prove_Dependency_Order (G, Work.DFS, Order);
   end Topological_Sort;

   procedure Subtree_Is_Unassigned
     (G : Graph; S : Search_State; Result : Components; Root : Vertex_Id)
   with
     Ghost,
     Pre  =>
       Well_Formed (G)
       and then S.Vertices = G.Vertices
       and then Result.Vertices = G.Vertices
       and then DFS_Valid (G, S)
       and then S.Closed = G.Vertices
       and then Finished_Groups (G, Result)
       and then Root <= G.Vertices
       and then Component_Of (Result, Root) = 0,
     Post =>
       (for all K in S.Nodes (Root).First .. S.Position (Root) =>
          Component_Of (Result, S.Order (K)) = 0)
   is
      Last : constant Vertex_Id := S.Position (Root);
   begin
      for K in reverse S.Nodes (Root).First .. Last - 1 loop
         declare
            V : constant Vertex_Id := S.Order (K);
            E : constant Edge_Id := S.Nodes (V).Link;
            P : constant Vertex_Id := Parent_Slot (G, S, V);
         begin
            pragma Assert (P in K + 1 .. Last);
            pragma Assert (G.Arcs (E) = (V, S.Order (P)));
            pragma Assert (Component_Of (Result, S.Order (P)) = 0);
            pragma Assert (Component_Of (Result, V) = 0);
         end;
         pragma
           Loop_Invariant
             (for all J in K .. Last =>
                Component_Of (Result, S.Order (J)) = 0);
      end loop;
   end Subtree_Is_Unassigned;

   procedure Visited_Inside_Subtree
     (G                         : Graph;
      S                         : Search_State;
      Found                     : Marks;
      Queue                     : Numbers;
      First, Count, Root, Group : Vertex_Id)
   with
     Ghost,
     Pre  =>
       Well_Formed (G)
       and then S.Vertices = G.Vertices
       and then DFS_Valid (G, S)
       and then S.Closed = G.Vertices
       and then Root <= G.Vertices
       and then Found'First = 1
       and then Found'Length = G.Vertices
       and then Queue'First = 1
       and then Queue'Length = G.Vertices
       and then Count in First .. G.Vertices
       and then Queue (First) = Root
       and then (for all K in First .. Count =>
                   Queue (K) in 1 .. G.Vertices
                   and then Found (Queue (K)).Group = Group
                   and then Found (Queue (K)).Rank = K)
       and then (for all V in 1 .. G.Vertices =>
                   (if Found (V).Group = Group
                    then
                      Tree_Node (G, Outgoing, Found, V, Root)
                      and then Found (V).Rank in First .. Count
                      and then Queue (Found (V).Rank) = V
                      and then S.Position (V) <= S.Position (Root))),
     Post =>
       (for all V in 1 .. G.Vertices =>
          (if Found (V).Group = Group
           then S.Position (V) >= S.Nodes (Root).First))
   is
      Low : constant Size := S.Nodes (Root).First;
   begin
      for K in First .. Count loop
         declare
            V : constant Vertex_Id := Queue (K);
         begin
            if V /= Root then
               declare
                  E : constant Edge_Id := Found (V).Link;
                  P : constant Vertex_Id := G.Arcs (E).Source;
               begin
                  pragma Assert (S.Position (P) in Low .. S.Position (Root));
                  pragma Assert (S.Nodes (P).First >= Low);
                  pragma Assert (S.Nodes (P).First <= S.Position (V));
               end;
            end if;
         end;
         pragma
           Loop_Invariant
             (for all J in First .. K => S.Position (Queue (J)) >= Low);
      end loop;
   end Visited_Inside_Subtree;

   procedure Capture_Component
     (G               : Graph;
      S               : Search_State;
      Root            : Vertex_Id;
      Result          : in out Components;
      Queue, Position : in out Numbers;
      Count           : in out Size)
   with
     Pre  =>
       Well_Formed (G)
       and then S.Vertices = G.Vertices
       and then Result.Vertices = G.Vertices
       and then DFS_Valid (G, S)
       and then S.Closed = G.Vertices
       and then Finished_Groups (G, Result)
       and then Root <= G.Vertices
       and then Component_Of (Result, Root) = 0
       and then (for all K in S.Position (Root) + 1 .. G.Vertices =>
                   Component_Of (Result, S.Order (K)) /= 0)
       and then Queue'First = 1
       and then Queue'Length = G.Vertices
       and then Is_Permutation (Queue, Position)
       and then Occupied (Result.Forward, Position, Count)
       and then Result.Groups <= Count,
     Post =>
       Finished_Groups (G, Result)
       and then Is_Permutation (Queue, Position)
       and then Occupied (Result.Forward, Position, Count)
       and then Result.Groups = Result.Groups'Old + 1
       and then Result.Groups <= Count
       and then Component_Of (Result, Root) = Result.Groups
       and then (for all V in 1 .. G.Vertices =>
                   (if Component_Of (Result'Old, V) /= 0
                    then
                      Component_Of (Result, V) = Component_Of (Result'Old, V)))
   is
      Initial   : constant Components := Result
      with Ghost;
      First     : constant Vertex_Id := Count + 1;
      Group     : constant Vertex_Id := Result.Groups + 1;
      Root_Slot : constant Vertex_Id := S.Position (Root);
   begin
      Subtree_Is_Unassigned (G, S, Result, Root);
      Traverse
        (G,
         G.Forward,
         Outgoing,
         Root,
         Group,
         Result.Forward,
         Queue,
         Position,
         Count);
      pragma
        Assert
          (for all V in 1 .. G.Vertices =>
             (if Component_Of (Result, V) = Group
              then S.Position (V) <= Root_Slot));
      Visited_Inside_Subtree
        (G, S, Result.Forward, Queue, First, Count, Root, Group);

      Result.Groups := Group;
      Result.Root (Group) := Root;
      for K in First .. Count loop
         declare
            V : constant Vertex_Id := Queue (K);
         begin
            Result.Backward (V) :=
              (Group,
               Root_Slot - S.Position (V) + 1,
               (if V = Root then 0 else S.Nodes (V).Link),
               0);
         end;
         pragma
           Loop_Invariant
             (for all J in First .. K =>
                (declare
                   V : constant Vertex_Id := Queue (J);
                 begin
                   Result.Backward (V)
                   = (Group,
                      Root_Slot - S.Position (V) + 1,
                      (if V = Root then 0 else S.Nodes (V).Link),
                      0)));
         pragma
           Loop_Invariant
             (for all V in 1 .. G.Vertices =>
                (if Component_Of (Result, V) /= Group
                 then Result.Backward (V) = Initial.Backward (V)));
      end loop;

      --  The reverse DFS parent of a new member is in the same subtree.
      --  It was unassigned before this search and the new group is closed
      --  under edges to vertices that were unassigned.
      pragma
        Assert
          (for all V in 1 .. G.Vertices =>
             (if Component_Of (Result, V) = Group and V /= Root
              then
                (declare
                   E : constant Edge_Id := S.Nodes (V).Link;
                 begin
                   Component_Of (Result, G.Arcs (E).Target) = Group)));
      pragma
        Assert
          (for all V in 1 .. G.Vertices =>
             (if Component_Of (Result, V) = Group
              then Tree_Node (G, Incoming, Result.Backward, V, Root)));
   end Capture_Component;

   procedure Every_Vertex_Assigned
     (Result : Components; Order, Position : Numbers)
   with
     Ghost,
     Pre  =>
       Is_Permutation (Order, Position)
       and then Order'Last = Result.Vertices
       and then (for all K in Order'Range =>
                   Component_Of (Result, Order (K)) /= 0),
     Post =>
       (for all V in 1 .. Result.Vertices => Component_Of (Result, V) /= 0)
   is
   begin
      for V in 1 .. Result.Vertices loop
         pragma Assert (Order (Position (V)) = V);
         pragma Assert (Component_Of (Result, Order (Position (V))) /= 0);
         pragma
           Loop_Invariant
             (for all U in 1 .. V => Component_Of (Result, U) /= 0);
      end loop;
   end Every_Vertex_Assigned;

   procedure Strong_Components
     (G : Graph; Work : in out Workspace; Result : out Components)
   is
      Count : Size := 0;
   begin
      Result.Forward := (others => (others => 0));
      Result.Backward := (others => (others => 0));
      Result.Root := (others => 0);
      Result.Groups := 0;
      Reverse_Postorder (G, Work.DFS);
      Reset_Queue (Work.Queue, Work.Position);
      for K in reverse 1 .. G.Vertices loop
         declare
            Root : constant Vertex_Id := Work.DFS.Order (K);
         begin
            if Component_Of (Result, Root) = 0 then
               Capture_Component
                 (G, Work.DFS, Root, Result, Work.Queue, Work.Position, Count);
            end if;
         end;
         pragma Loop_Invariant (Finished_Groups (G, Result));
         pragma Loop_Invariant (Is_Permutation (Work.Queue, Work.Position));
         pragma
           Loop_Invariant (Occupied (Result.Forward, Work.Position, Count));
         pragma Loop_Invariant (Result.Groups <= Count);
         pragma
           Loop_Invariant
             (for all J in K .. G.Vertices =>
                Component_Of (Result, Work.DFS.Order (J)) /= 0);
      end loop;
      pragma
        Assert
          (for all K in 1 .. G.Vertices =>
             Component_Of (Result, Work.DFS.Order (K)) /= 0);
      Every_Vertex_Assigned (Result, Work.DFS.Order, Work.DFS.Position);
   end Strong_Components;

   procedure Walk_Component_Order
     (G              : Graph;
      Result         : Components;
      Source, Target : Vertex_Id;
      Walk           : Edge_Path) is
   begin
      if Walk'Length /= 0 then
         for K in Walk'Range loop
            pragma
              Loop_Invariant
                (Component_Of (Result, G.Arcs (Walk (K)).Source)
                   <= Component_Of (Result, Source));
            pragma
              Assert
                (Component_Of (Result, G.Arcs (Walk (K)).Target)
                   <= Component_Of (Result, Source));
         end loop;
      end if;
   end Walk_Component_Order;

   procedure Find_Impact
     (G       : Graph;
      Changed : Vertex_Id;
      Work    : in out Workspace;
      Result  : out Impact)
   is
      Count : Size := 0;
   begin
      Result.Found := (others => (others => 0));
      Reset_Queue (Work.Queue, Work.Position);
      Traverse
        (G,
         G.Backward,
         Incoming,
         Changed,
         1,
         Result.Found,
         Work.Queue,
         Work.Position,
         Count);
   end Find_Impact;

   procedure Follow_Tree
     (G            : Graph;
      Path         : in out Edge_Path;
      Found        : Marks;
      Way          : Direction;
      Start, Root  : Vertex_Id;
      Used         : out Size;
      Exact_Depths : Boolean := False)
   with
     Pre  =>
       Well_Formed (G)
       and then Start <= G.Vertices
       and then Root <= G.Vertices
       and then Found'First = 1
       and then Found'Length = G.Vertices
       and then Path'First = 1
       and then Path'Length >= G.Vertices - 1
       and then (for all V in 1 .. G.Vertices =>
                   (if Found (V).Group = Found (Start).Group
                    then
                      Tree_Node (G, Way, Found, V, Root)
                      and then (if Exact_Depths
                                then Breadth_Node (G, Way, Found, V, Root)))),
     Post =>
       Used < G.Vertices
       and then (if Exact_Depths then Used = Found (Start).Depth - 1)
       and then (if Way = Incoming
                 then Is_Walk (G, Path (1 .. Used), Start, Root)
                 else
                   Is_Walk
                     (G,
                      Path (Path'Last - Used + 1 .. Path'Last),
                      Root,
                      Start))
   is
      V : Vertex_Id := Start;
   begin
      Used := 0;
      while V /= Root loop
         pragma
           Loop_Invariant
             (V <= G.Vertices and Found (V).Group = Found (Start).Group);
         pragma Loop_Invariant (Used <= Found (Start).Rank - Found (V).Rank);
         pragma
           Loop_Invariant
             (if Way = Incoming
                then Is_Walk (G, Path (1 .. Used), Start, V)
                else
                  Is_Walk
                    (G, Path (Path'Last - Used + 1 .. Path'Last), V, Start));
         pragma
           Loop_Invariant
             (if Exact_Depths
                then Used + Found (V).Depth = Found (Start).Depth);
         pragma Loop_Variant (Decreases => Found (V).Rank);

         declare
            E : constant Edge_Id := Found (V).Link;
            P : constant Vertex_Id := Origin (G.Arcs (E), Way);
         begin
            if Way = Incoming then
               Path (Used + 1) := E;
            else
               Path (Path'Last - Used) := E;
            end if;
            V := P;
            Used := Used + 1;
         end;
      end loop;
   end Follow_Tree;

   function Is_Shortest_Paths
     (G : Graph; Source : Vertex_Id; Result : Shortest_Paths) return Boolean
   is (Distance (Result, Source) = 0
       and then (for all V in 1 .. G.Vertices =>
                   (if Result.Found (V).Group /= 0
                    then
                      Result.Found (V).Group = 1
                      and then Breadth_Node
                                 (G, Outgoing, Result.Found, V, Source)))
       and then (for all E of G.Arcs =>
                   (if Result.Found (E.Source).Group /= 0
                    then Breadth_Edge (Result.Found, Outgoing, E, 1))));

   procedure Find_Shortest_Paths
     (G      : Graph;
      Source : Vertex_Id;
      Work   : in out Workspace;
      Result : out Shortest_Paths)
   is
      Count : Size := 0;
   begin
      Result.Found := (others => (others => 0));
      Reset_Queue (Work.Queue, Work.Position);
      Traverse
        (G,
         G.Forward,
         Outgoing,
         Source,
         1,
         Result.Found,
         Work.Queue,
         Work.Position,
         Count);
   end Find_Shortest_Paths;

   procedure Write_Shortest_Walk
     (G              : Graph;
      Source, Target : Vertex_Id;
      Result         : Shortest_Paths;
      Path           : in out Edge_Path;
      Used           : out Size) is
   begin
      Follow_Tree
        (G,
         Path,
         Result.Found,
         Outgoing,
         Target,
         Source,
         Used,
         Exact_Depths => True);
   end Write_Shortest_Walk;

   procedure Walk_Bounds_Distance
     (G              : Graph;
      Source, Target : Vertex_Id;
      Result         : Shortest_Paths;
      Walk           : Edge_Path) is
   begin
      for K in Walk'Range loop
         pragma
           Loop_Invariant
             (Distance (Result, G.Arcs (Walk (K)).Source) /= No_Path
                and then Distance (Result, G.Arcs (Walk (K)).Source)
                         <= K - Walk'First);
         pragma
           Assert (Distance (Result, G.Arcs (Walk (K)).Target) /= No_Path);
         pragma
           Assert
             (Distance (Result, G.Arcs (Walk (K)).Target)
                <= K - Walk'First + 1);
      end loop;
   end Walk_Bounds_Distance;

   procedure Write_Impact_Walk
     (G               : Graph;
      Changed, Source : Vertex_Id;
      Result          : Impact;
      Path            : in out Edge_Path;
      Used            : out Size) is
   begin
      Follow_Tree (G, Path, Result.Found, Incoming, Source, Changed, Used);
   end Write_Impact_Walk;

   procedure Write_Walk_To_Representative
     (G      : Graph;
      Result : Components;
      V      : Vertex_Id;
      Path   : in out Edge_Path;
      Used   : out Size) is
   begin
      Follow_Tree
        (G,
         Path,
         Result.Backward,
         Incoming,
         V,
         Representative (Result, V),
         Used);
   end Write_Walk_To_Representative;

   procedure Write_Walk_From_Representative
     (G      : Graph;
      Result : Components;
      V      : Vertex_Id;
      Path   : in out Edge_Path;
      Used   : out Size) is
   begin
      Follow_Tree
        (G,
         Path,
         Result.Forward,
         Outgoing,
         V,
         Representative (Result, V),
         Used);
   end Write_Walk_From_Representative;

   procedure Walk_Reaches_Change
     (G               : Graph;
      Changed, Source : Vertex_Id;
      Result          : Impact;
      Walk            : Edge_Path) is
   begin
      if Walk'Length /= 0 then
         for K in reverse Walk'Range loop
            pragma
              Loop_Invariant (Affected (Result, G.Arcs (Walk (K)).Target));
            pragma Assert (Affected (Result, G.Arcs (Walk (K)).Source));
         end loop;
      end if;
   end Walk_Reaches_Change;
end Directed_Graphs;
