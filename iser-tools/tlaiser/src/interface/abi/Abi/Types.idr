-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Tlaiser
|||
||| Defines the Application Binary Interface for the TLAiser state machine
||| extraction and model checking engine: the platform model, result codes, an
||| opaque handle, and descriptions of state machines, temporal formulae,
||| properties and model check results.
|||
||| Core domain types: StateMachine, TemporalFormula, SafetyProperty,
||| LivenessProperty, Invariant, ModelCheckResult.
|||
||| Its Zig side is src/main.zig of the FFI directory: `resultCode` uses the
||| same integers as the Zig `Result` enum there.
|||
||| @see https://idris2.readthedocs.io for Idris2 documentation
||| @see https://lamport.azurewebsites.net/tla/tla.html for TLA+ reference

module Abi.Types

import Data.Bits
import Data.Fin
import Data.List
import Data.Nat
import Data.So
import Data.Vect
import Decidable.Equality

%default total

--------------------------------------------------------------------------------
-- Platform Model
--------------------------------------------------------------------------------

||| Target platforms for the FFI bridge
public export
data Platform = Linux | MacOS | Windows | WASM | RISCV

||| Pointer size in bits per platform
public export
ptrSize : Platform -> Nat
ptrSize Linux = 64
ptrSize MacOS = 64
ptrSize Windows = 64
ptrSize WASM = 32
ptrSize RISCV = 64

||| Current target platform. Fixed to Linux; nothing detects it.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- FFI Result Codes
--------------------------------------------------------------------------------

||| Result codes for FFI operations between Rust CLI and Zig bridge.
||| One constructor per case of the Zig `Result = enum(c_int)`, in its order.
public export
data Result : Type where
  ||| Operation succeeded
  Ok : Result
  ||| Generic error (unspecified failure)
  Error : Result
  ||| Invalid parameter provided to FFI function
  InvalidParam : Result
  ||| Memory allocation failed
  OutOfMemory : Result
  ||| Null pointer encountered at FFI boundary
  NullPointer : Result
  ||| TLC model checker returned an error
  TlcError : Result
  ||| Generated TLA+ spec has syntax errors
  SpecSyntaxError : Result
  ||| State space explosion — too many states to explore
  StateSpaceExhausted : Result

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode TlcError = 5
resultCode SpecSyntaxError = 6
resultCode StateSpaceExhausted = 7

||| Decode a C integer from the seam. Anything outside the table is Nothing:
||| the caller decides what an unknown code means.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just TlcError
fromCode 6 = Just SpecSyntaxError
fromCode 7 = Just StateSpaceExhausted
fromCode _ = Nothing

||| The code table round-trips: decoding what we encode gives back the
||| constructor.
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl
fromCodeResultCode TlcError = Refl
fromCodeResultCode SpecSyntaxError = Refl
fromCodeResultCode StateSpaceExhausted = Refl

||| `Just` is injective (local, so the proof below needs no extra import).
justInjective : {0 x, y : a} -> Just x = Just y -> x = y
justInjective Refl = Refl

||| No two constructors share a code.
export
resultCodeInjective : (a, b : Result) -> resultCode a = resultCode b -> a = b
resultCodeInjective a b prf =
  justInjective (trans (sym (fromCodeResultCode a))
                       (trans (cong fromCode prf) (fromCodeResultCode b)))

||| Results are decidably equal (one clause per pair)
public export
implementation DecEq Result where
  decEq Ok Ok = Yes Refl
  decEq Ok Error = No (\case Refl impossible)
  decEq Ok InvalidParam = No (\case Refl impossible)
  decEq Ok OutOfMemory = No (\case Refl impossible)
  decEq Ok NullPointer = No (\case Refl impossible)
  decEq Ok TlcError = No (\case Refl impossible)
  decEq Ok SpecSyntaxError = No (\case Refl impossible)
  decEq Ok StateSpaceExhausted = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error TlcError = No (\case Refl impossible)
  decEq Error SpecSyntaxError = No (\case Refl impossible)
  decEq Error StateSpaceExhausted = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam TlcError = No (\case Refl impossible)
  decEq InvalidParam SpecSyntaxError = No (\case Refl impossible)
  decEq InvalidParam StateSpaceExhausted = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory TlcError = No (\case Refl impossible)
  decEq OutOfMemory SpecSyntaxError = No (\case Refl impossible)
  decEq OutOfMemory StateSpaceExhausted = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer TlcError = No (\case Refl impossible)
  decEq NullPointer SpecSyntaxError = No (\case Refl impossible)
  decEq NullPointer StateSpaceExhausted = No (\case Refl impossible)
  decEq TlcError Ok = No (\case Refl impossible)
  decEq TlcError Error = No (\case Refl impossible)
  decEq TlcError InvalidParam = No (\case Refl impossible)
  decEq TlcError OutOfMemory = No (\case Refl impossible)
  decEq TlcError NullPointer = No (\case Refl impossible)
  decEq TlcError TlcError = Yes Refl
  decEq TlcError SpecSyntaxError = No (\case Refl impossible)
  decEq TlcError StateSpaceExhausted = No (\case Refl impossible)
  decEq SpecSyntaxError Ok = No (\case Refl impossible)
  decEq SpecSyntaxError Error = No (\case Refl impossible)
  decEq SpecSyntaxError InvalidParam = No (\case Refl impossible)
  decEq SpecSyntaxError OutOfMemory = No (\case Refl impossible)
  decEq SpecSyntaxError NullPointer = No (\case Refl impossible)
  decEq SpecSyntaxError TlcError = No (\case Refl impossible)
  decEq SpecSyntaxError SpecSyntaxError = Yes Refl
  decEq SpecSyntaxError StateSpaceExhausted = No (\case Refl impossible)
  decEq StateSpaceExhausted Ok = No (\case Refl impossible)
  decEq StateSpaceExhausted Error = No (\case Refl impossible)
  decEq StateSpaceExhausted InvalidParam = No (\case Refl impossible)
  decEq StateSpaceExhausted OutOfMemory = No (\case Refl impossible)
  decEq StateSpaceExhausted NullPointer = No (\case Refl impossible)
  decEq StateSpaceExhausted TlcError = No (\case Refl impossible)
  decEq StateSpaceExhausted SpecSyntaxError = No (\case Refl impossible)
  decEq StateSpaceExhausted StateSpaceExhausted = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle for a TLAiser engine instance.
||| Invariant: Handle pointer must be non-null
public export
record Handle where
  constructor MkHandle
  ptr : Bits64
  0 prf : So (ptr /= 0)

||| Returns Nothing if pointer is null
public export
createHandle : Bits64 -> Maybe Handle
createHandle 0 = Nothing
createHandle ptr = case decSo (ptr /= 0) of
  Yes p => Just (MkHandle ptr p)
  No _ => Nothing

--------------------------------------------------------------------------------
-- State Machine Types
--------------------------------------------------------------------------------

||| A state identifier within a state machine.
||| Bounded by the total number of states to prevent out-of-bounds references.
public export
data StateId : (numStates : Nat) -> Type where
  MkStateId : (id : Fin numStates) -> StateId numStates

||| A named state with an identifier and human-readable label
public export
record State (numStates : Nat) where
  constructor MkState
  stateId : StateId numStates
  label : String

||| A transition guard — a boolean condition that must hold for a transition
||| to be enabled. Guards reference state variables by index.
public export
data Guard : (numVars : Nat) -> Type where
  ||| Always true — no guard condition
  TrueGuard : Guard numVars
  ||| Variable equals a constant value
  VarEquals : (varIdx : Fin numVars) -> (value : Bits64) -> Guard numVars
  ||| Variable is less than a constant
  VarLessThan : (varIdx : Fin numVars) -> (value : Bits64) -> Guard numVars
  ||| Conjunction of two guards
  AndGuard : Guard numVars -> Guard numVars -> Guard numVars
  ||| Disjunction of two guards
  OrGuard : Guard numVars -> Guard numVars -> Guard numVars
  ||| Negation of a guard
  NotGuard : Guard numVars -> Guard numVars

||| An action that modifies state variables during a transition.
||| Actions reference variables by bounded index.
public export
data Action : (numVars : Nat) -> Type where
  ||| No-op action
  NoAction : Action numVars
  ||| Assign a constant value to a variable
  Assign : (varIdx : Fin numVars) -> (value : Bits64) -> Action numVars
  ||| Increment a variable by a constant
  Increment : (varIdx : Fin numVars) -> (delta : Bits64) -> Action numVars
  ||| Sequence two actions
  SeqAction : Action numVars -> Action numVars -> Action numVars

||| A transition between two states, guarded by a condition and executing
||| an action. All indices are bounded by the state machine dimensions.
public export
record Transition (numStates : Nat) (numVars : Nat) where
  constructor MkTransition
  fromState : StateId numStates
  toState : StateId numStates
  guard : Guard numVars
  action : Action numVars
  label : String

||| A complete state machine with states, variables, transitions, and
||| an initial state. Parameterised by state count and variable count; state
||| and variable references are `Fin` indices below those counts. Transition
||| labels are plain strings, and nothing requires `states` to list its
||| identifiers in order or without repeats.
public export
record StateMachine (numStates : Nat) (numVars : Nat) where
  constructor MkStateMachine
  name : String
  states : Vect numStates (State numStates)
  transitions : List (Transition numStates numVars)
  initialState : StateId numStates
  numProcesses : Nat

||| Proof that a state machine has at least one state (non-trivial)
public export
data NonEmpty : StateMachine n v -> Type where
  IsNonEmpty : {auto prf : n `GT` 0} -> NonEmpty sm

--------------------------------------------------------------------------------
-- Temporal Logic Formulae
--------------------------------------------------------------------------------

||| TLA+ temporal logic formulae, parameterised by the state machine
||| dimensions. Variable references (inside guards) are `Fin numVars` indices;
||| the transition labels named by fairness conditions are plain strings and
||| are not checked against any state machine.
|||
||| Covers the core temporal operators:
|||   [] (Always/Box)    — safety: invariant holds in every reachable state
|||   <> (Eventually/Diamond) — liveness: property holds in some future state
|||   ~> (LeadsTo)       — if P holds, Q eventually holds
|||   WF (Weak Fairness) — if action is continuously enabled, it eventually occurs
|||   SF (Strong Fairness)— if action is infinitely often enabled, it eventually occurs
public export
data TemporalFormula : (numStates : Nat) -> (numVars : Nat) -> Type where
  ||| State predicate — holds in a single state
  StatePred : Guard numVars -> TemporalFormula numStates numVars
  ||| □ P — P holds in every reachable state (safety)
  Always : TemporalFormula numStates numVars -> TemporalFormula numStates numVars
  ||| ◇ P — P holds in some future state (liveness)
  Eventually : TemporalFormula numStates numVars -> TemporalFormula numStates numVars
  ||| P ↝ Q — whenever P holds, Q eventually holds
  LeadsTo : TemporalFormula numStates numVars ->
            TemporalFormula numStates numVars ->
            TemporalFormula numStates numVars
  ||| WF_vars(Action) — weak fairness: if continuously enabled, eventually taken
  WeakFairness : (transLabel : String) -> TemporalFormula numStates numVars
  ||| SF_vars(Action) — strong fairness: if infinitely often enabled, eventually taken
  StrongFairness : (transLabel : String) -> TemporalFormula numStates numVars
  ||| Conjunction of two temporal formulae
  TFAnd : TemporalFormula numStates numVars ->
          TemporalFormula numStates numVars ->
          TemporalFormula numStates numVars
  ||| Disjunction of two temporal formulae
  TFOr : TemporalFormula numStates numVars ->
         TemporalFormula numStates numVars ->
         TemporalFormula numStates numVars
  ||| Implication between temporal formulae
  TFImplies : TemporalFormula numStates numVars ->
              TemporalFormula numStates numVars ->
              TemporalFormula numStates numVars

--------------------------------------------------------------------------------
-- Safety and Liveness Properties
--------------------------------------------------------------------------------

||| A safety property: □ P — asserts that P holds in every reachable state.
||| Safety properties can be checked by TLC as invariants.
public export
record SafetyProperty (numStates : Nat) (numVars : Nat) where
  constructor MkSafetyProperty
  name : String
  description : String
  formula : TemporalFormula numStates numVars
  {auto 0 isSafety : So True}  -- placeholder: holds for any formula

||| A liveness property: ◇ P or P ↝ Q — asserts eventual progress.
||| Liveness properties require fairness conditions to be meaningful.
public export
record LivenessProperty (numStates : Nat) (numVars : Nat) where
  constructor MkLivenessProperty
  name : String
  description : String
  formula : TemporalFormula numStates numVars
  fairness : List (TemporalFormula numStates numVars)

||| An invariant: a state predicate that must hold in every reachable state.
||| Invariants are a special case of safety properties where the formula
||| is a pure state predicate (no temporal operators).
public export
record Invariant (numVars : Nat) where
  constructor MkInvariant
  name : String
  description : String
  predicate : Guard numVars

||| A marker that can be built for every invariant; it checks nothing. The
||| bound on variable references comes from the `Fin numVars` indices in Guard.
public export
data InvariantWellFormed : Invariant numVars -> Type where
  InvOk : InvariantWellFormed inv

--------------------------------------------------------------------------------
-- Model Check Results
--------------------------------------------------------------------------------

||| A single step in a counterexample trace.
||| Records the state values and which transition was taken.
public export
record TraceStep (numStates : Nat) (numVars : Nat) where
  constructor MkTraceStep
  stepNumber : Nat
  currentState : StateId numStates
  variableValues : Vect numVars Bits64
  transitionTaken : Maybe String

||| The outcome of a TLC model check run.
public export
data ModelCheckResult : (numStates : Nat) -> (numVars : Nat) -> Type where
  ||| All properties hold — no violations found
  AllPropertiesHold :
    (statesExplored : Nat) ->
    (distinctStates : Nat) ->
    (depth : Nat) ->
    ModelCheckResult numStates numVars
  ||| Safety violation found — an invariant was broken
  SafetyViolation :
    (property : String) ->
    (trace : List (TraceStep numStates numVars)) ->
    {auto 0 nonEmptyTrace : Data.List.NonEmpty trace} ->
    ModelCheckResult numStates numVars
  ||| Liveness violation found — a liveness property was not satisfied
  LivenessViolation :
    (property : String) ->
    (trace : List (TraceStep numStates numVars)) ->
    (loopStart : Nat) ->
    ModelCheckResult numStates numVars
  ||| Deadlock found — a state with no enabled transitions
  DeadlockFound :
    (trace : List (TraceStep numStates numVars)) ->
    ModelCheckResult numStates numVars
  ||| Model checking was interrupted (timeout or state space limit)
  Interrupted :
    (reason : String) ->
    (statesExplored : Nat) ->
    ModelCheckResult numStates numVars

||| Evidence that a successful model check result has explored at least one
||| state (there is no case for the other results)
public export
data ValidResult : ModelCheckResult n v -> Type where
  ValidPass : {auto prf : statesExplored `GT` 0} ->
              ValidResult (AllPropertiesHold statesExplored d depth)

--------------------------------------------------------------------------------
-- TLC Configuration Types
--------------------------------------------------------------------------------

||| TLC model checker configuration, specifying bounds for state exploration
public export
record TlcConfig where
  constructor MkTlcConfig
  workerThreads : Nat
  maxStates : Nat
  maxDepth : Nat
  useSimulationMode : Bool
  symmetrySets : List String

--------------------------------------------------------------------------------
-- FFI Transport Struct
--------------------------------------------------------------------------------

||| The fields of a model check request, for passing across the FFI. Its C
||| layout, with padding, is `modelCheckRequestLayout` in Abi.Layout.
public export
record ModelCheckRequest where
  constructor MkModelCheckRequest
  specPtr : Bits64        -- pointer to generated TLA+ spec string
  specLen : Bits32        -- length of spec string
  configPtr : Bits64      -- pointer to TLC config
  numWorkers : Bits32     -- TLC worker thread count
  maxStates : Bits64      -- state space exploration limit
  maxDepth : Bits32       -- maximum trace depth

--------------------------------------------------------------------------------
-- C-Types Mapping
--------------------------------------------------------------------------------

||| Tagged types for C-FFI boundary
public export
data CType = CInt | CUInt | CLong | CULong | CPtrType

||| Pointer type for platform. It is Bits64 for every platform, including
||| those where `ptrSize` is 32.
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- Status messages
--------------------------------------------------------------------------------

namespace Verify

  ||| Print where the struct sizes are written down. Runs no check.
  export
  verifySizes : IO ()
  verifySizes = do
    putStrLn "TLAiser ABI struct sizes: declared in Abi.Layout"

  ||| Print where the struct alignments are written down. Runs no check.
  export
  verifyAlignments : IO ()
  verifyAlignments = do
    putStrLn "TLAiser ABI struct alignments: declared in Abi.Layout"
