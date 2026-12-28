-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
--
||| ABI Type Definitions for Affinescriptiser
|||
||| This module defines the types used to describe affine resource tracking:
||| ResourceKind (what kind of resource), Linearity (how many times it may be
||| used) and Ownership (who holds the resource), plus result codes and an
||| opaque handle. These are descriptions: nothing here shows that any wrapped
||| code is free of leaks, double frees or use after release.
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

||| Target platforms for the FFI bridge.
||| WASM is the primary target; native platforms are for testing and FFI
public export
data Platform = Linux | MacOS | Windows | WASM | RISCV

||| Pointer size in bits per platform. WASM is 32-bit
public export
ptrSize : Platform -> Nat
ptrSize Linux = 64
ptrSize MacOS = 64
ptrSize Windows = 64
ptrSize WASM = 32
ptrSize RISCV = 64

||| Current target platform. Fixed to WASM; nothing detects it.
public export
thisPlatform : Platform
thisPlatform = WASM

--------------------------------------------------------------------------------
-- Resource Kinds
--------------------------------------------------------------------------------

||| Classification of trackable resources
||| Each variant represents a distinct kind of resource that affinescriptiser
||| is meant to wrap with affine types.
public export
data ResourceKind : Type where
  ||| File descriptor or file handle (open/close pair)
  FileDescriptor : ResourceKind
  ||| Heap allocation (malloc/free, alloc/dealloc pair)
  HeapAllocation : ResourceKind
  ||| Network socket (connect/close pair)
  NetworkSocket : ResourceKind
  ||| Mutex or lock (lock/unlock pair)
  MutexLock : ResourceKind
  ||| GPU buffer (allocate/release pair, CUDA or Vulkan)
  GPUBuffer : ResourceKind
  ||| Memory-mapped region (mmap/munmap pair)
  MemoryMap : ResourceKind
  ||| Database connection or transaction handle
  DatabaseHandle : ResourceKind
  ||| Generic opaque resource for user-defined acquire/release pairs
  OpaqueResource : String -> ResourceKind

||| Boolean equality on resource kinds; opaque resources compare by name
public export
Eq ResourceKind where
  FileDescriptor == FileDescriptor = True
  HeapAllocation == HeapAllocation = True
  NetworkSocket  == NetworkSocket  = True
  MutexLock      == MutexLock      = True
  GPUBuffer      == GPUBuffer      = True
  MemoryMap      == MemoryMap      = True
  DatabaseHandle == DatabaseHandle = True
  (OpaqueResource a) == (OpaqueResource b) = a == b
  _ == _ = False

--------------------------------------------------------------------------------
-- Linearity
--------------------------------------------------------------------------------

||| Linearity constraint for a resource
||| Describes how many times a resource value may be used.
public export
data Linearity : Type where
  ||| Must be used exactly once (linear type)
  Linear : Linearity
  ||| May be used at most once (affine type — the primary mode)
  Affine : Linearity
  ||| May be used any number of times (no tracking, opt-out)
  Unrestricted : Linearity

||| Boolean equality on linearity constraints
public export
Eq Linearity where
  Linear == Linear = True
  Affine == Affine = True
  Unrestricted == Unrestricted = True
  _ == _ = False

||| The "weaker than" relation between linearity constraints: Affine is weaker
||| than Linear, Unrestricted is weaker than both, and each is related to itself
public export
data WeakerThan : Linearity -> Linearity -> Type where
  AffineWeakerThanLinear : WeakerThan Affine Linear
  UnrestrictedWeakerThanAffine : WeakerThan Unrestricted Affine
  UnrestrictedWeakerThanLinear : WeakerThan Unrestricted Linear
  ReflexiveLinearity : (l : Linearity) -> WeakerThan l l

||| Default linearity for each resource kind
||| Most resources are affine (at-most-once).
||| Mutex locks are linear (exactly-once) because failing to unlock is a bug.
public export
defaultLinearity : ResourceKind -> Linearity
defaultLinearity MutexLock = Linear
defaultLinearity _         = Affine

--------------------------------------------------------------------------------
-- Ownership
--------------------------------------------------------------------------------

||| Ownership state of a resource at a given program point
public export
data Ownership : Type where
  ||| Resource is owned by the current scope — may be used or transferred
  Owned : Ownership
  ||| Resource has been borrowed immutably — must not be released
  BorrowedImmutable : Ownership
  ||| Resource has been borrowed mutably — exclusive access, must not be released
  BorrowedMutable : Ownership
  ||| Ownership has been transferred to another scope — must not be used
  Transferred : Ownership
  ||| Resource has been released — must not be used or released again
  Released : Ownership

||| Evidence that a resource in a given ownership state may be used
public export
data CanUse : Ownership -> Type where
  CanUseOwned : CanUse Owned
  CanUseBorrowedImmutable : CanUse BorrowedImmutable
  CanUseBorrowedMutable : CanUse BorrowedMutable

||| Evidence that a resource in a given ownership state may be released
public export
data CanRelease : Ownership -> Type where
  CanReleaseOwned : CanRelease Owned

||| Evidence that a resource in a given ownership state may be transferred
public export
data CanTransfer : Ownership -> Type where
  CanTransferOwned : CanTransfer Owned

||| Ownership transition: release an owned resource
public export
release : (o : Ownership) -> {auto prf : CanRelease o} -> Ownership
release Owned = Released

||| Ownership transition: transfer an owned resource
public export
transfer : (o : Ownership) -> {auto prf : CanTransfer o} -> Ownership
transfer Owned = Transferred

--------------------------------------------------------------------------------
-- FFI Result Codes
--------------------------------------------------------------------------------

||| Result codes for FFI operations. One constructor per case of the Zig
||| `Result = enum(c_int)` in src/main.zig of the FFI directory.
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
  ||| Affine violation detected (double use or use after release)
  AffineViolation : Result
  ||| Resource leak detected (affine resource not released before scope exit)
  ResourceLeak : Result

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok              = 0
resultCode Error           = 1
resultCode InvalidParam    = 2
resultCode OutOfMemory     = 3
resultCode NullPointer     = 4
resultCode AffineViolation = 5
resultCode ResourceLeak    = 6

||| Decode a C integer from the seam. Anything outside the table is Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just AffineViolation
fromCode 6 = Just ResourceLeak
fromCode _ = Nothing

||| Decoding an encoded result gives back the constructor
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl
fromCodeResultCode AffineViolation = Refl
fromCodeResultCode ResourceLeak = Refl

||| `Just` is injective (local, so the lemma below needs no extra import).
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
  decEq Ok AffineViolation = No (\case Refl impossible)
  decEq Ok ResourceLeak = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error AffineViolation = No (\case Refl impossible)
  decEq Error ResourceLeak = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam AffineViolation = No (\case Refl impossible)
  decEq InvalidParam ResourceLeak = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory AffineViolation = No (\case Refl impossible)
  decEq OutOfMemory ResourceLeak = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer AffineViolation = No (\case Refl impossible)
  decEq NullPointer ResourceLeak = No (\case Refl impossible)
  decEq AffineViolation Ok = No (\case Refl impossible)
  decEq AffineViolation Error = No (\case Refl impossible)
  decEq AffineViolation InvalidParam = No (\case Refl impossible)
  decEq AffineViolation OutOfMemory = No (\case Refl impossible)
  decEq AffineViolation NullPointer = No (\case Refl impossible)
  decEq AffineViolation AffineViolation = Yes Refl
  decEq AffineViolation ResourceLeak = No (\case Refl impossible)
  decEq ResourceLeak Ok = No (\case Refl impossible)
  decEq ResourceLeak Error = No (\case Refl impossible)
  decEq ResourceLeak InvalidParam = No (\case Refl impossible)
  decEq ResourceLeak OutOfMemory = No (\case Refl impossible)
  decEq ResourceLeak NullPointer = No (\case Refl impossible)
  decEq ResourceLeak AffineViolation = No (\case Refl impossible)
  decEq ResourceLeak ResourceLeak = Yes Refl

--------------------------------------------------------------------------------
-- Tracked Resource Handle
--------------------------------------------------------------------------------

||| A tracked resource: a non-null raw handle indexed by its kind, linearity and
||| ownership. The only constructor makes an `Owned` value. Nothing here stops a
||| value being used again after a release or transfer.
public export
data TrackedResource : ResourceKind -> Linearity -> Ownership -> Type where
  MkTracked : (ptr : Bits64)
           -> (kind : ResourceKind)
           -> (lin : Linearity)
           -> {auto 0 nonNull : So (ptr /= 0)}
           -> TrackedResource kind lin Owned

||| Extract the raw pointer from a tracked resource
public export
trackedPtr : TrackedResource kind lin own -> Bits64
trackedPtr (MkTracked ptr _ _) = ptr

||| Create a tracked resource from a raw pointer; Nothing if it is null
public export
trackResource : (ptr : Bits64) -> (kind : ResourceKind) -> Maybe (TrackedResource kind (defaultLinearity kind) Owned)
trackResource 0 _    = Nothing
trackResource ptr kind = case decSo (ptr /= 0) of
  Yes p => Just (MkTracked ptr kind (defaultLinearity kind) {nonNull = p})
  No _ => Nothing

--------------------------------------------------------------------------------
-- Opaque Handles (for FFI bridge)
--------------------------------------------------------------------------------

||| Opaque handle for the Zig compilation context.
||| Invariant: the pointer is non-null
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

||| Pointer type for platform. It is Bits64 for every platform, including
||| WASM, where `ptrSize` is 32.
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64

||| Size of C types in bytes (platform-specific). A type not listed is given
||| the pointer size.
public export
cSizeOf : (p : Platform) -> (t : Type) -> Nat
cSizeOf p Bits32    = 4
cSizeOf p Bits64    = 8
cSizeOf p Double    = 8
cSizeOf p _         = ptrSize p `div` 8

--------------------------------------------------------------------------------
-- WASM-Specific Predicates
--------------------------------------------------------------------------------

||| Evidence that a WASM linear memory offset is within bounds
||| WASM linear memory uses 32-bit addresses (max 4GiB). The bound is compared
||| as Integer: comparing with a Nat of this size exhausts the type checker.
public export
data WASMOffsetValid : Nat -> Nat -> Type where
  OffsetOk : (offset : Nat) -> (size : Nat) -> {auto 0 inBounds : So (natToInteger (offset + size) <= 4294967296)} -> WASMOffsetValid offset size

||| Whether a tracked resource's pointer is below 4GiB, when the platform is
||| WASM; True on every other platform
public export
wasmPtrValid : TrackedResource kind lin own -> Platform -> Bool
wasmPtrValid res WASM = trackedPtr res < 4294967296
wasmPtrValid _ _      = True

--------------------------------------------------------------------------------
-- Status messages
--------------------------------------------------------------------------------

namespace Verify

  ||| Print three comparisons of `defaultLinearity` with the expected value
  export
  verifyDefaultLinearities : IO ()
  verifyDefaultLinearities = do
    putStrLn $ "FileDescriptor: " ++ show (defaultLinearity FileDescriptor == Affine)
    putStrLn $ "HeapAllocation: " ++ show (defaultLinearity HeapAllocation == Affine)
    putStrLn $ "MutexLock: " ++ show (defaultLinearity MutexLock == Linear)
    putStrLn "ABI linearities printed"

  ||| Print two WASM sizes. Compares nothing.
  export
  verifySizes : IO ()
  verifySizes = do
    putStrLn $ "WASM ptr size: " ++ show (ptrSize WASM) ++ " bits"
    putStrLn $ "WASM CSize: " ++ show (cSizeOf WASM Bits32) ++ " bytes"
    putStrLn "ABI sizes printed"
