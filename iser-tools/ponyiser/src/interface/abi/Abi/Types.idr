-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Ponyiser
|||
||| This module defines the Application Binary Interface for Pony reference
||| capability analysis and actor codegen: the capabilities, a subtyping
||| relation and a sendability predicate over them, actor and behaviour
||| descriptions, result codes and an opaque handle.
|||
||| Its Zig side is src/main.zig of the FFI directory: `capToInt` and
||| `resultCode` use the same integers as the Zig `RefCapability` and `Result`
||| enums there.
|||
||| @see https://www.ponylang.io/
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

||| Current target platform. Fixed to Linux; nothing detects it.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- Pony Reference Capabilities
--------------------------------------------------------------------------------

||| The six Pony reference capabilities.
|||
||| These form the core of Pony's type system for data-race freedom:
||| - Iso: isolated - sole reference, exclusive read/write, sendable (consumed)
||| - Val: immutable - globally immutable, any number of aliases, sendable
||| - Ref: mutable - read/write but actor-local only, not sendable
||| - Box: read-only - read access, may alias ref (same actor) or val (any), not sendable
||| - Trn: transitional - write access with read-only aliases, consumed into val
||| - Tag: identity-only - no read, no write, sendable (actor addresses, identity checks)
public export
data RefCapability : Type where
  Iso : RefCapability
  Val : RefCapability
  Ref : RefCapability
  Box : RefCapability
  Trn : RefCapability
  Tag : RefCapability

||| Reference capabilities are decidably equal (one clause per pair)
public export
implementation DecEq RefCapability where
  decEq Iso Iso = Yes Refl
  decEq Iso Val = No (\case Refl impossible)
  decEq Iso Ref = No (\case Refl impossible)
  decEq Iso Box = No (\case Refl impossible)
  decEq Iso Trn = No (\case Refl impossible)
  decEq Iso Tag = No (\case Refl impossible)
  decEq Val Iso = No (\case Refl impossible)
  decEq Val Val = Yes Refl
  decEq Val Ref = No (\case Refl impossible)
  decEq Val Box = No (\case Refl impossible)
  decEq Val Trn = No (\case Refl impossible)
  decEq Val Tag = No (\case Refl impossible)
  decEq Ref Iso = No (\case Refl impossible)
  decEq Ref Val = No (\case Refl impossible)
  decEq Ref Ref = Yes Refl
  decEq Ref Box = No (\case Refl impossible)
  decEq Ref Trn = No (\case Refl impossible)
  decEq Ref Tag = No (\case Refl impossible)
  decEq Box Iso = No (\case Refl impossible)
  decEq Box Val = No (\case Refl impossible)
  decEq Box Ref = No (\case Refl impossible)
  decEq Box Box = Yes Refl
  decEq Box Trn = No (\case Refl impossible)
  decEq Box Tag = No (\case Refl impossible)
  decEq Trn Iso = No (\case Refl impossible)
  decEq Trn Val = No (\case Refl impossible)
  decEq Trn Ref = No (\case Refl impossible)
  decEq Trn Box = No (\case Refl impossible)
  decEq Trn Trn = Yes Refl
  decEq Trn Tag = No (\case Refl impossible)
  decEq Tag Iso = No (\case Refl impossible)
  decEq Tag Val = No (\case Refl impossible)
  decEq Tag Ref = No (\case Refl impossible)
  decEq Tag Box = No (\case Refl impossible)
  decEq Tag Trn = No (\case Refl impossible)
  decEq Tag Tag = Yes Refl

||| Convert RefCapability to C integer for FFI
public export
capToInt : RefCapability -> Bits32
capToInt Iso = 0
capToInt Val = 1
capToInt Ref = 2
capToInt Box = 3
capToInt Trn = 4
capToInt Tag = 5

||| Convert C integer back to RefCapability
public export
intToCap : Bits32 -> Maybe RefCapability
intToCap 0 = Just Iso
intToCap 1 = Just Val
intToCap 2 = Just Ref
intToCap 3 = Just Box
intToCap 4 = Just Trn
intToCap 5 = Just Tag
intToCap _ = Nothing

||| Roundtrip proof: intToCap . capToInt = Just
public export
capRoundtrip : (cap : RefCapability) -> intToCap (capToInt cap) = Just cap
capRoundtrip Iso = Refl
capRoundtrip Val = Refl
capRoundtrip Ref = Refl
capRoundtrip Box = Refl
capRoundtrip Trn = Refl
capRoundtrip Tag = Refl

--------------------------------------------------------------------------------
-- Capability Subtyping Relation
--------------------------------------------------------------------------------

||| The Pony capability subtyping relation, as this project models it.
|||
||| The generating steps are:
|||   iso <: trn <: ref <: box
|||   iso <: val <: box
|||   trn <: val
|||   every capability <: tag (tag is the weakest capability)
|||
||| Reflexivity and transitivity are constructors of the relation.
public export
data CapabilitySubtyping : RefCapability -> RefCapability -> Type where
  ||| Reflexivity: every capability subtypes itself
  SubRefl  : CapabilitySubtyping cap cap
  ||| iso <: trn
  IsoTrn   : CapabilitySubtyping Iso Trn
  ||| iso <: val
  IsoVal   : CapabilitySubtyping Iso Val
  ||| trn <: ref
  TrnRef   : CapabilitySubtyping Trn Ref
  ||| trn <: val (via trn -> val consumption)
  TrnVal   : CapabilitySubtyping Trn Val
  ||| ref <: box
  RefBox   : CapabilitySubtyping Ref Box
  ||| val <: box
  ValBox   : CapabilitySubtyping Val Box
  ||| Anything subtypes to tag (tag is the weakest capability)
  AnyTag   : CapabilitySubtyping cap Tag
  ||| Transitivity
  SubTrans : CapabilitySubtyping a b -> CapabilitySubtyping b c -> CapabilitySubtyping a c

||| Proof: iso <: ref (via iso <: trn <: ref)
public export
isoRef : CapabilitySubtyping Iso Ref
isoRef = SubTrans IsoTrn TrnRef

||| Proof: iso <: box (via iso <: trn <: ref <: box)
public export
isoBox : CapabilitySubtyping Iso Box
isoBox = SubTrans Abi.Types.isoRef RefBox

||| Proof: trn <: box (via trn <: ref <: box)
public export
trnBox : CapabilitySubtyping Trn Box
trnBox = SubTrans TrnRef RefBox

--------------------------------------------------------------------------------
-- Sendability
--------------------------------------------------------------------------------

||| Whether a reference capability can be sent across actor boundaries.
|||
||| Only iso (consumed on send), val (immutable), and tag (identity-only)
||| are sendable. ref, box, and trn are actor-local.
public export
data Sendable : RefCapability -> Type where
  IsoSendable : Sendable Iso
  ValSendable : Sendable Val
  TagSendable : Sendable Tag

||| Decide whether a capability is sendable
public export
isSendable : (cap : RefCapability) -> Dec (Sendable cap)
isSendable Iso = Yes IsoSendable
isSendable Val = Yes ValSendable
isSendable Tag = Yes TagSendable
isSendable Ref = No (\case IsoSendable impossible)
isSendable Box = No (\case IsoSendable impossible)
isSendable Trn = No (\case IsoSendable impossible)

--------------------------------------------------------------------------------
-- Actors
--------------------------------------------------------------------------------

||| A Pony actor declaration.
|||
||| Each actor has:
||| - A name
||| - A list of fields, each annotated with a reference capability
||| - A list of behaviours (asynchronous message handlers)
public export
record Actor where
  constructor MkActor
  {fieldCount : Nat}
  {behaviourCount : Nat}
  actorName   : String
  fields      : Vect fieldCount (String, RefCapability)
  behaviours  : Vect behaviourCount String

||| One constructor step per actor field. It places no condition on the
||| capabilities: local fields can have any capability.
public export
data ValidActorFields : Vect len (String, RefCapability) -> Type where
  NoFields    : ValidActorFields []
  ConsField   : ValidActorFields rest -> ValidActorFields ((name, cap) :: rest)

--------------------------------------------------------------------------------
-- Behaviours
--------------------------------------------------------------------------------

||| A Pony behaviour (asynchronous message handler).
|||
||| Each behaviour has a name and parameters, each with a capability
||| annotation. The record itself does not require the parameters to be
||| sendable; `ValidBehaviourParams` states that.
public export
record Behaviour where
  constructor MkBehaviour
  {paramCount : Nat}
  behaviourName : String
  params        : Vect paramCount (String, RefCapability)

||| Proof that all behaviour parameters are sendable: there is no way to
||| build it for a list containing ref, box or trn.
public export
data ValidBehaviourParams : Vect len (String, RefCapability) -> Type where
  NoParams   : ValidBehaviourParams []
  ConsParam  : Sendable cap -> ValidBehaviourParams rest
             -> ValidBehaviourParams ((name, cap) :: rest)

--------------------------------------------------------------------------------
-- Causal Messages
--------------------------------------------------------------------------------

||| A causal message between actors.
|||
||| Pony guarantees causal (FIFO) ordering: if actor A sends M1 then M2
||| to actor B, B processes M1 before M2. This record does not model the
||| ordering. It does require the payload capability to be sendable.
public export
record CausalMessage where
  constructor MkCausalMessage
  sender      : String
  receiver    : String
  behaviour   : String
  payloadCap  : RefCapability
  {auto 0 sendable : Sendable payloadCap}

--------------------------------------------------------------------------------
-- Result Codes
--------------------------------------------------------------------------------

||| Return codes for FFI calls. One constructor per case of the Zig
||| `Result = enum(c_int)`, in its order.
public export
data Result
  = Ok
  | Error
  | InvalidParam
  | OutOfMemory
  | NullPointer
  | InvalidCapability
  | SendabilityViolation
  | ActorNotFound

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode InvalidCapability = 5
resultCode SendabilityViolation = 6
resultCode ActorNotFound = 7

||| Decode a C integer from the seam. Anything outside the table is Nothing:
||| the caller decides what an unknown code means.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just InvalidCapability
fromCode 6 = Just SendabilityViolation
fromCode 7 = Just ActorNotFound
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
fromCodeResultCode InvalidCapability = Refl
fromCodeResultCode SendabilityViolation = Refl
fromCodeResultCode ActorNotFound = Refl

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
  decEq Ok InvalidCapability = No (\case Refl impossible)
  decEq Ok SendabilityViolation = No (\case Refl impossible)
  decEq Ok ActorNotFound = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error InvalidCapability = No (\case Refl impossible)
  decEq Error SendabilityViolation = No (\case Refl impossible)
  decEq Error ActorNotFound = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam InvalidCapability = No (\case Refl impossible)
  decEq InvalidParam SendabilityViolation = No (\case Refl impossible)
  decEq InvalidParam ActorNotFound = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory InvalidCapability = No (\case Refl impossible)
  decEq OutOfMemory SendabilityViolation = No (\case Refl impossible)
  decEq OutOfMemory ActorNotFound = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer InvalidCapability = No (\case Refl impossible)
  decEq NullPointer SendabilityViolation = No (\case Refl impossible)
  decEq NullPointer ActorNotFound = No (\case Refl impossible)
  decEq InvalidCapability Ok = No (\case Refl impossible)
  decEq InvalidCapability Error = No (\case Refl impossible)
  decEq InvalidCapability InvalidParam = No (\case Refl impossible)
  decEq InvalidCapability OutOfMemory = No (\case Refl impossible)
  decEq InvalidCapability NullPointer = No (\case Refl impossible)
  decEq InvalidCapability InvalidCapability = Yes Refl
  decEq InvalidCapability SendabilityViolation = No (\case Refl impossible)
  decEq InvalidCapability ActorNotFound = No (\case Refl impossible)
  decEq SendabilityViolation Ok = No (\case Refl impossible)
  decEq SendabilityViolation Error = No (\case Refl impossible)
  decEq SendabilityViolation InvalidParam = No (\case Refl impossible)
  decEq SendabilityViolation OutOfMemory = No (\case Refl impossible)
  decEq SendabilityViolation NullPointer = No (\case Refl impossible)
  decEq SendabilityViolation InvalidCapability = No (\case Refl impossible)
  decEq SendabilityViolation SendabilityViolation = Yes Refl
  decEq SendabilityViolation ActorNotFound = No (\case Refl impossible)
  decEq ActorNotFound Ok = No (\case Refl impossible)
  decEq ActorNotFound Error = No (\case Refl impossible)
  decEq ActorNotFound InvalidParam = No (\case Refl impossible)
  decEq ActorNotFound OutOfMemory = No (\case Refl impossible)
  decEq ActorNotFound NullPointer = No (\case Refl impossible)
  decEq ActorNotFound InvalidCapability = No (\case Refl impossible)
  decEq ActorNotFound SendabilityViolation = No (\case Refl impossible)
  decEq ActorNotFound ActorNotFound = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle for library resources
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
-- Status messages
--------------------------------------------------------------------------------

namespace Verify

  ||| Print what the module states about subtyping. Runs no check.
  export
  verifySubtyping : IO ()
  verifySubtyping = do
    putStrLn "Capability subtyping relation: declared in Abi.Types"

  ||| Print the sendability rule. Runs no check.
  export
  verifySendability : IO ()
  verifySendability = do
    putStrLn "Sendability rule: only iso, val, tag are sendable"

  ||| Print the actor field rule. Runs no check.
  export
  verifyActorFields : IO ()
  verifyActorFields = do
    putStrLn "Actor field rule: any capability is allowed"
