# Directed graphs

An independent Ada 2022/SPARK library for strongly connected components,
topological sorting, reverse reachability, and unweighted shortest paths.
The library has no runtime dependencies outside Ada.
Clients map their vertex names to integers in `1 .. Vertices`. Parallel
edges, self-loops, isolated vertices and the empty graph are supported.
`Build` takes a one-based edge array and preserves its indices as edge IDs.

An edge from `U` to `V` represents “`U` depends on `V`” in a dependency
graph. `Strong_Components` assigns dense component IDs in dependency-first
order. An edge to a different component always points to a lower ID.
`Find_Impact` marks the changed vertex and every vertex with a directed walk
to it. A dependency model can supply edges from Ada units, build targets, or
any other domain.

```ada
with Directed_Graphs; use Directed_Graphs;

procedure Example is
   --  App (1) depends on A (2). A and B (3) depend on each other.
   --  B also depends on C (4).
   Input   : constant Edge_Array := [(1, 2), (2, 3), (3, 2), (3, 4)];
   G       : Graph (4, Input'Length);
   Work    : Workspace (G.Vertices);
   Groups  : Components (G.Vertices);
   Impacted : Impact (G.Vertices);
   Path    : Edge_Path (1 .. G.Vertices - 1) := (others => 1);
   Used    : Size;
begin
   Build (G, Input);
   Strong_Components (G, Work, Groups);
   pragma Assert (Component_Of (Groups, 2) = Component_Of (Groups, 3));
   pragma Assert (Component_Of (Groups, 4) < Component_Of (Groups, 3));

   Find_Impact (G, Changed => 3, Work => Work, Result => Impacted);
   pragma Assert (Affected (Impacted, 1));
   Write_Impact_Walk (G, Changed => 3, Source => 1, Result => Impacted,
                      Path => Path, Used => Used);
   pragma Assert (Path (1 .. Used) = [1, 2]);
end Example;
```

A walk is a sequence of original edge IDs. The two component witness
operations produce walks to and from the shared representative. The walk
toward a representative uses the prefix `Path (1 .. Used)`. The walk from
a representative uses the suffix `Path (Path'Last - Used + 1 .. Path'Last)`.
Each operation needs a one-based buffer with space for `Vertices - 1` edges.
A walk from a vertex to itself can be empty.

`Find_Shortest_Paths` computes distances from a source in the direction of
the original edges. `Distance` returns the minimum edge count or `No_Path`
for an unreachable vertex. `Write_Shortest_Walk` writes a witness into the
suffix of a caller-owned buffer. Source-to-source has distance zero.

`Topological_Sort` returns a vertex order with dependencies before their
users when the graph is acyclic. If a cycle exists, the cycle buffer prefix
`Cycle (1 .. Used)` contains a nonempty closed walk. Supply a one-based order
array of length `Vertices` and a one-based cycle buffer with at least that
many slots. `Used = 0` indicates that the order is valid.

## Algorithms and contracts

The graph stores both directions of adjacency. Component decomposition uses
iterative Kosaraju. A reverse DFS assigns finish slots and records parent
edges within each subtree. A forward breadth-first traversal starts at the
highest unassigned finish slot. The proof shows that it stays in that
vertex's reverse-DFS subtree. Its traversal tree proves reachability from
the representative, and within that group the reverse-DFS parent edges
prove reachability back to the representative.

Every edge respects component order. `Walk_Component_Order` lifts this fact
to any valid walk. Therefore two vertices can reach each other exactly when
they have the same component ID. For impact, the result contains a ranked
witness tree toward the changed vertex. `Write_Impact_Walk` constructs a valid
walk from any reported vertex, and `Walk_Reaches_Change` proves that any
valid walk to the changed vertex implies membership.

Shortest paths use the same breadth-first traversal. The queue visits
vertices by distance. Each stored parent accounts for one edge, and every
edge out of a reachable vertex leads to a distance at most one greater.
`Walk_Bounds_Distance` proves that the resulting distance is a lower bound
on the length of every walk from the source. The extracted witness attains
that bound.

Topological sorting reuses the reverse DFS. It emits vertices in descending
finish order when every edge respects that order. For a violating edge
`U -> V`, the proof puts `V` in `U`'s reverse-DFS subtree. Following the
parent edges leads from `V` back to `U`, yielding the cycle witness.

In the normal build, graph construction, components, topological sorting,
impact, and shortest paths take linear time in the number of vertices and
edges. Witness extraction takes time proportional to the returned walk.
All graph-sized storage lives in caller objects. Reuse a workspace across
calls on graphs of the same vertex count. Separate concurrent calls use
separate workspaces and results.

## Build and verify

Run `make build`, `make test`, `make test-contracts`, `make flow` and
`make prove`. Build clients that call ghost functions in executable assertions
with `-XMODE=contracts` so that the library and client both include ghost code.

The tests use an independent Floyd–Warshall oracle, exhaust
all directed graphs on up to four vertices, and exercise a 200,000-vertex
chain and cycle. The assertion-enabled run exhausts up to three vertices.
