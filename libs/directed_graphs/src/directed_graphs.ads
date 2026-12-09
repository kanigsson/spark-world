package Directed_Graphs
  with SPARK_Mode, Always_Terminates
is
   subtype Size is Natural range 0 .. Natural'Last - 1;
   subtype Vertex_Id is Size range 1 .. Size'Last;
   subtype Edge_Id is Size range 1 .. Size'Last;

   type Edge is record
      Source, Target : Vertex_Id;
   end record;

   type Edge_Array is array (Edge_Id range <>) of Edge;
   type Edge_Path is array (Edge_Id range <>) of Edge_Id;

   type Graph (Vertices, Edges : Size) is private;

   function Edge_At (G : Graph; Id : Edge_Id) return Edge
   with Pre => Id <= G.Edges;

   function Well_Formed (G : Graph) return Boolean
   with Ghost;

   procedure Build (G : out Graph; Input : Edge_Array)
   with
     Pre  =>
       Input'First = 1
       and then Input'Length = G.Edges
       and then (for all E of Input =>
                   E.Source <= G.Vertices and E.Target <= G.Vertices),
     Post =>
       Well_Formed (G)
       and then (for all E in Input'Range => Edge_At (G, E) = Input (E));

   --  A walk follows edge IDs in order. Empty walks are reflexive.
   function Is_Walk
     (G : Graph; Walk : Edge_Path; Source, Target : Vertex_Id) return Boolean
   is ((for all E of Walk => E <= G.Edges)
       and then (if Walk'Length = 0
                 then Source = Target
                 else
                   Edge_At (G, Walk (Walk'First)).Source = Source
                   and Edge_At (G, Walk (Walk'Last)).Target = Target
                   and (for all K in Walk'First .. Walk'Last - 1 =>
                          Edge_At (G, Walk (K)).Target
                          = Edge_At (G, Walk (K + 1)).Source)))
   with Ghost, Pre => Source <= G.Vertices and Target <= G.Vertices;

   type Workspace (Vertices : Size) is limited private;

   type Vertex_Order is array (Vertex_Id range <>) of Vertex_Id;

   function Contains_Vertex
     (Order : Vertex_Order; V : Vertex_Id) return Boolean
   with
     Ghost,
     Post =>
       Contains_Vertex'Result = (for some K in Order'Range => Order (K) = V);

   --  The order is a permutation, and dependencies precede their users.
   function Is_Dependency_Order
     (G : Graph; Order : Vertex_Order) return Boolean
   is (Order'First = 1
       and then Order'Length = G.Vertices
       and then (for all V of Order => V <= G.Vertices)
       and then (for all V in 1 .. G.Vertices => Contains_Vertex (Order, V))
       and then (for all I in Order'Range =>
                   (for all J in I + 1 .. Order'Last =>
                      Order (I) /= Order (J)))
       and then (for all E in 1 .. G.Edges =>
                   (for all I in Order'Range =>
                      (if Order (I) = Edge_At (G, E).Source
                       then
                         (for all J in I .. Order'Last =>
                            Order (J) /= Edge_At (G, E).Target)))))
   with Ghost;

   function Is_Closed_Walk (G : Graph; Walk : Edge_Path) return Boolean
   is (Walk'Length > 0
       and then Walk (Walk'First) <= G.Edges
       and then (declare
                   Root : constant Vertex_Id :=
                     Edge_At (G, Walk (Walk'First)).Source;
                 begin
                   Root <= G.Vertices and then Is_Walk (G, Walk, Root, Root)))
   with Ghost;

   --  A nonzero Used reports a cycle in Cycle (1 .. Used).
   --  On success Used is zero and Order lists each vertex once.
   procedure Topological_Sort
     (G     : Graph;
      Work  : in out Workspace;
      Order : out Vertex_Order;
      Cycle : in out Edge_Path;
      Used  : out Size)
   with
     Pre  =>
       Well_Formed (G)
       and Work.Vertices = G.Vertices
       and Order'First = 1
       and Order'Length = G.Vertices
       and Cycle'First = 1
       and Cycle'Length >= G.Vertices,
     Post =>
       Used <= G.Vertices
       and then (if Used = 0
                 then Is_Dependency_Order (G, Order)
                 else Is_Closed_Walk (G, Cycle (1 .. Used)));

   type Impact (Vertices : Size) is private;

   function Affected (Result : Impact; V : Vertex_Id) return Boolean
   with Pre => V <= Result.Vertices;

   function Impact_Rank (Result : Impact; V : Vertex_Id) return Size
   with Pre => V <= Result.Vertices;

   --  Zero marks the changed vertex itself. Every other affected vertex
   --  has an outgoing edge whose target has a smaller positive rank.
   function Toward_Change (Result : Impact; V : Vertex_Id) return Size
   with Pre => V <= Result.Vertices and then Affected (Result, V);

   function Is_Impact
     (G : Graph; Changed : Vertex_Id; Result : Impact) return Boolean
   with
     Ghost,
     Pre =>
       Well_Formed (G)
       and Changed <= G.Vertices
       and Result.Vertices = G.Vertices;

   procedure Find_Impact
     (G       : Graph;
      Changed : Vertex_Id;
      Work    : in out Workspace;
      Result  : out Impact)
   with
     Pre  =>
       Well_Formed (G)
       and Changed <= G.Vertices
       and Work.Vertices = G.Vertices
       and Result.Vertices = G.Vertices,
     Post =>
       Is_Impact (G, Changed, Result) and then Affected (Result, Changed);

   --  On return Path (1 .. Used) is a walk from Source to Changed.
   procedure Write_Impact_Walk
     (G               : Graph;
      Changed, Source : Vertex_Id;
      Result          : Impact;
      Path            : in out Edge_Path;
      Used            : out Size)
   with
     Pre  =>
       Well_Formed (G)
       and then Changed <= G.Vertices
       and then Source <= G.Vertices
       and then Result.Vertices = G.Vertices
       and then Is_Impact (G, Changed, Result)
       and then Affected (Result, Source)
       and then Path'First = 1
       and then Path'Length >= G.Vertices - 1,
     Post =>
       Used < G.Vertices
       and then Is_Walk (G, Path (1 .. Used), Source, Changed);

   procedure Walk_Reaches_Change
     (G               : Graph;
      Changed, Source : Vertex_Id;
      Result          : Impact;
      Walk            : Edge_Path)
   with
     Ghost,
     Pre  =>
       Well_Formed (G)
       and then Changed <= G.Vertices
       and then Source <= G.Vertices
       and then Result.Vertices = G.Vertices
       and then Is_Impact (G, Changed, Result)
       and then Is_Walk (G, Walk, Source, Changed),
     Post => Affected (Result, Source);

   type Shortest_Paths (Vertices : Size) is private;

   --  Number of edges on a shortest walk. No_Path denotes an unreachable vertex.
   No_Path : constant Size := Size'Last;

   function Distance (Result : Shortest_Paths; V : Vertex_Id) return Size
   with Pre => V <= Result.Vertices;

   function Is_Shortest_Paths
     (G : Graph; Source : Vertex_Id; Result : Shortest_Paths) return Boolean
   with
     Ghost,
     Pre =>
       Well_Formed (G)
       and Source <= G.Vertices
       and Result.Vertices = G.Vertices;

   procedure Find_Shortest_Paths
     (G      : Graph;
      Source : Vertex_Id;
      Work   : in out Workspace;
      Result : out Shortest_Paths)
   with
     Pre  =>
       Well_Formed (G)
       and Source <= G.Vertices
       and Work.Vertices = G.Vertices
       and Result.Vertices = G.Vertices,
     Post =>
       Is_Shortest_Paths (G, Source, Result)
       and then Distance (Result, Source) = 0;

   --  The suffix Path (Path'Last - Used + 1 .. Path'Last) contains the walk.
   procedure Write_Shortest_Walk
     (G              : Graph;
      Source, Target : Vertex_Id;
      Result         : Shortest_Paths;
      Path           : in out Edge_Path;
      Used           : out Size)
   with
     Pre  =>
       Well_Formed (G)
       and then Source <= G.Vertices
       and then Target <= G.Vertices
       and then Result.Vertices = G.Vertices
       and then Is_Shortest_Paths (G, Source, Result)
       and then Distance (Result, Target) /= No_Path
       and then Path'First = 1
       and then Path'Length >= G.Vertices - 1,
     Post =>
       Used < G.Vertices
       and then Used = Distance (Result, Target)
       and then Is_Walk
                  (G,
                   Path (Path'Last - Used + 1 .. Path'Last),
                   Source,
                   Target);

   procedure Walk_Bounds_Distance
     (G              : Graph;
      Source, Target : Vertex_Id;
      Result         : Shortest_Paths;
      Walk           : Edge_Path)
   with
     Ghost,
     Pre  =>
       Well_Formed (G)
       and then Source <= G.Vertices
       and then Target <= G.Vertices
       and then Result.Vertices = G.Vertices
       and then Is_Shortest_Paths (G, Source, Result)
       and then Is_Walk (G, Walk, Source, Target),
     Post =>
       Distance (Result, Target) /= No_Path
       and then Distance (Result, Target) <= Walk'Length;

   type Components (Vertices : Size) is private;

   function Number_Of_Components (Result : Components) return Size;

   --  If a source depends on a target, the target's ID is at most the
   --  source's ID. Distinct components have IDs in 1 .. Number_Of_Components.
   function Component_Of (Result : Components; V : Vertex_Id) return Size
   with Pre => V <= Result.Vertices;

   function Representative (Result : Components; V : Vertex_Id) return Size
   with Pre => V <= Result.Vertices;

   --  For a member other than its representative, these return the first
   --  edge toward the representative and the last edge from it, respectively.
   --  Both return zero for the representative.
   function Toward_Representative
     (Result : Components; V : Vertex_Id) return Size
   with Pre => V <= Result.Vertices;

   function From_Representative
     (Result : Components; V : Vertex_Id) return Size
   with Pre => V <= Result.Vertices;

   function Is_Decomposition (G : Graph; Result : Components) return Boolean
   with Ghost, Pre => Well_Formed (G) and Result.Vertices = G.Vertices;

   procedure Strong_Components
     (G : Graph; Work : in out Workspace; Result : out Components)
   with
     Pre  =>
       Well_Formed (G)
       and Work.Vertices = G.Vertices
       and Result.Vertices = G.Vertices,
     Post =>
       Is_Decomposition (G, Result)
       and then Number_Of_Components (Result) <= G.Vertices
       and then (for all V in 1 .. G.Vertices =>
                   Component_Of (Result, V)
                   in 1 .. Number_Of_Components (Result)
                   and then Representative (Result, V) in 1 .. G.Vertices
                   and then Component_Of (Result, Representative (Result, V))
                            = Component_Of (Result, V))
       and then (for all U in 1 .. G.Vertices =>
                   (for all V in 1 .. G.Vertices =>
                      (if Component_Of (Result, U) = Component_Of (Result, V)
                       then
                         Representative (Result, U)
                         = Representative (Result, V))))
       and then (for all E in 1 .. G.Edges =>
                   Component_Of (Result, Edge_At (G, E).Source)
                   >= Component_Of (Result, Edge_At (G, E).Target));

   --  The first operation writes a prefix from V to its representative.
   --  The second writes a suffix from the representative to V.
   procedure Write_Walk_To_Representative
     (G      : Graph;
      Result : Components;
      V      : Vertex_Id;
      Path   : in out Edge_Path;
      Used   : out Size)
   with
     Pre  =>
       Well_Formed (G)
       and then Result.Vertices = G.Vertices
       and then V <= G.Vertices
       and then Is_Decomposition (G, Result)
       and then Path'First = 1
       and then Path'Length >= G.Vertices - 1,
     Post =>
       Used < G.Vertices
       and then Is_Walk (G, Path (1 .. Used), V, Representative (Result, V));

   procedure Write_Walk_From_Representative
     (G      : Graph;
      Result : Components;
      V      : Vertex_Id;
      Path   : in out Edge_Path;
      Used   : out Size)
   with
     Pre  =>
       Well_Formed (G)
       and then Result.Vertices = G.Vertices
       and then V <= G.Vertices
       and then Is_Decomposition (G, Result)
       and then Path'First = 1
       and then Path'Length >= G.Vertices - 1,
     Post =>
       Used < G.Vertices
       and then Is_Walk
                  (G,
                   Path (Path'Last - Used + 1 .. Path'Last),
                   Representative (Result, V),
                   V);

   procedure Walk_Component_Order
     (G              : Graph;
      Result         : Components;
      Source, Target : Vertex_Id;
      Walk           : Edge_Path)
   with
     Ghost,
     Pre  =>
       Well_Formed (G)
       and then Result.Vertices = G.Vertices
       and then Source <= G.Vertices
       and then Target <= G.Vertices
       and then Is_Decomposition (G, Result)
       and then Is_Walk (G, Walk, Source, Target),
     Post => Component_Of (Result, Source) >= Component_Of (Result, Target);

private
   type Numbers is array (Vertex_Id range <>) of Size;

   type Direction is (Outgoing, Incoming);

   type Adjacency (Vertices, Edges : Size) is record
      Head : Numbers (1 .. Vertices) := (others => 0);
      Next : Numbers (1 .. Edges) := (others => 0);
   end record;

   type Graph (Vertices, Edges : Size) is record
      Arcs     : Edge_Array (1 .. Edges) := (others => (1, 1));
      Forward  : Adjacency (Vertices, Edges);
      Backward : Adjacency (Vertices, Edges);
   end record;

   function Origin (E : Edge; Way : Direction) return Vertex_Id
   is (if Way = Outgoing then E.Source else E.Target);
   function Destination (E : Edge; Way : Direction) return Vertex_Id
   is (if Way = Outgoing then E.Target else E.Source);

   --  Each list contains every edge of its vertex, in descending ID order.
   --  The gap facts let a traverser establish completeness one edge at a time.
   function Sound_Lists
     (Arcs : Edge_Array; Lists : Adjacency; Way : Direction; Last : Size)
      return Boolean
   is ((for all V in Lists.Head'Range =>
          Lists.Head (V) <= Last
          and then (Lists.Head (V) = 0
                    or else Origin (Arcs (Lists.Head (V)), Way) = V)
          and then (for all K in Lists.Head (V) + 1 .. Last =>
                      Origin (Arcs (K), Way) /= V))
       and then (for all E in 1 .. Last =>
                   Lists.Next (E) < E
                   and then (Lists.Next (E) = 0
                             or else Origin (Arcs (Lists.Next (E)), Way)
                                     = Origin (Arcs (E), Way))
                   and then (for all K in Lists.Next (E) + 1 .. E - 1 =>
                               Origin (Arcs (K), Way)
                               /= Origin (Arcs (E), Way))))
   with
     Ghost,
     Pre =>
       Arcs'First = 1 and Arcs'Length = Lists.Edges and Last <= Lists.Edges;

   function Well_Formed (G : Graph) return Boolean
   is ((for all E of G.Arcs =>
          E.Source <= G.Vertices and E.Target <= G.Vertices)
       and then Sound_Lists (G.Arcs, G.Forward, Outgoing, G.Edges)
       and then Sound_Lists (G.Arcs, G.Backward, Incoming, G.Edges));

   type Mark is record
      Group, Rank, Link, Depth : Size := 0;
   end record;

   type Marks is array (Vertex_Id range <>) of Mark;

   type Impact (Vertices : Size) is record
      Found : Marks (1 .. Vertices);
   end record;

   type Shortest_Paths (Vertices : Size) is record
      Found : Marks (1 .. Vertices);
   end record;

   function Distance (Result : Shortest_Paths; V : Vertex_Id) return Size
   is (if Result.Found (V).Group = 0
       then No_Path
       else Size'Max (Result.Found (V).Depth, 1) - 1);

   type Visit is record
      First, Link, Cursor : Size := 0;
   end record;

   type Visits is array (Vertex_Id range <>) of Visit;

   type Search_State (Vertices : Size) is record
      Order, Position : Numbers (1 .. Vertices) := (others => 0);
      Nodes           : Visits (1 .. Vertices);
      Closed          : Size := 0;
      Top             : Natural := 0;
   end record;

   type Workspace (Vertices : Size) is limited record
      Queue, Position : Numbers (1 .. Vertices) := (others => 0);
      DFS             : Search_State (Vertices);
   end record;

   type Components (Vertices : Size) is record
      Forward, Backward : Marks (1 .. Vertices);
      Root              : Numbers (1 .. Vertices) := (others => 0);
      Groups            : Size := 0;
   end record;

   function Number_Of_Components (Result : Components) return Size
   is (Result.Groups);

   function Component_Of (Result : Components; V : Vertex_Id) return Size
   is (Result.Forward (V).Group);

   function Representative (Result : Components; V : Vertex_Id) return Size
   is (if Component_Of (Result, V) in 1 .. Result.Vertices
       then Result.Root (Component_Of (Result, V))
       else 0);

   --  For a member other than its representative, these return the first
   --  edge toward the representative and the last edge from it, respectively.
   --  Both return zero for the representative.
   function Toward_Representative
     (Result : Components; V : Vertex_Id) return Size
   is (Result.Backward (V).Link);

   function From_Representative
     (Result : Components; V : Vertex_Id) return Size
   is (Result.Forward (V).Link);

   function Affected (Result : Impact; V : Vertex_Id) return Boolean
   is (Result.Found (V).Group /= 0);

   function Impact_Rank (Result : Impact; V : Vertex_Id) return Size
   is (Result.Found (V).Rank);

   function Toward_Change (Result : Impact; V : Vertex_Id) return Size
   is (Result.Found (V).Link);

   function Tree_Node
     (G : Graph; Way : Direction; Found : Marks; V, Root : Vertex_Id)
      return Boolean
   is (Found (V).Rank in 1 .. Found'Length
       and then (if V = Root
                 then Found (V).Link = 0
                 else
                   Found (V).Link in 1 .. G.Edges
                   and then Destination (G.Arcs (Found (V).Link), Way) = V
                   and then (declare
                               P : constant Vertex_Id :=
                                 Origin (G.Arcs (Found (V).Link), Way);
                             begin
                               Found (P).Group = Found (V).Group
                               and Found (P).Rank in 1 .. Found (V).Rank - 1)))
   with
     Ghost,
     Pre =>
       Well_Formed (G)
       and then Found'First = 1
       and then Found'Length = G.Vertices
       and then V <= G.Vertices
       and then Root <= G.Vertices;

   function Is_Impact
     (G : Graph; Changed : Vertex_Id; Result : Impact) return Boolean
   is (Affected (Result, Changed)
       and then (for all V in 1 .. G.Vertices =>
                   (if Affected (Result, V)
                    then Tree_Node (G, Incoming, Result.Found, V, Changed)
                    else Result.Found (V).Rank = 0))
       and then (for all E of G.Arcs =>
                   (if Affected (Result, E.Target)
                    then Affected (Result, E.Source))));
   function Finished_Groups (G : Graph; Result : Components) return Boolean
   is (Result.Groups <= G.Vertices
       and then (for all C in 1 .. Result.Groups =>
                   Result.Root (C) in 1 .. G.Vertices
                   and then Component_Of (Result, Result.Root (C)) = C)
       and then (for all V in 1 .. G.Vertices =>
                   (if Component_Of (Result, V) /= 0
                    then
                      Component_Of (Result, V) <= Result.Groups
                      and then Result.Backward (V).Group
                               = Component_Of (Result, V)
                      and then Tree_Node
                                 (G,
                                  Outgoing,
                                  Result.Forward,
                                  V,
                                  Result.Root (Component_Of (Result, V)))
                      and then Tree_Node
                                 (G,
                                  Incoming,
                                  Result.Backward,
                                  V,
                                  Result.Root (Component_Of (Result, V)))))
       and then (for all E of G.Arcs =>
                   (if Component_Of (Result, E.Source) /= 0
                    then
                      Component_Of (Result, E.Target)
                      in 1 .. Component_Of (Result, E.Source))))
   with Ghost, Pre => Well_Formed (G) and Result.Vertices = G.Vertices;

   function Is_Decomposition (G : Graph; Result : Components) return Boolean
   is (Finished_Groups (G, Result)
       and then (for all V in 1 .. G.Vertices =>
                   Component_Of (Result, V) /= 0));

end Directed_Graphs;
