with Unified_Rules;  use Unified_Rules;
with Unified_Syntax; use Unified_Syntax;

package Unified_Patches
  with SPARK_Mode, Pure, Always_Terminates
is
   function Supported (Old, Patch : String) return Boolean
   is (Old'First = 1
       and then Patch'First = 1
       and then Old'Length <= Max_Input
       and then Patch'Length <= Max_Input);

   type Outcome is record
      Success : Boolean;
      Length  : Total;
   end record;
   Failure : constant Outcome := (False, 0);

   function Has_Nul (Text : String) return Boolean
   is (for some C of Text => C = ASCII.NUL);

   --  Denotation of the grammar. Interpret gives acceptance and exact
   --  output length. Byte_At selects a byte of its concatenated slices.
   function Interpret (Old, Patch : String; S : Cursor) return Outcome
   with
     Ghost,
     Pre                =>
       Supported (Old, Patch) and then Fits (S, Old'Length, Patch'Length),
     Post               =>
       Interpret'Result.Length
       <= Old'Length + Patch'Length - S.Source - S.Patch
       and then (if not Interpret'Result.Success
                 then Interpret'Result = Failure),
     Subprogram_Variant => (Increases => S.Source + S.Patch);

   function Byte_At
     (Old, Patch : String; S : Cursor; I : Positive) return Character
   with
     Ghost,
     Pre                =>
       Supported (Old, Patch) and then Fits (S, Old'Length, Patch'Length),
     Subprogram_Variant => (Increases => S.Source + S.Patch);

   function Meaning (Old, Patch : String) return Outcome
   is (if Has_Nul (Old) or else Has_Nul (Patch)
       then Failure
       else Interpret (Old, Patch, Start))
   with Ghost, Pre => Supported (Old, Patch);

   function Describes
     (Old, Patch, Target : String; S : Cursor; W : Natural) return Boolean
   is (Interpret (Old, Patch, S) = (True, Target'Length - W)
       and then (for all I in W + 1 .. Target'Length =>
                   Byte_At (Old, Patch, S, I - W) = Target (I)))
   with
     Ghost,
     Pre =>
       Supported (Old, Patch)
       and then Fits (S, Old'Length, Patch'Length)
       and then Target'First = 1
       and then Target'Length <= Max_Input
       and then W <= Target'Length;

   procedure End_Proof (Old, Patch, Target : String; S : Cursor)
   with
     Ghost,
     Pre  =>
       Supported (Old, Patch)
       and then Fits (S, Old'Length, Patch'Length)
       and then Target'First = 1
       and then Target'Length <= Max_Input
       and then Step (Old, Patch, S).Kind = Finish,
     Post => Describes (Old, Patch, Target, S, Target'Length);

   procedure Prepend_Proof
     (Old, Patch, Target : String; S : Cursor; W : Natural)
   with
     Ghost,
     Pre  =>
       Supported (Old, Patch)
       and then Fits (S, Old'Length, Patch'Length)
       and then Target'First = 1
       and then Target'Length <= Max_Input
       and then W <= Target'Length
       and then (declare
                   T : constant Transition := Step (Old, Patch, S);
                 begin
                   T.Kind in Consume .. Copy_Patch
                   and then Width (T) <= Target'Length - W
                   and then (case T.Kind is
                               when Copy_Source =>
                                 Target (W + 1 .. W + Width (T))
                                 = Old (T.First .. T.Last),
                               when Copy_Patch  =>
                                 Target (W + 1 .. W + Width (T))
                                 = Patch (T.First .. T.Last),
                               when others      => True)
                   and then Describes
                              (Old, Patch, Target, T.After, W + Width (T))),
     Post => Describes (Old, Patch, Target, S, W);

   procedure Prepend_Silent (Old, Patch, Target : String; S, Next : Cursor)
   with
     Ghost,
     Pre  =>
       Supported (Old, Patch)
       and then Fits (S, Old'Length, Patch'Length)
       and then Fits (Next, Old'Length, Patch'Length)
       and then Target'First = 1
       and then Target'Length <= Max_Input
       and then Step (Old, Patch, S) = (Consume, Next, 1, 0)
       and then Describes (Old, Patch, Target, Next, 0),
     Post => Describes (Old, Patch, Target, S, 0);

   --  Check a proposed patch against the actual target without allocating
   --  a second copy of the target. Used to certify external layout hints.
   function Matches (Old, Patch, Target : String) return Boolean
   with
     Pre  =>
       Supported (Old, Patch)
       and then Target'First = 1
       and then Target'Length <= Max_Input,
     Post =>
       (if Matches'Result
        then
          Meaning (Old, Patch) = (True, Target'Length)
          and then Describes (Old, Patch, Target, Start, 0));

   --  On rejection no prefix is published. Buffer is scratch storage.
   procedure Apply
     (Old, Patch : String; Buffer : out String; Result : out Outcome)
   with
     Pre  =>
       Supported (Old, Patch)
       and then Buffer'First = 1
       and then Buffer'Length >= Old'Length + Patch'Length,
     Post =>
       Result = Meaning (Old, Patch)
       and then (for all I in 1 .. Result.Length =>
                   Buffer (I) = Byte_At (Old, Patch, Start, I));
end Unified_Patches;
