with Command_Protocol; use Command_Protocol;

package Display_Description
  with SPARK_Mode
is
   Help_Option : constant := 1;
   Type_Option : constant := 2;
   Ion_Option  : constant := 3;
   Options     : constant Option_Array :=
     [(T ("help"),
       'h',
       T ("Show this help in plain text."),
       False,
       False,
       T ("")),
      (T ("type"),
       Character'Val (0),
       T
         ("Emit the normal input/output contract as binary Ion without reading input."),
       False,
       False,
       T ("")),
      (T ("ion"),
       Character'Val (0),
       T ("Render every value as generic Ion text."),
       False,
       False,
       T (""))];
   Info        : constant Command_Descriptor :=
     (T ("ion-display"),
      T
        ("Render binary Ion with file, tree and help views; other values use Ion text."),
      T ("ion-display [--ion] [--help | --type] [--] [FILE|-]"),
      T ("FILE"),
      T
        ("Read binary Ion from this file, or stdin when omitted or -. Text Ion input is deferred."),
      T ("stdin"),
      False);
end Display_Description;
