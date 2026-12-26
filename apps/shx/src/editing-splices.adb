package body Editing.Splices
  with SPARK_Mode
is
   --  Isolate the induction step from the mutable output array.
   procedure Extend
     (Source, Data, Output : Wide_Wide_String;
      Edits                : List;
      S                    : Selection;
      K                    : Positive;
      Prior                : Progress;
      E                    : Edit)
   with
     Ghost => Static,
     Pre   =>
       (K <= Edits'Length + 1
        and Source'First = 1
        and Source'Length <= Max
        and Output'First = 1)
       and then Prior = Fold (Edits, Source'Length, S, Data'Length, K - 1)
       and then E = Part (Edits, Source'Length, K)
       and then Fits (Prior, E, Source'Length, Data'Length)
       and then Output'Length = Prior.Written + (E.From - Prior.Next) + E.Size
       and then Output (Prior.Written + 1 .. Output'Last - E.Size)
                = Source (Prior.Next .. E.From - 1)
       and then Output (Output'Last - E.Size + 1 .. Output'Last)
                = Chunk (Data, Prior.Used, E.Size)
       and then Exact
                  (Source, Data, Output (1 .. Prior.Written), Edits, S, K - 1),
     Post  => Exact (Source, Data, Output, Edits, S, K)
   is
   begin
      null;
   end Extend;

   procedure Single
     (Old, B     : Text;
      Before, N  : Length;
      S          : Selection;
      From, Stop : Position;
      Item       : Wide_Wide_String)
   is
      Edits  : constant List := [(From, Stop, Item'Length)];
      Source : constant Wide_Wide_String := Model (Old, Before);
      Output : constant Wide_Wide_String := Model (B, N);
      Init   : constant Progress := (others => <>);
      First  : constant Progress :=
        Step (Init, Edits (1), Before, S, Item'Length, False);
   begin
      pragma Assert (First.OK and First.Written = From - 1 + Item'Length);
      pragma Assert (Chunk (Item, 0, Item'Length) = Item);
      Extend
        (Source,
         Item,
         Output (1 .. First.Written),
         Edits,
         S,
         1,
         Init,
         Edits (1));
      pragma Assert (First = Fold (Edits, Before, S, Item'Length, 1));
      Extend
        (Source,
         Item,
         Output,
         Edits,
         S,
         2,
         First,
         (Before + 1, Before + 1, 0));
   end Single;

   procedure Prepare
     (B      : Text;
      N      : Length;
      S      : Selection;
      Edits  : List;
      Data   : Wide_Wide_String;
      Target : out Text;
      A      : out Progress)
   is
      E     : Edit;
      Prior : Progress;
   begin
      Target := Empty;
      A := (others => <>);
      for K in 1 .. Edits'Length + 1 loop
         Prior := A;
         E := Part (Edits, N, K);
         A := Step (Prior, E, N, S, Data'Length, K > Edits'Length);
         pragma
           Assert (Static => Prior = Fold (Edits, N, S, Data'Length, K - 1));
         if A.OK then
            pragma
              Assert
                (Static =>
                   Exact
                     (Model (B, N),
                      Data,
                      Model (Target, Prior.Written),
                      Edits,
                      S,
                      K - 1));
            Append
              (Target,
               Prior.Written,
               B,
               N,
               Prior.Next,
               E.From,
               Chunk (Data, Prior.Used, E.Size),
               A.Written);
            Extend
              (Model (B, N),
               Data,
               Model (Target, A.Written),
               Edits,
               S,
               K,
               Prior,
               E);
         end if;
         pragma Loop_Invariant (Last (A.Mapped) <= A.Written + 1);
         pragma
           Loop_Invariant (Static => A = Fold (Edits, N, S, Data'Length, K));
         pragma
           Loop_Invariant
             (Static =>
                (if A.OK
                 then
                   Exact
                     (Model (B, N),
                      Data,
                      Model (Target, A.Written),
                      Edits,
                      S,
                      K)));
      end loop;
   end Prepare;
end Editing.Splices;
