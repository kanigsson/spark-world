package body BWT_Induced.Suffixes.Kasai
  with SPARK_Mode
is
   procedure Symmetric
     (S : String; Stops : Boundaries; A, B : Positive; H : Natural) is
   begin
      if H > 0 then
         Symmetric (S, Stops, A, B, H - 1);
      end if;
   end Symmetric;

   procedure Shorten
     (S : String; Stops : Boundaries; A, B : Positive; H, K : Natural)
   with
     Pre                =>
       Supported (S, Stops)
       and then A in S'Range
       and then B in S'Range
       and then Common (S, Stops, A, B, H)
       and then K <= H,
     Post               => Common (S, Stops, A, B, K),
     Subprogram_Variant => (Decreases => H)
   is
   begin
      if K < H then
         Shorten (S, Stops, A, B, H - 1, K);
      end if;
   end Shorten;

   procedure Drop_First
     (S : String; Stops : Boundaries; A, B : Positive; H : Natural)
   with
     Pre                =>
       Supported (S, Stops)
       and then A in S'Range
       and then B in S'Range
       and then A < S'Last
       and then B < S'Last
       and then H < S'Length
       and then Common (S, Stops, A, B, H + 1),
     Post               => Common (S, Stops, A + 1, B + 1, H),
     Subprogram_Variant => (Decreases => H)
   is
   begin
      if H > 0 then
         Drop_First (S, Stops, A, B, H - 1);
      end if;
   end Drop_First;

   procedure Prepend
     (S : String; Stops : Boundaries; A, B : Positive; H : Natural)
   with
     Pre                =>
       Supported (S, Stops)
       and then A in S'Range
       and then B in S'Range
       and then A < S'Last
       and then B < S'Last
       and then Common (S, Stops, A, B, 1)
       and then Common (S, Stops, A + 1, B + 1, H),
     Post               => Common (S, Stops, A, B, H + 1),
     Subprogram_Variant => (Decreases => H)
   is
   begin
      if H > 0 then
         Prepend (S, Stops, A, B, H - 1);
      end if;
   end Prepend;

   procedure Next_Exact
     (S : String; Stops : Boundaries; A, B, Length : Positive) is
   begin
      Drop_First (S, Stops, A, B, Length - 1);
      if Common (S, Stops, A + 1, B + 1, Length) then
         Shorten (S, Stops, A, B, Length, 1);
         Prepend (S, Stops, A, B, Length);
      end if;
   end Next_Exact;

   --  Distinct suffixes cannot agree on an end marker. Equal keys following
   --  a common prefix therefore extend that prefix by one data byte.
   procedure Extend
     (S : String; Stops : Boundaries; A, B : Positive; H : Natural)
   with
     Pre  =>
       Supported (S, Stops)
       and then A in S'Range
       and then B in S'Range
       and then A /= B
       and then Common (S, Stops, A, B, H)
       and then Key (S, Stops, A + H) = Key (S, Stops, B + H),
     Post => Common (S, Stops, A, B, H + 1)
   is
   begin
      pragma Assert (A + H in S'Range and then B + H in S'Range);
      pragma
        Assert
          (not Is_Stop (Stops, A + H) and then not Is_Stop (Stops, B + H));
   end Extend;

   procedure Strict (S : String; Stops : Boundaries; A, B : Positive)
   with
     Pre  =>
       Supported (S, Stops)
       and then A in S'Range
       and then B in S'Range
       and then A /= B
       and then Before (S, Stops, A, B),
     Post => not Before (S, Stops, B, A)
   is
   begin
      if Before (S, Stops, B, A) then
         for H in 0 .. S'Last - Positive'Max (A, B) + 1 loop
            pragma Loop_Invariant (Common (S, Stops, A, B, H));
            Symmetric (S, Stops, A, B, H);
            pragma Assert (Key (S, Stops, A + H) = Key (S, Stops, B + H));
            Extend (S, Stops, A, B, H);
         end loop;
      end if;
   end Strict;

   procedure Shift (S : String; Stops : Boundaries; A, B : Positive)
   with
     Pre  =>
       Supported (S, Stops)
       and then A in S'Range
       and then B in S'Range
       and then A < S'Last
       and then B < S'Last
       and then Before (S, Stops, A, B)
       and then Common (S, Stops, A, B, 1),
     Post => Before (S, Stops, A + 1, B + 1)
   is
   begin
      for H in 0 .. S'Last - Positive'Max (A, B) loop
         if Common (S, Stops, A + 1, B + 1, H) then
            Prepend (S, Stops, A, B, H);
            pragma
              Assert (Key (S, Stops, A + 1 + H) <= Key (S, Stops, B + 1 + H));
         end if;
         pragma
           Loop_Invariant
             (for all K in 0 .. H =>
                (if Common (S, Stops, A + 1, B + 1, K)
                 then Key (S, Stops, A + 1 + K) <= Key (S, Stops, B + 1 + K)));
      end loop;
   end Shift;

   --  In lexicographic order, suffixes sharing H bytes occupy an interval.
   procedure Between
     (S : String; Stops : Boundaries; A, M, B : Positive; H : Natural)
   with
     Pre  =>
       Supported (S, Stops)
       and then A in S'Range
       and then B in S'Range
       and then M in S'Range
       and then A /= M
       and then M /= B
       and then Before (S, Stops, A, M)
       and then Before (S, Stops, M, B)
       and then Common (S, Stops, A, B, H),
     Post => Common (S, Stops, B, M, H)
   is
   begin
      for K in 0 .. H - 1 loop
         pragma
           Loop_Invariant
             (Common (S, Stops, A, M, K) and then Common (S, Stops, M, B, K));
         Shorten (S, Stops, A, B, H, K + 1);
         pragma Assert (Key (S, Stops, A + K) = Key (S, Stops, B + K));
         pragma Assert (Key (S, Stops, A + K) <= Key (S, Stops, M + K));
         pragma Assert (Key (S, Stops, M + K) <= Key (S, Stops, B + K));
         Extend (S, Stops, A, M, K);
         Extend (S, Stops, M, B, K);
      end loop;
      Symmetric (S, Stops, M, B, H);
   end Between;

   procedure Carry
     (S        : String;
      Stops    : Boundaries;
      SA, Rank : Positions;
      A, B     : Positive;
      H        : Positive)
   is
      X : constant Positive := A + 1;
      Y : constant Positive := B + 1;
   begin
      pragma Assert (Before (S, Stops, A, B));
      Shorten (S, Stops, A, B, H + 1, 1);
      Shift (S, Stops, A, B);
      Strict (S, Stops, X, Y);
      if Rank (Y) < Rank (X) then
         pragma Assert (Before (S, Stops, Y, X));
      end if;
      pragma Assert (Rank (X) < Rank (Y));
      Drop_First (S, Stops, A, B, H);
      Symmetric (S, Stops, X, Y, H);
      if Rank (X) < Rank (Y) - 1 then
         declare
            M : constant Positive := SA (Rank (Y) - 1);
         begin
            Between (S, Stops, X, M, Y, H);
         end;
      end if;
   end Carry;
end BWT_Induced.Suffixes.Kasai;
