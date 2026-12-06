package body Unified_Patches
  with SPARK_Mode
is
   function Interpret (Old, Patch : String; S : Cursor) return Outcome
   is (declare
         T : constant Transition := Step (Old, Patch, S);
       begin
         (case T.Kind is
            when Reject => Failure,
            when Finish => (True, 0),
            when others =>
              (declare
                 Rest : constant Outcome := Interpret (Old, Patch, T.After);
               begin
                 (if Rest.Success
                  then (True, Width (T) + Rest.Length)
                  else Failure))));

   function Byte_At
     (Old, Patch : String; S : Cursor; I : Positive) return Character
   is (declare
         T : constant Transition := Step (Old, Patch, S);
       begin
         (if T.Kind in Reject | Finish
          then ASCII.NUL
          elsif I > Width (T)
          then Byte_At (Old, Patch, T.After, I - Width (T))
          elsif T.Kind = Copy_Source
          then Old (T.First + (I - 1))
          else Patch (T.First + (I - 1))));

   procedure End_Proof (Old, Patch, Target : String; S : Cursor) is
   begin
      null;
   end End_Proof;

   procedure Prepend_Proof
     (Old, Patch, Target : String; S : Cursor; W : Natural)
   is
      T : constant Transition := Step (Old, Patch, S);
   begin
      for I in W + 1 .. Target'Length loop
         if I > W + Width (T) then
            pragma
              Assert
                (Byte_At (Old, Patch, T.After, I - W - Width (T))
                   = Target (I));
         elsif T.Kind = Copy_Source then
            pragma Assert (Old (T.First + (I - W - 1)) = Target (I));
         else
            pragma Assert (Patch (T.First + (I - W - 1)) = Target (I));
         end if;
         pragma
           Loop_Invariant
             (for all J in W + 1 .. I =>
                Byte_At (Old, Patch, S, J - W) = Target (J));
      end loop;
   end Prepend_Proof;

   procedure Prepend_Silent (Old, Patch, Target : String; S, Next : Cursor) is
   begin
      pragma Assert (Step (Old, Patch, S).After = Next);
      Prepend_Proof (Old, Patch, Target, S, 0);
   end Prepend_Silent;

   procedure Lift (Old, Patch, Target : String; S : Cursor; W : Natural)
   with
     Ghost,
     Pre  =>
       Supported (Old, Patch)
       and then Fits (S, Old'Length, Patch'Length)
       and then Target'First = 1
       and then Target'Length <= Max_Input
       and then W <= Target'Length
       and then (declare
                   T : constant Transition := Step (Old, Patch, S);
                 begin
                   T.Kind in Consume .. Copy_Patch
                   and then Width (T) <= Target'Length - W
                   and then (case T.Kind is
                               when Copy_Source =>
                                 Target (W + 1 .. W + Width (T))
                                 = Old (T.First .. T.Last),
                               when Copy_Patch  =>
                                 Target (W + 1 .. W + Width (T))
                                 = Patch (T.First .. T.Last),
                               when others      => True)),
     Post =>
       (declare
          T : constant Transition := Step (Old, Patch, S);
        begin
          (if Describes (Old, Patch, Target, T.After, W + Width (T))
           then Describes (Old, Patch, Target, S, W)))
   is
      T : constant Transition := Step (Old, Patch, S);
   begin
      if Describes (Old, Patch, Target, T.After, W + Width (T)) then
         Prepend_Proof (Old, Patch, Target, S, W);
      end if;
   end Lift;

   function Matches (Old, Patch, Target : String) return Boolean is
      S : Cursor := Start;
      W : Natural := 0;
   begin
      if Has_Nul (Old) or else Has_Nul (Patch) then
         return False;
      end if;
      loop
         pragma
           Loop_Invariant
             (Fits (S, Old'Length, Patch'Length) and then W <= Target'Length);
         pragma
           Loop_Invariant
             (if Describes (Old, Patch, Target, S, W)
                then Describes (Old, Patch, Target, Start, 0));
         pragma Loop_Variant (Increases => S.Source + S.Patch);
         declare
            T : constant Transition := Step (Old, Patch, S);
            N : constant Natural := Width (T);
         begin
            if T.Kind = Reject then
               return False;
            elsif T.Kind = Finish then
               if W = Target'Length then
                  End_Proof (Old, Patch, Target, S);
                  return True;
               end if;
               return False;
            elsif N > Target'Length - W
              or else (T.Kind = Copy_Source
                       and then Target (W + 1 .. W + N)
                                /= Old (T.First .. T.Last))
              or else (T.Kind = Copy_Patch
                       and then Target (W + 1 .. W + N)
                                /= Patch (T.First .. T.Last))
            then
               return False;
            end if;
            Lift (Old, Patch, Target, S, W);
            W := W + N;
            S := T.After;
         end;
      end loop;
   end Matches;

   procedure Apply
     (Old, Patch : String; Buffer : out String; Result : out Outcome)
   is
      S : Cursor := Start;
      W : Total := 0;
   begin
      Buffer := [others => ASCII.NUL];
      Result := Failure;
      if Has_Nul (Old) or else Has_Nul (Patch) then
         return;
      end if;
      loop
         pragma Loop_Invariant (Fits (S, Old'Length, Patch'Length));
         pragma Loop_Invariant (W <= S.Source + S.Patch);
         pragma
           Loop_Invariant
             (Interpret (Old, Patch, Start).Success
                = Interpret (Old, Patch, S).Success);
         pragma
           Loop_Invariant
             (if Interpret (Old, Patch, S).Success
                then
                  Interpret (Old, Patch, Start).Length
                  = W + Interpret (Old, Patch, S).Length);
         pragma
           Loop_Invariant
             (for all I in 1 .. W =>
                Buffer (I) = Byte_At (Old, Patch, Start, I));
         pragma
           Loop_Invariant
             (for all I in W + 1 .. Old'Length + Patch'Length =>
                Byte_At (Old, Patch, Start, I)
                = Byte_At (Old, Patch, S, I - W));
         pragma Loop_Variant (Increases => S.Source + S.Patch);
         declare
            T : constant Transition := Step (Old, Patch, S);
            N : constant Natural := Width (T);
         begin
            case T.Kind is
               when Reject      =>
                  return;

               when Finish      =>
                  Result := (True, W);
                  return;

               when Copy_Source =>
                  Buffer (W + 1 .. W + N) := Old (T.First .. T.Last);

               when Copy_Patch  =>
                  Buffer (W + 1 .. W + N) := Patch (T.First .. T.Last);

               when Consume     =>
                  null;
            end case;
            pragma
              Assert
                (for all I in W + 1 .. W + N =>
                   Byte_At (Old, Patch, S, I - W) = Buffer (I));
            pragma
              Assert
                (for all I in W + N + 1 .. Old'Length + Patch'Length =>
                   Byte_At (Old, Patch, S, I - W)
                   = Byte_At (Old, Patch, T.After, I - (W + N)));
            W := W + N;
            S := T.After;
         end;
      end loop;
   end Apply;
end Unified_Patches;
