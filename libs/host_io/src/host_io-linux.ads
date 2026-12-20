--  Linux errno mapping shared by the native bindings. C returns errno
--  separately from data so a failed call never creates a usable owner.

private package Host_IO.Linux
  with SPARK_Mode
is
   function Decode (Error : Integer) return Status
   is (case Error is
         when 0                 => Ok,
         when 2                 => Missing,
         when 17                => Already_Exists,
         when 1 | 13 | 30       => Denied,
         when 20 | 21 | 40      => Wrong_Kind,
         when 28 | 122          => No_Space,
         when 24 | 23 | 36 | 75 => Limit_Exceeded,
         when others            => IO_Error)
   with Post => (Decode'Result = Ok) = (Error = 0);
end Host_IO.Linux;
