with Command_Protocol; use Command_Protocol;

package Files_Description
  with SPARK_Mode
is
   Help_Option     : constant := 1;
   Type_Option     : constant := 2;
   All_Option      : constant := 3;
   Metadata_Option : constant := 4;
   Tree_Option     : constant := 5;
   Options         : constant Option_Array :=
     [(T ("help"),
       'h',
       T ("Emit structured help in Ion."),
       False,
       False,
       T ("")),
      (T ("type"),
       Character'Val (0),
       T ("Describe normal input/output types without filesystem access."),
       False,
       False,
       T ("")),
      (T ("all"),
       'a',
       T ("Include hidden entries; omit the . and .. directory entries."),
       False,
       False,
       T ("")),
      (T ("metadata"),
       Character'Val (0),
       T
         ("Include available regular-file sizes in bytes; changes the output type."),
       False,
       True,
       T ("")),
      (T ("tree"),
       Character'Val (0),
       T ("Emit nested directory trees; changes the output type."),
       False,
       True,
       T (""))];
   Info            : constant Command_Descriptor :=
     (T ("ion-files"),
      T ("List directory entries as a stream of structured Ion records."),
      T
        ("ion-files [--all] [--metadata] [--tree] [--help | --type] [--] [PATH ...]"),
      T ("PATH"),
      T
        ("List a directory's children by default; --tree reports each operand and its descendants."),
      T ("."),
      True);
   Examples        : constant Text_Array :=
     [T ("ion-files | ion-display"),
      T ("ion-files --metadata . | ion-display"),
      T ("ion-files --tree . | ion-display"),
      T ("ion-files --help | ion-display"),
      T ("ion-files --metadata --type | ion-display")];
end Files_Description;
