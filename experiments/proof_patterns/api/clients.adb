package body Clients
  with SPARK_Mode
is
   procedure Equivalent (Before : String; X : Character; After : String)
   is null;

   procedure Push_Two (V : in out Vector; X, Y : Character) is
   begin
      Push (V, X);
      Push (V, Y);
   end Push_Two;

   procedure Read_Last
     (V : in out Vector; X : Character; Result : out Character) is
   begin
      Push (V, X);
      Result := Element (V, Length (V));
   end Read_Last;

   procedure Preserve (V : in out Vector; I : Positive; X : Character) is
   begin
      Push (V, X);
   end Preserve;

   procedure Extend (V : in out Vector; S : String) is
   begin
      for I in S'Range loop
         Push (V, S (I));
         pragma Loop_Invariant (Model (V) = Model (V'Loop_Entry) & S (1 .. I));
      end loop;
   end Extend;

   procedure Cancel (V : in out Vector; X : Character) is
   begin
      Push (V, X);
      Pop (V);
   end Cancel;

   procedure Build_Both (S : String; X : Character; A, B : out Vector) is
   begin
      A := Empty;
      B := Empty;
      Extend (A, S);
      Push (A, X);
      Extend (B, S & X);
   end Build_Both;

   function Filter (S : String; X : Character) return Vector is
      V : Vector := Empty;
   begin
      for I in S'Range loop
         if S (I) /= X then
            Push (V, S (I));
         end if;
         pragma Loop_Invariant (Model (V) = Without (S, I, X));
      end loop;
      return V;
   end Filter;
end Clients;
