with Sorted_Vectors; use Sorted_Vectors;

package Sorted_Clients
  with SPARK_Mode, Pure, Always_Terminates
is
   procedure After_Insert
     (V : in out Vector; I : Positive; X : Character; K : Positive)
   with
     Pre  =>
       Sorted (Contents (V))
       and then Fits (Contents (V), I, X)
       and then K <= Contents (V)'Length,
     Post =>
       K < Contents (V)'Length
       and then Contents (V) (K) <= Contents (V) (K + 1);

   procedure After_Delete (V : in out Vector; I, K : Positive)
   with
     Pre  =>
       Sorted (Contents (V))
       and then I <= Contents (V)'Length
       and then K < Contents (V)'Length - 1,
     Post =>
       K < Contents (V)'Length
       and then Contents (V) (K) <= Contents (V) (K + 1);

   procedure Insert_Order (Before, After : String; I : Positive; X : Character)
   with
     Ghost,
     Pre  =>
       Before'First = 1
       and then After'First = 1
       and then Sorted (Before)
       and then Fits (Before, I, X)
       and then Inserted (Before, After, I, X),
     Post => Sorted (After);

   procedure Delete_Order (Before, After : String; I : Positive)
   with
     Ghost,
     Pre  =>
       Before'First = 1
       and then After'First = 1
       and then Before'Length <= Capacity
       and then I <= Before'Length
       and then Sorted (Before)
       and then Deleted (Before, After, I),
     Post => Sorted (After);
end Sorted_Clients;
