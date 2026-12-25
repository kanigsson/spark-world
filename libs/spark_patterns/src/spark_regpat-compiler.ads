with Pattern_Bytes;
with Regpat_Syntax; use Regpat_Syntax;
with Spark_Regpat.Codec;

private package Spark_Regpat.Compiler
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   function Final (E : String; F : Regexp_Flags) return Cursor
   is (Prefix (E, Caseless (F), E'Length))
   with Ghost => Static;

   function Present
     (Code : Tape; E : String; F : Regexp_Flags; I : Positive; Limit : Address)
      return Boolean
   with Ghost => Static;

   function Compiled
     (P : Pattern_Matcher; E : String; F : Regexp_Flags) return Boolean
   is (declare
         C : constant Cursor := Final (E, F);
       begin
         C = Prefix (E, Caseless (F), C.Steps)
         and then P.Valid = Complete (C)
         and then P.Flags = F
         and then P.Count = C.Count
         and then P.Peak = C.Peak
         and then P.Used = C.Used
         and then P.Alternation = C.Alternation
         and then (if Enabled (P)
                   then
                     (for all I in 1 .. C.Steps =>
                        Present (P.Code, E, F, I, P.Used))
                     and then (for all J in P.Used + 1 .. Natural (P.Size) =>
                                 Codec.Read (P.Code, J) = 0)))
   with Ghost => Static;

   --  A client of the compiler can decode any token of a successful
   --  compilation. I is a source token number, PC is the byte offset
   --  obtained by scanning exactly I - 1 tokens.
   procedure Lemma_Token
     (P : Pattern_Matcher; E : String; F : Regexp_Flags; I : Positive)
   with
     Ghost => Static,
     Pre   =>
       Compiled (P, E, F)
       and then Enabled (P)
       and then I <= Final (E, F).Steps,
     Post  =>
       (declare
          C : constant Cursor := Prefix (E, Caseless (F), I - 1);
        begin
          not C.Error
          and then C.Offset < E'Length
          and then (declare
                      T : constant Token := Scan (E, Caseless (F), C).Item;
                    begin
                      Codec.Decode (P.Code, C.Used) = T.Head
                      and then C.Used + Cost (T.Head) <= P.Used
                      and then (if T.Head.Op = Class
                                then
                                  (for all B in Character =>
                                     Codec.Member (P.Code, C.Used, T.Head, B)
                                     = Pattern_Bytes.Contains (T.Bytes, B)))));

   function Equivalent (L, R : Pattern_Matcher) return Boolean
   is (Enabled (L)
       and then Enabled (R)
       and then L.Flags = R.Flags
       and then L.Count = R.Count
       and then L.Peak = R.Peak
       and then L.Used = R.Used
       and then L.Alternation = R.Alternation
       and then Codec.Same_Bytes (L.Code, R.Code))
   with Ghost => Static;

   --  A pure image of the source. Each byte is a projection from its
   --  enclosing lexical token. No call to Build, Prepare or Put.
   function Script (E : String; F : Regexp_Flags) return Pattern_Matcher
   with Ghost => Static;

   procedure Lemma_Script (P : Pattern_Matcher; E : String; F : Regexp_Flags)
   with
     Ghost => Static,
     Pre   => Compiled (P, E, F) and then Enabled (P),
     Post  => Equivalent (P, Script (E, F));

   function Build
     (E : String; F : Regexp_Flags; Capacity : Program_Size)
      return Pattern_Matcher
   with Post => Build'Result.Size = Capacity;
   pragma Postcondition (Static => Compiled (Build'Result, E, F));

   function Identical (L, R : Pattern_Matcher) return Boolean
   with Ghost => Static, Annotate => (GNATprove, Logical_Equal);

   --  Automatic sizing uses the same canonical bytes as direct
   --  compilation into a buffer of exactly the required size.
   function Prepare
     (E : String; F : Regexp_Flags; Capacity : Program_Size := Auto_Size)
      return Pattern_Matcher
   with
     Post =>
       (Static =>
          (declare
             Size : constant Program_Size :=
               (if Capacity = Auto_Size
                then Program_Size (Required (Final (E, F)))
                else Capacity);
           begin
             Identical (Prepare'Result, Build (E, F, Size))));
end Spark_Regpat.Compiler;
