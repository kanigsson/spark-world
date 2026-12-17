with Attempts; use Attempts;

package body Capacity_Clients
  with SPARK_Mode
is
   procedure Equivalent
     (Before, After : String; X : Character; Accepted : Boolean)
   is null;

   procedure Compare
     (Input : Vector; X : Character; A, B : out Vector; Accepted : out Boolean)
   is
   begin
      A := Input;
      B := Input;
      if Length (A) < Capacity then
         Push (A, X);
      end if;
      Try_Push (B, X, Accepted);
   end Compare;

   procedure Guarded (V : in out Vector; X : Character; Accepted : out Boolean)
   is
      Free : constant Natural := Capacity - Length (V)
      with Ghost;
   begin
      for I in 1 .. Capacity + 1 loop
         Accepted := Length (V) < Capacity;
         if Accepted then
            Push (V, X);
         end if;
         pragma Loop_Invariant (Accepted = (I <= Free));
         pragma
           Loop_Invariant
             (Length (V) = Length (V'Loop_Entry) + Natural'Min (I, Free));
         pragma
           Loop_Invariant
             (for all K in 1 .. Length (V) =>
                Model (V) (K)
                = (if K <= Length (V'Loop_Entry)
                   then Model (V'Loop_Entry) (K)
                   else X));
         exit when not Accepted;
      end loop;
   end Guarded;

   procedure Reported
     (V : in out Vector; X : Character; Accepted : out Boolean)
   is
      Free : constant Natural := Capacity - Length (V)
      with Ghost;
   begin
      for I in 1 .. Capacity + 1 loop
         Try_Push (V, X, Accepted);
         pragma Loop_Invariant (Accepted = (I <= Free));
         pragma
           Loop_Invariant
             (Length (V) = Length (V'Loop_Entry) + Natural'Min (I, Free));
         pragma
           Loop_Invariant
             (for all K in 1 .. Length (V) =>
                Model (V) (K)
                = (if K <= Length (V'Loop_Entry)
                   then Model (V'Loop_Entry) (K)
                   else X));
         exit when not Accepted;
      end loop;
   end Reported;
end Capacity_Clients;
