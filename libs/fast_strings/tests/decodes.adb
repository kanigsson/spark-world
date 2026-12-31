--  Independent decoder. Reconstruct scalar values and check their
--  minimum encoding widths instead of inspecting overlapping windows.

function Decodes (S : String) return Boolean is
   Left, Value, Minimum : Natural := 0;
begin
   for C of S loop
      declare
         B : constant Natural := Character'Pos (C);
      begin
         if Left > 0 then
            if B not in 128 .. 191 then
               return False;
            end if;
            Value := 64 * Value + B mod 64;
            Left := Left - 1;
            if Left = 0
              and then (Value not in Minimum .. 16#10_FFFF#
                        or Value in 16#D800# .. 16#DFFF#)
            then
               return False;
            end if;
         else
            case B is
               when 0 .. 127   =>
                  null;

               when 192 .. 223 =>
                  Left := 1;
                  Minimum := 128;
                  Value := B mod 32;

               when 224 .. 239 =>
                  Left := 2;
                  Minimum := 2048;
                  Value := B mod 16;

               when 240 .. 247 =>
                  Left := 3;
                  Minimum := 65536;
                  Value := B mod 8;

               when others     =>
                  return False;
            end case;
         end if;
      end;
   end loop;
   return Left = 0;
end Decodes;
