with Command_Protocol; use Command_Protocol;

package Display_Description is
   Help_Option : constant := 1;
   Type_Option : constant := 2;
   Options     : constant Option_Array :=
     [(T ("help"), 'h', T ("Show this help in plain text."), False, False),
      (T ("type"),
       Character'Val (0),
       T
         ("Emit the normal input/output contract as binary Ion without reading input."),
       False,
       False)];
   Info        : constant Command_Descriptor :=
     (T ("display"),
      T ("Render a binary Ion 1.0 stream as escaped, indented Ion text."),
      T ("display [--help | --type] [--] [FILE|-]"),
      T ("FILE"),
      T
        ("Read binary Ion from this file, or stdin when omitted or -. Text Ion input is deferred."),
      T ("stdin"),
      False);
end Display_Description;
