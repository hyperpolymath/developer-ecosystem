-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
--
||| ABI Type Definitions for Oblibeniser
|||
||| This module defines the types of the Application Binary Interface (ABI) of
||| the oblibeniser reversible computing library. The Zig side is src/main.zig
||| of the FFI directory.
|||
||| What is proved here: the Result code table round-trips and no two results
||| share a code. The ReversibleOperation inverse property,
||| inverse(forward(x)) = x, is NOT proved anywhere in this ABI.
|||
||| This module also declares two bindings (namespace Foreign below).
||| `oblibeniser_record_operation` has no `export fn` in src/main.zig.
|||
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

||| The platform assumed by this module. It is fixed to Linux, not detected.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- Core Result Codes
--------------------------------------------------------------------------------

||| Result codes for FFI operations. One constructor per case of the Zig
||| `Result = enum(c_int)` in src/main.zig, in its order.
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
  ||| Operation is not reversible (inverse cannot be computed)
  NotReversible : Result
  ||| Audit trail integrity violation
  AuditViolation : Result
  ||| Inverse proof failed verification
  InverseProofFailed : Result

||| The C integer each constructor crosses the seam as. The Zig enum is
||| `enum(c_int)`, a 32-bit C `int`, so the code is 32 bits wide. Every code
||| here is non-negative.
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode NotReversible = 5
resultCode AuditViolation = 6
resultCode InverseProofFailed = 7

||| Decode a C integer from the seam. Anything outside the table is Nothing:
||| the caller decides what an unknown code means, never this function.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just NotReversible
fromCode 6 = Just AuditViolation
fromCode 7 = Just InverseProofFailed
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
fromCodeResultCode NotReversible = Refl
fromCodeResultCode AuditViolation = Refl
fromCodeResultCode InverseProofFailed = Refl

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
  decEq Ok NotReversible = No (\case Refl impossible)
  decEq Ok AuditViolation = No (\case Refl impossible)
  decEq Ok InverseProofFailed = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error NotReversible = No (\case Refl impossible)
  decEq Error AuditViolation = No (\case Refl impossible)
  decEq Error InverseProofFailed = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam NotReversible = No (\case Refl impossible)
  decEq InvalidParam AuditViolation = No (\case Refl impossible)
  decEq InvalidParam InverseProofFailed = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory NotReversible = No (\case Refl impossible)
  decEq OutOfMemory AuditViolation = No (\case Refl impossible)
  decEq OutOfMemory InverseProofFailed = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer NotReversible = No (\case Refl impossible)
  decEq NullPointer AuditViolation = No (\case Refl impossible)
  decEq NullPointer InverseProofFailed = No (\case Refl impossible)
  decEq NotReversible Ok = No (\case Refl impossible)
  decEq NotReversible Error = No (\case Refl impossible)
  decEq NotReversible InvalidParam = No (\case Refl impossible)
  decEq NotReversible OutOfMemory = No (\case Refl impossible)
  decEq NotReversible NullPointer = No (\case Refl impossible)
  decEq NotReversible NotReversible = Yes Refl
  decEq NotReversible AuditViolation = No (\case Refl impossible)
  decEq NotReversible InverseProofFailed = No (\case Refl impossible)
  decEq AuditViolation Ok = No (\case Refl impossible)
  decEq AuditViolation Error = No (\case Refl impossible)
  decEq AuditViolation InvalidParam = No (\case Refl impossible)
  decEq AuditViolation OutOfMemory = No (\case Refl impossible)
  decEq AuditViolation NullPointer = No (\case Refl impossible)
  decEq AuditViolation NotReversible = No (\case Refl impossible)
  decEq AuditViolation AuditViolation = Yes Refl
  decEq AuditViolation InverseProofFailed = No (\case Refl impossible)
  decEq InverseProofFailed Ok = No (\case Refl impossible)
  decEq InverseProofFailed Error = No (\case Refl impossible)
  decEq InverseProofFailed InvalidParam = No (\case Refl impossible)
  decEq InverseProofFailed OutOfMemory = No (\case Refl impossible)
  decEq InverseProofFailed NullPointer = No (\case Refl impossible)
  decEq InverseProofFailed NotReversible = No (\case Refl impossible)
  decEq InverseProofFailed AuditViolation = No (\case Refl impossible)
  decEq InverseProofFailed InverseProofFailed = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle for library resources.
||| It carries an erased proof that the pointer value is not zero.
public export
record Handle where
  constructor MkHandle
  ptr : Bits64
  0 prf : So (ptr /= 0)

||| Returns Nothing if the pointer value is zero
public export
createHandle : Bits64 -> Maybe Handle
createHandle 0 = Nothing
createHandle ptr = case decSo (ptr /= 0) of
  Yes p => Just (MkHandle ptr p)
  No _ => Nothing

--------------------------------------------------------------------------------
-- Reversible Operation Types
--------------------------------------------------------------------------------

||| A state snapshot describes the state before or after an operation.
||| Intended for time-travel debugging and undo.
public export
record StateSnapshot where
  constructor MkStateSnapshot
  ||| Identifier for this snapshot
  snapshotId : Bits64
  ||| Timestamp (nanoseconds since epoch)
  timestamp : Bits64
  ||| Hash of the serialised state
  stateHash : Bits64
  ||| Size of the serialised state in bytes
  stateSize : Bits32
  ||| Pointer to the serialised state data (opaque, managed by FFI)
  statePtr : Bits64

||| A record of an operation that is meant to be reversible: its snapshots
||| and an inverse-verified flag. The intended invariant is
||| inverse(forward(x)) = x; the record holds no functions and no evidence of it.
public export
record ReversibleOperation where
  constructor MkReversibleOperation
  ||| Operation identifier
  operationId : Bits64
  ||| Human-readable operation name (pointer to C string)
  namePtr : Bits64
  ||| State snapshot taken before the forward operation
  preSnapshot : StateSnapshot
  ||| State snapshot taken after the forward operation
  postSnapshot : StateSnapshot
  ||| Inverse-verified flag
  inverseVerified : Bits32

||| A token for an operation whose pre-state hash is not zero.
|||
||| Despite its name it is not evidence of reversibility: the only condition is
||| `preSnapshot.stateHash /= 0`. No inverse is applied and no hashes are
||| compared.
public export
data InverseProof : Type where
  MkInverseProof :
    (op : ReversibleOperation) ->
    {auto 0 hashMatch : So (op.preSnapshot.stateHash /= 0)} ->
    InverseProof

||| An audit entry records who performed what operation, when, and with
||| what authority. Entries carry the previous entry's hash, forming a chain.
public export
record AuditEntry where
  constructor MkAuditEntry
  ||| Sequence number
  sequenceNo : Bits64
  ||| Timestamp (nanoseconds since epoch)
  timestamp : Bits64
  ||| Hash of the previous audit entry
  prevHash : Bits64
  ||| Hash of this entry's content
  entryHash : Bits64
  ||| The operation that was performed
  operationId : Bits64
  ||| Actor identity (pointer to C string, e.g. username or service ID)
  actorPtr : Bits64
  ||| Authorisation token hash
  authHash : Bits64
  ||| Whether the operation was a forward (1) or inverse/undo (0)
  isForward : Bits32

||| Undo stack for reversible operation history, with a maximum depth.
||| The record itself does not enforce the bound; see StackBounded.
public export
record UndoStack where
  constructor MkUndoStack
  ||| Pointer to the stack's internal storage (managed by FFI)
  stackPtr : Bits64
  ||| Current number of entries on the stack
  depth : Bits32
  ||| Maximum allowed depth
  maxDepth : Bits32
  ||| Hash of the current top-of-stack entry
  topHash : Bits64

||| Proof that the undo stack depth is within bounds
public export
data StackBounded : UndoStack -> Type where
  BoundedProof :
    (stack : UndoStack) ->
    {auto 0 inBounds : So (stack.depth <= stack.maxDepth)} ->
    StackBounded stack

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
-- FFI Declarations
--------------------------------------------------------------------------------

||| Bindings declared alongside the types
namespace Foreign

  ||| Record a forward operation, returning its operation ID.
  ||| src/main.zig has no `export fn` of this name.
  export
  %foreign "C:oblibeniser_record_operation, liboblibeniser"
  prim__recordOperation : Bits64 -> Bits64 -> PrimIO Bits64

  ||| Request the inverse of an operation
  export
  %foreign "C:oblibeniser_apply_inverse, liboblibeniser"
  prim__applyInverse : Bits64 -> Bits64 -> PrimIO Bits32

  ||| Wrapper around record operation: 0 is reported as Error
  export
  recordOperation : Handle -> Bits64 -> IO (Either Result Bits64)
  recordOperation h namePtr = do
    result <- primIO (prim__recordOperation h.ptr namePtr)
    if result == 0
      then pure (Left Error)
      else pure (Right result)

  ||| Wrapper around apply inverse: every non-zero code is reported as Error
  export
  applyInverse : Handle -> Bits64 -> IO (Either Result ())
  applyInverse h opId = do
    result <- primIO (prim__applyInverse h.ptr opId)
    pure $ case result of
      0 => Right ()
      _ => Left Error

--------------------------------------------------------------------------------
-- Status messages
--------------------------------------------------------------------------------

namespace Verify

  ||| Print the intended struct sizes. Runs no check.
  export
  verifySizes : IO ()
  verifySizes = do
    putStrLn "StateSnapshot: 40 bytes"
    putStrLn "AuditEntry: 64 bytes"
    putStrLn "UndoStack: 24 bytes"
    putStrLn "Layouts are described in Abi.Layout; nothing is measured here"

  ||| Print the intended struct alignment. Runs no check.
  export
  verifyAlignments : IO ()
  verifyAlignments = do
    putStrLn "StateSnapshot, AuditEntry, UndoStack: alignment 8 bytes"
    putStrLn "Layouts are described in Abi.Layout; nothing is measured here"
