unit ShreeLipi.Engine;

interface

uses
  System.SysUtils,
  Winapi.Windows,
  System.Generics.Collections,
  EngineState,
  LayoutModel,
  SendInputHelper,
  Logger;

type
  // M2.1: engine output boundary. The engine decides WHAT to output (
  // translation, pending-state commits, backspace) and routes each decision as a
  // discrete action through this seam. The OUTPUT IMPLEMENTATION (default = the
  // hardened SendInputHelper-backed layer) owns physical injection. Tests capture
  // these actions to verify engine decisions without sending real keystrokes.

  TEngineOutputAction = (
    eoEmitText,        // payload = text to insert (via SendUnicodeText (
    eoEmitBackspace,   // no payload --- explicit backspace decision (via SendBackspace (
    eoResetState        // no payload --- engine cleared/committed its state (via ResetEngineState (
  );
  TEngineOutputHandler = procedure(
    const AAction: TEngineOutputAction;
    const AText: string
  );

procedure SetActiveLayout(ALayout: TKeyboardLayout);
function ProcessKeyChar(const AKey: string): TInjectionOutcome;
// A key typed from the on-screen keyboard. Unlike a physical key there is
// nothing to pass through, so the engine types unmapped keys itself.
function ProcessScreenKey(const AKey: string): TInjectionOutcome;
procedure ResetPendingOnPassThrough;
procedure ResetClusterContext;
procedure SetEngineOutputHandler(AHandler: TEngineOutputHandler);
// Item 9.5: read access to the layout object the engine is currently
// attached to (nil = detached), so callers and tests can verify re-attach
// decisions without reaching into this unit's state.
function EngineActiveLayout: TKeyboardLayout;

implementation

var
  ActiveLayout: TKeyboardLayout = nil;
  OnOutput: TEngineOutputHandler = nil;

{ --------------------------------------------------
  Phase B.2: auto-halant opt-in. A phonetic layout whose halant modifier
  declares "behavior": "join_next" (LayoutFromJson parses that into
  MapType) lets a consonant key pressed while a consonant cluster is open
  become a half-form: the halant glyph joins the new consonant. Legacy
  layouts keep emitting their font-key strings verbatim, and a phonetic
  layout without the tag keeps the explicit-halant-only behavior.
-------------------------------------------------- }
function AutoHalantGlyph(out AHalantGlyph: string): Boolean;
var
  ModRule: TKeyMapping;
begin
  Result := False;
  if (ActiveLayout = nil) or (not SameText(ActiveLayout.LayoutType, 'phonetic')) then
    Exit;
  if not ActiveLayout.Modifiers.TryGetValue('halant', ModRule) then
    Exit;
  if not SameText(ModRule.MapType, 'join_next') then
    Exit;
  AHalantGlyph := ModRule.Glyph;
  Result := True;
end;

procedure SetEngineOutputHandler(AHandler: TEngineOutputHandler);
begin
  // nil restores the default physical output path via SendInputHelper.
  OnOutput := AHandler;
end;

function EngineActiveLayout: TKeyboardLayout;
begin
  Result := ActiveLayout;
end;

{ --------------------------------------------------
  Item 6: emitted-length bookkeeping. Legacy glyphs can span several UTF-16
  code units ("vks", ",%#"), so one Backspace must delete the WHOLE last
  emitted glyph. Every text emission records its unit length; a real backspace
  pops the last length and deletes that many units.
-------------------------------------------------- }
procedure PushEmittedUnits(const AText: string);
begin
  if Length(AText) = 0 then
    Exit;
  // Item 9.1: bounded stack — when full, drop the OLDEST entry so the newest
  // glyphs (and pass-through keys) stay backspace-able with correct counts.
  if Length(gEngineState.EmittedUnits) >= MAX_EMITTED_UNITS then
  begin
    Move(gEngineState.EmittedUnits[1], gEngineState.EmittedUnits[0],
      (MAX_EMITTED_UNITS - 1) * SizeOf(Integer));
    SetLength(gEngineState.EmittedUnits, MAX_EMITTED_UNITS);
  end
  else
    SetLength(gEngineState.EmittedUnits, Length(gEngineState.EmittedUnits) + 1);
  gEngineState.EmittedUnits[High(gEngineState.EmittedUnits)] := Length(AText);
end;

// Returns the unit length of the last emitted glyph, or 1 when nothing is
// tracked (text typed before the engine was enabled, foreign text): fail
// safe to the historical single-backspace behavior.
function PopEmittedUnits: Integer;
begin
  if Length(gEngineState.EmittedUnits) = 0 then
    Exit(1);
  Result := gEngineState.EmittedUnits[High(gEngineState.EmittedUnits)];
  SetLength(gEngineState.EmittedUnits, Length(gEngineState.EmittedUnits) - 1);
end;

// Route an output action through the boundary. With no injected handler the
// actions are dispatched to the hardened SendInputHelper-backed output layer.
// The eoEmitBackspace payload carries the backspace count ('' = one) so the
// decision stays engine-owned while the physical layer stays generic.
function EmitOutput(const AAction: TEngineOutputAction; const AText: string): TInjectionOutcome;
begin
  Result := ioNoOutput;
  if Assigned(OnOutput) then
  begin
    if AAction = eoEmitText then
      PushEmittedUnits(AText);
    OnOutput(AAction, AText);
    Exit(ioSuccess);
  end
  else
  case AAction Of
    eoEmitText:
      begin
        PushEmittedUnits(AText);
        Result := SendUnicodeText(AText);
      end;
    eoEmitBackspace:
      if AText = '' then
        Result := SendBackspace
      else
        Result := SendBackspace(StrToIntDef(AText, 1));
    eoResetState:
      begin
        ResetEngineState;
        Result := ioNoOutput;
      end;
    end;
end;

{ --------------------------------------------------
  Emit any pending pre-base matra / reph ra-glyph that was
  consumed but not yet placed, BEFORE we commit a real glyph or
  fall back. Without this the hook has already swallowed the trigger
  key, so dropping this state loses the matra/ra entirely.
-------------------------------------------------- }
// Phase B.4: the reph rule is located by its "behavior":
// "move_to_cluster_start" tag when one exists, falling back to the
// historical rule name 'reph' (untagged layouts, synthetic/test layouts).
// The pending/flush mechanics are unchanged; only the lookup stops being
// hardcoded to the rule name.
function TryGetRephRule(out ModRule: TKeyMapping): Boolean;
var
  Pair: TPair<string, TKeyMapping>;
begin
  Result := False;
  if ActiveLayout = nil then
    Exit;
  for Pair in ActiveLayout.Modifiers do
    if SameText(Pair.Value.MapType, 'move_to_cluster_start') then
    begin
      ModRule := Pair.Value;
      Exit(True);
    end;
  Result := ActiveLayout.Modifiers.TryGetValue('reph', ModRule);
end;

procedure FlushPendingPreludes(var AOutcome: TInjectionOutcome);
var
  ModRule: TKeyMapping;
begin
  if ActiveLayout = nil then
    Exit;

  if gEngineState.PendingReph then
  begin
    if TryGetRephRule(ModRule) then
      AOutcome := CombineInjectionOutcomes(AOutcome, EmitOutput(eoEmitText, ModRule.Glyph));
    gEngineState.PendingReph := False;
  end;

  if gEngineState.PendingPrebase <> '' then
  begin
    AOutcome := CombineInjectionOutcomes(AOutcome,
      EmitOutput(eoEmitText, gEngineState.PendingPrebase));
    gEngineState.PendingPrebase := '';
  end;
end;

{ --------------------------------------------------
  Unicode syllable placement (layouts with "encoding": "unicode" only).

  Legacy-font layouts store text in VISUAL order, so emitting a consumed
  pre-base matra before the next glyph (FlushPendingPreludes) is right for
  them. Unicode stores text in LOGICAL order: कि is क + ि and र्म is र + ् + म.
  A typewriter (Remington / KrutiDev-style) layout is typed in visual order,
  so for Unicode layouts the engine reorders:

  - Pre-base matra (ि): typed before the consonant, it stays pending until the
    next FULL consonant and is emitted right after it. Half-forms (glyphs that
    end in a virama) pass while it waits, so ि + स् + थ gives स्थि. If the
    cluster is then extended (्र, nukta, or a halant that turns the consonant
    into a half-form) the placed matra is deleted and re-placed behind the
    extension (or made pending again after a halant).
  - Reph (a modifier rule tagged "move_to_cluster_start"): typed after the
    syllable it belongs to, it is moved to the syllable's start by deleting
    the syllable and retyping it as reph + syllable. With no syllable open it
    stays pending and is put in front of the next consonant instead, so the
    typed-first order keeps working.

  The syllable is the run of emissions since its first consonant: consonants
  continue it only after a half-form; vowel signs, nukta and halants extend
  it; anything else closes it. Characters are recognised by their Unicode
  block position (consonants, virama, nukta, combining signs), which is the
  same across the Indic blocks U+0900..U+0DFF.
-------------------------------------------------- }
type
  TUnicodeGlyphKind = (
    ugBase,          // starts with a consonant, does not end in a virama
    ugHalfForm,      // starts with a consonant, ends in a virama (म्)
    ugContinuation,  // starts with a virama or nukta: extends the cluster (्र)
    ugMark,          // starts with a vowel sign / anusvara / visarga
    ugOther          // anything else: digits, punctuation, independent vowels
  );

function IsUnicodeLayout: Boolean;
begin
  Result := (ActiveLayout <> nil) and SameText(ActiveLayout.Encoding, 'unicode');
end;

function IndicOffset(C: Char; out AOffset: Integer): Boolean;
begin
  Result := (Ord(C) >= $0900) and (Ord(C) <= $0DFF);
  if Result then
    AOffset := Ord(C) and $7F
  else
    AOffset := -1;
end;

function IsViramaChar(C: Char): Boolean;
var
  Off: Integer;
  ModRule: TKeyMapping;
begin
  if IndicOffset(C, Off) and (Off = $4D) then
    Exit(True);
  Result := (ActiveLayout <> nil) and
    ActiveLayout.Modifiers.TryGetValue('halant', ModRule) and
    (Length(ModRule.Glyph) = 1) and (ModRule.Glyph[1] = C);
end;

function IsNuktaChar(C: Char): Boolean;
var
  Off: Integer;
begin
  Result := IndicOffset(C, Off) and (Off = $3C);
end;

function IsIndicConsonantChar(C: Char): Boolean;
var
  Off: Integer;
begin
  Result := IndicOffset(C, Off) and
    (((Off >= $15) and (Off <= $39)) or ((Off >= $58) and (Off <= $5F)) or
     ((Ord(C) >= $0979) and (Ord(C) <= $097F)));
end;

function IsIndicCombiningMarkChar(C: Char): Boolean;
var
  Off: Integer;
begin
  Result := IndicOffset(C, Off) and
    ((Off <= $03) or ((Off >= $3A) and (Off <= $4F) and (Off <> $3D)) or
     ((Off >= $51) and (Off <= $57)) or (Off = $62) or (Off = $63));
end;

function EndsWithVirama(const AText: string): Boolean;
begin
  Result := (AText <> '') and IsViramaChar(AText[Length(AText)]);
end;

function ClassifyUnicodeGlyph(const AGlyph: string): TUnicodeGlyphKind;
var
  First: Char;
begin
  if AGlyph = '' then
    Exit(ugOther);
  First := AGlyph[1];
  if IsViramaChar(First) or IsNuktaChar(First) then
    Exit(ugContinuation);
  if IsIndicConsonantChar(First) then
  begin
    if EndsWithVirama(AGlyph) then
      Exit(ugHalfForm);
    Exit(ugBase);
  end;
  if IsIndicCombiningMarkChar(First) then
    Exit(ugMark);
  Result := ugOther;
end;

procedure CloseSyllable;
begin
  gEngineState.SyllablePieces := nil;
  gEngineState.PrebasePlaced := False;
end;

function SyllableOpen: Boolean;
begin
  Result := Length(gEngineState.SyllablePieces) > 0;
end;

function LastSyllablePiece: string;
begin
  if SyllableOpen then
    Result := gEngineState.SyllablePieces[High(gEngineState.SyllablePieces)]
  else
    Result := '';
end;

// The pieces must be exactly the top entries of the emitted-length stack
// before anything is deleted on their behalf. A mismatch (the bounded stack
// dropped entries, or some emission bypassed the bookkeeping) closes the
// syllable instead: no retyping is ever based on a guess.
function SyllableAligned: Boolean;
var
  N, Base, I: Integer;
begin
  N := Length(gEngineState.SyllablePieces);
  Base := Length(gEngineState.EmittedUnits) - N;
  if (N = 0) or (Base < 0) then
    Exit(False);
  for I := 0 to N - 1 do
    if gEngineState.EmittedUnits[Base + I] <>
       Length(gEngineState.SyllablePieces[I]) then
      Exit(False);
  Result := True;
end;

// Emits one syllable piece (one emitted-length stack entry).
function EmitPiece(const AText: string): TInjectionOutcome;
begin
  Result := EmitOutput(eoEmitText, AText);
  if Result <> ioSuccess then
    Exit;
  if Length(gEngineState.SyllablePieces) >= MAX_SYLLABLE_PIECES then
    CloseSyllable;
  SetLength(gEngineState.SyllablePieces, Length(gEngineState.SyllablePieces) + 1);
  gEngineState.SyllablePieces[High(gEngineState.SyllablePieces)] := AText;
end;

// Deletes the last ACount pieces from the screen (one backspace per UTF-16
// unit) and from the bookkeeping. The caller has checked SyllableAligned.
function RetractPieces(ACount: Integer): TInjectionOutcome;
var
  Units, I, Keep: Integer;
begin
  Keep := Length(gEngineState.SyllablePieces) - ACount;
  Units := 0;
  for I := Keep to High(gEngineState.SyllablePieces) do
    Inc(Units, Length(gEngineState.SyllablePieces[I]));
  SetLength(gEngineState.SyllablePieces, Keep);
  SetLength(gEngineState.EmittedUnits, Length(gEngineState.EmittedUnits) - ACount);
  if Units = 1 then
    Result := EmitOutput(eoEmitBackspace, '')
  else
    Result := EmitOutput(eoEmitBackspace, IntToStr(Units));
end;

// Commits pending prelude glyphs the historical way (before the glyph that
// follows). Those glyphs are not syllable pieces, so the syllable closes.
procedure FlushPendingPreludesClosing(var AOutcome: TInjectionOutcome);
begin
  if gEngineState.PendingReph or (gEngineState.PendingPrebase <> '') then
  begin
    CloseSyllable;
    FlushPendingPreludes(AOutcome);
  end;
end;

// Vowel signs, other marks and non-letters: any pending prelude is committed
// first, as before. A sign extends the open syllable; anything else closes it.
function EmitAfterFlush(const AGlyph: string; AExtendsSyllable: Boolean): TInjectionOutcome;
begin
  Result := ioNoOutput;
  FlushPendingPreludesClosing(Result);
  if AExtendsSyllable and SyllableOpen then
    Result := CombineInjectionOutcomes(Result, EmitPiece(AGlyph))
  else
  begin
    CloseSyllable;
    Result := CombineInjectionOutcomes(Result, EmitOutput(eoEmitText, AGlyph));
  end;
end;

function EmitUnicodeGlyph(const AGlyph: string): TInjectionOutcome;
var
  Kind: TUnicodeGlyphKind;
  WasPlaced: Boolean;
  Placed: string;
  RephRule: TKeyMapping;
begin
  Result := ioNoOutput;
  Kind := ClassifyUnicodeGlyph(AGlyph);
  if SyllableOpen and not SyllableAligned then
    CloseSyllable;
  WasPlaced := gEngineState.PrebasePlaced;
  gEngineState.PrebasePlaced := False;

  case Kind of
    ugBase, ugHalfForm:
      begin
        // A consonant joins the open syllable only after a half-form or a
        // halant; otherwise it starts the next syllable.
        if not EndsWithVirama(LastSyllablePiece) then
          CloseSyllable;
        // A pending (typed-first) reph goes in front as its own piece; it
        // ends in a virama, so the consonant continues its syllable.
        if gEngineState.PendingReph then
        begin
          gEngineState.PendingReph := False;
          if TryGetRephRule(RephRule) and (RephRule.Glyph <> '') then
          begin
            Result := EmitPiece(RephRule.Glyph);
            if Result <> ioSuccess then
              Exit;
          end;
        end;
        Result := CombineInjectionOutcomes(Result, EmitPiece(AGlyph));
        if (Result = ioSuccess) and (Kind = ugBase) and
           (gEngineState.PendingPrebase <> '') then
        begin
          Placed := gEngineState.PendingPrebase;
          gEngineState.PendingPrebase := '';
          Result := CombineInjectionOutcomes(Result, EmitPiece(Placed));
          gEngineState.PrebasePlaced := Result = ioSuccess;
        end;
      end;

    ugContinuation:
      if WasPlaced and SyllableOpen then
      begin
        // The cluster the matra was placed after is being extended: take the
        // matra back and put it behind the extension, or keep it pending for
        // the next consonant when the extension is a halant.
        Placed := LastSyllablePiece;
        Result := RetractPieces(1);
        if Result <> ioSuccess then
          Exit;
        Result := CombineInjectionOutcomes(Result, EmitPiece(AGlyph));
        if Result <> ioSuccess then
          Exit;
        if EndsWithVirama(AGlyph) and (gEngineState.PendingPrebase = '') then
          gEngineState.PendingPrebase := Placed
        else
        begin
          Result := CombineInjectionOutcomes(Result, EmitPiece(Placed));
          gEngineState.PrebasePlaced := Result = ioSuccess;
        end;
      end
      else
        Result := EmitAfterFlush(AGlyph, True);

    ugMark:
      Result := EmitAfterFlush(AGlyph, True);
  else
    Result := EmitAfterFlush(AGlyph, False);
  end;
end;

// The reph key in a Unicode layout. With a syllable open, the syllable is
// deleted and retyped behind the reph (the reph is its own piece, so
// Backspace removes the syllable's pieces first and the reph last, in
// logical order). With none open the reph waits for the next consonant.
function ApplyUnicodeReph(const ARephGlyph: string): TInjectionOutcome;
var
  Pieces: TArray<string>;
  WasPlaced: Boolean;
  I: Integer;
begin
  Result := ioNoOutput;
  if SyllableOpen and SyllableAligned and not gEngineState.PendingReph then
  begin
    Pieces := Copy(gEngineState.SyllablePieces);
    WasPlaced := gEngineState.PrebasePlaced;
    Result := RetractPieces(Length(Pieces));
    if Result <> ioSuccess then
      Exit;
    CloseSyllable;
    Result := CombineInjectionOutcomes(Result, EmitPiece(ARephGlyph));
    for I := 0 to High(Pieces) do
      if Result = ioSuccess then
        Result := CombineInjectionOutcomes(Result, EmitPiece(Pieces[I]));
    gEngineState.PrebasePlaced := WasPlaced and (Result = ioSuccess);
    Exit;
  end;

  CloseSyllable;
  // A second reph with one already pending commits the first one.
  if gEngineState.PendingReph then
    Result := EmitOutput(eoEmitText, ARephGlyph);
  gEngineState.PendingReph := True;
end;

// One mapped glyph out of the direct / postbase / halant branches: Unicode
// layouts go through syllable placement, legacy layouts keep the historical
// flush-then-emit order.
procedure EmitMappedGlyph(var AOutcome: TInjectionOutcome; const AGlyph: string);
begin
  if IsUnicodeLayout then
    AOutcome := CombineInjectionOutcomes(AOutcome, EmitUnicodeGlyph(AGlyph))
  else
  begin
    FlushPendingPreludes(AOutcome);
    AOutcome := CombineInjectionOutcomes(AOutcome, EmitOutput(eoEmitText, AGlyph));
  end;
end;

{ --------------------------------------------------
  Public API
-------------------------------------------------- }

procedure SetActiveLayout(ALayout: TKeyboardLayout);
var
  Outcome: TInjectionOutcome;
begin
  // M1.1: commit any consumed pending matra/reph using the OLD active layout's
  // glyphs before switching, so input typed in the previous layout is not
  // silently dropped on a layout switch.
  Outcome := ioNoOutput;
  FlushPendingPreludes(Outcome);

  ActiveLayout := ALayout;
  SetEngineHasActiveLayout(ALayout <> nil);
  EmitOutput(eoResetState, '');
  ResetInjectionStatus;
end;

{ --------------------------------------------------
  Item 3: keys that pass through the hook (navigation keys, application
  shortcuts) and foreground-window changes clear ALL consumed-but-unemitted
  state without emitting anything, so a stale matra/reph can never leak into
  the next field. The engine owns this reset (rather than the hook clearing
  EngineState directly) because the engine owns whatever auxiliary state
  belongs to pending output.
-------------------------------------------------- }
procedure ResetPendingOnPassThrough;
begin
  ResetEngineState;
end;

{ --------------------------------------------------
  Item 9.1: clears ONLY the consonant-cluster context, leaving the
  emitted-length stack intact. A printable key that passes through natively
  still ends the cluster context (a vowel key after a space is standalone
  again) — but what that key put on screen must stay backspace-able with its
  true unit count, so the stack is kept and extended instead of cleared.

  Which events call which:
  - ResetClusterContext: natively-passed printable keys (engine ioPassThrough
    fallback) — caret stays where it is; the screen gained Length(AKey) units.
  - ResetPendingOnPassThrough / ResetEngineState: events where the caret or
    the field may have changed — Esc, Ctrl/Alt/Win shortcuts, empty-conversion
    keys (arrows, Home/End, Delete, F-keys), foreground change, Tab/Enter,
    layout switch, engine disable, and injection failure. These drop the
    stack: the next Backspace fails safe to one unit.
-------------------------------------------------- }
procedure ResetClusterContext;
begin
  gEngineState.CurrentCluster := '';
  // The key that passed through sits on top of the emitted-length stack, so
  // the Unicode syllable can no longer be retyped.
  CloseSyllable;
end;

{ --------------------------------------------------
  Core typing logic
-------------------------------------------------- }
function ProcessKeyChar(const AKey: string): TInjectionOutcome;
var
  OutGlyph: string;
  ClusterGlyph: string;
  HalantGlyph: string;
  Matra: TKeyMapping;
  ModRule: TKeyMapping;
  KeyClass: string;
  InherentKey: string;
  Outcome: TInjectionOutcome;
  Units: Integer;
begin
  Outcome := ioNoOutput;
  try
    // ---------------- BACKSPACE ----------------
    if AKey = #8 then
    begin
      // Reset pending state first. Cancelling a pending prebase/reph does NOT
      // clear the cluster context: nothing was deleted from the screen, so the
      // last emitted output is still the consonant and the next vowel key must
      // stay contextual.
      if gEngineState.PendingPrebase <> '' then
      begin
        gEngineState.PendingPrebase := '';
        Exit(ioSuccess);
      end;

      if gEngineState.PendingReph then
      begin
        gEngineState.PendingReph := False;
        Exit(ioSuccess);
      end;

      // A real backspace deletes emitted output, so the "last output was a
      // consonant" context can no longer be trusted.
      gEngineState.CurrentCluster := '';
      // Unicode placement: the deleted glyph is the open syllable's last
      // piece (pieces mirror the top of the emitted-length stack).
      if SyllableOpen then
        SetLength(gEngineState.SyllablePieces, Length(gEngineState.SyllablePieces) - 1);
      gEngineState.PrebasePlaced := False;
      // Item 6: delete the whole last emitted glyph — one backspace per UTF-16
      // unit of that glyph. The emitted-length stack deliberately SURVIVES the
      // backspace (a full reset here would make a multi-unit glyph followed by
      // single-unit glyphs undeleteable), so state is cleared field by field
      // instead of through the eoResetState action. On injection failure the
      // full reset still applies: what the target app received is unknown.
      Units := PopEmittedUnits;
      if Units > 1 then
        Outcome := CombineInjectionOutcomes(Outcome, EmitOutput(eoEmitBackspace, IntToStr(Units)))
      else
        Outcome := CombineInjectionOutcomes(Outcome, EmitOutput(eoEmitBackspace, ''));
      gEngineState.KeyBuffer := '';
      gEngineState.LastOutput := '';
      if Outcome <> ioSuccess then
        ResetEngineState;
      Exit(Outcome);
    end;

    if (AKey = #9) or (AKey = #13) then
    begin
      // M1.1: commit any consumed pending matra/reph BEFORE the Tab/Enter so the
      // already-consumed keystroke is not silently lost on the control key.
      // Tab/Enter leave the field's text flow, so the cluster context ends here.
      // Item 4: with nothing pending and nothing emitted the original control
      // key passes through natively — the hook must not re-inject it, and the
      // pass-through emits nothing through the boundary (state is cleared
      // directly; in production that is exactly what the eoResetState handler
      // would do).
      FlushPendingPreludes(Outcome);
      if Outcome = ioNoOutput then
      begin
        ResetEngineState;
        Exit(ioPassThrough);
      end;
      gEngineState.CurrentCluster := '';
      EmitOutput(eoResetState, '');
      if Outcome <> ioSuccess then
        ResetEngineState;
      Exit(Outcome);
    end;

    if not EngineEnabled then
      Exit(ioPassThrough);

    if ActiveLayout = nil then
      Exit(ioPassThrough);

    { ---------------- REPH ---------------- }
    if TryGetRephRule(ModRule) then
    begin
      if AKey = ModRule.Key then
      begin
        // Unicode layouts: the reph moves to the start of the syllable typed
        // before it (or waits for the next consonant when none is open).
        if IsUnicodeLayout then
        begin
          Outcome := ApplyUnicodeReph(ModRule.Glyph);
          if (Outcome <> ioSuccess) and (Outcome <> ioNoOutput) then
            ResetEngineState;
          Exit(Outcome);
        end;
        // Item 7: a reph key pressed while pending state exists flushes the
        // FIRST one instead of silently overwriting it.
        FlushPendingPreludes(Outcome);
        gEngineState.PendingReph := True;
        Exit(Outcome);
      end;
    end;

    { ---------------- PREBASE MATRA (િ) ---------------- }
    if ActiveLayout.PrebaseMap.TryGetValue(AKey, Matra) then
    begin
      if IsUnicodeLayout then
      begin
        // Unicode layouts: a pending reph also waits for the consonant, so
        // only an earlier pending matra is committed (item 7).
        if gEngineState.PendingPrebase <> '' then
        begin
          CloseSyllable;
          Outcome := EmitOutput(eoEmitText, gEngineState.PendingPrebase);
        end;
        gEngineState.PendingPrebase := Matra.Glyph;
        Exit(Outcome);
      end;
      // Item 7: a prebase key pressed while pending state exists flushes the
      // FIRST one instead of silently overwriting it.
      FlushPendingPreludes(Outcome);
      gEngineState.PendingPrebase := Matra.Glyph;
      Exit(Outcome);
    end;

    { ---------------- CONTEXTUAL POSTBASE MATRA ---------------- }
    // Item 2: legacy layouts (krutidev, shree-lipi, remington) put the same
    // vowel key in both DirectMap and PostbaseMap with different glyphs —
    // direct A = "vk" (standalone vowel), postbase A = "k" (aa-matra). After a
    // consonant (CurrentCluster holds the last emitted consonant glyph) the
    // matra reading must win, so the postbase map is consulted BEFORE the
    // direct map. Unicode/phonetic layouts keep the two maps disjoint, so this
    // reordering can never change their output.
    // Phase B: the engine now implements inherent-vowel absorption (below)
    // and auto-halant (direct branch) for opt-in phonetic layouts; the
    // validator warns about phonetic layouts missing the opt-ins.
    if (gEngineState.CurrentCluster <> '') and
       ActiveLayout.PostbaseMap.TryGetValue(AKey, OutGlyph) then
    begin
      EmitMappedGlyph(Outcome, OutGlyph);
      // A matra is not a consonant: the cluster context ends here.
      gEngineState.CurrentCluster := '';
      if Outcome <> ioSuccess then
        ResetEngineState;
      Exit(Outcome);
    end;

    { ---------------- INHERENT VOWEL ABSORPTION (Phase B.3) ---------------- }
    // In a phonetic layout that declares properties "inherent_vowel_key",
    // that vowel-CLASSIFIED key right after an open consonant cluster emits
    // NOTHING — the inherent vowel is already visible in the consonant
    // glyph — and ends the cluster, so "ka" types the bare consonant while
    // "kak" gives two full consonants and "kk" keeps its B.2 half-form.
    // Placed AFTER the contextual postbase check: if the layout also maps
    // the key to a matra via postbase, the matra reading wins, consistent
    // with item 2's ordering. Exact-case compare: the capital variant is a
    // standalone vowel, never the inherent one. Strict opt-in: layouts
    // without the property keep emitting the standalone vowel.
    if SameText(ActiveLayout.LayoutType, 'phonetic') and
       ActiveLayout.Properties.TryGetValue('inherent_vowel_key', InherentKey) and
       (AKey = InherentKey) and
       (gEngineState.CurrentCluster <> '') and
       ActiveLayout.DirectClasses.TryGetValue(AKey, KeyClass) and
       SameText(KeyClass, 'vowel') then
    begin
      FlushPendingPreludesClosing(Outcome);
      gEngineState.CurrentCluster := '';
      Exit(Outcome);
    end;

    { ---------------- DIRECT CONSONANT ---------------- }
    if ActiveLayout.DirectMap.TryGetValue(AKey, OutGlyph) then
    begin
      // Phase B.2 (auto-halant): a consonant-class key pressed while a
      // consonant cluster is open becomes a half-form in a phonetic layout
      // that opted in via the halant modifier's "join_next" behavior. The
      // halant glyph + the consonant go out as ONE atomic string, so one
      // backspace unit deletes the whole half-form (same accounting as the
      // legacy multi-glyph strings). The cluster context tracks the new
      // consonant itself, not the halant.
      ClusterGlyph := OutGlyph;
      if (gEngineState.CurrentCluster <> '') and
         ActiveLayout.DirectClasses.TryGetValue(AKey, KeyClass) and
         SameText(KeyClass, 'consonant') and
         AutoHalantGlyph(HalantGlyph) then
        OutGlyph := HalantGlyph + OutGlyph;
      EmitMappedGlyph(Outcome, OutGlyph);
      // Item 9.4: only a consonant-class direct output opens the cluster
      // context, so after a standalone vowel another vowel key is standalone
      // again. Layouts without direct_classes (or keys left unlisted) keep
      // the historical behavior — every direct output opens the cluster.
      // Phase B.2: a CLASSIFIED vowel/other direct output now also ENDS an
      // open cluster — a standalone vowel or matra completes the consonant,
      // so auto-halant can never fire across one.
      if (not ActiveLayout.DirectClasses.TryGetValue(AKey, KeyClass)) or
         SameText(KeyClass, 'consonant') then
        gEngineState.CurrentCluster := ClusterGlyph
      else
        gEngineState.CurrentCluster := '';
      if Outcome <> ioSuccess then
        ResetEngineState;
      Exit(Outcome);
    end;

    { ---------------- POSTBASE MATRA ---------------- }
    if ActiveLayout.PostbaseMap.TryGetValue(AKey, OutGlyph) then
    begin
      EmitMappedGlyph(Outcome, OutGlyph);
      // A matra is a non-consonant output: the cluster context ends here.
      gEngineState.CurrentCluster := '';
      if Outcome <> ioSuccess then
        ResetEngineState;
      Exit(Outcome);
    end;

    { ---------------- HALANT ---------------- }
    if ActiveLayout.Modifiers.TryGetValue('halant', ModRule) then
    begin
      if AKey = ModRule.Key then
      begin
        EmitMappedGlyph(Outcome, ModRule.Glyph);
        // The halant glyph is a non-consonant output: the cluster context ends.
        gEngineState.CurrentCluster := '';
        if Outcome <> ioSuccess then
          ResetEngineState;
        Exit(Outcome);
      end;
    end;

    { ---------------- FALLBACK (English / Symbols) ---------------- }
    // Place any consumed prebase/reph before sending the literal key; the hook
    // has already eaten the trigger key, so dropping it here would lose input.
    // Item 4: when nothing was pending, the engine consumed nothing — report
    // pass-through so the original key goes through natively instead of being
    // re-injected as a Unicode event. The pass-through itself emits nothing
    // through the boundary.
    // Item 9.1: the original key still lands on screen (typically one UTF-16
    // unit; a surrogate-pair conversion puts two), so its length joins the
    // emitted-length stack and the cluster context ends — but the stack is
    // NOT cleared: backspacing across the word boundary must still delete the
    // previous word's legacy glyph whole.
    FlushPendingPreludesClosing(Outcome);
    if Outcome = ioNoOutput then
    begin
      ResetClusterContext;
      PushEmittedUnits(AKey);
      Exit(ioPassThrough);
    end;
    gEngineState.CurrentCluster := '';
    EmitOutput(eoResetState, '');
    Outcome := CombineInjectionOutcomes(Outcome, EmitOutput(eoEmitText, AKey));
    if Outcome <> ioSuccess then
      ResetEngineState;
    Result := Outcome;
  except
    on E: Exception do
    begin
      LogError('ProcessKeyChar failed for "' + AKey + '": ' + E.Message);
      raise;
    end;
  end;
end;

function ProcessScreenKey(const AKey: string): TInjectionOutcome;
begin
  if (not EngineEnabled) or (ActiveLayout = nil) then
    Exit(ioNoOutput);

  Result := ProcessKeyChar(AKey);
  if Result <> ioPassThrough then
    Exit;

  // ProcessKeyChar has already counted the key on the emitted-length stack,
  // so send it directly instead of through EmitOutput, which would count it
  // a second time.
  if Assigned(OnOutput) then
  begin
    OnOutput(eoEmitText, AKey);
    Result := ioSuccess;
  end
  else
    Result := SendUnicodeText(AKey);
  if Result <> ioSuccess then
    ResetEngineState;
end;

end.
