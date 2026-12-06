package body Repo_Search
  with SPARK_Mode
is
   function In_Path (Name, Scope : String) return Boolean
   is (Scope'Length > 0
       and then (Name = Scope
                 or else (Scope'Length < Name'Length
                          and then Name (Name'First + Scope'Length) = '/'
                          and then Name
                                     (Name'First
                                      .. Name'First + (Scope'Length - 1))
                                   = Scope)));

   function Next
     (Text, Pattern : String; Spans : Line_Spans; From : Cursor) return Cursor
   is
      C : Cursor := From;
   begin
      while C.Pos < Text'Length loop
         pragma Loop_Invariant (C.Pos >= From.Pos and then Valid (Text, C));
         pragma
           Loop_Invariant
             (for all J in From.Pos .. C.Pos - 1 =>
                not Eligible (Text, Pattern, Spans, J));
         pragma Loop_Variant (Increases => C.Pos);
         declare
            Hit : constant Offset := Find (Text, Pattern, C.Pos, Text'Length);
         begin
            while C.Pos < Hit loop
               pragma
                 Loop_Invariant
                   (Valid (Text, C) and then C.Pos in From.Pos .. Hit);
               pragma
                 Loop_Invariant
                   (for all J in From.Pos .. C.Pos - 1 =>
                      not Eligible (Text, Pattern, Spans, J));
               pragma
                 Loop_Invariant
                   (for all J in C.Pos .. Hit - 1 =>
                      not Matches (Text, Pattern, J, Text'Length));
               pragma Loop_Variant (Increases => C.Pos);
               C := Following (Text, C);
            end loop;
            if Hit = Text'Length or else Includes (Spans, C.Line) then
               return C;
            end if;
            C := Following (Text, C);
         end;
      end loop;
      return C;
   end Next;

   procedure Page
     (Text, Pattern : String;
      Spans         : Line_Spans;
      From          : Cursor;
      Hits          : out Results;
      Used          : out Natural;
      Resume        : out Cursor)
   is
      Hit : Cursor;
   begin
      Hits := (others => Start);
      Used := 0;
      Resume := From;
      while Used < Hits'Length loop
         pragma
           Loop_Invariant (Used <= Hits'Length and then Valid (Text, Resume));
         pragma
           Loop_Invariant
             (for all I in 1 .. Used =>
                Valid (Text, Hits (I))
                and then Hits (I).Pos < Text'Length
                and then Hits (I)
                         = Next
                             (Text,
                              Pattern,
                              Spans,
                              (if I = 1
                               then From
                               else Following (Text, Hits (I - 1)))));
         pragma
           Loop_Invariant
             (Resume
                = (if Used = 0 then From else Following (Text, Hits (Used))));
         pragma Loop_Variant (Increases => Used);
         Hit := Next (Text, Pattern, Spans, Resume);
         if Hit.Pos = Text'Length then
            Resume := Hit;
            return;
         end if;
         Used := Used + 1;
         Hits (Used) := Hit;
         Resume := Following (Text, Hit);
      end loop;
   end Page;
end Repo_Search;
