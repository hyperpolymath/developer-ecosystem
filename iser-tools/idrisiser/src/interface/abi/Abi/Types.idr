-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Idrisiser
|||
||| This module defines the types that Idrisiser uses to represent interface
||| contracts, proof obligations, and dependent wrappers. These are the types
||| that flow through the proof generation pipeline:
||| parsed interface -> proof obligations -> wrapper.
|||
||| `Result` carries the same integer codes as the `Result` enum in the Zig
||| FFI source (src/main.zig), in the same order.
|||
||| @see Idrisiser TOPOLOGY.md for pipeline architecture

module Abi.Types

import Data.Bits
import Data.So
import Data.Vect
import Data.List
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

||| The platform these modules assume. It is fixed to Linux; nothing detects it.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- Interface Contract Types
--------------------------------------------------------------------------------

||| An interface source format that Idrisiser can parse.
||| Each variant corresponds to a bridge adapter in src/bridges/.
public export
data InterfaceFormat
  = OpenAPI      -- OpenAPI 3.x JSON/YAML specifications
  | CHeader      -- C .h header files
  | ProtoBuf     -- Protocol Buffers .proto definitions
  | TypeSig      -- Bare Haskell/Idris/ML-style type signatures
  | Custom String -- User-defined format with named parser

||| A single contract clause extracted from a parsed interface.
||| Preconditions restrict inputs; postconditions constrain outputs;
||| invariants must hold across the entire call.
public export
data ContractClause
  = Precondition String    -- Must hold before the call
  | Postcondition String   -- Must hold after the call
  | Invariant String       -- Must hold before and after

||| An interface contract: the collection of all obligations that the
||| generated wrapper is meant to prove.
public export
record InterfaceContract where
  constructor MkInterfaceContract
  ||| Human-readable name of the interface (e.g., "PetStore API v3")
  name : String
  ||| Source format this contract was extracted from
  format : InterfaceFormat
  ||| Individual contract clauses to prove
  clauses : List ContractClause
  ||| Number of endpoints / functions / messages in the interface
  arity : Nat

||| Proof that a contract is non-trivial (has at least one clause)
public export
data NonTrivialContract : InterfaceContract -> Type where
  HasClauses : {auto prf : NonEmpty (clauses c)} -> NonTrivialContract c

--------------------------------------------------------------------------------
-- Proof Obligations
--------------------------------------------------------------------------------

||| The kind of proof that Idrisiser must generate for each obligation.
public export
data ProofKind
  = TotalityProof      -- Function is total (covers all inputs, terminates)
  | TerminationProof   -- Recursive contract terminates (well-founded)
  | InvariantProof     -- State invariant is preserved across the call
  | TypeSafetyProof    -- Input/output types match declared schemas
  | ResourceProof      -- Linear/affine resource is correctly managed (QTT)
  | RoundTripProof     -- Encode then decode yields the original value

||| A single proof obligation: something Idrisiser must prove about the
||| generated wrapper.
public export
record ProofObligation where
  constructor MkProofObligation
  ||| Which contract clause generates this obligation
  source : ContractClause
  ||| What kind of proof is required
  kind : ProofKind
  ||| Idris2 type signature of the proof term (as a string, pre-elaboration)
  proofType : String
  ||| Flag recording that this obligation has been discharged. It is a plain
  ||| Bool: no proof term is stored with it.
  discharged : Bool

||| Evidence that every obligation in a list has its `discharged` flag set
public export
data AllDischarged : List ProofObligation -> Type where
  NilDischarged : AllDischarged []
  ConsDischarged :
    {auto prf : discharged ob = True} ->
    AllDischarged rest ->
    AllDischarged (ob :: rest)

--------------------------------------------------------------------------------
-- Totality Witness
--------------------------------------------------------------------------------

||| A tag for the totality status of a generated function. It is a value the
||| caller chooses; it is not connected to the Idris2 totality checker.
public export
data Totality : Type where
  ||| Function covers all inputs and terminates on all inputs
  Total : Totality
  ||| Function covers all inputs but may not terminate (rejected by idrisiser)
  Covering : Totality

||| Idrisiser rejects non-total functions: only Total is acceptable
public export
data AcceptableTotality : Totality -> Type where
  OnlyTotal : AcceptableTotality Total

--------------------------------------------------------------------------------
-- Dependent Wrapper
--------------------------------------------------------------------------------

||| A dependent wrapper: the final output of the proof generation pipeline.
||| It bundles the interface contract with evidence that the contract has at
||| least one clause, that every listed obligation is flagged as discharged,
||| and that the totality tag is `Total`.
public export
record DependentWrapper where
  constructor MkDependentWrapper
  ||| The interface contract this wrapper is for
  contract : InterfaceContract
  ||| All proof obligations derived from the contract
  obligations : List ProofObligation
  ||| Evidence that the contract is non-trivial
  0 nonTrivial : NonTrivialContract contract
  ||| Evidence that all obligations are flagged as discharged
  0 allProven : AllDischarged obligations
  ||| Totality tag for the generated functions
  totality : Totality
  ||| Evidence that the totality tag is acceptable
  0 totalOk : AcceptableTotality totality

--------------------------------------------------------------------------------
-- Quantitative Usage (QTT)
--------------------------------------------------------------------------------

||| Quantitative type theory usage annotations.
||| These record how many times a resource may be used in the generated wrapper.
public export
data QuantitativeUsage
  = Unrestricted   -- Value can be used any number of times (default)
  | Linear         -- Value must be used exactly once
  | Affine         -- Value must be used at most once
  | Erased         -- Value exists only at compile time (0-use in QTT)

||| A resource-tracked parameter in a generated wrapper
public export
record TrackedParam where
  constructor MkTrackedParam
  paramName : String
  paramType : String
  usage : QuantitativeUsage

--------------------------------------------------------------------------------
-- FFI Result Codes
--------------------------------------------------------------------------------

||| Result codes for FFI operations between Idris2 and Zig layers.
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
  ||| Proof obligation could not be discharged
  ProofFailure : Result

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode ProofFailure = 5

||| Decode a C integer from the seam. Anything outside the table is Nothing:
||| the caller decides what an unknown code means.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just ProofFailure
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
fromCodeResultCode ProofFailure = Refl

||| `Just` is injective (local, so the proof below needs no extra import).
justInjective : {0 x, y : a} -> Just x = Just y -> x = y
justInjective Refl = Refl

||| No two constructors share a code: the table is injective.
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
  decEq Ok ProofFailure = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error ProofFailure = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam ProofFailure = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory ProofFailure = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer ProofFailure = No (\case Refl impossible)
  decEq ProofFailure Ok = No (\case Refl impossible)
  decEq ProofFailure Error = No (\case Refl impossible)
  decEq ProofFailure InvalidParam = No (\case Refl impossible)
  decEq ProofFailure OutOfMemory = No (\case Refl impossible)
  decEq ProofFailure NullPointer = No (\case Refl impossible)
  decEq ProofFailure ProofFailure = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle for the Idrisiser proof engine instance. The record carries
||| erased evidence that the pointer is not zero.
public export
record Handle where
  constructor MkHandle
  ptr : Bits64
  0 prf : So (ptr /= 0)

||| Create a handle from a pointer value. Returns Nothing if the pointer is null.
public export
createHandle : Bits64 -> Maybe Handle
createHandle 0 = Nothing
createHandle ptr = case decSo (ptr /= 0) of
  Yes p => Just (MkHandle ptr p)
  No _ => Nothing

--------------------------------------------------------------------------------
-- C-Types Mapping
--------------------------------------------------------------------------------

||| Tagged types for the C FFI boundary
public export
data CType = CInt | CUInt | CLong | CULong | CPtrType

||| Pointer type for platform
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64 -- Bits64 for every platform, including WASM

--------------------------------------------------------------------------------
-- Wrapper Report
--------------------------------------------------------------------------------

namespace Verify

  ||| Print a short report about a DependentWrapper. It runs no checker: the
  ||| conditions it reports are the ones the record's fields require.
  export
  verifyWrapper : DependentWrapper -> IO ()
  verifyWrapper w = do
    putStrLn $ "Wrapper for: " ++ w.contract.name
    putStrLn $ "  Obligations: " ++ show (length w.obligations)
    putStrLn $ "  Totality: Total"
    putStrLn "  Every obligation is flagged as discharged; nothing is checked here."
