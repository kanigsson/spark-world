with Pattern_Bytes.Runs;
with Pattern_Bytes; use Pattern_Bytes;

package body Spark_Regpat.Atoms
  with SPARK_Mode
is
   function Same_Text
     (S : String; L, R, Count : Natural; Ignore_Case : Boolean) return Boolean
   with
     Pre  => L <= S'Length - Count and R <= S'Length - Count,
     Post =>
       (Static =>
          Same_Text'Result
          = (for all I in 0 .. Count - 1 =>
               Fold (Byte (S, L + I), Ignore_Case)
               = Fold (Byte (S, R + I), Ignore_Case)))
   is
   begin
      for I in 0 .. Count - 1 loop
         if Fold (Byte (S, L + I), Ignore_Case)
           /= Fold (Byte (S, R + I), Ignore_Case)
         then
            return False;
         end if;
         pragma
           Loop_Invariant
             (for all J in 0 .. I =>
                Fold (Byte (S, L + J), Ignore_Case)
                = Fold (Byte (S, R + J), Ignore_Case));
      end loop;
      return True;
   end Same_Text;

   function Matches_Byte
     (P : Pattern_Matcher; A : Atom; C : Character) return Boolean
   is (case A.H.Op is
         when Literal   => Fold (C, Caseless (P.Flags)) = A.H.Arg,
         when Dot       => C /= ASCII.LF or (P.Flags and Single_Line) /= 0,
         when Class     => Codec.Member (P.Code, A.PC, A.H, C),
         when Digit     => C in '0' .. '9',
         when Not_Digit => C not in '0' .. '9',
         when Space     => Space (C),
         when Not_Space => not Space (C),
         when Word      => Word (C),
         when Not_Word  => not Word (C),
         when others    => False)
   with Inline;

   function Accepts
     (P : Pattern_Matcher; A : Atom; Data : String; W : Span; Pos : Natural)
      return Boolean
   is (case A.H.Op is
         when Literal .. Not_Word     =>
           Pos < W.Hi and then Matches_Byte (P, A, Byte (Data, Pos)),
         when Begin_Data              => Pos = 0,
         when End_Data                => Pos = Data'Length,
         when Begin_Line              =>
           Pos = 0
           or else ((P.Flags and Multiple_Lines) /= 0
                    and then Byte (Data, Pos - 1) = ASCII.LF),
         when End_Line                =>
           Pos = Data'Length
           or else ((P.Flags and Multiple_Lines) /= 0
                    and then Pos < W.Hi
                    and then Byte (Data, Pos) = ASCII.LF),
         when Boundary | Not_Boundary =>
           ((Pos > W.Lo and then Word (Byte (Data, Pos - 1)))
            /= (Pos < W.Hi and then Word (Byte (Data, Pos))))
           = (A.H.Op = Boundary),
         when Reference               =>
           A.Saved.Lo <= A.Saved.Hi
           and then A.Saved.Hi <= Data'Length
           and then Width (A) <= W.Hi - Pos
           and then Same_Text
                      (Data, A.Saved.Lo, Pos, Width (A), Caseless (P.Flags)),
         when others                  => False);

   --  The bounds of these two slices establish that each lookup is
   --  valid. A class occupies 32 consecutive bytes on the tape.
   subtype Class_Data is Tape (0 .. 31);

   function Included (Map : Class_Data; C : Character) return Boolean
   is (Codec.Test_Bit (Map (Character'Pos (C) / 8), C))
   with Inline;

   --  On long runs, exchange 256 bytes of local storage for a single
   --  indexed load per byte. Keep this frame off the short path.
   function Expanded_Count (Map : Class_Data; Block : String) return Natural
   with Post => Expanded_Count'Result <= Block'Length;
   pragma
     Postcondition
       (Static =>
          (for all I in 0 .. Expanded_Count'Result - 1 =>
             Included (Map, Byte (Block, I)))
          and then (Expanded_Count'Result = Block'Length
                    or else not Included
                                  (Map, Byte (Block, Expanded_Count'Result))));
   pragma No_Inline (Expanded_Count);

   function Expanded_Count (Map : Class_Data; Block : String) return Natural is
      type Expanded is array (Character) of Boolean;
      Members : constant Expanded := [for C in Character => Included (Map, C)];
   begin
      for J in Block'Range loop
         if not Members (Block (J)) then
            return J - Block'First;
         end if;
         pragma
           Loop_Invariant
             (Static =>
                (for all I in Block'First .. J => Included (Map, Block (I))));
      end loop;
      return Block'Length;
   end Expanded_Count;

   function Class_Count (Map : Class_Data; Block : String) return Natural
   with Inline, Post => Class_Count'Result <= Block'Length;
   pragma
     Postcondition
       (Static =>
          (for all I in 0 .. Class_Count'Result - 1 =>
             Included (Map, Byte (Block, I)))
          and then (Class_Count'Result = Block'Length
                    or else not Included
                                  (Map, Byte (Block, Class_Count'Result))));

   function Class_Count (Map : Class_Data; Block : String) return Natural is
      --  Only build the expanded table once the first 128 bytes
      --  actually match and the search window justifies the setup.
      Split : constant Natural :=
        (if Block'Length >= 1024 then 128 else Block'Length);
   begin
      for I in 0 .. Split - 1 loop
         if not Included (Map, Byte (Block, I)) then
            return I;
         end if;
         pragma
           Loop_Invariant
             (Static =>
                (for all J in 0 .. I => Included (Map, Byte (Block, J))));
      end loop;
      if Split = Block'Length then
         return Split;
      end if;
      return
        Split
        + Expanded_Count (Map, Block (Block'First + Split .. Block'Last));
   end Class_Count;

   function Byte_Count
     (P : Pattern_Matcher; A : Atom; Data : String; W : Span; Base : Natural)
      return Natural
   with
     Inline,
     Pre  => Within (Data, W, Base) and A.H.Op in Literal .. Not_Word,
     Post =>
       Byte_Count'Result <= Natural'Min (Limit (A, W, Base), W.Hi - Base);
   pragma
     Postcondition
       (Static =>
          (for all I in 0 .. Byte_Count'Result - 1 =>
             Accepts (P, A, Data, W, Base + I))
          and then (Byte_Count'Result = Limit (A, W, Base)
                    or else not Accepts
                                  (P, A, Data, W, Base + Byte_Count'Result)));

   function Byte_Count
     (P : Pattern_Matcher; A : Atom; Data : String; W : Span; Base : Natural)
      return Natural
   is
      Last : constant Natural := Natural'Min (Limit (A, W, Base), W.Hi - Base);
   begin
      --  Hoist the class header and the bound check out of long
      --  single-byte runs. Each iteration is just a bitmap lookup.
      if A.H.Op = Class and then A.PC + Cost (A.H) <= Natural (P.Size) then
         if Last = 0 then
            return 0;
         end if;
         declare
            First : constant Program_Size :=
              Program_Size (A.PC + Header_Size (A.H) + 1);
            Count : constant Natural :=
              Class_Count
                (P.Code (First .. First + 31),
                 Data (Data'First + Base .. Data'First + Base + (Last - 1)));

            --  Convert the bitmap result on the two slices back to
            --  instruction and subject coordinates.
            procedure Relate with Ghost => Static is
            begin
               for I in 0 .. Count - 1 loop
                  pragma
                    Assert
                      (Included
                         (P.Code (First .. First + 31),
                          Byte
                            (Data
                               (Data'First
                                + Base
                                .. Data'First + Base + (Last - 1)),
                             I)));
                  pragma
                    Assert
                      (Included
                         (P.Code (First .. First + 31),
                          Byte (Data, Base + I)));
                  pragma
                    Assert
                      (Codec.Bitmap
                         (P.Code, Natural (First), Byte (Data, Base + I)));
                  pragma
                    Loop_Invariant
                      (for all J in 0 .. I =>
                         Accepts (P, A, Data, W, Base + J));
               end loop;
            end Relate;
         begin
            Relate;
            return Count;
         end;
      end if;

      if A.H.Op = Dot then
         if (P.Flags and Single_Line) = 0 then
            return Runs.First (Data, Base, Base + Last, ASCII.LF) - Base;
         end if;
         return Last;
      elsif A.H.Op = Literal and then not Caseless (P.Flags) then
         return
           Runs.First (Data, Base, Base + Last, A.H.Arg, Equal => False)
           - Base;
      end if;
      for J in 0 .. Last - 1 loop
         if not Matches_Byte (P, A, Byte (Data, Base + J)) then
            return J;
         end if;
         pragma
           Loop_Invariant
             (Static =>
                (for all I in 0 .. J => Accepts (P, A, Data, W, Base + I)));
      end loop;
      return Last;
   end Byte_Count;

   function Greedy_Count
     (P : Pattern_Matcher; A : Atom; Data : String; W : Span; Base : Natural)
      return Natural
   is
      D   : constant Positive := Width (A);
      Max : constant Natural := Limit (A, W, Base);
      Pos : Natural := Base;
      N   : Natural := 0;
   begin
      if A.H.Op in Literal .. Not_Word then
         return Byte_Count (P, A, Data, W, Base);
      end if;

      while N < Max and then Accepts (P, A, Data, W, Pos) loop
         pragma Loop_Variant (Increases => N);
         pragma Loop_Invariant (Pos in Base .. W.Hi and then N < Max);
         pragma Loop_Invariant (Static => Wide (Pos) = Endpoint (Base, N, D));
         pragma
           Loop_Invariant
             (Static =>
                (for all I in 0 .. N - 1 =>
                   Endpoint (Base, I, D) <= Wide (W.Hi)
                   and then Accepts
                              (P,
                               A,
                               Data,
                               W,
                               Natural (Endpoint (Base, I, D)))));
         Pos := Pos + D;
         N := N + 1;
      end loop;
      return N;
   end Greedy_Count;

   function Choices
     (P : Pattern_Matcher; A : Atom; Data : String; W : Span; Base : Natural)
      return Progression
   is
      D  : constant Natural := Width (A);
      Lo : constant Natural := A.H.Repeat.Low;
   begin
      if D = 0 then
         if Lo = 0 or else Accepts (P, A, Data, W, Base) then
            return ((Base, Base), 1);
         end if;
      else
         declare
            N : constant Natural := Greedy_Count (P, A, Data, W, Base);
         begin
            if N >= Lo then
               return
                 ((Natural (Endpoint (Base, Lo, D)),
                   Natural (Endpoint (Base, N, D))),
                  D);
            end if;
         end;
      end if;
      return (None, 1);
   end Choices;
   function Endpoints
     (P : Pattern_Matcher; A : Atom; Data : String; W : Span; Base : Natural)
      return Progression
   is (if A.H.Repeat /= Once
       then Choices (P, A, Data, W, Base)
       elsif Accepts (P, A, Data, W, Base)
       then ((Base + Width (A), Base + Width (A)), 1)
       else (None, 1));

   --  These lemmas compare the same test in two different caller
   --  buffers. The captured byte ranges, flags and subject are fixed.
   procedure Same_Test
     (L, R : Pattern_Matcher; A : Atom; Data : String; W : Span; Pos : Natural)
   with
     Ghost => Static,
     Pre   => Compiler.Equivalent (L, R) and then Within (Data, W, Pos),
     Post  => Accepts (L, A, Data, W, Pos) = Accepts (R, A, Data, W, Pos)
   is
   begin
      if Pos < W.Hi then
         Codec.Lemma_Member (L.Code, R.Code, A.PC, A.H, Byte (Data, Pos));
         pragma
           Assert
             (Matches_Byte (L, A, Byte (Data, Pos))
                = Matches_Byte (R, A, Byte (Data, Pos)));
      end if;
   end Same_Test;

   --  Two maximal accepted prefixes cannot first differ at step N.
   --  The shorter prefix must either continue or be at the common limit.
   procedure No_Shorter
     (L, R : Pattern_Matcher; A : Atom; Data : String; W : Span; Pos : Natural)
   with
     Ghost => Static,
     Pre   =>
       Compiler.Equivalent (L, R)
       and then Within (Data, W, Pos)
       and then Width (A) > 0,
     Post  =>
       Greedy_Count (L, A, Data, W, Pos) >= Greedy_Count (R, A, Data, W, Pos)
   is
      N : constant Natural := Greedy_Count (L, A, Data, W, Pos);
      M : constant Natural := Greedy_Count (R, A, Data, W, Pos);
      I : constant Wide := Endpoint (Pos, N, Width (A));
   begin
      if N < M then
         pragma Assert (N < Limit (A, W, Pos));
         pragma Assert (Accepts (R, A, Data, W, Natural (I)));
         pragma Assert (not Accepts (L, A, Data, W, Natural (I)));
         Same_Test (L, R, A, Data, W, Natural (I));
      end if;
   end No_Shorter;

   procedure Same_Endpoints
     (L, R : Pattern_Matcher; A : Atom; Data : String; W : Span; Pos : Natural)
   is
   begin
      Same_Test (L, R, A, Data, W, Pos);
      if A.H.Repeat /= Once then
         if Width (A) > 0 then
            No_Shorter (L, R, A, Data, W, Pos);
            No_Shorter
              (L => R, R => L, A => A, Data => Data, W => W, Pos => Pos);
         end if;
         pragma
           Assert
             (Choices (L, A, Data, W, Pos) = Choices (R, A, Data, W, Pos));
      end if;
   end Same_Endpoints;
end Spark_Regpat.Atoms;
