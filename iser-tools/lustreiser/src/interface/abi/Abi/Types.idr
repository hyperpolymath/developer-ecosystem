-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Lustreiser
|||
||| This module defines the types of the Application Binary Interface (ABI) for
||| the Lustre synchronous dataflow code generator: clocks, temporal operators,
||| streams, nodes, timing predicates, FFI result codes and the library handle.
|||
||| The timing predicates compare the numbers recorded in a node; this module
||| does not measure or analyse any execution time.
|||
||| Lustre (Caspi, Pilaud, Halbwachs, Plaice, Grenoble) is the synchronous
||| dataflow language underlying SCADE.
|||
||| @see https://en.wikipedia.org/wiki/Lustre_(programming_language)
||| @see https://idris2.readthedocs.io for Idris2 documentation

module Abi.Types

import Data.Bits
import Data.So
import Data.Vect
import Data.Nat
import Decidable.Equality

%default total

--------------------------------------------------------------------------------
-- Platform Model
--------------------------------------------------------------------------------

||| Supported embedded platforms for generated Lustre/C code
public export
data Platform = Linux | Windows | MacOS | BSD | WASM
              | ARMCortexM | RISCV | Bare

||| The platform this module assumes. It is fixed to Linux, not detected.
public export
thisPlatform : Platform
thisPlatform = Linux

||| Pointer size in bits per platform
public export
ptrSize : Platform -> Nat
ptrSize WASM = 32
ptrSize ARMCortexM = 32
ptrSize _ = 64

--------------------------------------------------------------------------------
-- Lustre Clock Types
--------------------------------------------------------------------------------

||| A clock defines the sampling rate of a dataflow stream.
||| In Lustre every stream has exactly one clock; this module does not
||| implement the clock calculus that checks it.
|||
||| @period  Tick period in microseconds (must be positive)
||| @phase   Phase offset in microseconds from the base clock
public export
record Clock where
  constructor MkClock
  period : Nat
  phase  : Nat
  {auto 0 periodPositive : So (period > 0)}

||| The base clock — fastest sampling rate in the system.
||| Intended as the clock others are derived from (see DerivedFrom); nothing
||| requires another Clock to be a multiple of it.
public export
baseClock : Clock
baseClock = MkClock 1000 0  -- 1ms base tick (1kHz)

||| A derived clock has a period that is a multiple of the base clock's.
public export
data DerivedFrom : Clock -> Clock -> Type where
  ||| `derived` is a valid derived clock of `base` when its period
  ||| is an exact multiple of the base period.
  DeriveBy : (factor : Nat) ->
             {base : Clock} ->
             {derived : Clock} ->
             (derived.period = factor * base.period) ->
             DerivedFrom base derived

--------------------------------------------------------------------------------
-- Temporal Operators
--------------------------------------------------------------------------------

||| The four temporal operators in Lustre. These are the primitives
||| that introduce state and multi-rate behaviour into dataflow programs.
|||
||| - `Pre`   — access the previous value of a stream (one tick delay)
||| - `Fby`   — "followed by": initial value, then previous of another stream
||| - `When`  — downsample a stream to a slower clock
||| - `Merge` — combine streams from different clocks onto a faster clock
public export
data TemporalOperator : Type where
  ||| `pre(x)` — the value of stream `x` at the previous tick.
  ||| Undefined on the first tick; must be paired with `->` for initialisation.
  Pre : TemporalOperator
  ||| `x fby y` — equivalent to `x -> pre(y)`.
  ||| Returns `x` on the first tick, then `pre(y)` on subsequent ticks.
  Fby : TemporalOperator
  ||| `x when c` — sample stream `x` only when boolean clock `c` is true.
  ||| The resulting stream runs on a slower (derived) clock.
  When : TemporalOperator
  ||| `merge(c; x; y)` — combine two streams from different sub-clocks
  ||| back onto the base clock. `x` supplies values when `c` is true,
  ||| `y` when `c` is false.
  Merge : TemporalOperator

||| Temporal operators that introduce state (require memory allocation).
||| `When` and `Merge` are purely combinational clock operators.
public export
isStateful : TemporalOperator -> Bool
isStateful Pre = True
isStateful Fby = True
isStateful When = False
isStateful Merge = False

||| Decidable equality for temporal operators (one clause per pair)
public export
implementation DecEq TemporalOperator where
  decEq Pre Pre = Yes Refl
  decEq Pre Fby = No (\case Refl impossible)
  decEq Pre When = No (\case Refl impossible)
  decEq Pre Merge = No (\case Refl impossible)
  decEq Fby Pre = No (\case Refl impossible)
  decEq Fby Fby = Yes Refl
  decEq Fby When = No (\case Refl impossible)
  decEq Fby Merge = No (\case Refl impossible)
  decEq When Pre = No (\case Refl impossible)
  decEq When Fby = No (\case Refl impossible)
  decEq When When = Yes Refl
  decEq When Merge = No (\case Refl impossible)
  decEq Merge Pre = No (\case Refl impossible)
  decEq Merge Fby = No (\case Refl impossible)
  decEq Merge When = No (\case Refl impossible)
  decEq Merge Merge = Yes Refl

--------------------------------------------------------------------------------
-- Dataflow Streams
--------------------------------------------------------------------------------

||| A typed dataflow stream sampled on a specific clock.
||| In Lustre, every expression denotes a stream — there are no scalar values.
|||
||| @elemType   The type of each element (e.g., Bits32, Double)
||| @clock      The clock that governs this stream's sampling rate
||| @bufSize    Number of elements to buffer (for `pre` operator)
public export
record DataflowStream where
  constructor MkStream
  elemType : Type
  clock    : Clock
  bufSize  : Nat
  {auto 0 bufPositive : So (bufSize > 0)}

||| A stream that uses the base clock (most common case)
public export
baseStream : (t : Type) -> DataflowStream
baseStream t = MkStream t baseClock 1

||| A stream that needs history for `pre` operator
public export
statefulStream : (t : Type) -> (clock : Clock) -> (depth : Nat) ->
                 {auto prf : So (depth > 0)} -> DataflowStream
statefulStream t c d = MkStream t c d

--------------------------------------------------------------------------------
-- Lustre Node Types
--------------------------------------------------------------------------------

||| A Lustre node, the fundamental unit of computation: input streams, output
||| streams, a clock and a stated worst-case execution time.
|||
||| @name        Node identifier (non-empty; uniqueness is not enforced)
||| @inputs      Input port declarations (at least one)
||| @outputs     Output port declarations (at least one)
||| @clock       The clock this node runs on
||| @wcet        Worst-case execution time in microseconds, as supplied
public export
record LustreNode where
  constructor MkNode
  {n : Nat}
  {m : Nat}
  name    : String
  inputs  : Vect n DataflowStream
  outputs : Vect m DataflowStream
  clock   : Clock
  wcet    : Nat
  {auto 0 nameNonEmpty : So (length name > 0)}
  {auto 0 hasInputs : So (n > 0)}
  {auto 0 hasOutputs : So (m > 0)}
  {auto 0 wcetPositive : So (wcet > 0)}

||| Bytes counted for a node's input and output stream buffers, taking every
||| element to be 8 bytes whatever its element type.
public export
nodeMemoryFootprint : LustreNode -> Nat
nodeMemoryFootprint node =
  let inputMem  = sum (map (\s => s.bufSize * 8) node.inputs)
      outputMem = sum (map (\s => s.bufSize * 8) node.outputs)
  in inputMem + outputMem

--------------------------------------------------------------------------------
-- WCET (Worst-Case Execution Time)
--------------------------------------------------------------------------------

||| Evidence that a node's stated WCET is strictly less than its clock period.
public export
data WCET : LustreNode -> Type where
  ||| Holds the comparison `wcet < clock.period` for this node.
  MeetsDeadline : (node : LustreNode) ->
                  So (node.wcet < node.clock.period) ->
                  WCET node

||| Decide at run time (or by evaluation) whether a node's stated WCET is less
||| than its clock period.
public export
checkDeadline : (node : LustreNode) -> Either String (WCET node)
checkDeadline node =
  case decSo (node.wcet < node.clock.period) of
    Yes prf => Right (MeetsDeadline node prf)
    No _    => Left ("Node '" ++ node.name ++ "' WCET (" ++
               show node.wcet ++ "us) exceeds clock period (" ++
               show node.clock.period ++ "us)")

||| Evidence that the sum of two nodes' stated WCETs is strictly less than the
||| FIRST node's clock period. The second node's clock is not examined, and
||| nothing states that the two nodes are connected.
public export
data CompositionSafe : LustreNode -> LustreNode -> Type where
  SafeComposition : (a : LustreNode) -> (b : LustreNode) ->
                    So (a.wcet + b.wcet < a.clock.period) ->
                    CompositionSafe a b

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
  ||| Out of memory (static buffer exhausted)
  OutOfMemory : Result
  ||| Null pointer encountered
  NullPointer : Result
  ||| WCET deadline would be violated
  DeadlineViolation : Result
  ||| Clock calculus inconsistency detected
  ClockError : Result

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode DeadlineViolation = 5
resultCode ClockError = 6

||| Decode a C integer from the seam. Anything outside the table is Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just DeadlineViolation
fromCode 6 = Just ClockError
fromCode _ = Nothing

||| Decoding an encoded result gives back the constructor
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl
fromCodeResultCode DeadlineViolation = Refl
fromCodeResultCode ClockError = Refl

||| `Just` is injective (local, so the proof below needs no extra import)
justInjective : {0 x, y : a} -> Just x = Just y -> x = y
justInjective Refl = Refl

||| No two constructors share a code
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
  decEq Ok DeadlineViolation = No (\case Refl impossible)
  decEq Ok ClockError = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error DeadlineViolation = No (\case Refl impossible)
  decEq Error ClockError = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam DeadlineViolation = No (\case Refl impossible)
  decEq InvalidParam ClockError = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory DeadlineViolation = No (\case Refl impossible)
  decEq OutOfMemory ClockError = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer DeadlineViolation = No (\case Refl impossible)
  decEq NullPointer ClockError = No (\case Refl impossible)
  decEq DeadlineViolation Ok = No (\case Refl impossible)
  decEq DeadlineViolation Error = No (\case Refl impossible)
  decEq DeadlineViolation InvalidParam = No (\case Refl impossible)
  decEq DeadlineViolation OutOfMemory = No (\case Refl impossible)
  decEq DeadlineViolation NullPointer = No (\case Refl impossible)
  decEq DeadlineViolation DeadlineViolation = Yes Refl
  decEq DeadlineViolation ClockError = No (\case Refl impossible)
  decEq ClockError Ok = No (\case Refl impossible)
  decEq ClockError Error = No (\case Refl impossible)
  decEq ClockError InvalidParam = No (\case Refl impossible)
  decEq ClockError OutOfMemory = No (\case Refl impossible)
  decEq ClockError NullPointer = No (\case Refl impossible)
  decEq ClockError DeadlineViolation = No (\case Refl impossible)
  decEq ClockError ClockError = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle for the library's compilation context.
||| The stored pointer is non-null.
public export
record Handle where
  constructor MkHandle
  ptr : Bits64
  0 prf : So (ptr /= 0)

||| Returns Nothing if the pointer is null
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

||| Pointer type for platform (Bits64 for every platform, including 32-bit ones)
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64

--------------------------------------------------------------------------------
-- Safety Standard Tags
--------------------------------------------------------------------------------

||| Names of safety integrity levels, used to label a node's intended target.
public export
data SafetyLevel : Type where
  ||| DO-178C Design Assurance Level A (catastrophic failure condition)
  DAL_A : SafetyLevel
  ||| DO-178C Design Assurance Level B (hazardous failure condition)
  DAL_B : SafetyLevel
  ||| IEC 61508 Safety Integrity Level 3
  SIL_3 : SafetyLevel
  ||| IEC 61508 Safety Integrity Level 4
  SIL_4 : SafetyLevel
  ||| ISO 26262 Automotive Safety Integrity Level D
  ASIL_D : SafetyLevel

||| A node with a safety level label and evidence that its stated WCET is less
||| than its clock period. It is not a certification of anything.
public export
record CertifiedNode where
  constructor MkCertifiedNode
  node        : LustreNode
  safetyLevel : SafetyLevel
  wcetProof   : WCET node

--------------------------------------------------------------------------------
-- Timing Checks
--------------------------------------------------------------------------------

namespace Verify

  ||| Check the stated WCET of each node against its clock period
  export
  verifyTimingBounds : Vect n LustreNode -> Either String ()
  verifyTimingBounds [] = Right ()
  verifyTimingBounds (node :: rest) =
    case checkDeadline node of
      Left err => Left err
      Right _  => verifyTimingBounds rest

  ||| Check that two nodes' stated WCETs sum to less than the first one's period
  export
  verifyComposition : LustreNode -> LustreNode -> Either String ()
  verifyComposition a b =
    case decSo (a.wcet + b.wcet < a.clock.period) of
      Yes _ => Right ()
      No _  => Left ("Composition of '" ++ a.name ++ "' and '" ++ b.name ++
                "' exceeds clock period")
