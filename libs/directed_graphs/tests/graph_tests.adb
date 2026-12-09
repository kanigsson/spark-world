with Ada.Command_Line;
with Ada.Numerics.Discrete_Random;
with Directed_Graphs;
with Test_Checks;

procedure Graph_Tests is
   use Directed_Graphs;
   use Test_Checks;

   Small : constant Boolean :=
     Ada.Command_Line.Argument_Count /= 0
     and then Ada.Command_Line.Argument (1) = "--small";

   function Follows
     (G : Graph; Walk : Edge_Path; Source, Target : Vertex_Id) return Boolean
   is
      Current : Vertex_Id := Source;
   begin
      for Id of Walk loop
         if Id > G.Edges or else Edge_At (G, Id).Source /= Current then
            return False;
         end if;
         Current := Edge_At (G, Id).Target;
      end loop;
      return Current = Target;
   end Follows;

   procedure Compare_With_Closure (N : Size; Input : Edge_Array) is
      type Matrix is array (Vertex_Id range <>, Vertex_Id range <>) of Size;

      G        : Graph (N, Input'Length);
      Work     : Workspace (N);
      Result   : Components (N);
      Impacted : Impact (N);
      Shortest : Shortest_Paths (N);
      Length   : Matrix (1 .. N, 1 .. N) := (others => (others => N));
      Order    : Vertex_Order (1 .. N);
      Cycle    : Edge_Path (1 .. N) := (others => 1);
      Path     : Edge_Path (1 .. Size'Max (N, 1) - 1) := (others => 1);
      Used     : Size;
      Count    : Size := 0;
   begin
      for V in 1 .. N loop
         Length (V, V) := 0;
      end loop;
      for E of Input loop
         if E.Source /= E.Target then
            Length (E.Source, E.Target) := 1;
         end if;
      end loop;
      for K in 1 .. N loop
         for U in 1 .. N loop
            for V in 1 .. N loop
               Length (U, V) :=
                 Size'Min (Length (U, V), Length (U, K) + Length (K, V));
            end loop;
         end loop;
      end loop;

      Build (G, Input);
      Strong_Components (G, Work, Result);
      Topological_Sort (G, Work, Order, Cycle, Used);
      Check
        ((Used /= 0)
         = (for some E of Input => Length (E.Target, E.Source) < N),
         "topological sort cycle detection");
      if Used = 0 then
         declare
            Position : array (1 .. N) of Size := (others => 0);
         begin
            for K in Order'Range loop
               Check
                 (Order (K) <= N and then Position (Order (K)) = 0,
                  "topological order permutation");
               Position (Order (K)) := K;
            end loop;
            for E of Input loop
               Check
                 (Position (E.Target) < Position (E.Source),
                  "dependencies precede users");
            end loop;
         end;
      else
         declare
            Root : constant Vertex_Id := Edge_At (G, Cycle (1)).Source;
         begin
            Check
              (Used <= N and then Follows (G, Cycle (1 .. Used), Root, Root),
               "directed cycle witness");
         end;
      end if;

      for E in Input'Range loop
         Check (Edge_At (G, E) = Input (E), "edge identity");
         Check
           (Component_Of (Result, Input (E).Source)
            >= Component_Of (Result, Input (E).Target),
            "dependency order");
      end loop;
      for V in 1 .. N loop
         if (for all U in 1 .. V - 1 =>
               (Length (U, V) = N or Length (V, U) = N))
         then
            Count := Count + 1;
         end if;
         declare
            Root : constant Vertex_Id := Representative (Result, V);
         begin
            Check
              (Component_Of (Result, Root) = Component_Of (Result, V),
               "representative");
            Write_Walk_To_Representative (G, Result, V, Path, Used);
            Check
              (Follows (G, Path (1 .. Used), V, Root),
               "walk to representative");
            Write_Walk_From_Representative (G, Result, V, Path, Used);
            Check
              (Follows (G, Path (Path'Last - Used + 1 .. Path'Last), Root, V),
               "walk from representative");
         end;
         Find_Impact (G, V, Work, Impacted);
         Find_Shortest_Paths (G, V, Work, Shortest);
         for U in 1 .. N loop
            Check
              ((Component_Of (Result, U) = Component_Of (Result, V))
               = (Length (U, V) < N and Length (V, U) < N),
               "mutual reachability");
            Check
              (Affected (Impacted, U) = (Length (U, V) < N),
               "impact completeness");
            Check
              (Distance (Shortest, U)
               = (if Length (V, U) = N then No_Path else Length (V, U)),
               "shortest distance");
            if Distance (Shortest, U) /= No_Path then
               Write_Shortest_Walk (G, V, U, Shortest, Path, Used);
               Check
                 (Used = Length (V, U)
                  and then Follows
                             (G,
                              Path (Path'Last - Used + 1 .. Path'Last),
                              V,
                              U),
                  "shortest walk");
            end if;
            if Affected (Impacted, U) then
               Write_Impact_Walk (G, V, U, Impacted, Path, Used);
               Check (Follows (G, Path (1 .. Used), U, V), "impact witness");
            end if;
         end loop;
      end loop;
      Check (Count = Number_Of_Components (Result), "component count");
   end Compare_With_Closure;

   procedure Enumerate (N : Vertex_Id) is
      Input : Edge_Array (1 .. N * N);
      Used  : Size;
      Bits  : Natural;
   begin
      for Mask in 0 .. 2**(N * N) - 1 loop
         Used := 0;
         Bits := Mask;
         for U in 1 .. N loop
            for V in 1 .. N loop
               if Bits mod 2 = 1 then
                  Used := Used + 1;
                  Input (Used) := (U, V);
               end if;
               Bits := Bits / 2;
            end loop;
         end loop;
         Compare_With_Closure (N, Input (1 .. Used));
      end loop;
   end Enumerate;

   procedure Random_Graphs is
      N     : constant Vertex_Id := 24;
      subtype Test_Vertex is Vertex_Id range 1 .. N;
      package Random_Vertex is new Ada.Numerics.Discrete_Random (Test_Vertex);
      Gen   : Random_Vertex.Generator;
      Input : Edge_Array (1 .. 100);
   begin
      Random_Vertex.Reset (Gen, 121_697);
      for Run in 1 .. 60 loop
         for E of Input loop
            E := (Random_Vertex.Random (Gen), Random_Vertex.Random (Gen));
         end loop;
         Compare_With_Closure (N, Input (1 .. Run + 12));
      end loop;
   end Random_Graphs;

   procedure Deep_Graphs is
      N : constant Size := 200_000;
      type Graph_Access is access Graph;
      type Workspace_Access is access Workspace;
      type Components_Access is access Components;
      type Impact_Access is access Impact;
      type Shortest_Access is access Shortest_Paths;
      type Edges_Access is access Edge_Array;
      type Path_Access is access Edge_Path;
      type Order_Access is access Vertex_Order;

      Edges      : constant Edges_Access := new Edge_Array (1 .. N);
      Chain      : constant Graph_Access := new Graph (N, N - 1);
      Cycle      : constant Graph_Access := new Graph (N, N);
      Work       : constant Workspace_Access := new Workspace (N);
      Result     : constant Components_Access := new Components (N);
      Impacts    : constant Impact_Access := new Impact (N);
      Paths      : constant Shortest_Access := new Shortest_Paths (N);
      Path       : constant Path_Access := new Edge_Path'(1 .. N - 1 => 1);
      Cycle_Path : constant Path_Access := new Edge_Path'(1 .. N => 1);
      Order      : constant Order_Access := new Vertex_Order (1 .. N);
      Used       : Size;
   begin
      for V in 1 .. N - 1 loop
         Edges (V) := (V, V + 1);
      end loop;
      Edges (N) := (N, 1);
      Build (Chain.all, Edges (1 .. N - 1));
      Strong_Components (Chain.all, Work.all, Result.all);
      Check
        (Number_Of_Components (Result.all) = N, "deep chain component count");
      for V in 1 .. N loop
         Check
           (Component_Of (Result.all, V) = N - V + 1,
            "deep chain dependency order");
      end loop;

      Topological_Sort (Chain.all, Work.all, Order.all, Cycle_Path.all, Used);
      Check
        (Used = 0 and then (for all K in 1 .. N => Order (K) = N - K + 1),
         "deep chain topological order");

      Find_Impact (Chain.all, N, Work.all, Impacts.all);
      Write_Impact_Walk (Chain.all, N, 1, Impacts.all, Path.all, Used);
      Check
        (Used = N - 1 and then Follows (Chain.all, Path (1 .. Used), 1, N),
         "full-length chain witness");

      Find_Shortest_Paths (Chain.all, 1, Work.all, Paths.all);
      Write_Shortest_Walk (Chain.all, 1, N, Paths.all, Path.all, Used);
      Check
        (Used = N - 1 and then Follows (Chain.all, Path (1 .. Used), 1, N),
         "deep shortest walk");

      Build (Cycle.all, Edges.all);
      Topological_Sort (Cycle.all, Work.all, Order.all, Cycle_Path.all, Used);
      declare
         Root : constant Vertex_Id :=
           Edge_At (Cycle.all, Cycle_Path (1)).Source;
      begin
         Check
           (Used = N
            and then Follows (Cycle.all, Cycle_Path (1 .. Used), Root, Root),
            "full-length cycle witness");
      end;
      Strong_Components (Cycle.all, Work.all, Result.all);
      Check
        (Number_Of_Components (Result.all) = 1, "deep cycle component count");
   end Deep_Graphs;
begin
   Start ("directed graphs", Stop_On_Fail => True);
   if Ada.Command_Line.Argument_Count /= 0
     and then Ada.Command_Line.Argument (1) = "--deep"
   then
      Deep_Graphs;
   else
      Compare_With_Closure (0, []);
      Compare_With_Closure (5, []);
      --  1 depends on 2; 2 and 3 are mutually dependent; 3 depends on 4.
      --  The duplicate edge and self-loop leave the fifth unit isolated.
      Compare_With_Closure
        (5, [(1, 2), (2, 3), (3, 2), (3, 4), (2, 3), (4, 4)]);
      for N in 1 .. (if Small then 3 else 4) loop
         Enumerate (N);
      end loop;
      if not Small then
         Random_Graphs;
         Deep_Graphs;
      end if;
   end if;
   Report;
end Graph_Tests;
