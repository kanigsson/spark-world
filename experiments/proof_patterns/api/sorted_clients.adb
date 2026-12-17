package body Sorted_Clients
  with SPARK_Mode
is
   procedure After_Insert
     (V : in out Vector; I : Positive; X : Character; K : Positive) is
   begin
      Insert (V, I, X);
   end After_Insert;

   procedure After_Delete (V : in out Vector; I, K : Positive) is
   begin
      Delete (V, I);
   end After_Delete;

   procedure Insert_Order (Before, After : String; I : Positive; X : Character)
   is null;

   procedure Delete_Order (Before, After : String; I : Positive) is null;
end Sorted_Clients;
