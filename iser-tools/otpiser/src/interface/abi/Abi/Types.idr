-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Otpiser
|||
||| This module defines the Application Binary Interface (ABI) types for OTP
||| supervision tree generation. Some properties are stated in the types (a
||| supervisor node has at least one child, a restart window is greater than
||| zero) and two integer code tables are shown to round-trip. Nothing here
||| checks the Elixir code that is generated from a tree.
|||
||| @see https://www.erlang.org/doc/design_principles/sup_princ
||| @see https://idris2.readthedocs.io for Idris2 documentation

module Abi.Types

import Data.Bits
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

||| The platform assumed by this package. It is fixed to Linux; nothing
||| detects the target.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- OTP Supervision Strategy Types
--------------------------------------------------------------------------------

||| OTP supervision strategies.
||| These control how sibling processes are affected when one child fails.
||| @see https://www.erlang.org/doc/design_principles/sup_princ#restart-strategy
public export
data SupervisorStrategy : Type where
  ||| Restart only the failed child. Other children are unaffected.
  ||| Use for independent services with no shared state.
  OneForOne : SupervisorStrategy
  ||| Restart all children when any child fails.
  ||| Use for tightly coupled service groups with shared invariants.
  OneForAll : SupervisorStrategy
  ||| Restart the failed child and all children started after it.
  ||| Use for ordered dependency chains (e.g., DB pool → cache → API).
  RestForOne : SupervisorStrategy

||| Supervisor strategies are decidably equal
public export
DecEq SupervisorStrategy where
  decEq OneForOne OneForOne = Yes Refl
  decEq OneForOne OneForAll = No (\case Refl impossible)
  decEq OneForOne RestForOne = No (\case Refl impossible)
  decEq OneForAll OneForOne = No (\case Refl impossible)
  decEq OneForAll OneForAll = Yes Refl
  decEq OneForAll RestForOne = No (\case Refl impossible)
  decEq RestForOne OneForOne = No (\case Refl impossible)
  decEq RestForOne OneForAll = No (\case Refl impossible)
  decEq RestForOne RestForOne = Yes Refl

||| Convert SupervisorStrategy to C-compatible integer for FFI
public export
strategyToInt : SupervisorStrategy -> Bits32
strategyToInt OneForOne = 0
strategyToInt OneForAll = 1
strategyToInt RestForOne = 2

||| Convert C integer back to SupervisorStrategy
public export
intToStrategy : Bits32 -> Maybe SupervisorStrategy
intToStrategy 0 = Just OneForOne
intToStrategy 1 = Just OneForAll
intToStrategy 2 = Just RestForOne
intToStrategy _ = Nothing

||| Round-trip proof: encoding then decoding yields the original strategy
public export
strategyRoundTrip : (s : SupervisorStrategy) -> intToStrategy (strategyToInt s) = Just s
strategyRoundTrip OneForOne = Refl
strategyRoundTrip OneForAll = Refl
strategyRoundTrip RestForOne = Refl

--------------------------------------------------------------------------------
-- Restart Intensity
--------------------------------------------------------------------------------

||| Restart intensity configuration for a supervisor.
||| Controls how many restarts are tolerated within a time window
||| before the supervisor itself shuts down (escalating the failure).
|||
||| @maxRestarts Maximum restart count in the window
||| @maxSeconds  Time window in seconds
public export
record RestartIntensity where
  constructor MkRestartIntensity
  maxRestarts : Nat
  maxSeconds  : Nat
  {auto 0 secondsPositive : So (maxSeconds > 0)}

||| Default restart intensity: 3 restarts in 5 seconds
public export
defaultIntensity : RestartIntensity
defaultIntensity = MkRestartIntensity 3 5

||| High-availability intensity: 10 restarts in 10 seconds
public export
highAvailabilityIntensity : RestartIntensity
highAvailabilityIntensity = MkRestartIntensity 10 10

||| Conservative intensity: 1 restart in 60 seconds (best-effort services)
public export
conservativeIntensity : RestartIntensity
conservativeIntensity = MkRestartIntensity 1 60

--------------------------------------------------------------------------------
-- Child Restart Type
--------------------------------------------------------------------------------

||| How a child process should be restarted.
public export
data ChildRestartType : Type where
  ||| Always restart the child when it terminates (normal or abnormal).
  Permanent : ChildRestartType
  ||| Only restart the child on abnormal termination.
  Transient : ChildRestartType
  ||| Never restart the child.
  Temporary : ChildRestartType

||| Convert ChildRestartType to C integer
public export
restartTypeToInt : ChildRestartType -> Bits32
restartTypeToInt Permanent = 0
restartTypeToInt Transient = 1
restartTypeToInt Temporary = 2

--------------------------------------------------------------------------------
-- Child Shutdown Behaviour
--------------------------------------------------------------------------------

||| How long to wait for a child to shut down gracefully.
public export
data ShutdownType : Type where
  ||| Wait up to N milliseconds, then force kill.
  Timeout : (ms : Nat) -> ShutdownType
  ||| Shut down immediately (brutal kill).
  BrutalKill : ShutdownType
  ||| Wait indefinitely (for supervisors that must drain children).
  Infinity : ShutdownType

--------------------------------------------------------------------------------
-- GenServer Callback Specification
--------------------------------------------------------------------------------

||| Specification for a GenServer module's callback interface.
||| Captures the types of state, call messages, cast messages,
||| and info messages for a generated GenServer.
public export
record GenServerCallback where
  constructor MkGenServerCallback
  moduleName : String
  stateType  : String
  callTypes  : List String
  castTypes  : List String
  infoTypes  : List String

||| Evidence that a GenServer callback has a non-empty module name
public export
data ValidCallback : GenServerCallback -> Type where
  CallbackOk : {cb : GenServerCallback} -> So (length cb.moduleName > 0) -> ValidCallback cb

--------------------------------------------------------------------------------
-- Child Specification
--------------------------------------------------------------------------------

||| Whether a child is a worker process or a supervisor.
public export
data ChildType : Type where
  Worker     : ChildType
  Supervisor : ChildType

||| A child specification defines how a supervisor starts, monitors,
||| and restarts a child process.
||| @see https://www.erlang.org/doc/man/supervisor#type-child_spec
public export
record ChildSpec where
  constructor MkChildSpec
  childId     : String
  startModule : String
  startArgs   : List String
  restartType : ChildRestartType
  shutdown    : ShutdownType
  childType   : ChildType

||| Evidence that a child spec has a non-empty ID
public export
data ValidChildSpec : ChildSpec -> Type where
  ChildSpecOk : {cs : ChildSpec} -> So (length cs.childId > 0) -> ValidChildSpec cs

--------------------------------------------------------------------------------
-- Process Tree
--------------------------------------------------------------------------------

||| A supervision tree node. Either a supervisor (with children) or a worker leaf.
||| The type requires every supervisor node to have at least one child.
public export
data ProcessTree : Type where
  ||| A supervisor node with strategy, intensity, and children.
  SupervisorNode :
    (name : String) ->
    (strategy : SupervisorStrategy) ->
    (intensity : RestartIntensity) ->
    (children : Vect (S n) ProcessTree) ->  -- At least one child (S n ensures non-empty)
    ProcessTree
  ||| A worker leaf node backed by a GenServer or GenStateMachine.
  WorkerNode :
    (spec : ChildSpec) ->
    ProcessTree

||| Count total nodes in a process tree
public export
treeSize : ProcessTree -> Nat
treeSize (WorkerNode _) = 1
treeSize (SupervisorNode _ _ _ children) = 1 + sizes children
  where
    sizes : Vect k ProcessTree -> Nat
    sizes [] = 0
    sizes (c :: cs) = treeSize c + sizes cs

||| Count worker nodes only
public export
workerCount : ProcessTree -> Nat
workerCount (WorkerNode _) = 1
workerCount (SupervisorNode _ _ _ children) = workers children
  where
    workers : Vect k ProcessTree -> Nat
    workers [] = 0
    workers (c :: cs) = workerCount c + workers cs

||| Depth of the supervision tree
public export
treeDepth : ProcessTree -> Nat
treeDepth (WorkerNode _) = 0
treeDepth (SupervisorNode _ _ _ children) = 1 + deepest children
  where
    deepest : Vect k ProcessTree -> Nat
    deepest [] = 0
    deepest (c :: cs) = max (treeDepth c) (deepest cs)

||| Evidence that a worker is reached by following first children from the root
public export
data HasWorkers : ProcessTree -> Type where
  IsWorker : HasWorkers (WorkerNode _)
  HasChildWorker :
    {0 name : String} ->
    {0 strategy : SupervisorStrategy} ->
    {0 intensity : RestartIntensity} ->
    {0 k : Nat} ->
    {0 child : ProcessTree} ->
    {0 rest : Vect k ProcessTree} ->
    HasWorkers child ->
    HasWorkers (SupervisorNode name strategy intensity (child :: rest))

--------------------------------------------------------------------------------
-- FFI Result Codes
--------------------------------------------------------------------------------

||| Result codes for FFI operations. One constructor per case of the Zig
||| `Result = enum(c_int)` in src/main.zig of the FFI directory, in its order.
public export
data Result : Type where
  ||| Operation succeeded
  Ok : Result
  ||| Generic error
  Error : Result
  ||| Invalid parameter provided
  InvalidParam : Result
  ||| Out of memory
  OutOfMemory : Result
  ||| Null pointer encountered
  NullPointer : Result
  ||| Invalid supervision strategy
  InvalidStrategy : Result
  ||| Malformed tree structure
  MalformedTree : Result

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode InvalidStrategy = 5
resultCode MalformedTree = 6

||| Decode a C integer from the seam. Anything outside the table is Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just InvalidStrategy
fromCode 6 = Just MalformedTree
fromCode _ = Nothing

||| Decoding what we encode gives back the constructor
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl
fromCodeResultCode InvalidStrategy = Refl
fromCodeResultCode MalformedTree = Refl

||| `Just` is injective (local, so the proof below needs no extra import).
justInjective : {0 x, y : a} -> Just x = Just y -> x = y
justInjective Refl = Refl

||| No two constructors share a code
export
resultCodeInjective : (a, b : Result) -> resultCode a = resultCode b -> a = b
resultCodeInjective a b prf =
  justInjective (trans (sym (fromCodeResultCode a))
                       (trans (cong fromCode prf) (fromCodeResultCode b)))

||| Results are decidably equal
public export
DecEq Result where
  decEq Ok Ok = Yes Refl
  decEq Ok Error = No (\case Refl impossible)
  decEq Ok InvalidParam = No (\case Refl impossible)
  decEq Ok OutOfMemory = No (\case Refl impossible)
  decEq Ok NullPointer = No (\case Refl impossible)
  decEq Ok InvalidStrategy = No (\case Refl impossible)
  decEq Ok MalformedTree = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error InvalidStrategy = No (\case Refl impossible)
  decEq Error MalformedTree = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam InvalidStrategy = No (\case Refl impossible)
  decEq InvalidParam MalformedTree = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory InvalidStrategy = No (\case Refl impossible)
  decEq OutOfMemory MalformedTree = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer InvalidStrategy = No (\case Refl impossible)
  decEq NullPointer MalformedTree = No (\case Refl impossible)
  decEq InvalidStrategy Ok = No (\case Refl impossible)
  decEq InvalidStrategy Error = No (\case Refl impossible)
  decEq InvalidStrategy InvalidParam = No (\case Refl impossible)
  decEq InvalidStrategy OutOfMemory = No (\case Refl impossible)
  decEq InvalidStrategy NullPointer = No (\case Refl impossible)
  decEq InvalidStrategy InvalidStrategy = Yes Refl
  decEq InvalidStrategy MalformedTree = No (\case Refl impossible)
  decEq MalformedTree Ok = No (\case Refl impossible)
  decEq MalformedTree Error = No (\case Refl impossible)
  decEq MalformedTree InvalidParam = No (\case Refl impossible)
  decEq MalformedTree OutOfMemory = No (\case Refl impossible)
  decEq MalformedTree NullPointer = No (\case Refl impossible)
  decEq MalformedTree InvalidStrategy = No (\case Refl impossible)
  decEq MalformedTree MalformedTree = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle for a pointer returned by the library.
||| It carries an erased witness that the pointer is non-null.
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
-- C-Types Mapping
--------------------------------------------------------------------------------

||| Tagged types for C-FFI boundary
public export
data CType = CInt | CUInt | CLong | CULong | CPtrType

||| Pointer type for platform. It is Bits64 on every platform here.
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64

--------------------------------------------------------------------------------
-- Supervision Tree Serialisation
--------------------------------------------------------------------------------

||| Serialised representation of a supervision tree node for FFI transport.
||| Flat structure suitable for C-ABI transfer. The Zig serialiser is a stub
||| and main.zig declares no matching struct.
public export
record SerializedNode where
  constructor MkSerializedNode
  nodeType   : Bits32   -- 0 = supervisor, 1 = worker
  strategy   : Bits32   -- SupervisorStrategy (only for supervisors)
  maxRestarts : Bits32
  maxSeconds  : Bits32
  childCount : Bits32   -- Number of direct children
  nameLen    : Bits32   -- Length of name string
  namePtr    : Bits64   -- Pointer to name string

--------------------------------------------------------------------------------
-- Runtime Checks
--------------------------------------------------------------------------------

namespace Verify

  ||| Print a note about sizes. It checks nothing.
  export
  verifySizes : IO ()
  verifySizes = do
    putStrLn "OTPiser ABI: no size check is run here"

  ||| Check that the name (or child ID) of the given node is non-empty.
  ||| Only that node is examined; its children are not visited.
  export
  verifyTreeInvariants : ProcessTree -> Either String ()
  verifyTreeInvariants (WorkerNode spec) =
    if length spec.childId > 0
      then Right ()
      else Left "Worker node has empty child ID"
  verifyTreeInvariants (SupervisorNode name _ _ children) =
    if length name > 0
      then Right ()  -- Children are non-empty by the type, Vect (S n)
      else Left "Supervisor node has empty name"
