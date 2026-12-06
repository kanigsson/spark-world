package body VCDIFF.Matching
  with SPARK_Mode
is
   function Probe
     (Source, Target : String;
      SA             : Suffixes.Arrays.Positions;
      Last, Width    : Positive) return Match
   with
     Pre  =>
       Image_OK (Source)
       and then Source'First = 1
       and then Image_OK (Target)
       and then Last in Target'Range
       and then SA'First = 1
       and then (SA'Length = 0 or SA'Length = Source'Length)
       and then Width in Anchor .. Last - Target'First + 1
       and then (for all P of SA => P in Source'Range),
     Post =>
       (if Probe'Result.Length /= 0
        then
          Probe'Result.Length in Width .. Last - Target'First + 1
          and then Probe'Result.Offset <= Source'Length - Probe'Result.Length
          and then Source
                     (1
                      + Probe'Result.Offset
                      .. Probe'Result.Offset + Probe'Result.Length)
                   = Target (Last - Probe'Result.Length + 1 .. Last))
   is
      Lo : Positive := 1;
      Hi : Natural := SA'Length;
   begin
      declare
         Key : String renames Target (Last - Width + 1 .. Last);
      begin
         while Lo <= Hi loop
            pragma Loop_Invariant (Hi <= SA'Length);
            pragma Loop_Variant (Decreases => Hi - Lo);
            declare
               Mid    : constant Positive := Lo + (Hi - Lo) / 2;
               P      : constant Positive := SA (Mid);
               E      : constant Natural :=
                 Natural'Min (Source'Last, P + Width - 1);
               Prefix : String renames Source (P .. E);
            begin
               if Prefix < Key then
                  Lo := Mid + 1;
               elsif Prefix > Key then
                  Hi := Mid - 1;
               else
                  declare
                     N : Positive := Width;
                  begin
                     while N < E
                       and then Last - N >= Target'First
                       and then Source (E - N) = Target (Last - N)
                     loop
                        pragma
                          Loop_Invariant
                            (N in Width .. E and N <= Last - Target'First + 1);
                        pragma
                          Loop_Invariant
                            (Source (E - N + 1 .. E)
                               = Target (Last - N + 1 .. Last));
                        pragma Loop_Variant (Increases => N);
                        N := N + 1;
                     end loop;
                     return (N, E - N);
                  end;
               end if;
            end;
         end loop;
      end;
      return (0, 0);
   end Probe;

   function Ending_At
     (Source, Target : String; SA : Suffixes.Arrays.Positions; Last : Positive)
      return Match
   is
      Limit : constant Natural :=
        Natural'Min (Source'Length, Last - Target'First + 1);
      Best  : Match;
      Width : Positive := Anchor;
   begin
      while Width <= Limit loop
         pragma Loop_Invariant (Width >= Anchor);
         pragma
           Loop_Invariant
             (Best.Length = 0
                or else (Best.Length in Anchor .. Last - Target'First + 1
                         and then Best.Offset <= Source'Length - Best.Length
                         and then Source
                                    (Best.Offset
                                     + 1
                                     .. Best.Offset + Best.Length)
                                  = Target (Last - Best.Length + 1 .. Last)));
         pragma Loop_Variant (Increases => Width);
         declare
            Candidate : constant Match :=
              Probe (Source, Target, SA, Last, Width);
         begin
            exit when Candidate.Length = 0;
            Best := Candidate;
            exit when Best.Length >= Limit;
            --  An anchor can have many occurrences. Probe a longer suffix
            --  before accepting a short copy from a repetitive dictionary.
            Width := Natural'Min (Limit, 2 * Best.Length);
         end;
      end loop;
      return Best;
   end Ending_At;
end VCDIFF.Matching;
