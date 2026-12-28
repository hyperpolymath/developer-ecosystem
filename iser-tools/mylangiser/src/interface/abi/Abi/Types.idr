-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Mylangiser
|||
||| Defines the core types used by the progressive-disclosure layer generator.
|||
||| Key domain types:
|||   - DisclosureLevel: the three progressive-disclosure tiers
|||   - ComplexityScore: cognitive-load rating for an API endpoint
|||   - APIEndpoint: a single callable unit in the target API
|||   - LayeredWrapper: the generated disclosure-tiered interface
|||   - SmartDefault: an inferred safe default for a parameter
|||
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

||| Current target platform. Fixed to Linux; nothing detects it.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- Disclosure Levels
--------------------------------------------------------------------------------

||| The three progressive-disclosure tiers.
||| Each level is intended to be a superset of the previous one:
|||   Beginner < Intermediate < Expert
public export
data DisclosureLevel : Type where
  ||| Simplified signatures, smart defaults, friendly error messages.
  ||| Hides optional parameters and advanced features.
  Beginner     : DisclosureLevel
  ||| Full parameter access, named arguments, complete type signatures.
  ||| All optional parameters visible; advanced features documented.
  Intermediate : DisclosureLevel
  ||| Raw API access, performance tuning, batch operations, escape hatches.
  ||| No simplification: the full power of the underlying API.
  Expert       : DisclosureLevel

||| Equality of disclosure levels
public export
Eq DisclosureLevel where
  Beginner     == Beginner     = True
  Intermediate == Intermediate = True
  Expert       == Expert       = True
  _            == _            = False

||| Ordering: Beginner < Intermediate < Expert
public export
Ord DisclosureLevel where
  compare Beginner     Beginner     = EQ
  compare Beginner     _            = LT
  compare Intermediate Beginner     = GT
  compare Intermediate Intermediate = EQ
  compare Intermediate Expert       = LT
  compare Expert       Expert       = EQ
  compare Expert       _            = GT

||| Convert DisclosureLevel to C-compatible integer
public export
disclosureLevelToInt : DisclosureLevel -> Bits32
disclosureLevelToInt Beginner     = 0
disclosureLevelToInt Intermediate = 1
disclosureLevelToInt Expert       = 2

||| The declared subset relation between levels
||| (Beginner is meant to expose fewer capabilities than Intermediate, etc.).
||| The relation is stated by its constructors; it is not derived from any
||| model of what each level exposes.
public export
data IsSubsetOf : DisclosureLevel -> DisclosureLevel -> Type where
  BeginnerSubIntermediate : IsSubsetOf Beginner Intermediate
  BeginnerSubExpert       : IsSubsetOf Beginner Expert
  IntermediateSubExpert   : IsSubsetOf Intermediate Expert
  ReflSubset              : IsSubsetOf l l

--------------------------------------------------------------------------------
-- Complexity Scoring
--------------------------------------------------------------------------------

||| A cognitive-load score for an API endpoint.
||| Bounded 0-100; higher means more complex.
public export
record ComplexityScore where
  constructor MkComplexityScore
  ||| Raw score value, 0 to 100 inclusive
  score : Bits32
  ||| Proof the score is within bounds
  {auto 0 inBounds : So (score <= 100)}

||| Create a complexity score, returning Nothing if out of bounds
public export
mkComplexityScore : Bits32 -> Maybe ComplexityScore
mkComplexityScore s =
  case decSo (s <= 100) of
    Yes prf => Just (MkComplexityScore s)
    No _    => Nothing

||| Determine which disclosure level an endpoint belongs to based on score.
||| Thresholds: 0-33 -> Beginner, 34-66 -> Intermediate, 67-100 -> Expert
public export
scoreToLevel : ComplexityScore -> DisclosureLevel
scoreToLevel (MkComplexityScore s) =
  if s <= 33 then Beginner
  else if s <= 66 then Intermediate
  else Expert

--------------------------------------------------------------------------------
-- API Endpoint Descriptor
--------------------------------------------------------------------------------

||| Describes a single callable unit in the target API.
public export
record APIEndpoint where
  constructor MkAPIEndpoint
  ||| Endpoint name (e.g. "send_email", "create_user")
  name          : String
  ||| Number of required parameters
  requiredParams : Bits32
  ||| Number of optional parameters
  optionalParams : Bits32
  ||| Type nesting depth (how deep the type tree goes)
  typeDepth     : Bits32
  ||| Number of distinct error codes this endpoint can return
  errorSurface  : Bits32

||| Total parameter count for an endpoint (Bits32 addition, which wraps)
public export
totalParams : APIEndpoint -> Bits32
totalParams ep = ep.requiredParams + ep.optionalParams

--------------------------------------------------------------------------------
-- Smart Defaults
--------------------------------------------------------------------------------

||| A safe default value inferred for an optional parameter.
public export
data SmartDefaultKind : Type where
  ||| Default inferred from an enum's first variant
  EnumFirst    : SmartDefaultKind
  ||| Default inferred from a numeric lower bound
  NumericLower : SmartDefaultKind
  ||| Default inferred from API documentation annotation
  DocAnnotated : SmartDefaultKind
  ||| Default explicitly provided by the user in mylangiser.toml
  UserProvided : SmartDefaultKind

||| A smart default pairs a parameter name with its inferred value.
public export
record SmartDefault where
  constructor MkSmartDefault
  ||| Name of the parameter this default applies to
  paramName    : String
  ||| How this default was inferred
  kind         : SmartDefaultKind
  ||| String representation of the default value
  defaultValue : String

--------------------------------------------------------------------------------
-- Layered Wrapper
--------------------------------------------------------------------------------

||| A generated progressive-disclosure wrapper for an API endpoint.
||| Holds the number of parameters visible at each disclosure level. The
||| record does not constrain these counts against each other.
public export
record LayeredWrapper where
  constructor MkLayeredWrapper
  ||| The original endpoint this wraps
  endpointName   : String
  ||| Complexity score assigned during analysis
  complexity     : ComplexityScore
  ||| Number of parameters visible at @beginner level
  beginnerParams : Bits32
  ||| Number of parameters visible at @intermediate level
  intermediateParams : Bits32
  ||| Number of parameters visible at @expert level (intended: all of them)
  expertParams   : Bits32
  ||| Smart defaults applied at @beginner level
  defaultCount   : Bits32

--------------------------------------------------------------------------------
-- Result Codes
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
  ||| Endpoint not found in API surface
  EndpointNotFound : Result
  ||| Score out of valid range
  InvalidScore : Result

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok               = 0
resultCode Error            = 1
resultCode InvalidParam     = 2
resultCode OutOfMemory      = 3
resultCode NullPointer      = 4
resultCode EndpointNotFound = 5
resultCode InvalidScore     = 6

||| Decode a C integer from the seam. Anything outside the table is Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just EndpointNotFound
fromCode 6 = Just InvalidScore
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
fromCodeResultCode EndpointNotFound = Refl
fromCodeResultCode InvalidScore = Refl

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
implementation DecEq Result where
  decEq Ok Ok = Yes Refl
  decEq Ok Error = No (\case Refl impossible)
  decEq Ok InvalidParam = No (\case Refl impossible)
  decEq Ok OutOfMemory = No (\case Refl impossible)
  decEq Ok NullPointer = No (\case Refl impossible)
  decEq Ok EndpointNotFound = No (\case Refl impossible)
  decEq Ok InvalidScore = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error EndpointNotFound = No (\case Refl impossible)
  decEq Error InvalidScore = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam EndpointNotFound = No (\case Refl impossible)
  decEq InvalidParam InvalidScore = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory EndpointNotFound = No (\case Refl impossible)
  decEq OutOfMemory InvalidScore = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer EndpointNotFound = No (\case Refl impossible)
  decEq NullPointer InvalidScore = No (\case Refl impossible)
  decEq EndpointNotFound Ok = No (\case Refl impossible)
  decEq EndpointNotFound Error = No (\case Refl impossible)
  decEq EndpointNotFound InvalidParam = No (\case Refl impossible)
  decEq EndpointNotFound OutOfMemory = No (\case Refl impossible)
  decEq EndpointNotFound NullPointer = No (\case Refl impossible)
  decEq EndpointNotFound EndpointNotFound = Yes Refl
  decEq EndpointNotFound InvalidScore = No (\case Refl impossible)
  decEq InvalidScore Ok = No (\case Refl impossible)
  decEq InvalidScore Error = No (\case Refl impossible)
  decEq InvalidScore InvalidParam = No (\case Refl impossible)
  decEq InvalidScore OutOfMemory = No (\case Refl impossible)
  decEq InvalidScore NullPointer = No (\case Refl impossible)
  decEq InvalidScore EndpointNotFound = No (\case Refl impossible)
  decEq InvalidScore InvalidScore = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Handle for library resources, carrying an erased proof that the pointer
||| is non-null. The constructor is public.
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

||| Pointer type for platform
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64 -- 64 bits on every platform, including WASM

--------------------------------------------------------------------------------
-- Printed Summaries
--------------------------------------------------------------------------------

namespace Verify

  ||| Print the intended ordering of the disclosure levels. Runs no check.
  export
  verifyDisclosureLevels : IO ()
  verifyDisclosureLevels = do
    putStrLn "Disclosure levels: Beginner < Intermediate < Expert"

  ||| Print the complexity score bound. Runs no check.
  export
  verifyScoreBounds : IO ()
  verifyScoreBounds = do
    putStrLn "Complexity score bound: 0-100"
