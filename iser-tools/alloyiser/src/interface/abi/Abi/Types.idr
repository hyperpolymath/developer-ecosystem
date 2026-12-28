-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Alloyiser
|||
||| This module defines the Alloy model types used by alloyiser: signatures
||| (entities), fields (relations), facts (invariants), predicates (reusable
||| constraints), assertions (properties to verify) and scopes (bounded model
||| checking limits), together with the result codes and the opaque handle of
||| the C interface.
|||
||| The `Valid...` types state non-emptiness and positivity conditions. Nothing
||| in these modules requires a value to satisfy them.
|||
||| @see https://alloytools.org for Alloy documentation
||| @see https://idris2.readthedocs.io for Idris2 documentation

module Abi.Types

import Data.So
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

||| The platform assumed by this module (a fixed value, not detected)
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- Alloy Multiplicity
--------------------------------------------------------------------------------

||| Field multiplicity in an Alloy model.
||| Controls how many target atoms a field can map to from a single source atom.
|||
||| - `One`  : exactly one target (like a required foreign key)
||| - `Lone` : zero or one target (like an optional foreign key)
||| - `Set`  : zero or more targets (like a has-many relation)
||| - `Seq`  : ordered sequence of targets (like an ordered list)
public export
data Multiplicity = One | Lone | Set | Seq

||| Convert multiplicity to its Alloy keyword string representation
public export
showMultiplicity : Multiplicity -> String
showMultiplicity One  = "one"
showMultiplicity Lone = "lone"
showMultiplicity Set  = "set"
showMultiplicity Seq  = "seq"

||| Decidable equality, one clause per pair of constructors
public export
implementation DecEq Multiplicity where
  decEq One One = Yes Refl
  decEq One Lone = No (\case Refl impossible)
  decEq One Set = No (\case Refl impossible)
  decEq One Seq = No (\case Refl impossible)
  decEq Lone One = No (\case Refl impossible)
  decEq Lone Lone = Yes Refl
  decEq Lone Set = No (\case Refl impossible)
  decEq Lone Seq = No (\case Refl impossible)
  decEq Set One = No (\case Refl impossible)
  decEq Set Lone = No (\case Refl impossible)
  decEq Set Set = Yes Refl
  decEq Set Seq = No (\case Refl impossible)
  decEq Seq One = No (\case Refl impossible)
  decEq Seq Lone = No (\case Refl impossible)
  decEq Seq Set = No (\case Refl impossible)
  decEq Seq Seq = Yes Refl

||| Boolean equality of multiplicities
public export
implementation Eq Multiplicity where
  One == One = True
  Lone == Lone = True
  Set == Set = True
  Seq == Seq = True
  _ == _ = False

--------------------------------------------------------------------------------
-- Alloy Signature (Entity)
--------------------------------------------------------------------------------

||| An Alloy signature represents an entity type, analogous to a class,
||| table, or schema object in the source API specification.
|||
||| `abstract` sigs cannot have direct instances (used for inheritance).
||| A sig with no parent is top-level.
||| `extends` sigs inherit fields from a parent sig.
public export
record Signature where
  constructor MkSignature
  ||| Name of the signature (e.g., "Pet", "Order", "Customer")
  name : String
  ||| Whether this is an abstract signature (no direct instances)
  isAbstract : Bool
  ||| Parent signature name, if this sig extends another
  parent : Maybe String
  ||| Whether this sig is marked `one` (exactly one instance in every state)
  isSingleton : Bool

||| A valid signature has a non-empty name
public export
data ValidSignature : Signature -> Type where
  SigValid : {sig : Signature} -> (So (length sig.name > 0)) -> ValidSignature sig

--------------------------------------------------------------------------------
-- Alloy Field (Relation)
--------------------------------------------------------------------------------

||| An Alloy field represents a relation between signatures.
||| In API terms: a property on a schema object that references another object.
|||
||| Example: `pets: set Pet` on a Customer sig means a customer can own
||| zero or more pets.
public export
record AlloyField where
  constructor MkAlloyField
  ||| Field name (e.g., "owner", "pets", "status")
  name : String
  ||| Name of the target signature this field points to
  targetSig : String
  ||| Multiplicity: how many targets per source atom
  multiplicity : Multiplicity

||| Boolean equality of fields, on all three components.
||| Needed by `elem` in Abi.Layout.AllFieldsResolved.
public export
implementation Eq AlloyField where
  f == g = f.name == g.name
        && f.targetSig == g.targetSig
        && f.multiplicity == g.multiplicity

||| A valid field has a non-empty name and a non-empty target signature name
public export
data ValidField : AlloyField -> Type where
  FieldValid : {f : AlloyField}
            -> (So (length f.name > 0))
            -> (So (length f.targetSig > 0))
            -> ValidField f

--------------------------------------------------------------------------------
-- Alloy Fact (Invariant)
--------------------------------------------------------------------------------

||| An Alloy fact is a constraint that must hold in every valid state of the model.
||| Facts are generated from:
||| - Required fields in OpenAPI specs (field must be non-empty)
||| - Uniqueness constraints (all disj a, b: Sig | a.id != b.id)
||| - Enum restrictions (field value must be one of a fixed set)
||| - User-declared invariants in alloyiser.toml
public export
record Fact where
  constructor MkFact
  ||| Human-readable name for this fact (for error reporting)
  name : String
  ||| The Alloy expression body (e.g., "all p: Pet | some p.owner")
  body : String

||| A valid fact has a non-empty name and a non-empty body
public export
data ValidFact : Fact -> Type where
  FactValid : {f : Fact}
           -> (So (length f.name > 0))
           -> (So (length f.body > 0))
           -> ValidFact f

--------------------------------------------------------------------------------
-- Alloy Assertion
--------------------------------------------------------------------------------

||| An assertion is a property the user wants to verify.
||| Unlike facts (which are assumed true), assertions are checked by the SAT solver.
||| If the solver finds a counterexample, the assertion is violated.
public export
record Assertion where
  constructor MkAssertion
  ||| Name of the assertion (maps to alloyiser.toml [invariants] key)
  name : String
  ||| The Alloy expression to verify
  body : String

||| A valid assertion has a non-empty name and a non-empty body
public export
data ValidAssertion : Assertion -> Type where
  AssertValid : {a : Assertion}
             -> (So (length a.name > 0))
             -> (So (length a.body > 0))
             -> ValidAssertion a

--------------------------------------------------------------------------------
-- Alloy Scope
--------------------------------------------------------------------------------

||| A scope defines the upper bound on instances during bounded model checking.
||| The Alloy Analyzer checks states with up to `bound` instances of each sig.
||| Larger scopes examine more states and take longer.
public export
record Scope where
  constructor MkScope
  ||| Default bound for all signatures
  defaultBound : Nat
  ||| Per-signature overrides (e.g., check up to 3 Customers but 10 Pets)
  overrides : List (String, Nat)

||| A valid scope has a positive default bound
public export
data ValidScope : Scope -> Type where
  ScopeValid : {s : Scope} -> (So (s.defaultBound > 0)) -> ValidScope s

||| The default scope: 5 instances per signature
public export
defaultScope : Scope
defaultScope = MkScope 5 []

--------------------------------------------------------------------------------
-- Alloy Predicate
--------------------------------------------------------------------------------

||| A predicate is a reusable named constraint, like a function returning a boolean.
||| Predicates can be invoked in facts, assertions, and run commands.
public export
record Predicate where
  constructor MkPredicate
  ||| Predicate name (e.g., "createPet", "transferOwnership")
  name : String
  ||| Parameter declarations (e.g., ["p: Pet", "c: Customer"])
  params : List String
  ||| Predicate body expression
  body : String

--------------------------------------------------------------------------------
-- Complete Alloy Model
--------------------------------------------------------------------------------

||| An Alloy model: the intermediate representation between spec parsing and
||| .als output.
public export
record AlloyModel where
  constructor MkAlloyModel
  ||| Module name (becomes `module <name>` in the .als file)
  moduleName : String
  ||| All signatures (entities)
  signatures : List Signature
  ||| All fields (relations), each paired with its owner signature name
  fields : List (String, AlloyField)  -- (ownerSigName, field)
  ||| All facts (invariants)
  facts : List Fact
  ||| All predicates (reusable constraints)
  predicates : List Predicate
  ||| All assertions (properties to verify)
  assertions : List Assertion
  ||| Scope for bounded model checking
  scope : Scope

||| A valid model has a non-empty module name and at least one signature
public export
data ValidModel : AlloyModel -> Type where
  ModelValid : {m : AlloyModel}
            -> (So (length m.moduleName > 0))
            -> (So (length m.signatures > 0))
            -> ValidModel m

--------------------------------------------------------------------------------
-- FFI Result Codes
--------------------------------------------------------------------------------

||| Result codes for alloyiser FFI operations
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
  ||| Alloy model parsing failed
  ModelParseError : Result
  ||| SAT solver timed out
  SolverTimeout : Result
  ||| Counterexample found (assertion violated)
  CounterexampleFound : Result

||| The C integer for each result code
public export
resultCode : Result -> Bits32
resultCode Ok                  = 0
resultCode Error               = 1
resultCode InvalidParam        = 2
resultCode OutOfMemory         = 3
resultCode NullPointer         = 4
resultCode ModelParseError     = 5
resultCode SolverTimeout       = 6
resultCode CounterexampleFound = 7

||| Decode a C integer. Anything outside the table is Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just ModelParseError
fromCode 6 = Just SolverTimeout
fromCode 7 = Just CounterexampleFound
fromCode _ = Nothing

||| Decoding what we encode gives back the constructor
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl
fromCodeResultCode ModelParseError = Refl
fromCodeResultCode SolverTimeout = Refl
fromCodeResultCode CounterexampleFound = Refl

||| `Just` is injective (local, so the proof below needs no extra import)
justInjective : {0 x, y : a} -> Just x = Just y -> x = y
justInjective Refl = Refl

||| No two constructors share a code. Derived from the round trip.
export
resultCodeInjective : (a, b : Result) -> resultCode a = resultCode b -> a = b
resultCodeInjective a b prf =
  justInjective (trans (sym (fromCodeResultCode a))
                       (trans (cong fromCode prf) (fromCodeResultCode b)))

||| Decidable equality, one clause per pair of constructors
public export
implementation DecEq Result where
  decEq Ok Ok = Yes Refl
  decEq Ok Error = No (\case Refl impossible)
  decEq Ok InvalidParam = No (\case Refl impossible)
  decEq Ok OutOfMemory = No (\case Refl impossible)
  decEq Ok NullPointer = No (\case Refl impossible)
  decEq Ok ModelParseError = No (\case Refl impossible)
  decEq Ok SolverTimeout = No (\case Refl impossible)
  decEq Ok CounterexampleFound = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error ModelParseError = No (\case Refl impossible)
  decEq Error SolverTimeout = No (\case Refl impossible)
  decEq Error CounterexampleFound = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam ModelParseError = No (\case Refl impossible)
  decEq InvalidParam SolverTimeout = No (\case Refl impossible)
  decEq InvalidParam CounterexampleFound = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory ModelParseError = No (\case Refl impossible)
  decEq OutOfMemory SolverTimeout = No (\case Refl impossible)
  decEq OutOfMemory CounterexampleFound = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer ModelParseError = No (\case Refl impossible)
  decEq NullPointer SolverTimeout = No (\case Refl impossible)
  decEq NullPointer CounterexampleFound = No (\case Refl impossible)
  decEq ModelParseError Ok = No (\case Refl impossible)
  decEq ModelParseError Error = No (\case Refl impossible)
  decEq ModelParseError InvalidParam = No (\case Refl impossible)
  decEq ModelParseError OutOfMemory = No (\case Refl impossible)
  decEq ModelParseError NullPointer = No (\case Refl impossible)
  decEq ModelParseError ModelParseError = Yes Refl
  decEq ModelParseError SolverTimeout = No (\case Refl impossible)
  decEq ModelParseError CounterexampleFound = No (\case Refl impossible)
  decEq SolverTimeout Ok = No (\case Refl impossible)
  decEq SolverTimeout Error = No (\case Refl impossible)
  decEq SolverTimeout InvalidParam = No (\case Refl impossible)
  decEq SolverTimeout OutOfMemory = No (\case Refl impossible)
  decEq SolverTimeout NullPointer = No (\case Refl impossible)
  decEq SolverTimeout ModelParseError = No (\case Refl impossible)
  decEq SolverTimeout SolverTimeout = Yes Refl
  decEq SolverTimeout CounterexampleFound = No (\case Refl impossible)
  decEq CounterexampleFound Ok = No (\case Refl impossible)
  decEq CounterexampleFound Error = No (\case Refl impossible)
  decEq CounterexampleFound InvalidParam = No (\case Refl impossible)
  decEq CounterexampleFound OutOfMemory = No (\case Refl impossible)
  decEq CounterexampleFound NullPointer = No (\case Refl impossible)
  decEq CounterexampleFound ModelParseError = No (\case Refl impossible)
  decEq CounterexampleFound SolverTimeout = No (\case Refl impossible)
  decEq CounterexampleFound CounterexampleFound = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle to an alloyiser session, holding a non-null pointer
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
-- Counterexample Representation
--------------------------------------------------------------------------------

||| An atom in a counterexample instance (e.g., "Pet$0", "Customer$1")
public export
record Atom where
  constructor MkAtom
  ||| Signature this atom belongs to
  sigName : String
  ||| Instance index within the signature
  index : Nat

||| A tuple in a counterexample (field value assignment)
public export
record FieldValue where
  constructor MkFieldValue
  ||| The field being assigned
  fieldName : String
  ||| Source atom
  source : Atom
  ||| Target atom(s). An empty list means the field is unset
  targets : List Atom

||| A counterexample: a concrete state that violates an assertion
public export
record Counterexample where
  constructor MkCounterexample
  ||| Which assertion was violated
  assertionName : String
  ||| All atoms in this state
  atoms : List Atom
  ||| All field values in this state
  fieldValues : List FieldValue

--------------------------------------------------------------------------------
-- C-Types Mapping
--------------------------------------------------------------------------------

||| Tagged types for C-FFI boundary
public export
data CType = CInt | CUInt | CLong | CULong | CPtrType

||| Pointer type for platform (64 bits on every platform in this definition)
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64
