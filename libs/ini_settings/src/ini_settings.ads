with Fast_Strings;         use Fast_Strings;
with Fast_Strings.Buffers; use Fast_Strings.Buffers;
with Ore.Records;

--  Read a supplied byte snapshot. No environment or file access.

package Ini_Settings
  with Pure, SPARK_Mode, Always_Terminates
is
   type Span is record
      Offset, Length : Natural;
   end record;
   function Inside (Source : String; Field : Span) return Boolean
   is (Field.Offset <= Source'Length
       and then Field.Length <= Source'Length - Field.Offset);

   function Text (Source : String; Field : Span) return String
   is (Slice (Source, Field.Offset, Field.Length))
   with
     Pre  => Inside (Source, Field),
     Post => Text'Result'Length = Field.Length;

   type Lookup_Status is (Missing, Found, Malformed);
   type Lookup_Result (Status : Lookup_Status := Missing) is record
      case Status is
         when Missing =>
            null;

         when Found =>
            Value : Span;

         when Malformed =>
            Error_Offset : Natural;
      end case;
   end record;
   function Valid (Source : String; Item : Lookup_Result) return Boolean
   is (case Item.Status is
         when Missing   => True,
         when Found     => Inside (Source, Item.Value),
         when Malformed => Item.Error_Offset < Source'Length);

   --  The line grammar and fold are also available to clients that
   --  need to inspect several settings in a single pass.
   function Space (C : Character) return Boolean
   is (C in ' ' | ASCII.HT | ASCII.CR);

   function Trim (Source : String; Field : Span) return Span
   with
     Pre  => Inside (Source, Field),
     Post =>
       (Static =>
          (declare
             R : constant Span := Trim'Result;
           begin
             Inside (Source, R)
             and then R.Offset >= Field.Offset
             and then R.Offset + R.Length <= Field.Offset + Field.Length
             and then (for all I in
                         Field.Offset .. Field.Offset + Field.Length - 1 =>
                         (if I < R.Offset or else I >= R.Offset + R.Length
                          then Space (Source (Source'First + I))))
             and then (if R.Length > 0
                       then
                         not Space (Source (Source'First + R.Offset))
                         and then not Space
                                        (Source
                                           (Source'First
                                            + (R.Offset + R.Length - 1))))));

   type Line_Kind is (Ignored, Header, Assignment, Invalid);
   Empty : constant Span := (0, 0);
   type Line is record
      Kind        : Line_Kind;
      Name, Value : Span := Empty;
   end record;
   Bad   : constant Line := (Invalid, others => <>);
   function Make_Header (Source : String; Name : Span) return Line
   is (if Name.Length = 0
         or else Find (Text (Source, Name), '[') /= 0
         or else Find (Text (Source, Name), ']') /= 0
       then Bad
       else (Header, Name, Empty))
   with Pre => Inside (Source, Name);

   function Assignment_Line (Source : String; F : Span) return Line
   is (declare
         S   : constant String := Text (Source, F);
         Sep : constant Natural := Find (S, '=');
       begin
         (if Sep <= S'First
          then Bad
          else
            (Assignment,
             Trim (Source, (F.Offset, Sep - S'First)),
             Trim (Source, (F.Offset + (Sep - S'First) + 1, S'Last - Sep)))))
   with Pre => Inside (Source, F);

   function Decode (Source : String; Raw : Span) return Line
   is (declare
         F : constant Span := Trim (Source, Raw);
       begin
         (if F.Length = 0 or else Source (Source'First + F.Offset) in '#' | ';'
          then (Ignored, others => <>)
          elsif Source (Source'First + F.Offset) = '['
          then
            (if F.Length < 3
               or else Source (Source'First + (F.Offset + F.Length - 1)) /= ']'
             then Bad
             else
               Make_Header
                 (Source, Trim (Source, (F.Offset + 1, F.Length - 2))))
          else Assignment_Line (Source, F)))
   with
     Pre  => Inside (Source, Raw),
     Post =>
       Inside (Source, Decode'Result.Name)
       and then Inside (Source, Decode'Result.Value)
       and then (if Decode'Result.Kind in Header | Assignment
                 then Decode'Result.Name.Length > 0);

   type State is record
      Position : Natural;
      Selected : Boolean;
      Item     : Lookup_Result;
   end record;

   function Done (Source : String; S : State) return Boolean
   is (S.Position = Source'Length or else S.Item.Status = Malformed);

   function Step (Source, Section, Key : String; S : State) return State
   is (if Done (Source, S)
       then S
       else
         (declare
            P    : constant Natural := S.Position;
            Row  : constant Ore.Records.Fragment :=
              Ore.Records.Scan
                (Source (Source'First + P .. Source'Last), ASCII.LF);
            L    : constant Line := Decode (Source, (P, Row.Count));
            Next : constant Natural :=
              P + Row.Count + Boolean'Pos (Row.Terminated);
          begin
            (case L.Kind is
               when Ignored    => (Next, S.Selected, S.Item),
               when Header     =>
                 (Next, Text (Source, L.Name) = Section, S.Item),
               when Assignment =>
                 (Next,
                  S.Selected,
                  (if S.Selected and then Text (Source, L.Name) = Key
                   then (Found, L.Value)
                   else S.Item)),
               when Invalid    => (Next, S.Selected, (Malformed, P)))))
   with
     Pre  => S.Position <= Source'Length and then Valid (Source, S.Item),
     Post =>
       Step'Result.Position <= Source'Length
       and then Valid (Source, Step'Result.Item)
       and then (if not Done (Source, S)
                 then Step'Result.Position > S.Position);

   function Model (Source, Section, Key : String; Count : Natural) return State
   is (if Count = 0
       then (0, Section'Length = 0, (Status => Missing))
       else
         Step (Source, Section, Key, Model (Source, Section, Key, Count - 1)))
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Count),
     Post               =>
       Model'Result.Position <= Source'Length
       and then Valid (Source, Model'Result.Item);

   --  Empty section selects global entries. Matching is case sensitive.
   --  Last assignment wins. A syntax error anywhere invalidates the lookup.
   function Lookup (Source, Section, Key : String) return Lookup_Result
   with
     Post =>
       (Static =>
          Valid (Source, Lookup'Result)
          and then Lookup'Result
                   = Model (Source, Section, Key, Source'Length).Item);
end Ini_Settings;
