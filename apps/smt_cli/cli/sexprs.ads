--  A command and its children live until the next Read.

package Sexprs is
   Input_Error : exception;
   subtype Node is Positive;
   type Nodes is array (Positive range <>) of Node;

   function Read return Natural; -- zero at end of script
   function Line_Number return Positive;
   function Is_List (N : Node) return Boolean;
   function Items (N : Node) return Nodes;
   function Token (N : Node) return String;
   function Image (N : Node) return String;
end Sexprs;
