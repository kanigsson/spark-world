with Vectors.Updates; use Vectors.Updates;

package body Update_Clients
  with SPARK_Mode
is
   procedure Equivalent (Before, After : String; I : Positive; X : Character)
   is null;

   procedure Read_Back
     (V : in out Vector; I : Positive; X : Character; Result : out Character)
   is
   begin
      Replace (V, I, X);
      Result := Element (V, I);
   end Read_Back;

   procedure Preserve (V : in out Vector; I, J : Positive; X : Character) is
   begin
      Replace (V, I, X);
   end Preserve;

   procedure Overwrite (V : in out Vector; I : Positive; X, Y : Character) is
   begin
      Replace (V, I, X);
      Replace (V, I, Y);
   end Overwrite;

   procedure Swap (V : in out Vector; I, J : Positive) is
      Saved : constant Character := Element (V, I);
   begin
      Replace (V, I, Element (V, J));
      Replace (V, J, Saved);
   end Swap;

   procedure Fill (V : in out Vector; First, Last : Positive; X : Character) is
   begin
      for I in First .. Last loop
         Replace (V, I, X);
         pragma Loop_Invariant (Length (V) = Length (V'Loop_Entry));
         pragma
           Loop_Invariant
             (for all K in 1 .. Length (V'Loop_Entry) =>
                Element (V, K)
                = (if K in First .. I then X else Element (V'Loop_Entry, K)));
      end loop;
   end Fill;
end Update_Clients;
