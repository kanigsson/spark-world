with Ada.Command_Line;
with Ada.Exceptions;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with Command_Protocol;
with GNAT.OS_Lib;
with Ion;
with Ion.Builders;
with Ion.Documents;
with Ion.Reader;
with Ion.Symbols;
with Ion_Tool_IO;
with Manipulation.Parser;
with Manipulation.Typing;
with Manipulation.Runtime;
with Stream_Types;

package body Ion_Tools_Main is
   procedure Run (Mode : Manipulation.Operation) is
      use Ion;
      use Manipulation;
      use type Documents.Error_Kind;
      use Command_Protocol;
      function Name return String
      is (case Mode is
            when Require_Operation => "ion-require",
            when Where_Operation   => "ion-where",
            when Project_Operation => "ion-project",
            when Map_Operation     => "ion-map",
            when others            => "ion-fold");
      Help_Descriptor                                                  :
        constant Option_Descriptor :=
          (T ("help"),
           'h',
           T ("Emit structured help without reading stdin."),
           False,
           False,
           T (""));
      Type_Descriptor                                                  :
        constant Option_Descriptor :=
          (T ("type"),
           Character'Val (0),
           T ("Emit the quantified type scheme for these arguments."),
           False,
           False,
           T (""));
      Options                                                          :
        constant Option_Array :=
          (if Mode = Where_Operation
           then
             [Help_Descriptor,
              Type_Descriptor,
              (T ("not"),
               Character'Val (0),
               T ("Invert the predicate."),
               False,
               False,
               T (""))]
           elsif Mode = Fold_Operation
           then
             [Help_Descriptor,
              Type_Descriptor,
              (T ("init"),
               Character'Val (0),
               T
                 ("Constant initializer expression; determines the accumulator type."),
               False,
               True,
               T ("INIT"))]
           else [Help_Descriptor, Type_Descriptor]);
      Info                                                             :
        constant Command_Descriptor :=
          (T (Name),
           T ("Transform typed binary Ion streams."),
           T
             (Name
              & (if Mode = Fold_Operation then " --init INIT" else "")
              & " [--help | --type] [--] EXPR"),
           T ("EXPR"),
           T
             (if Mode in Require_Operation | Project_Operation
              then "Comma-separated field names/paths."
              elsif Mode = Fold_Operation
              then
                "Step expression; acc denotes the accumulator. --init supplies a constant expression."
              else
                "Field paths, literals, records/lists, arithmetic, comparisons and boolean operators."),
           T (""),
           False);
      Examples                                                         :
        constant Text_Array :=
          [T
             ("ion-files --metadata . | ion-require size | ion-where 'size > 1048576' | ion-project path,size | ion-display")];
      Expr, Init                                                       :
        Unbounded_String;
      Expression_Given, Has_Init, Help, Type_Info, Invert, End_Options :
        Boolean := False;
      P, Initial                                                       :
        Program;
      Types                                                            :
        Stream_Types.Arena;
      St                                                               :
        Status_Type := OK;
      type String_Access is access String;
      type Document_Access is access Documents.Document;
      Input, Output, Acc_Buffer, Swap                                  :
        String_Access;
      D, Acc_D                                                         :
        Document_Access;
      R                                                                :
        Reader.State;
      Acc_Table                                                        :
        Symbols.Table;
      Build                                                            :
        Builders.State;
      Result                                                           :
        Runtime.Evaluation;
      Used, Acc_Used                                                   :
        Natural := 0;
      EOF                                                              :
        Boolean;
      J                                                                :
        Positive := 1;
      procedure Error (Message : String) is
      begin
         Ion_Tool_IO.Diagnostic (Name, Message);
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      end Error;
      procedure Check is
      begin
         if St /= OK then
            raise Ion_Tool_IO.IO_Error
              with
                Status_Type'Image (St)
                & ": "
                & (if P.Error.Length /= 0
                   then Stream_Types.Image (P.Error)
                   elsif Types.Error.Length /= 0
                   then Stream_Types.Image (Types.Error)
                   elsif Result.Error.Length /= 0
                   then Stream_Types.Image (Result.Error)
                   else "invalid typed Ion or resource limit");
         end if;
      end Check;
      procedure Compile is
      begin
         if not Expression_Given then
            raise Ion_Tool_IO.IO_Error
              with "expected one expression; see --help";
         end if;
         if Mode = Fold_Operation then
            if not Has_Init then
               raise Ion_Tool_IO.IO_Error with "ion-fold requires --init INIT";
            end if;
            Parser.Compile (To_String (Init), Map_Operation, Initial, St);
            for N in 1 .. Initial.Count loop
               if Initial.Nodes (N).Kind in Field_Expr | Acc_Expr | Has_Expr
               then
                  raise Ion_Tool_IO.IO_Error
                    with "initializer must be a constant expression";
               end if;
            end loop;
            Typing.Infer (Initial, Types, St);
         end if;
         if St /= OK then
            P.Error := Initial.Error;
            Check;
         end if;
         Parser.Compile (To_String (Expr), Mode, P, St);
         Typing.Infer
           (P,
            Types,
            St,
            (if Mode = Fold_Operation then Initial.Signature.Output else 0));
         Check;
      end Compile;
   begin
      while J <= Ada.Command_Line.Argument_Count loop
         declare
            Arg   : constant String := Ada.Command_Line.Argument (J);
            Found : Natural;
         begin
            if not End_Options and Arg = "--" then
               End_Options := True;
            elsif not End_Options and Arg = "--init" then
               if Mode /= Fold_Operation
                 or Has_Init
                 or J = Ada.Command_Line.Argument_Count
               then
                  raise Ion_Tool_IO.IO_Error
                    with "--init expects one initializer for ion-fold";
               end if;
               J := J + 1;
               Init := To_Unbounded_String (Ada.Command_Line.Argument (J));
               Has_Init := True;
            elsif not End_Options
              and then (Arg = "-h"
                        or else (Arg'Length > 1
                                 and then Arg (Arg'First .. Arg'First + 1)
                                          = "--"))
            then
               Found := Find (Options, Arg);
               case Found is
                  when 1      =>
                     Help := True;

                  when 2      =>
                     Type_Info := True;

                  when 3      =>
                     if Mode /= Where_Operation then
                        raise Ion_Tool_IO.IO_Error
                          with "--not is an ion-where option";
                     end if;
                     Invert := True;

                  when others =>
                     raise Ion_Tool_IO.IO_Error
                       with "unknown option; see --help";
               end case;
            elsif Expression_Given then
               raise Ion_Tool_IO.IO_Error
                 with "expected one quoted expression; see --help";
            else
               Expr := To_Unbounded_String (Arg);
               Expression_Given := True;
            end if;
         end;
         J := J + 1;
      end loop;
      if Help and Type_Info then
         raise Ion_Tool_IO.IO_Error
           with "--help and --type are mutually exclusive";
      end if;
      if Has_Init and Mode /= Fold_Operation then
         raise Ion_Tool_IO.IO_Error with "unexpected initializer";
      end if;
      if Expression_Given or not Help then
         Compile;
      end if;
      if Help or Type_Info then
         declare
            B : String (1 .. 262_144) := [others => ' '];
         begin
            if Help then
               Command_Protocol.Help (Info, Options, Examples, B, Build, St);
            else
               Begin_Typed_Contract
                 (Name, True, False, True, Types, P.Signature, B, Build, St);
               End_Contract (B, Build, St);
            end if;
            Check;
            Ion_Tool_IO.Emit (B (1 .. Build.Used), Build.Table);
            return;
         end;
      end if;
      Input := new String'(1 .. 16 * 1024 * 1024 => ' ');
      Output := new String'(1 .. 16 * 1024 * 1024 => ' ');
      Acc_Buffer := new String'(1 .. 16 * 1024 * 1024 => ' ');
      D := new Documents.Document;
      Acc_D := new Documents.Document;
      if Mode = Fold_Operation then
         Runtime.Evaluate
           (Initial,
            "",
            D.all,
            R.Symbol_Table,
            "",
            Acc_D.all,
            Acc_Table,
            Result,
            St);
         Check;
         Runtime.Emit
           (Initial,
            Result,
            "",
            D.all,
            R.Symbol_Table,
            "",
            Acc_D.all,
            Acc_Table,
            Acc_Buffer.all,
            Build,
            St);
         Check;
         Acc_Used := Build.Used;
         Acc_Table := Build.Table;
         Documents.Read
           (Acc_Buffer (1 .. Acc_Used), Acc_Table, Acc_D.all, St, True);
         Check;
      end if;
      Ion_Tool_IO.Send (Version_Marker);
      loop
         Ion_Tool_IO.Read_Value
           (GNAT.OS_Lib.Standin, Input.all, R, D.all, Used, EOF, St);
         if St /= OK and D.Error = Documents.Duplicate_Field then
            raise Ion_Tool_IO.IO_Error
              with
                "duplicate field "
                & (if Symbols.Exists (R.Symbol_Table, D.Error_Field)
                   then Symbols.Text (R.Symbol_Table, D.Error_Field)
                   else "<unknown>")
                & " at value byte offset"
                & Natural'Image (D.Error_Offset);
         end if;
         Check;
         exit when EOF;
         Runtime.Evaluate
           (P,
            Input (1 .. Used),
            D.all,
            R.Symbol_Table,
            Acc_Buffer (1 .. Acc_Used),
            Acc_D.all,
            Acc_Table,
            Result,
            St);
         Check;
         if Invert then
            Result.Keep := not Result.Keep;
         end if;
         if Result.Keep then
            Build := (others => <>);
            Runtime.Emit
              (P,
               Result,
               Input (1 .. Used),
               D.all,
               R.Symbol_Table,
               Acc_Buffer (1 .. Acc_Used),
               Acc_D.all,
               Acc_Table,
               Output.all,
               Build,
               St);
            Check;
            if Mode = Fold_Operation then
               Swap := Acc_Buffer;
               Acc_Buffer := Output;
               Output := Swap;
               Acc_Used := Build.Used;
               Acc_Table := Build.Table;
               Documents.Read
                 (Acc_Buffer (1 .. Acc_Used), Acc_Table, Acc_D.all, St, True);
               Check;
            else
               Ion_Tool_IO.Emit (Output (1 .. Build.Used), Build.Table);
            end if;
         end if;
      end loop;
      if Mode = Fold_Operation then
         Ion_Tool_IO.Emit (Acc_Buffer (1 .. Acc_Used), Acc_Table);
      end if;
   exception
      when Ion_Tool_IO.Broken_Pipe =>
         null;
      when E : Ion_Tool_IO.IO_Error =>
         Error (Ada.Exceptions.Exception_Message (E));
   end Run;
end Ion_Tools_Main;
