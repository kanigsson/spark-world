package Host_IO.Entropy
  with
    SPARK_Mode,
    Abstract_State => (Source with External => Async_Writers),
    Initializes    => null
is
   --  Only the first Filled bytes may be used. Discard the rest on failure.
   procedure Fill
     (Data : out String; Filled : out Natural; Result : out Status)
   with
     Global => (Input => Source),
     Post   =>
       Filled <= Data'Length
       and then Result in Ok | IO_Error
       and then (Result = Ok) = (Filled = Data'Length);
end Host_IO.Entropy;
