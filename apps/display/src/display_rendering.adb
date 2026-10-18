with Ion.Buffers;
with Ion.Numbers;
with Ion.Text;

package body Display_Rendering
  with SPARK_Mode
is
   use Ion.Binary;
   use Ion.Buffers;
   LF : constant String := [Character'Val (10)];
   function Named
     (Table : Symbols.Table; SID : Symbol_ID; Name : String) return Boolean
   is (Symbols.Exists (Table, SID)
       and then Symbols.Known (Table, SID)
       and then Symbols.Text (Table, SID) = Name)
   with Pre => Symbols.Valid (Table);
   function Annotation
     (Root : Event; Table : Symbols.Table; Name : String) return Boolean
   is (Root.Event_Type = Container_Start
       and then Root.Value_Kind = Struct_Kind
       and then Root.Annotation_Count = 1
       and then Named (Table, Root.Annotations (1), Name))
   with Pre => Symbols.Valid (Table);
   function Recognized (Root : Event; Table : Symbols.Table) return Boolean
   is (Annotation (Root, Table, "filesystem_entry_v1")
       or else Annotation (Root, Table, "filesystem_entry_metadata_v1")
       or else Annotation (Root, Table, "filesystem_tree_v1")
       or else Annotation (Root, Table, "filesystem_tree_metadata_v1")
       or else Annotation (Root, Table, "command_help_v1"));
   function Fits (E : Event; Length : Natural) return Boolean
   is (E.First <= Length and then E.Length <= Length - E.First);
   function Plain (E : Event; K : Kind) return Boolean
   is (E.Value_Kind = K
       and then not E.Is_Null
       and then E.Annotation_Count = 0);

   --  Walk immediate children without recursion. Binary validation and SID
   --  validation are performed by Reader before this presentation pass.
   procedure Child
     (Data   : String;
      Parent : Event;
      Offset : in out Natural;
      E      : out Event;
      Found  : out Boolean)
   with
     Pre  =>
       Data'Last < Positive'Last
       and then Fits (Parent, Data'Length)
       and then Parent.Value_Kind in Container_Kind
       and then Offset <= Parent.Length,
     Post =>
       Fits (E, Data'Length)
       and then Offset <= Parent.Length
       and then Offset >= Offset'Old
       and then (if Found then Offset > Offset'Old)
   is
      C : Cursor;
      S : Status_Type;
   begin
      C.Version_Seen := True;
      C.Pos := Parent.First + Offset;
      C.Depth := 1;
      C.Stack (1) :=
        (Parent.First + Parent.Length, Parent.Value_Kind, False, 0);
      Next (Data, C, E, S);
      Found := False;
      if S = OK
        and then E.Event_Type /= Container_End
        and then E.First >= Parent.First
        and then E.First - Parent.First <= Parent.Length
        and then E.Length <= Parent.Length - (E.First - Parent.First)
        and then E.First - Parent.First + E.Length > Offset
      then
         Offset := E.First - Parent.First + E.Length;
         Found := True;
      else
         Offset := Parent.Length;
      end if;
   end Child;

   type Field_ID is
     (Path_F,
      Raw_F,
      Text_F,
      Kind_F,
      Size_F,
      Children_F,
      Complete_F,
      Command_F,
      Summary_F,
      Usage_F,
      Arguments_F,
      Options_F,
      Examples_F,
      Name_F,
      Default_F,
      Multiple_F,
      Long_F,
      Short_F,
      Changes_F,
      Value_Name_F);
   function Name (F : Field_ID) return String
   is (case F is
         when Path_F       => "path",
         when Raw_F        => "raw",
         when Text_F       => "text",
         when Kind_F       => "kind",
         when Size_F       => "size",
         when Children_F   => "children",
         when Complete_F   => "complete",
         when Command_F    => "command",
         when Summary_F    => "summary",
         when Usage_F      => "usage",
         when Arguments_F  => "arguments",
         when Options_F    => "options",
         when Examples_F   => "examples",
         when Name_F       => "name",
         when Default_F    => "default",
         when Multiple_F   => "multiple",
         when Long_F       => "long",
         when Short_F      => "short",
         when Changes_F    => "changes_type",
         when Value_Name_F => "value_name");
   type Mask is array (Field_ID) of Boolean;
   type Events is array (Field_ID) of Event;
   type Fields is record
      Seen   : Mask := [others => False];
      Values : Events := [others => <>];
   end record;
   function Fits (F : Fields; Length : Natural) return Boolean
   is (for all V of F.Values => Fits (V, Length));
   procedure Collect
     (Data    : String;
      Parent  : Event;
      Table   : Symbols.Table;
      Allowed : Mask;
      F       : out Fields;
      Good    : out Boolean)
   with
     Pre  =>
       Data'Last < Positive'Last
       and then Fits (Parent, Data'Length)
       and then Symbols.Valid (Table),
     Post => Fits (F, Data'Length)
   is
      Offset         : Natural := 0;
      E              : Event;
      Found, Matched : Boolean;
   begin
      F := (others => <>);
      Good := False;
      if Parent.Value_Kind /= Struct_Kind or Parent.Is_Null then
         return;
      end if;
      loop
         pragma
           Loop_Invariant (Offset <= Parent.Length and Fits (F, Data'Length));
         pragma Loop_Variant (Decreases => Parent.Length - Offset);
         Child (Data, Parent, Offset, E, Found);
         exit when not Found;
         Matched := False;
         for K in Field_ID loop
            pragma Loop_Invariant (Fits (F, Data'Length));
            if E.Has_Field and then Named (Table, E.Field, Name (K)) then
               if not Allowed (K) or F.Seen (K) then
                  return;
               end if;
               F.Seen (K) := True;
               F.Values (K) := E;
               Matched := True;
            end if;
         end loop;
         if not Matched then
            return;
         end if;
      end loop;
      Good := True;
   end Collect;
   function Symbol
     (Data : String; E : Event; Table : Symbols.Table) return String
   with Pre => Fits (E, Data'Length) and then Symbols.Valid (Table)
   is
      SID : Natural;
      S   : Status_Type;
   begin
      if not Plain (E, Symbol_Kind) then
         return "";
      end if;
      Numbers.UInt (Slice (Data, E.First, E.Length), SID, S);
      if S = OK
        and then Symbols.Exists (Table, SID)
        and then Symbols.Known (Table, SID)
      then
         return Symbols.Text (Table, SID);
      end if;
      return "";
   end Symbol;
   type Entry_View is record
      Path, Size, Children : Event;
      Kind_Code            : Natural range 0 .. 4 := 0;
      Has_Size, Complete   : Boolean := False;
   end record;
   function Fits (V : Entry_View; Length : Natural) return Boolean
   is (Fits (V.Path, Length)
       and Fits (V.Size, Length)
       and Fits (V.Children, Length));
   procedure Read_Entry
     (Data           : String;
      Root           : Event;
      Table          : Symbols.Table;
      Tree, Metadata : Boolean;
      V              : out Entry_View;
      Good           : out Boolean)
   with
     Pre  =>
       Data'Last < Positive'Last
       and then Fits (Root, Data'Length)
       and then Symbols.Valid (Table),
     Post =>
       Fits (V, Data'Length)
       and then (if Good and Tree and V.Kind_Code = 2
                 then V.Children.Value_Kind = List_Kind)
   is
      F, Path : Fields;
      Allowed : Mask := [Path_F | Kind_F => True, others => False];
      St      : Boolean;
   begin
      V := (others => <>);
      Good := False;
      if not Annotation
               (Root,
                Table,
                (if Tree
                 then
                   (if Metadata
                    then "filesystem_tree_metadata_v1"
                    else "filesystem_tree_v1")
                 else
                   (if Metadata
                    then "filesystem_entry_metadata_v1"
                    else "filesystem_entry_v1")))
      then
         return;
      end if;
      Allowed (Size_F) := Metadata;
      Allowed (Children_F) := Tree;
      Allowed (Complete_F) := Tree;
      Collect (Data, Root, Table, Allowed, F, St);
      if not St or not F.Seen (Path_F) or not F.Seen (Kind_F) then
         return;
      end if;
      if not Plain (F.Values (Path_F), Struct_Kind) then
         return;
      end if;
      Collect
        (Data,
         F.Values (Path_F),
         Table,
         [Raw_F | Text_F => True, others => False],
         Path,
         St);
      if not St
        or not Path.Seen (Raw_F)
        or not Plain (Path.Values (Raw_F), Blob_Kind)
      then
         return;
      end if;
      V.Path := Path.Values (Raw_F);
      if Path.Seen (Text_F)
        and then (not Plain (Path.Values (Text_F), String_Kind)
                  or else Slice (Data, V.Path.First, V.Path.Length)
                          /= Slice
                               (Data,
                                Path.Values (Text_F).First,
                                Path.Values (Text_F).Length))
      then
         return;
      end if;
      declare
         K : constant String := Symbol (Data, F.Values (Kind_F), Table);
      begin
         V.Kind_Code :=
           (if K = "file"
            then 1
            elsif K = "directory"
            then 2
            elsif K = "symlink"
            then 3
            elsif K = "special"
            then 4
            else 0);
      end;
      if V.Kind_Code = 0 then
         return;
      end if;
      if F.Seen (Size_F) then
         V.Size := F.Values (Size_F);
         if V.Kind_Code /= 1
           or not Plain (V.Size, Int_Kind)
           or V.Size.Negative
           or V.Size.Length > 8
         then
            return;
         end if;
         V.Has_Size := True;
      end if;
      if Tree and V.Kind_Code = 2 then
         if not F.Seen (Children_F)
           or not F.Seen (Complete_F)
           or not Plain (F.Values (Children_F), List_Kind)
           or not Plain (F.Values (Complete_F), Bool_Kind)
         then
            return;
         end if;
         V.Children := F.Values (Children_F);
         V.Complete := F.Values (Complete_F).Bool;
      elsif F.Seen (Children_F) or F.Seen (Complete_F) then
         return;
      else
         V.Complete := True;
      end if;
      Good := True;
   end Read_Entry;

   --  Help prose is terminal-safe too: controls and non-ASCII bytes are
   --  escaped rather than interpreted by the terminal.
   procedure Prose
     (Value  : String;
      Buffer : in out String;
      Used   : in out Natural;
      Status : in out Status_Type)
   with Pre => Used <= Buffer'Length, Post => Used <= Buffer'Length
   is
      Hex : constant String := "0123456789abcdef";
      B   : Natural;
   begin
      for C of Value loop
         pragma Loop_Invariant (Used <= Buffer'Length);
         B := Character'Pos (C);
         if B in 32 .. 126 then
            Put (Buffer, Used, C, Status);
         else
            Append
              (Buffer,
               Used,
               "\x" & Hex (1 + B / 16) & Hex (1 + B mod 16),
               Status);
         end if;
      end loop;
   end Prose;
   procedure Line
     (Data     : String;
      V        : Entry_View;
      Basename : Boolean;
      Buffer   : in out String;
      Used     : in out Natural;
      Status   : in out Status_Type)
   with
     Pre  => Fits (V, Data'Length) and then Used <= Buffer'Length,
     Post => Used <= Buffer'Length
   is
      Start         : Natural := 0;
      N             : Natural;
      Digits_Buffer : String (1 .. 32);
      S             : Status_Type;
   begin
      if Basename then
         for J in 0 .. V.Path.Length loop
            pragma Loop_Invariant (Start <= V.Path.Length);
            if J < V.Path.Length
              and then Byte (Data, V.Path.First + J) = 47
              and then J + 1 < V.Path.Length
            then
               Start := J + 1;
            end if;
         end loop;
      end if;
      Append
        (Buffer,
         Used,
         (case V.Kind_Code is
            when 1      => "[file] ",
            when 2      => "[directory] ",
            when 3      => "[symlink] ",
            when others => "[special] "),
         Status);
      Text.Quoted
        (Slice (Data, V.Path.First + Start, V.Path.Length - Start),
         '"',
         Buffer,
         Used,
         Status,
         Byte_Mode => True);
      if V.Has_Size then
         Numbers.Image
           (Slice (Data, V.Size.First, V.Size.Length),
            8,
            False,
            Digits_Buffer,
            N,
            S);
         if S /= OK then
            Status := S;
            return;
         end if;
         Append (Buffer, Used, "  " & Digits_Buffer (1 .. N) & " B", Status);
      end if;
      if not V.Complete then
         Append (Buffer, Used, " [incomplete]", Status);
      end if;
      Append (Buffer, Used, LF, Status);
   end Line;

   procedure Render_Help
     (Data   : String;
      Root   : Event;
      Table  : Symbols.Table;
      Buffer : in out String;
      Used   : in out Natural;
      Good   : out Boolean;
      Status : in out Status_Type)
   with
     Pre  =>
       Data'Last < Positive'Last
       and then Fits (Root, Data'Length)
       and then Symbols.Valid (Table)
       and then Used <= Buffer'Length,
     Post => Used <= Buffer'Length
   is
      F, Item   : Fields;
      E         : Event;
      Offset    : Natural;
      Found, St : Boolean;
      procedure Write (E : Event)
      with
        Pre  => Fits (E, Data'Length) and then Used <= Buffer'Length,
        Post => Used <= Buffer'Length
      is
      begin
         if not Plain (E, String_Kind) then
            Good := False;
            return;
         end if;
         Prose (Slice (Data, E.First, E.Length), Buffer, Used, Status);
      end Write;
   begin
      Good := False;
      Collect
        (Data,
         Root,
         Table,
         [Command_F
          | Summary_F
          | Usage_F
          | Arguments_F
          | Options_F
          | Examples_F => True,
          others       => False],
         F,
         St);
      if not St then
         return;
      end if;
      for K in Command_F .. Examples_F loop
         if not F.Seen (K) then
            return;
         end if;
      end loop;
      if not Plain (F.Values (Command_F), String_Kind) then
         return;
      end if;
      Good := True;
      Append (Buffer, Used, "Usage: ", Status);
      Write (F.Values (Usage_F));
      Append (Buffer, Used, LF, Status);
      Write (F.Values (Summary_F));
      Append (Buffer, Used, LF, Status);
      for Section in Arguments_F .. Examples_F loop
         pragma Loop_Invariant (Used <= Buffer'Length);
         if not Plain (F.Values (Section), List_Kind) then
            Good := False;
            return;
         end if;
         Append
           (Buffer,
            Used,
            LF
            & (case Section is
                 when Arguments_F => "Arguments:",
                 when Options_F   => "Options:",
                 when others      => "Examples:")
            & LF,
            Status);
         Offset := 0;
         loop
            pragma
              Loop_Invariant
                (Offset <= F.Values (Section).Length
                   and Used <= Buffer'Length);
            pragma
              Loop_Variant (Decreases => F.Values (Section).Length - Offset);
            Child (Data, F.Values (Section), Offset, E, Found);
            exit when not Found;
            Append (Buffer, Used, "  ", Status);
            if Section = Examples_F then
               Write (E);
            else
               if not Plain (E, Struct_Kind) then
                  Good := False;
                  return;
               end if;
               Collect
                 (Data,
                  E,
                  Table,
                  (if Section = Arguments_F
                   then
                     [Name_F | Summary_F | Default_F | Multiple_F => True,
                      others                                      => False]
                   else
                     [Long_F
                      | Short_F
                      | Summary_F
                      | Default_F
                      | Changes_F
                      | Value_Name_F => True,
                      others         => False]),
                  Item,
                  St);
               if not St
                 or not Item.Seen (Summary_F)
                 or not Item.Seen (Default_F)
               then
                  Good := False;
                  return;
               end if;
               if Section = Arguments_F then
                  if not Item.Seen (Name_F)
                    or not Item.Seen (Multiple_F)
                    or not Plain (Item.Values (Multiple_F), Bool_Kind)
                    or not Plain (Item.Values (Default_F), String_Kind)
                  then
                     Good := False;
                     return;
                  end if;
                  Write (Item.Values (Name_F));
               else
                  if not Item.Seen (Long_F)
                    or not Item.Seen (Changes_F)
                    or not Plain (Item.Values (Changes_F), Bool_Kind)
                    or not Plain (Item.Values (Default_F), Bool_Kind)
                  then
                     Good := False;
                     return;
                  end if;
                  Write (Item.Values (Long_F));
                  if Item.Seen (Value_Name_F) then
                     Append (Buffer, Used, " ", Status);
                     Write (Item.Values (Value_Name_F));
                  end if;
                  if Item.Seen (Short_F) then
                     Append (Buffer, Used, ", ", Status);
                     Write (Item.Values (Short_F));
                  end if;
               end if;
               Append (Buffer, Used, "  ", Status);
               Write (Item.Values (Summary_F));
               if Section = Arguments_F then
                  Append (Buffer, Used, " (default: ", Status);
                  Write (Item.Values (Default_F));
                  Append (Buffer, Used, ")", Status);
               elsif Item.Values (Default_F).Bool then
                  Append (Buffer, Used, " (default: true)", Status);
               end if;
            end if;
            Append (Buffer, Used, LF, Status);
            if not Good or Status /= OK then
               return;
            end if;
         end loop;
      end loop;
   end Render_Help;

   procedure Render
     (Data    : String;
      Root    : Event;
      Table   : Symbols.Table;
      Buffer  : in out String;
      Used    : out Natural;
      Handled : out Boolean;
      Status  : out Status_Type)
   is
      Tree              : constant Boolean :=
        Annotation (Root, Table, "filesystem_tree_v1")
        or Annotation (Root, Table, "filesystem_tree_metadata_v1");
      Metadata          : constant Boolean :=
        Annotation (Root, Table, "filesystem_entry_metadata_v1")
        or Annotation (Root, Table, "filesystem_tree_metadata_v1");
      V                 : Entry_View;
      Good, Found, More : Boolean;
      E, Preview        : Event;
      Offset            : Natural;
      type Frame is record
         Children : Event;
         Offset   : Natural := 0;
         Last     : Boolean := True;
      end record;
      type Frames is array (1 .. Max_Depth) of Frame;
      Stack             : Frames := [others => <>];
      Depth             : Natural range 0 .. Max_Depth := 0;
   begin
      Used := 0;
      Status := OK;
      Handled := False;
      if not Recognized (Root, Table) then
         return;
      end if;
      if Annotation (Root, Table, "command_help_v1") then
         Render_Help (Data, Root, Table, Buffer, Used, Handled, Status);
      else
         Read_Entry (Data, Root, Table, Tree, Metadata, V, Good);
         if not Good then
            return;
         end if;
         Line (Data, V, False, Buffer, Used, Status);
         if Tree and V.Kind_Code = 2 then
            Depth := 1;
            Stack (Depth).Children := V.Children;
         end if;
         --  Each iteration consumes an encoded child or pops a list. There
         --  are fewer such operations than bytes in a well-formed tree.
         for Step in 1 .. Data'Length loop
            pragma Loop_Invariant (Used <= Buffer'Length);
            pragma
              Loop_Invariant
                (for all J in 1 .. Depth =>
                   Fits (Stack (J).Children, Data'Length)
                   and then Stack (J).Children.Value_Kind = List_Kind
                   and then Stack (J).Offset <= Stack (J).Children.Length);
            exit when Depth = 0 or Status /= OK;
            Child
              (Data, Stack (Depth).Children, Stack (Depth).Offset, E, Found);
            if not Found then
               Depth := Depth - 1;
            else
               Offset := Stack (Depth).Offset;
               Child (Data, Stack (Depth).Children, Offset, Preview, More);
               Stack (Depth).Last := not More;
               Read_Entry (Data, E, Table, True, Metadata, V, Good);
               if not Good then
                  Used := 0;
                  return;
               end if;
               for J in 1 .. Depth - 1 loop
                  pragma Loop_Invariant (Used <= Buffer'Length);
                  Append
                    (Buffer,
                     Used,
                     (if Stack (J).Last then "    " else "|   "),
                     Status);
               end loop;
               Append
                 (Buffer, Used, (if More then "|-- " else "`-- "), Status);
               Line (Data, V, True, Buffer, Used, Status);
               if V.Kind_Code = 2 then
                  if Depth = Max_Depth then
                     Status := Resource_Limit;
                     exit;
                  end if;
                  Depth := Depth + 1;
                  Stack (Depth) := (V.Children, 0, True);
               end if;
            end if;
         end loop;
         if Depth /= 0 and Status = OK then
            Status := Resource_Limit;
         end if;
         Handled := True;
      end if;
      if not Handled then
         Used := 0;
         Status := OK;
      end if;
   end Render;
end Display_Rendering;
