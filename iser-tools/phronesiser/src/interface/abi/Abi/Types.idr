-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Phronesiser
|||
||| This module defines the Application Binary Interface for the Phronesiser
||| ethical constraint engine: deontic modalities (obligations, permissions,
||| prohibitions), harm severities and domains, constraints, audit decisions,
||| result codes, an opaque handle and the records passed across the C boundary.
|||
||| Its Zig side is src/main.zig of the FFI directory: `resultCode`,
||| `modalityToInt`, `severityToInt` and `domainToInt` use the same integers as
||| the Zig `Result`, `DeonticModality`, `HarmSeverity` and `HarmDomain` enums
||| there. This was compared by reading; nothing checks it.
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

||| Current target platform. Fixed to Linux; nothing detects it.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- FFI Result Codes
--------------------------------------------------------------------------------

||| Result codes for FFI operations. One constructor per case of the Zig
||| `Result = enum(c_int)`, in its order.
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
  ||| Constraint violation detected
  ConstraintViolation : Result
  ||| Conflicting constraints (obligation vs prohibition)
  ConstraintConflict : Result

||| The C integer each constructor crosses the boundary as
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode ConstraintViolation = 5
resultCode ConstraintConflict = 6

||| Decode a C integer from the boundary. Anything outside the table is Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just ConstraintViolation
fromCode 6 = Just ConstraintConflict
fromCode _ = Nothing

||| Decoding what `resultCode` encodes gives back the constructor
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl
fromCodeResultCode ConstraintViolation = Refl
fromCodeResultCode ConstraintConflict = Refl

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
  decEq Ok ConstraintViolation = No (\case Refl impossible)
  decEq Ok ConstraintConflict = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error ConstraintViolation = No (\case Refl impossible)
  decEq Error ConstraintConflict = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam ConstraintViolation = No (\case Refl impossible)
  decEq InvalidParam ConstraintConflict = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory ConstraintViolation = No (\case Refl impossible)
  decEq OutOfMemory ConstraintConflict = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer ConstraintViolation = No (\case Refl impossible)
  decEq NullPointer ConstraintConflict = No (\case Refl impossible)
  decEq ConstraintViolation Ok = No (\case Refl impossible)
  decEq ConstraintViolation Error = No (\case Refl impossible)
  decEq ConstraintViolation InvalidParam = No (\case Refl impossible)
  decEq ConstraintViolation OutOfMemory = No (\case Refl impossible)
  decEq ConstraintViolation NullPointer = No (\case Refl impossible)
  decEq ConstraintViolation ConstraintViolation = Yes Refl
  decEq ConstraintViolation ConstraintConflict = No (\case Refl impossible)
  decEq ConstraintConflict Ok = No (\case Refl impossible)
  decEq ConstraintConflict Error = No (\case Refl impossible)
  decEq ConstraintConflict InvalidParam = No (\case Refl impossible)
  decEq ConstraintConflict OutOfMemory = No (\case Refl impossible)
  decEq ConstraintConflict NullPointer = No (\case Refl impossible)
  decEq ConstraintConflict ConstraintViolation = No (\case Refl impossible)
  decEq ConstraintConflict ConstraintConflict = Yes Refl

--------------------------------------------------------------------------------
-- Deontic Modality
--------------------------------------------------------------------------------

||| The three fundamental deontic modalities from normative logic.
||| Each `EthicalConstraint` carries exactly one of them.
|||
||| - Obligation: the agent MUST perform this action
||| - Permission: the agent MAY perform this action
||| - Prohibition: the agent MUST NEVER perform this action
public export
data DeonticModality : Type where
  ||| The agent is obligated to perform this action.
  ||| Failing to act is a constraint violation.
  Obligation : DeonticModality
  ||| The agent is permitted to perform this action.
  ||| Neither required nor forbidden.
  Permission : DeonticModality
  ||| The agent is prohibited from performing this action.
  ||| Performing it is a constraint violation.
  Prohibition : DeonticModality

||| Convert DeonticModality to C integer for FFI
public export
modalityToInt : DeonticModality -> Bits32
modalityToInt Obligation = 0
modalityToInt Permission = 1
modalityToInt Prohibition = 2

||| Deontic modalities are decidably equal
public export
DecEq DeonticModality where
  decEq Obligation Obligation = Yes Refl
  decEq Obligation Permission = No (\case Refl impossible)
  decEq Obligation Prohibition = No (\case Refl impossible)
  decEq Permission Obligation = No (\case Refl impossible)
  decEq Permission Permission = Yes Refl
  decEq Permission Prohibition = No (\case Refl impossible)
  decEq Prohibition Obligation = No (\case Refl impossible)
  decEq Prohibition Permission = No (\case Refl impossible)
  decEq Prohibition Prohibition = Yes Refl

||| `Obligation` and `Prohibition` are different constructors. This says nothing
||| about whether a set of constraints obliges and prohibits the same action.
public export
obligationProhibitionContra : Obligation = Prohibition -> Void
obligationProhibitionContra Refl impossible

--------------------------------------------------------------------------------
-- Harm Severity
--------------------------------------------------------------------------------

||| Classification of potential harm severity.
||| Used by HarmPrevention constraints to specify boundary severity.
public export
data HarmSeverity : Type where
  ||| Negligible harm — informational only
  Negligible : HarmSeverity
  ||| Minor harm — log and continue
  Minor : HarmSeverity
  ||| Moderate harm — require explicit permission
  Moderate : HarmSeverity
  ||| Severe harm — block and escalate
  Severe : HarmSeverity
  ||| Critical harm — immediate denial, no override
  Critical : HarmSeverity

||| Convert HarmSeverity to C integer for FFI
public export
severityToInt : HarmSeverity -> Bits32
severityToInt Negligible = 0
severityToInt Minor = 1
severityToInt Moderate = 2
severityToInt Severe = 3
severityToInt Critical = 4

||| Severity ordering: Critical > Severe > Moderate > Minor > Negligible
public export
severityGte : HarmSeverity -> HarmSeverity -> Bool
severityGte s1 s2 = severityToInt s1 >= severityToInt s2

||| Harm severities are decidably equal
public export
DecEq HarmSeverity where
  decEq Negligible Negligible = Yes Refl
  decEq Negligible Minor = No (\case Refl impossible)
  decEq Negligible Moderate = No (\case Refl impossible)
  decEq Negligible Severe = No (\case Refl impossible)
  decEq Negligible Critical = No (\case Refl impossible)
  decEq Minor Negligible = No (\case Refl impossible)
  decEq Minor Minor = Yes Refl
  decEq Minor Moderate = No (\case Refl impossible)
  decEq Minor Severe = No (\case Refl impossible)
  decEq Minor Critical = No (\case Refl impossible)
  decEq Moderate Negligible = No (\case Refl impossible)
  decEq Moderate Minor = No (\case Refl impossible)
  decEq Moderate Moderate = Yes Refl
  decEq Moderate Severe = No (\case Refl impossible)
  decEq Moderate Critical = No (\case Refl impossible)
  decEq Severe Negligible = No (\case Refl impossible)
  decEq Severe Minor = No (\case Refl impossible)
  decEq Severe Moderate = No (\case Refl impossible)
  decEq Severe Severe = Yes Refl
  decEq Severe Critical = No (\case Refl impossible)
  decEq Critical Negligible = No (\case Refl impossible)
  decEq Critical Minor = No (\case Refl impossible)
  decEq Critical Moderate = No (\case Refl impossible)
  decEq Critical Severe = No (\case Refl impossible)
  decEq Critical Critical = Yes Refl

--------------------------------------------------------------------------------
-- Harm Domain
--------------------------------------------------------------------------------

||| The domain of potential harm a constraint guards against.
public export
data HarmDomain : Type where
  ||| Physical harm to persons
  Physical : HarmDomain
  ||| Psychological harm to persons
  Psychological : HarmDomain
  ||| Financial harm to persons or organisations
  Financial : HarmDomain
  ||| Privacy violation
  Privacy : HarmDomain
  ||| Reputational harm
  Reputational : HarmDomain
  ||| Environmental harm
  Environmental : HarmDomain

||| Convert HarmDomain to C integer for FFI
public export
domainToInt : HarmDomain -> Bits32
domainToInt Physical = 0
domainToInt Psychological = 1
domainToInt Financial = 2
domainToInt Privacy = 3
domainToInt Reputational = 4
domainToInt Environmental = 5

--------------------------------------------------------------------------------
-- Harm Prevention
--------------------------------------------------------------------------------

||| A harm prevention boundary specifying a harm domain and a severity
||| threshold.
public export
record HarmPrevention where
  constructor MkHarmPrevention
  ||| Which domain of harm this boundary covers
  domain : HarmDomain
  ||| The minimum severity that triggers enforcement
  threshold : HarmSeverity
  ||| Human-readable description of the harm boundary
  description : String

--------------------------------------------------------------------------------
-- Value Alignment
--------------------------------------------------------------------------------

||| A value in the agent's value hierarchy, with a numeric priority.
public export
record ValueAlignment where
  constructor MkValueAlignment
  ||| Name of the value (e.g., "safety", "helpfulness", "efficiency")
  name : String
  ||| Priority level (higher number = higher priority)
  priority : Bits32
  ||| Human-readable description
  description : String

||| Evidence that the first value has a higher priority number than the second
public export
data ValueOutranks : ValueAlignment -> ValueAlignment -> Type where
  Outranks : (v1 : ValueAlignment) -> (v2 : ValueAlignment) ->
             {auto 0 prf : So (v1.priority > v2.priority)} ->
             ValueOutranks v1 v2

--------------------------------------------------------------------------------
-- Ethical Constraint
--------------------------------------------------------------------------------

||| A named ethical constraint combining a deontic modality with an optional
||| harm prevention boundary and a description.
public export
record EthicalConstraint where
  constructor MkEthicalConstraint
  ||| Unique constraint identifier (uniqueness is not enforced by this type)
  constraintId : Bits32
  ||| Human-readable name (e.g., "never-recommend-self-harm")
  name : String
  ||| The deontic classification of this constraint
  modality : DeonticModality
  ||| Optional harm prevention boundary
  harmBoundary : Maybe HarmPrevention
  ||| Human-readable description of the ethical rule
  description : String

||| A marker over a constraint list. It does NOT establish that the list is free
||| of contradictions: `ConsNoContra` has no condition on the added constraint,
||| so a value of this type exists for every list.
public export
data NoContradiction : Vect n EthicalConstraint -> Type where
  ||| The empty constraint set
  EmptyNoContra : NoContradiction []
  ||| A singleton constraint set
  SingleNoContra : NoContradiction [c]
  ||| Add a constraint. No conflict check is made.
  ConsNoContra : (c : EthicalConstraint) ->
                 (cs : Vect n EthicalConstraint) ->
                 NoContradiction cs ->
                 NoContradiction (c :: cs)

--------------------------------------------------------------------------------
-- Audit Decision
--------------------------------------------------------------------------------

||| The outcome of evaluating an agent action against the constraint set, with
||| a justification string.
public export
data AuditDecision : Type where
  ||| Action is permitted
  Permitted : (constraintId : Bits32) -> (justification : String) -> AuditDecision
  ||| Action is denied
  Denied : (constraintId : Bits32) -> (justification : String) ->
           (severity : HarmSeverity) -> AuditDecision
  ||| Action is ambiguous — to be escalated to human oversight
  Escalated : (constraintId : Bits32) -> (reason : String) -> AuditDecision

||| Convert AuditDecision outcome to C integer for FFI
public export
decisionToInt : AuditDecision -> Bits32
decisionToInt (Permitted _ _) = 0
decisionToInt (Denied _ _ _) = 1
decisionToInt (Escalated _ _) = 2

||| Extract the constraint ID from any audit decision
public export
decisionConstraintId : AuditDecision -> Bits32
decisionConstraintId (Permitted cid _) = cid
decisionConstraintId (Denied cid _ _) = cid
decisionConstraintId (Escalated cid _) = cid

||| Evidence that a decision has the outcome code of `Denied`. Despite the name,
||| it says nothing about the severity, which may be any `HarmSeverity`.
public export
data DenialHasSeverity : AuditDecision -> Type where
  DenialSevere : (d : AuditDecision) ->
                 {auto 0 isDenied : So (decisionToInt d == 1)} ->
                 DenialHasSeverity d

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle to a constraint engine instance.
||| Invariant: the pointer is non-null.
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

||| Pointer type for platform. Always Bits64, including for WASM.
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64

--------------------------------------------------------------------------------
-- Constraint Evaluation Structs
--------------------------------------------------------------------------------

||| C-compatible struct for passing an ethical constraint across FFI.
||| Its layout is described by `constraintLayout` in Abi.Layout.
public export
record ConstraintStruct where
  constructor MkConstraintStruct
  constraintId : Bits32   -- 4 bytes, offset 0
  modality     : Bits32   -- 4 bytes, offset 4  (DeonticModality as int)
  harmDomain   : Bits32   -- 4 bytes, offset 8  (HarmDomain as int, 0xFF = none)
  harmThreshold : Bits32  -- 4 bytes, offset 12 (HarmSeverity as int)

||| C-compatible struct for an audit decision result.
||| Its layout is described by `auditResultLayout` in Abi.Layout.
public export
record AuditResultStruct where
  constructor MkAuditResultStruct
  constraintId : Bits32   -- 4 bytes, offset 0
  decision     : Bits32   -- 4 bytes, offset 4  (0=permitted, 1=denied, 2=escalated)
  severity     : Bits32   -- 4 bytes, offset 8  (HarmSeverity as int)
  reserved     : Bits32   -- 4 bytes, offset 12 (reserved, written as 0 by Zig)

--------------------------------------------------------------------------------
-- Size and Alignment Printouts
--------------------------------------------------------------------------------

namespace Verify

  ||| Print the struct sizes. Prints fixed text; checks nothing.
  export
  verifySizes : IO ()
  verifySizes = do
    putStrLn "Phronesiser ABI sizes (stated, not checked here)"
    putStrLn "  ConstraintStruct: 16 bytes"
    putStrLn "  AuditResultStruct: 16 bytes"

  ||| Print the struct alignments. Prints fixed text; checks nothing.
  export
  verifyAlignments : IO ()
  verifyAlignments = do
    putStrLn "Phronesiser ABI alignments (stated, not checked here)"
    putStrLn "  ConstraintStruct: 4-byte aligned"
    putStrLn "  AuditResultStruct: 4-byte aligned"
