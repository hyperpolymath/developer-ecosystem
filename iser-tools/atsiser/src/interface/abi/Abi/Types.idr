-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Atsiser
|||
||| This module defines the core types for the atsiser ABI layer.
||| The types model C memory properties: pointer ownership, viewtypes,
||| allocation tracking and buffer bounds.
|||
||| What is proved here: the result-code table round-trips and is injective,
||| and no ownership transition starts from the Freed state. Nothing is proved
||| about generated ATS2 wrappers or about the C code they wrap.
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

||| The platform assumed by this package. It is a fixed value; nothing
||| detects the build target.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- Result Codes
--------------------------------------------------------------------------------

||| Result codes for FFI operations, one constructor per case of the Zig
||| `Result = enum(c_int)` in src/main.zig of the FFI directory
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
  ||| Ownership violation (double-free, use-after-free)
  OwnershipViolation : Result
  ||| Buffer bounds exceeded
  BoundsViolation : Result

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode OwnershipViolation = 5
resultCode BoundsViolation = 6

||| Decode a C integer from the seam. Anything outside the table is Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just OwnershipViolation
fromCode 6 = Just BoundsViolation
fromCode _ = Nothing

||| Decoding an encoded result gives back the same constructor
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl
fromCodeResultCode OwnershipViolation = Refl
fromCodeResultCode BoundsViolation = Refl

||| `Just` is injective (local helper for the proof below)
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
DecEq Result where
  decEq Ok Ok = Yes Refl
  decEq Ok Error = No (\case Refl impossible)
  decEq Ok InvalidParam = No (\case Refl impossible)
  decEq Ok OutOfMemory = No (\case Refl impossible)
  decEq Ok NullPointer = No (\case Refl impossible)
  decEq Ok OwnershipViolation = No (\case Refl impossible)
  decEq Ok BoundsViolation = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error OwnershipViolation = No (\case Refl impossible)
  decEq Error BoundsViolation = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam OwnershipViolation = No (\case Refl impossible)
  decEq InvalidParam BoundsViolation = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory OwnershipViolation = No (\case Refl impossible)
  decEq OutOfMemory BoundsViolation = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer OwnershipViolation = No (\case Refl impossible)
  decEq NullPointer BoundsViolation = No (\case Refl impossible)
  decEq OwnershipViolation Ok = No (\case Refl impossible)
  decEq OwnershipViolation Error = No (\case Refl impossible)
  decEq OwnershipViolation InvalidParam = No (\case Refl impossible)
  decEq OwnershipViolation OutOfMemory = No (\case Refl impossible)
  decEq OwnershipViolation NullPointer = No (\case Refl impossible)
  decEq OwnershipViolation OwnershipViolation = Yes Refl
  decEq OwnershipViolation BoundsViolation = No (\case Refl impossible)
  decEq BoundsViolation Ok = No (\case Refl impossible)
  decEq BoundsViolation Error = No (\case Refl impossible)
  decEq BoundsViolation InvalidParam = No (\case Refl impossible)
  decEq BoundsViolation OutOfMemory = No (\case Refl impossible)
  decEq BoundsViolation NullPointer = No (\case Refl impossible)
  decEq BoundsViolation OwnershipViolation = No (\case Refl impossible)
  decEq BoundsViolation BoundsViolation = Yes Refl

--------------------------------------------------------------------------------
-- Ownership State Machine
--------------------------------------------------------------------------------

||| States a pointer can be in during its lifecycle
public export
data OwnershipState
  = Unallocated    -- Pointer not yet allocated
  | Owned          -- Pointer owned by current scope (must be freed or transferred)
  | Borrowed       -- Pointer temporarily lent (must be returned to owner)
  | Consumed       -- Ownership transferred to another scope
  | Freed          -- Pointer has been freed (no further use permitted)

||| The listed transitions of the ownership state machine.
||| Nothing in this package makes a program follow them.
public export
data ValidTransition : OwnershipState -> OwnershipState -> Type where
  ||| Allocation: Unallocated → Owned
  Allocate : ValidTransition Unallocated Owned
  ||| Borrowing: Owned → Borrowed (owner retains obligation to free)
  Borrow : ValidTransition Owned Borrowed
  ||| Return: Borrowed → Owned (borrow ends, owner regains full control)
  Return : ValidTransition Borrowed Owned
  ||| Transfer: Owned → Consumed (new owner takes responsibility)
  Transfer : ValidTransition Owned Consumed
  ||| Deallocation: Owned → Freed (owner fulfils obligation)
  Deallocate : ValidTransition Owned Freed

||| No listed transition starts from Freed
public export
noUseAfterFree : ValidTransition Freed s -> Void
noUseAfterFree _ impossible

||| No listed transition goes from Freed to Freed
public export
noDoubleFree : ValidTransition Freed Freed -> Void
noDoubleFree _ impossible

--------------------------------------------------------------------------------
-- Viewtype Classification
--------------------------------------------------------------------------------

||| ATS2 viewtype classifications that atsiser generates.
||| Each classification maps to a specific ATS2 construct in the wrapper code.
public export
data Viewtype
  = ViewtypeOwned      -- `viewtype` — linear, must be consumed exactly once
  | ViewtypeBorrowed   -- `&viewtype` — borrowed reference, non-consuming
  | ViewtypeShared     -- `viewtype` with refcount proof
  | ViewtypeArray      -- `arrayview` — array with bounds proof
  | ViewtypeStruct     -- `viewtype` struct with per-field ownership

--------------------------------------------------------------------------------
-- Linear Pointer
--------------------------------------------------------------------------------

||| A non-null C pointer tagged with an ownership state. The only constructor
||| builds the Owned state. The type is not linear: nothing here stops a value
||| being used twice or not at all.
public export
data LinearPtr : OwnershipState -> Type where
  ||| Create a tracked pointer from a non-null raw address
  MkLinearPtr : (addr : Bits64)
             -> {auto 0 nonNull : So (addr /= 0)}
             -> LinearPtr Owned

||| Extract the raw address of an Owned pointer
public export
ptrAddr : LinearPtr Owned -> Bits64
ptrAddr (MkLinearPtr addr) = addr

||| Opaque handle for library resources. It carries an erased proof that the
||| pointer is non-null.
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
-- Allocation Site
--------------------------------------------------------------------------------

||| Describes where in the C source an allocation occurs.
||| Used to track malloc/calloc/realloc calls and pair them with frees.
public export
record AllocationSite where
  constructor MkAllocationSite
  ||| Source file path
  file : String
  ||| Line number in source file
  line : Nat
  ||| Column number in source file
  column : Nat
  ||| Allocation function name (malloc, calloc, realloc, etc.)
  allocator : String
  ||| Size expression as string (e.g. "sizeof(struct foo) * n")
  sizeExpr : String

--------------------------------------------------------------------------------
-- Buffer Bounds
--------------------------------------------------------------------------------

||| Description of an array or buffer: base address, element count and size
public export
record BufferBounds where
  constructor MkBufferBounds
  ||| Base address of the buffer
  base : Bits64
  ||| Number of elements
  length : Nat
  ||| Element size in bytes
  elemSize : Nat

||| Evidence that an index is below the buffer length
public export
data InBounds : (idx : Nat) -> (bounds : BufferBounds) -> Type where
  MkInBounds : {auto 0 prf : So (idx < bounds.length)} -> InBounds idx bounds

||| Total size of a buffer in bytes
public export
bufferTotalSize : BufferBounds -> Nat
bufferTotalSize b = b.length * b.elemSize

--------------------------------------------------------------------------------
-- Proof Obligation
--------------------------------------------------------------------------------

||| A proof obligation that atsiser is meant to emit as an ATS2 proof term.
||| This type only records what the obligation is about.
public export
data ProofObligation
  = OwnershipProof AllocationSite AllocationSite  -- malloc site paired with free site
  | BoundsProof BufferBounds Nat                  -- buffer access at index
  | NullCheckProof String Nat                     -- null check at file:line
  | LifecycleProof OwnershipState OwnershipState  -- state transition

--------------------------------------------------------------------------------
-- C-Types Mapping
--------------------------------------------------------------------------------

||| Tagged types for C-FFI boundary
public export
data CType = CInt | CUInt | CLong | CULong | CPtrType

||| Pointer type for platform. It is Bits64 on every platform, WASM included.
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64

--------------------------------------------------------------------------------
-- Verification
--------------------------------------------------------------------------------

namespace Verify

  ||| Print where the ownership transitions are declared. Runs no check.
  export
  verifyOwnership : IO ()
  verifyOwnership = do
    putStrLn "Ownership transitions: see Abi.Types.ValidTransition (no run-time check)"

  ||| Print where the buffer bounds types are declared. Runs no check.
  export
  verifyBounds : IO ()
  verifyBounds = do
    putStrLn "Buffer bounds types: see Abi.Types.InBounds (no run-time check)"

  ||| Print where the struct layouts are declared. Runs no check.
  export
  verifyLayouts : IO ()
  verifyLayouts = do
    putStrLn "ABI struct layouts: see Abi.Layout (no run-time check)"
