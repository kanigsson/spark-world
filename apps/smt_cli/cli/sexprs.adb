with Ada.Containers.Vectors;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;

package body Sexprs is
   package Indices is new Ada.Containers.Vectors (Positive, Node);
   type Entry_Data is record
      Atom     : Unbounded_String;
      Children : Indices.Vector;
   end record;
   package Entries is new Ada.Containers.Vectors (Positive, Entry_Data);
   Tree   : Entries.Vector;
   Line   : Unbounded_String;
   Number : Natural := 0;
   Pos    : Positive := 1;

   function Line_Number return Positive
   is (Natural'Max (1, Number));
   function Is_List (N : Node) return Boolean
   is (Length (Tree (N).Atom) = 0);

   function Items (N : Node) return Nodes is
   begin
      if not Is_List (N) then
         raise Input_Error with "expected a list";
      end if;
      return A : Nodes (1 .. Tree (N).Children.Last_Index) do
         for I in A'Range loop
            A (I) := Tree (N).Children (I);
         end loop;
      end return;
   end Items;

   function Token (N : Node) return String is
   begin
      if Is_List (N) then
         raise Input_Error with "expected a symbol";
      end if;
      return To_String (Tree (N).Atom);
   end Token;

   function Image (N : Node) return String is
      S : Unbounded_String;
   begin
      if not Is_List (N) then
         return Token (N);
      end if;
      Append (S, '(');
      for Child of Items (N) loop
         if Length (S) > 1 then
            Append (S, ' ');
         end if;
         Append (S, Image (Child));
      end loop;
      return To_String (S) & ")";
   end Image;

   function Current return Character
   is (Element (Line, Pos));

   function More return Boolean is
   begin
      loop
         if Pos > Length (Line) then
            if Ada.Text_IO.End_Of_File then
               return False;
            end if;
            Line := To_Unbounded_String (Ada.Text_IO.Get_Line);
            Number := Number + 1;
            Pos := 1;
         elsif Current = ';' then
            Pos := Length (Line) + 1;
         elsif Current in ' ' | ASCII.HT | ASCII.CR then
            Pos := Pos + 1;
         else
            return True;
         end if;
      end loop;
   end More;

   function Parse return Node is
      E         : Entry_Data;
      Start     : constant Positive := Pos;
      Delimiter : constant Character := Current;
   begin
      case Delimiter is
         when '('       =>
            Pos := Pos + 1;
            loop
               if not More then
                  raise Input_Error with "unclosed list";
               end if;
               exit when Current = ')';
               E.Children.Append (Parse);
            end loop;
            Pos := Pos + 1;

         when ')'       =>
            raise Input_Error with "unexpected closing parenthesis";

         when '|' | '"' =>
            --  Strings occur only in metadata. Embedded quotes are doubled.
            loop
               Append (E.Atom, Current);
               Pos := Pos + 1;
               while Pos > Length (Line) loop
                  if Ada.Text_IO.End_Of_File then
                     raise Input_Error with "unterminated quoted token";
                  end if;
                  Append (E.Atom, ASCII.LF);
                  Line := To_Unbounded_String (Ada.Text_IO.Get_Line);
                  Number := Number + 1;
                  Pos := 1;
               end loop;
               if Current = Delimiter then
                  Append (E.Atom, Current);
                  Pos := Pos + 1;
                  exit when
                    Delimiter = '|'
                    or else Pos > Length (Line)
                    or else Current /= '"';
               elsif Delimiter = '|' and then Current = '\' then
                  raise Input_Error with "backslash in quoted symbol";
               end if;
            end loop;

         when others    =>
            while Pos <= Length (Line)
              and then Current
                       not in ' '
                            | ASCII.HT
                            | ASCII.CR
                            | ';'
                            | '('
                            | ')'
                            | '|'
                            | '"'
            loop
               Pos := Pos + 1;
            end loop;
            E.Atom := Unbounded_Slice (Line, Start, Pos - 1);
      end case;
      Tree.Append (E);
      return Tree.Last_Index;
   end Parse;

   function Read return Natural is
   begin
      Tree.Clear;
      return (if More then Parse else 0);
   end Read;
end Sexprs;
