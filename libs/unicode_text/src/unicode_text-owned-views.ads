package Unicode_Text.Owned.Views
  with SPARK_Mode, Always_Terminates
is
   --  The first Byte_Length (S) bytes hold text. An observer of the backing
   --  allocation keeps S read-only for the observer's lifetime.
   function Constant_Reference (S : Owned_String) return access constant String
   with
     Global => null,
     Post   =>
       (Runtime =>
          (Constant_Reference'Result = null) = Is_Reclaimed (S)
          and then (if Constant_Reference'Result /= null
                    then Constant_Reference'Result'Length = Capacity (S)),
        Static  =>
          (if Constant_Reference'Result /= null
           then
             UTF_8.Is_Valid_UTF_8
               (UTF_8.Prefix_Bytes
                  (Constant_Reference'Result.all, Byte_Length (S)))
             and then UTF_8.Model
                        (UTF_8.Prefix_Bytes
                           (Constant_Reference'Result.all, Byte_Length (S)))
                      = Model (S)));
end Unicode_Text.Owned.Views;
