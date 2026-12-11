with Directed_Graphs; use Directed_Graphs;

package Impact_Plans
  with SPARK_Mode, Always_Terminates
is
   --  A seed has changed local inputs or lacks a successful baseline result.
   type Seeds is array (Vertex_Id range <>) of Boolean;
   type Decision is record
      Rebuild : Boolean := False;
      Via     : Size := 0;
   end record;
   type Decisions is array (Vertex_Id range <>) of Decision;

   function Valid (G : Graph) return Boolean
   is (Well_Formed (G)
       and then (for all E in 1 .. G.Edges =>
                   Edge_At (G, E).Source <= G.Vertices
                   and Edge_At (G, E).Target <= G.Vertices))
   with Ghost;

   --  Every indirect rebuild names an actual edge to a rebuild. Conversely
   --  every dependency of a reused vertex must itself be reusable.
   function Correct
     (G : Graph; V : Vertex_Id; Seed : Boolean; D : Decision; Plan : Decisions)
      return Boolean
   is (if Seed
       then D.Rebuild and D.Via = 0
       elsif D.Rebuild
       then
         D.Via in 1 .. G.Edges
         and then Edge_At (G, D.Via).Source = V
         and then Plan (Edge_At (G, D.Via).Target).Rebuild
       else
         D.Via = 0
         and then (for all E in 1 .. G.Edges =>
                     (if Edge_At (G, E).Source = V
                      then not Plan (Edge_At (G, E).Target).Rebuild)))
   with
     Ghost,
     Pre => Valid (G) and Plan'First = 1 and Plan'Length = G.Vertices;

   function Is_Plan
     (G : Graph; Changed : Seeds; Plan : Decisions) return Boolean
   is (for all V in 1 .. G.Vertices =>
         Correct (G, V, Changed (V), Plan (V), Plan))
   with
     Ghost,
     Pre =>
       Valid (G)
       and Changed'First = 1
       and Changed'Length = G.Vertices
       and Plan'First = 1
       and Plan'Length = G.Vertices;

   --  Process Order, skipping entries for which Rebuild is false. If Used
   --  is positive the graph is cyclic and no partial plan may be executed.
   procedure Schedule
     (G       : Graph;
      Changed : Seeds;
      Work    : in out Workspace;
      Order   : out Vertex_Order;
      Plan    : out Decisions;
      Cycle   : in out Edge_Path;
      Used    : out Size)
   with
     Pre  =>
       Valid (G)
       and Work.Vertices = G.Vertices
       and Changed'First = 1
       and Changed'Length = G.Vertices
       and Order'First = 1
       and Order'Length = G.Vertices
       and Plan'First = 1
       and Plan'Length = G.Vertices
       and Cycle'First = 1
       and Cycle'Length = G.Vertices,
     Post =>
       Used <= G.Vertices
       and then (if Used = 0
                 then
                   Is_Dependency_Order (G, Order)
                   and Is_Plan (G, Changed, Plan)
                 else Is_Closed_Walk (G, Cycle (1 .. Used)));

   procedure Explain
     (G       : Graph;
      Changed : Seeds;
      Order   : Vertex_Order;
      Plan    : Decisions;
      Source  : Vertex_Id;
      Path    : in out Edge_Path;
      Used    : out Size;
      Root    : out Vertex_Id)
   with
     Pre  =>
       (Valid (G)
        and Changed'First = 1
        and Changed'Length = G.Vertices
        and Plan'First = 1
        and Plan'Length = G.Vertices
        and Path'First = 1
        and Path'Length = G.Vertices
        and Source <= G.Vertices)
       and then Is_Dependency_Order (G, Order)
       and then Is_Plan (G, Changed, Plan)
       and then Plan (Source).Rebuild,
     Post =>
       Used < G.Vertices
       and then Root <= G.Vertices
       and then Changed (Root)
       and then Is_Walk (G, Path (1 .. Used), Source, Root);

   --  Converse of Explain, including the empty walk from a seed to itself.
   procedure Reaches_Seed
     (G            : Graph;
      Changed      : Seeds;
      Plan         : Decisions;
      Source, Root : Vertex_Id;
      Walk         : Edge_Path)
   with
     Ghost,
     Pre  =>
       (Valid (G)
        and Changed'First = 1
        and Changed'Length = G.Vertices
        and Plan'First = 1
        and Plan'Length = G.Vertices
        and Source <= G.Vertices
        and Root <= G.Vertices)
       and then Is_Plan (G, Changed, Plan)
       and then Changed (Root)
       and then Is_Walk (G, Walk, Source, Root),
     Post => Plan (Source).Rebuild;

   --  Result IDs stand for exact values, including any observable effects
   --  consumed downstream. Local determinism is required only when inputs
   --  match. A changed vertex can have an arbitrary old result.
   type Results is array (Vertex_Id range <>) of Natural with Ghost;
   function Same_Dependencies
     (G : Graph; V : Vertex_Id; A, B : Results) return Boolean
   is (for all E in 1 .. G.Edges =>
         (if Edge_At (G, E).Source = V
          then A (Edge_At (G, E).Target) = B (Edge_At (G, E).Target)))
   with
     Ghost,
     Pre =>
       Valid (G)
       and A'First = 1
       and A'Length = G.Vertices
       and B'First = 1
       and B'Length = G.Vertices;

   procedure Equivalent_To_Clean
     (G                            : Graph;
      Changed                      : Seeds;
      Order                        : Vertex_Order;
      Plan                         : Decisions;
      Previous, Incremental, Clean : Results)
   with
     Ghost,
     Pre  =>
       (Valid (G)
        and Changed'First = 1
        and Changed'Length = G.Vertices
        and Plan'First = 1
        and Plan'Length = G.Vertices
        and Previous'First = 1
        and Previous'Length = G.Vertices
        and Incremental'First = 1
        and Incremental'Length = G.Vertices
        and Clean'First = 1
        and Clean'Length = G.Vertices)
       and then Is_Dependency_Order (G, Order)
       and then Is_Plan (G, Changed, Plan)
       and then (for all V in 1 .. G.Vertices =>
                   (if not Changed (V)
                      and Same_Dependencies (G, V, Previous, Clean)
                    then Previous (V) = Clean (V)))
       and then (for all V in 1 .. G.Vertices =>
                   (if Plan (V).Rebuild
                    then
                      (if Same_Dependencies (G, V, Incremental, Clean)
                       then Incremental (V) = Clean (V))
                    else Incremental (V) = Previous (V))),
     Post => Incremental = Clean;
end Impact_Plans;
