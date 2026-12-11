package body Impact_Plans
  with SPARK_Mode
is
   function Choose
     (G : Graph; V : Vertex_Id; Seed : Boolean; Plan : Decisions)
      return Decision
   with
     Pre  => Valid (G) and Plan'First = 1 and Plan'Length = G.Vertices,
     Post => Correct (G, V, Seed, Choose'Result, Plan)
   is
   begin
      if Seed then
         return (True, 0);
      end if;
      for E in 1 .. G.Edges loop
         if Edge_At (G, E).Source = V
           and then Plan (Edge_At (G, E).Target).Rebuild
         then
            return (True, E);
         end if;
         pragma
           Loop_Invariant
             (for all J in 1 .. E =>
                (if Edge_At (G, J).Source = V
                 then not Plan (Edge_At (G, J).Target).Rebuild));
      end loop;
      return (False, 0);
   end Choose;

   function Position (Order : Vertex_Order; V : Vertex_Id) return Vertex_Id
   with
     Ghost,
     Pre  => Contains_Vertex (Order, V),
     Post =>
       Position'Result in Order'Range and then Order (Position'Result) = V
   is
   begin
      for I in Order'Range loop
         if Order (I) = V then
            return I;
         end if;
         pragma
           Loop_Invariant (for all J in Order'First .. I => Order (J) /= V);
      end loop;
      raise Program_Error;
   end Position;

   procedure Check_All
     (G : Graph; Changed : Seeds; Order : Vertex_Order; Plan : Decisions)
   with
     Ghost,
     Pre  =>
       (Valid (G)
        and Changed'First = 1
        and Changed'Length = G.Vertices
        and Plan'First = 1
        and Plan'Length = G.Vertices)
       and then Is_Dependency_Order (G, Order)
       and then (for all J in Order'Range =>
                   Correct
                     (G,
                      Order (J),
                      Changed (Order (J)),
                      Plan (Order (J)),
                      Plan)),
     Post => Is_Plan (G, Changed, Plan)
   is
   begin
      for V in 1 .. G.Vertices loop
         pragma Assert (Order (Position (Order, V)) = V);
         pragma
           Loop_Invariant
             (for all U in 1 .. V =>
                Correct (G, U, Changed (U), Plan (U), Plan));
      end loop;
   end Check_All;

   procedure Schedule
     (G       : Graph;
      Changed : Seeds;
      Work    : in out Workspace;
      Order   : out Vertex_Order;
      Plan    : out Decisions;
      Cycle   : in out Edge_Path;
      Used    : out Size) is
   begin
      Topological_Sort (G, Work, Order, Cycle, Used);
      Plan := (others => <>);
      if Used /= 0 then
         return;
      end if;
      for I in Order'Range loop
         declare
            V : constant Vertex_Id := Order (I);
         begin
            Plan (V) := Choose (G, V, Changed (V), Plan);
         end;
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Correct
                  (G, Order (J), Changed (Order (J)), Plan (Order (J)), Plan));
      end loop;
      Check_All (G, Changed, Order, Plan);
   end Schedule;

   procedure Explain
     (G       : Graph;
      Changed : Seeds;
      Order   : Vertex_Order;
      Plan    : Decisions;
      Source  : Vertex_Id;
      Path    : in out Edge_Path;
      Used    : out Size;
      Root    : out Vertex_Id) is
   begin
      Root := Source;
      Used := 0;
      while not Changed (Root) loop
         pragma
           Loop_Invariant (Root <= G.Vertices and then Plan (Root).Rebuild);
         pragma Loop_Invariant (Used <= G.Vertices - Position (Order, Root));
         pragma Loop_Invariant (Is_Walk (G, Path (1 .. Used), Source, Root));
         pragma Loop_Variant (Decreases => Position (Order, Root));
         declare
            E    : constant Edge_Id := Plan (Root).Via;
            Next : constant Vertex_Id := Edge_At (G, E).Target;
         begin
            pragma
              Assert (Order (Position (Order, Root)) = Edge_At (G, E).Source);
            pragma Assert (Position (Order, Next) < Position (Order, Root));
            Used := Used + 1;
            Path (Used) := E;
            Root := Next;
         end;
      end loop;
   end Explain;

   procedure Reaches_Seed
     (G            : Graph;
      Changed      : Seeds;
      Plan         : Decisions;
      Source, Root : Vertex_Id;
      Walk         : Edge_Path) is
   begin
      if Walk'Length /= 0 then
         for K in reverse Walk'Range loop
            pragma
              Loop_Invariant (Plan (Edge_At (G, Walk (K)).Target).Rebuild);
            pragma Assert (Plan (Edge_At (G, Walk (K)).Source).Rebuild);
         end loop;
      end if;
   end Reaches_Seed;

   procedure Equivalent_To_Clean
     (G                            : Graph;
      Changed                      : Seeds;
      Order                        : Vertex_Order;
      Plan                         : Decisions;
      Previous, Incremental, Clean : Results) is
   begin
      for I in Order'Range loop
         declare
            V : constant Vertex_Id := Order (I);
         begin
            for E in 1 .. G.Edges loop
               if Edge_At (G, E).Source = V then
                  pragma Assert (Position (Order, Edge_At (G, E).Target) < I);
               end if;
               pragma
                 Loop_Invariant
                   (for all J in 1 .. E =>
                      (if Edge_At (G, J).Source = V
                       then
                         Incremental (Edge_At (G, J).Target)
                         = Clean (Edge_At (G, J).Target)
                         and (if not Plan (V).Rebuild
                              then
                                Previous (Edge_At (G, J).Target)
                                = Clean (Edge_At (G, J).Target))));
            end loop;
            pragma Assert (Same_Dependencies (G, V, Incremental, Clean));
            pragma
              Assert
                (if not Plan (V).Rebuild
                   then Same_Dependencies (G, V, Previous, Clean));
            pragma Assert (Incremental (V) = Clean (V));
         end;
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Incremental (Order (J)) = Clean (Order (J)));
      end loop;
      for V in 1 .. G.Vertices loop
         pragma Assert (Order (Position (Order, V)) = V);
         pragma
           Loop_Invariant (for all U in 1 .. V => Incremental (U) = Clean (U));
      end loop;
   end Equivalent_To_Clean;
end Impact_Plans;
