--  Give a definite, assignable Regexp ownership of one variable-size
--  table. A constant reference avoids copying it on entry to each match.
with Regexp_Tables; use Regexp_Tables;
private with SPARK.Containers.Formal.Unbounded_Vectors;

package Regexp_Objects
  with SPARK_Mode, Always_Terminates
is
   type Holder is private
   with Default_Initial_Condition => not Present (Holder);

   function Present (H : Holder) return Boolean
   with Global => null, Inline;

   function Value (H : Holder) return Program
   with Ghost => Static, Pre => Present (H), Post => Safe (Value'Result);

   function Identical (X, Y : Program) return Boolean
   with
     Ghost    => Static,
     Global   => null,
     Annotate => (GNATprove, Logical_Equal);

   procedure Store (H : in out Holder; P : Program)
   with
     Global => null,
     Pre    => not Present (H),
     Post   => (Static => Present (H) and then Identical (Value (H), P));
   pragma Precondition (Static => Safe (P));

   function Run (H : Holder; S : String) return Boolean
   with
     Global => null,
     Pre    => Present (H),
     Post   => (Static => Run'Result = Result (Value (H), S));

private
   --  The vector owns a single variable-size element. A singleton
   --  index range avoids reserving unused capacity for more pointers.
   subtype Only is Positive range 1 .. 1;
   package Storage is new
     SPARK.Containers.Formal.Unbounded_Vectors (Only, Program);
   function Well_Formed (H : Holder) return Boolean
   with Ghost => Static;
   type Holder is record
      Box : aliased Storage.Vector;
   end record
   with Type_Invariant => (Static => Well_Formed (Holder));
end Regexp_Objects;
