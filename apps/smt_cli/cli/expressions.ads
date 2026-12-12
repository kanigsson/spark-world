with Constraints;
with Sexprs;

package Expressions is
   procedure Initialize (Mode : Constraints.Logic);
   procedure Push (Count : Natural);
   procedure Pop (Count : Natural);
   procedure Declare_Sort (Name : Sexprs.Node);
   procedure Declare_Symbol
     (Name : Sexprs.Node; Parameters : Sexprs.Nodes; Result : Sexprs.Node);
   procedure Assert_Term (Term : Sexprs.Node);
   procedure Get_Values (Terms : Sexprs.Nodes);
   procedure Get_Model;
end Expressions;
