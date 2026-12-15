with Transitions; use Transitions;

--  Booleans and enumerations use position numbers. A negative lower bound
--  selects two's complement. Subtype membership is a separate entry guard.

package Scalars
  with SPARK_Mode, Always_Terminates
is
   type Number is range -(2**65) .. 2**65;
   subtype Width is Positive range 1 .. 64;
   type Vector is array (Width) of Boolean;
   type Unsigned is mod 2**64;

   function Project (V : Values; F : Field; Signed : Boolean) return Vector
   with
     Pre  =>
       V'First = 0
       and then V'Last in Index
       and then F'Length in Width
       and then Fits (F, V'Last),
     Post =>
       (for all I in Width =>
          Project'Result (I)
          = (if I <= F'Length
             then Read (V, F (F'First + I - 1))
             else Signed and Read (V, F (F'Last))));

   --  Interpret bits I through 64 with bit I least significant.
   function Raw (Bits : Vector; I : Width) return Unsigned
   is (Boolean'Pos (Bits (I))
       + (if I = Width'Last then 0 else 2 * Raw (Bits, I + 1)))
   with Subprogram_Variant => (Increases => I);

   function Value (Bits : Vector; Signed : Boolean) return Number
   is (Number (Raw (Bits, 1))
       - (if Signed and Bits (Width'Last) then 2**64 else 0));

   --  Instantiating the field equality of Step_Equivalence preserves
   --  the decoded value, including signedness, for each leaf.
   procedure Same_Value (V, W : Values; F, G : Field; Signed : Boolean)
   with
     Ghost,
     Pre  =>
       V'First = 0
       and then V'Last in Index
       and then W'First = 0
       and then W'Last in Index
       and then F'Length in Width
       and then F'First = G'First
       and then F'Last = G'Last
       and then Fits (F, V'Last)
       and then Fits (G, W'Last)
       and then (for all J in F'Range => Read (V, F (J)) = Read (W, G (J))),
     Post =>
       Value (Project (V, F, Signed), Signed)
       = Value (Project (W, G, Signed), Signed);
end Scalars;
