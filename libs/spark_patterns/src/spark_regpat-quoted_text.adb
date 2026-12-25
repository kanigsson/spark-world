with Pattern_Bytes;          use Pattern_Bytes;
with Regpat_Syntax;          use Regpat_Syntax;
with Spark_Regpat.Atoms;     use Spark_Regpat.Atoms;
with Spark_Regpat.Paths;
with Spark_Regpat.Prefixes;  use Spark_Regpat.Prefixes;
with Spark_Regpat.Semantics; use Spark_Regpat.Semantics;
with Spark_Regpat.Spans;

package body Spark_Regpat.Quoted_Text
  with SPARK_Mode
is
   function Complete_Data (Data : String) return Span
   is ((0, Data'Length));

   function Encodes (P : Pattern_Matcher; Str, Q : String) return Boolean
   is (Regpat_Quoting.Literal_Sequence (Str, Q)
       and then Compiler.Compiled (P, Q, No_Flags)
       and then Enabled (P));

   --  After I characters the subject cursor has advanced by I, even
   --  when the quoted source or encoded program has advanced further.
   procedure Trial (P : Pattern_Matcher; Str, Q, Data : String; Base : Natural)
   with
     Pre  => Encodes (P, Str, Q) and then Base <= Data'Length,
     Post =>
       (declare
          V : constant Verdict :=
            Solve (P, Data, Complete_Data (Data), Paths.Initial (P, Base));
        begin
          V.Found = Model.Occurs (Str, Data, Base)
          and then (if V.Found then V.Last = Base + Str'Length))
   is
      W : constant Span := Complete_Data (Data);
      V : constant Verdict := Solve (P, Data, W, Paths.Initial (P, Base));
   begin
      Open_Chain (P, Data, W, Base);
      for I in 1 .. Str'Length loop
         pragma Loop_Invariant (I - 1 <= Data'Length - Base);
         pragma
           Loop_Invariant
             (for all K in 0 .. I - 2 =>
                Str (Str'First + K) = Data (Data'First + (Base + K)));
         pragma
           Loop_Invariant
             (Same
                (V,
                 From_PC
                   (P,
                    Data,
                    W,
                    Prefix (Q, False, I - 1).Used,
                    Base + (I - 1))));
         declare
            Pos : constant Natural := Base + (I - 1);
            PC  : constant Address := Prefix (Q, False, I - 1).Used;
            Ch  : constant Character := Byte (Str, I - 1);
         begin
            Compiler.Lemma_Token (P, Q, No_Flags, I);
            Regpat_Quoting.Read_Literal (Str, Q, I);
            Consume_Literal (P, Data, W, PC, Pos, Ch);
            if Pos = Data'Length or else Byte (Data, Pos) /= Ch then
               pragma Assert (not V.Found);
               pragma Assert (not Model.Occurs (Str, Data, Base));
               return;
            end if;
         end;
      end loop;
      pragma Assert (Model.Occurs (Str, Data, Base));
      pragma Assert (P.Used = Prefix (Q, False, Str'Length).Used);
      pragma
        Assert (Same (V, From_PC (P, Data, W, P.Used, Base + Str'Length)));
      End_Chain (P, Data, W, Base + Str'Length);
      pragma Assert (V.Found and then V.Last = Base + Str'Length);
   end Trial;

   procedure Seek (P : Pattern_Matcher; Str, Q, Data : String; Base : Natural)
   with
     Pre                => Encodes (P, Str, Q),
     Post               =>
       Selection.Try_From (P, Data, Complete_Data (Data), Base)
       = Model.All_Matches'
           (0 => Model.Find_Literal (Str, Data, Base), others => No_Match),
     Subprogram_Variant => (Increases => Base)
   is
      W : constant Span := Complete_Data (Data);
   begin
      if Base > Selection.Last_Start (Data, W) then
         return;
      end if;
      Trial (P, Str, Q, Data, Base);
      if Model.Occurs (Str, Data, Base) then
         declare
            V : constant Verdict :=
              Solve (P, Data, W, Paths.Initial (P, Base));
            M : constant Model.All_Matches :=
              Selection.Project (Data, Base, V);
         begin
            Spans.Trial (P, Data, W, Base);
            pragma Assert (M (0) = Model.Find_Literal (Str, Data, Base));
            for I in 1 .. Max_Paren_Count loop
               pragma Assert (V.Captures (I) = None);
               pragma
                 Assert (M (I) = Selection.Location (Data, V.Captures (I)));
               pragma Loop_Invariant (for all J in 1 .. I => M (J) = No_Match);
            end loop;
         end;
      else
         Seek (P, Str, Q, Data, Base + 1);
      end if;
   end Seek;

   procedure Prove (P : Pattern_Matcher; Str, Expression, Data : String) is
   begin
      Seek (P, Str, Expression, Data, 0);
   end Prove;
end Spark_Regpat.Quoted_Text;
