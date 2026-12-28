-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Ephapaxiser
|||
||| Core types for ephapaxiser's resource linearity enforcement. The intent is
||| single use: a resource handle is acquired, used and then consumed
||| (released). The types here name those states and the two permitted
||| transitions; they do not make Idris or C callers use a value only once.
|||
||| Project convention: when Idris2 proofs conflict with Ephapax linear types,
||| Idris2 always wins.
|||
||| @see Types: LinearResource, UsageCount, ResourceLifecycle, ConsumeProof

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

||| The platform assumed by this package: fixed to Linux, not detected
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- Result Codes
--------------------------------------------------------------------------------

||| Result codes for FFI operations, one per case of the Zig
||| `Result = enum(c_int)` in src/main.zig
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
  ||| Resource already consumed (use-after-free attempt)
  AlreadyConsumed : Result
  ||| Resource leaked (not consumed before scope exit)
  ResourceLeaked : Result
  ||| Double-free attempt (resource consumed more than once)
  DoubleFree : Result

||| The C integer for each Result
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode AlreadyConsumed = 5
resultCode ResourceLeaked = 6
resultCode DoubleFree = 7

||| Decode a C integer. Anything outside the table is Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just AlreadyConsumed
fromCode 6 = Just ResourceLeaked
fromCode 7 = Just DoubleFree
fromCode _ = Nothing

||| Decoding an encoded Result gives it back
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl
fromCodeResultCode AlreadyConsumed = Refl
fromCodeResultCode ResourceLeaked = Refl
fromCodeResultCode DoubleFree = Refl

||| `Just` is injective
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
  decEq Ok AlreadyConsumed = No (\case Refl impossible)
  decEq Ok ResourceLeaked = No (\case Refl impossible)
  decEq Ok DoubleFree = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error AlreadyConsumed = No (\case Refl impossible)
  decEq Error ResourceLeaked = No (\case Refl impossible)
  decEq Error DoubleFree = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam AlreadyConsumed = No (\case Refl impossible)
  decEq InvalidParam ResourceLeaked = No (\case Refl impossible)
  decEq InvalidParam DoubleFree = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory AlreadyConsumed = No (\case Refl impossible)
  decEq OutOfMemory ResourceLeaked = No (\case Refl impossible)
  decEq OutOfMemory DoubleFree = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer AlreadyConsumed = No (\case Refl impossible)
  decEq NullPointer ResourceLeaked = No (\case Refl impossible)
  decEq NullPointer DoubleFree = No (\case Refl impossible)
  decEq AlreadyConsumed Ok = No (\case Refl impossible)
  decEq AlreadyConsumed Error = No (\case Refl impossible)
  decEq AlreadyConsumed InvalidParam = No (\case Refl impossible)
  decEq AlreadyConsumed OutOfMemory = No (\case Refl impossible)
  decEq AlreadyConsumed NullPointer = No (\case Refl impossible)
  decEq AlreadyConsumed AlreadyConsumed = Yes Refl
  decEq AlreadyConsumed ResourceLeaked = No (\case Refl impossible)
  decEq AlreadyConsumed DoubleFree = No (\case Refl impossible)
  decEq ResourceLeaked Ok = No (\case Refl impossible)
  decEq ResourceLeaked Error = No (\case Refl impossible)
  decEq ResourceLeaked InvalidParam = No (\case Refl impossible)
  decEq ResourceLeaked OutOfMemory = No (\case Refl impossible)
  decEq ResourceLeaked NullPointer = No (\case Refl impossible)
  decEq ResourceLeaked AlreadyConsumed = No (\case Refl impossible)
  decEq ResourceLeaked ResourceLeaked = Yes Refl
  decEq ResourceLeaked DoubleFree = No (\case Refl impossible)
  decEq DoubleFree Ok = No (\case Refl impossible)
  decEq DoubleFree Error = No (\case Refl impossible)
  decEq DoubleFree InvalidParam = No (\case Refl impossible)
  decEq DoubleFree OutOfMemory = No (\case Refl impossible)
  decEq DoubleFree NullPointer = No (\case Refl impossible)
  decEq DoubleFree AlreadyConsumed = No (\case Refl impossible)
  decEq DoubleFree ResourceLeaked = No (\case Refl impossible)
  decEq DoubleFree DoubleFree = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle for FFI: a pointer value with an erased proof that it is
||| not null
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
-- Usage Tracking Types
--------------------------------------------------------------------------------

||| How many times a resource has been used. The intent is that it is exactly
||| 1 by the time the resource is consumed.
public export
data UsageCount : Type where
  ||| Resource has not been used yet (freshly acquired)
  Unused : UsageCount
  ||| Resource has been used exactly once (correct state for consumption)
  UsedOnce : UsageCount
  ||| Resource has been used more than once (ERROR: violates linearity)
  UsedMultiple : UsageCount

||| Proof that a UsageCount represents exactly-once usage
public export
data IsUsedOnce : UsageCount -> Type where
  ItIsUsedOnce : IsUsedOnce UsedOnce

||| Decidable equality for UsageCount
public export
DecEq UsageCount where
  decEq Unused Unused = Yes Refl
  decEq Unused UsedOnce = No (\case Refl impossible)
  decEq Unused UsedMultiple = No (\case Refl impossible)
  decEq UsedOnce Unused = No (\case Refl impossible)
  decEq UsedOnce UsedOnce = Yes Refl
  decEq UsedOnce UsedMultiple = No (\case Refl impossible)
  decEq UsedMultiple Unused = No (\case Refl impossible)
  decEq UsedMultiple UsedOnce = No (\case Refl impossible)
  decEq UsedMultiple UsedMultiple = Yes Refl

--------------------------------------------------------------------------------
-- Resource Lifecycle
--------------------------------------------------------------------------------

||| The lifecycle states a resource passes through:
||| Acquired -> InUse -> Consumed.
public export
data ResourceLifecycle : Type where
  ||| Resource has been acquired (handle obtained)
  Acquired : ResourceLifecycle
  ||| Resource is currently in use (handle dereferenced)
  InUse : ResourceLifecycle
  ||| Resource has been consumed (handle released/freed)
  Consumed : ResourceLifecycle

||| Proof of a valid lifecycle transition.
||| Only Acquired->InUse and InUse->Consumed have constructors.
public export
data ValidTransition : ResourceLifecycle -> ResourceLifecycle -> Type where
  ||| Transition from Acquired to InUse (start using the resource)
  AcquiredToInUse : ValidTransition Acquired InUse
  ||| Transition from InUse to Consumed (release the resource)
  InUseToConsumed : ValidTransition InUse Consumed

||| There is no ValidTransition out of Consumed. This is about the relation
||| above, not about what a program does with a pointer.
public export
consumedIsFinal : ValidTransition Consumed next -> Void
consumedIsFinal _ impossible

||| There is no direct ValidTransition from Acquired to Consumed
public export
noSkipToConsumed : ValidTransition Acquired Consumed -> Void
noSkipToConsumed _ impossible

--------------------------------------------------------------------------------
-- Linear Resource
--------------------------------------------------------------------------------

||| A handle indexed by a lifecycle state and a usage count. The only
||| constructor gives a fresh resource (Acquired, Unused), so there is no value
||| of this type at any other pair of indices.
public export
data LinearResource : ResourceLifecycle -> UsageCount -> Type where
  ||| Create a new linear resource (freshly acquired, unused)
  MkLinearResource :
    (handle : Handle) ->
    LinearResource Acquired Unused

||| A record of consumption: a handle, the InUse -> Consumed transition and
||| the exactly-once witness. It can be built from any handle, so it is not
||| evidence that the resource was released.
public export
data ConsumeProof : Type where
  ||| Evidence of the transition and the usage count
  MkConsumeProof :
    (handle : Handle) ->
    (lifecycle : ValidTransition InUse Consumed) ->
    (usage : IsUsedOnce UsedOnce) ->
    ConsumeProof

||| Consume a resource that is InUse and UsedOnce. No such value can be built
||| (see LinearResource), so this function can never be applied.
public export
consumeResource :
  LinearResource InUse UsedOnce ->
  ConsumeProof
consumeResource (MkLinearResource _) impossible

--------------------------------------------------------------------------------
-- Resource Kind Classification
--------------------------------------------------------------------------------

||| Classification of resource kinds that ephapaxiser can wrap.
||| Each kind has different acquire/release semantics.
public export
data ResourceKind : Type where
  ||| File descriptor (open/close)
  FileHandle : ResourceKind
  ||| Network socket (connect/disconnect)
  Socket : ResourceKind
  ||| Database connection (connect/disconnect, pooled)
  DbConnection : ResourceKind
  ||| GPU buffer (allocate/deallocate)
  GpuBuffer : ResourceKind
  ||| Cryptographic key material (generate/zeroize)
  CryptoKey : ResourceKind
  ||| Session token (issue/revoke)
  SessionToken : ResourceKind
  ||| Heap allocation (malloc/free)
  HeapAlloc : ResourceKind
  ||| User-defined resource kind
  Custom : (name : String) -> ResourceKind

--------------------------------------------------------------------------------
-- C-Types Mapping
--------------------------------------------------------------------------------

||| Tagged types for C-FFI boundary
public export
data CType = CInt | CUInt | CLong | CULong | CPtrType

||| Pointer type for platform (Bits64 on every platform, WASM included)
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64

--------------------------------------------------------------------------------
-- Resource Tracking Struct
--------------------------------------------------------------------------------

||| Resource tracking data for a wrapped resource: the handle, lifecycle
||| state, usage count and resource kind. Its C layout is described separately
||| by Abi.Layout.resourceTrackerLayout.
public export
record ResourceTracker where
  constructor MkResourceTracker
  handle    : Handle
  kind      : ResourceKind
  lifecycle : ResourceLifecycle
  usage     : UsageCount

--------------------------------------------------------------------------------
-- FFI Declarations (resource-specific)
--------------------------------------------------------------------------------

-- These three bindings do not match src/main.zig of the Zig side:
-- ephapaxiser_analyse is not exported there, and the Zig
-- ephapaxiser_wrap_resource and ephapaxiser_consume_resource each take one
-- more argument than declared here. Abi.Foreign declares the last two with the
-- argument counts that main.zig has.

namespace Foreign

  ||| Analyse a source file for resource handles
  export
  %foreign "C:ephapaxiser_analyse, libephapaxiser"
  prim__analyse : Bits64 -> PrimIO Bits32

  ||| Wrapper around the analyse FFI function. It always returns Right with
  ||| the integer received.
  export
  analyse : Handle -> IO (Either Result Bits32)
  analyse h = do
    result <- primIO (prim__analyse h.ptr)
    pure (Right result)

  ||| Wrap a resource handle with linearity enforcement
  export
  %foreign "C:ephapaxiser_wrap_resource, libephapaxiser"
  prim__wrapResource : Bits64 -> Bits32 -> PrimIO Bits64

  ||| Consume (release) a wrapped resource
  export
  %foreign "C:ephapaxiser_consume_resource, libephapaxiser"
  prim__consumeResource : Bits64 -> PrimIO Bits32

--------------------------------------------------------------------------------
-- Verification
--------------------------------------------------------------------------------

namespace Verify

  ||| Prints a note; checks no sizes
  export
  verifySizes : IO ()
  verifySizes = do
    putStrLn "ephapaxiser: verifySizes checks nothing at run time; see Abi.Layout"

  ||| Prints a note; checks no alignments
  export
  verifyAlignments : IO ()
  verifyAlignments = do
    putStrLn "ephapaxiser: verifyAlignments checks nothing at run time; see Abi.Layout"

  ||| Prints a note; checks no linearity property
  export
  verifyLinearity : IO ()
  verifyLinearity = do
    putStrLn "ephapaxiser: verifyLinearity checks nothing; single use is not established here"
