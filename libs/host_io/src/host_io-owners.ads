--  A native identifier has scalar representation and exclusive ownership.
--  Only the binding layer may wrap or invalidate one.

private generic
   type Identifier is range <>;
   Empty : Identifier;
package Host_IO.Owners with SPARK_Mode is
   type Owner is limited private
   with
     Default_Initial_Condition => Released (Owner),
     Annotate                  => (GNATprove, Ownership, "Needs_Reclamation");
   function Released (O : Owner) return Boolean
   with Global => null, Annotate => (GNATprove, Ownership, "Is_Reclaimed");
   function Value (O : Owner) return Identifier
   with Global => null, Post => (Value'Result = Empty) = Released (O);
   procedure Bind (O : in out Owner; Id : Identifier)
   with
     Global => null,
     Pre    => Released (O),
     Post   => Value (O) = Id and then Released (O) = (Id = Empty);
   procedure Invalidate (O : in out Owner)
   with Global => null, Pre => not Released (O), Post => Released (O);
private
   pragma SPARK_Mode (Off);
   type Owner is limited record
      Id : Identifier := Empty;
   end record;
end Host_IO.Owners;
