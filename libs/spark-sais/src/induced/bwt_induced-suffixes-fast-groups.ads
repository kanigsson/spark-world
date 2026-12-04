private package BWT_Induced.Suffixes.Fast.Groups
  with SPARK_Mode
is
   type Group is record
      First, Last : Positive;
   end record;
   type Group_List is array (Positive range <>) of Group;

   --  Each entry accounts for at least two rows. Groups are appended in
   --  decreasing row order, both initially and after a doubling round.
   function Descending (G : Group_List; Used, N : Natural) return Boolean
   is (N < BWT.Max_Length
       and then G'First = 1
       and then G'Last = N / 2
       and then Used <= G'Last
       and then (for all I in 1 .. Used =>
                   G (I)'Initialized
                   and then G (I).First < G (I).Last
                   and then G (I).Last <= N
                   and then 2 * I <= N - G (I).First + 1
                   and then (if I > 1
                             then
                               G (I - 1)'Initialized
                               and then G (I).Last < G (I - 1).First)))
   with Ghost, Relaxed_Initialization => G;

   procedure Disjoint (G : Group_List; Used, N : Natural)
   with
     Ghost,
     Relaxed_Initialization => G,
     Pre                    => Descending (G, Used, N),
     Post                   =>
       (for all I in 1 .. Used =>
          (for all J in I + 1 .. Used => G (J).Last < G (I).First));

   function Owners (G : Group_List; Used, N : Natural) return Slots
   with
     Ghost,
     Relaxed_Initialization => G,
     Pre                    => Descending (G, Used, N),
     Post                   =>
       Owners'Result'First = 1
       and then Owners'Result'Last = N
       and then (for all I in 1 .. N =>
                   Owners'Result (I) in 0 .. Used
                   and then (if Owners'Result (I) > 0
                             then
                               I
                               in G (Owners'Result (I)).First
                                .. G (Owners'Result (I)).Last))
       and then (for all H in 1 .. Used =>
                   (for all I in G (H).First .. G (H).Last =>
                      Owners'Result (I) = H));

   procedure Append
     (G : in out Group_List; Used : in out Natural; N, First, Last : Positive)
   with
     Inline,
     Relaxed_Initialization => G,
     Pre                    =>
       Descending (G, Used, N)
       and then First < Last
       and then Last <= N
       and then (Used = 0 or else Last < G (Used).First),
     Post                   =>
       Used = Used'Old + 1
       and then Descending (G, Used, N)
       and then G (Used) = (First, Last)
       and then (for all I in 1 .. Used'Old => G (I) = G'Old (I));
end BWT_Induced.Suffixes.Fast.Groups;
