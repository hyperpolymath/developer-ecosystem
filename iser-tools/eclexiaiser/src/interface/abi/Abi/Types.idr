-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Eclexiaiser
|||
||| This module defines the Application Binary Interface (ABI) types for
||| eclexiaiser's energy measurement, carbon tracking and resource-bound layer.
|||
||| Key domain types:
|||   - EnergyBudget: per-function energy limit in microjoules, non-zero
|||   - CarbonIntensity: carbon intensity of a grid zone
|||   - JouleAnnotation: record linking a function to its energy budget
|||   - ResourceBound: composite bound (energy + carbon + time + memory)
|||   - SustainabilityReport: aggregated energy and carbon metrics
|||
||| The `Foreign` namespace at the end of this module binds three symbols,
||| eclexiaiser_measure_energy, eclexiaiser_query_carbon and
||| eclexiaiser_enforce_budget, that src/interface/ffi/src/main.zig does not
||| declare with `export fn`.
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

||| Current target platform. A fixed value: nothing detects the target.
public export
thisPlatform : Platform
thisPlatform = Linux

||| Pointer size in bits per platform
public export
ptrSize : Platform -> Nat
ptrSize Linux = 64
ptrSize MacOS = 64
ptrSize Windows = 64
ptrSize WASM = 32
ptrSize RISCV = 64

--------------------------------------------------------------------------------
-- Result Codes
--------------------------------------------------------------------------------

||| Result codes for FFI operations. One constructor per case of the Zig
||| `Result = enum(c_int)` in src/interface/ffi/src/main.zig, in its order.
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
  ||| Energy budget exceeded
  BudgetExceeded : Result
  ||| Carbon intensity limit exceeded
  CarbonLimitExceeded : Result
  ||| Hardware counter not available (no RAPL/IPMI)
  CounterUnavailable : Result

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode BudgetExceeded = 5
resultCode CarbonLimitExceeded = 6
resultCode CounterUnavailable = 7

||| Decode a C integer from the seam. Anything outside the table is Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just BudgetExceeded
fromCode 6 = Just CarbonLimitExceeded
fromCode 7 = Just CounterUnavailable
fromCode _ = Nothing

||| Decoding an encoded result gives back the constructor
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl
fromCodeResultCode BudgetExceeded = Refl
fromCodeResultCode CarbonLimitExceeded = Refl
fromCodeResultCode CounterUnavailable = Refl

||| `Just` is injective (local, so the proof below needs no extra import).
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
  decEq Ok BudgetExceeded = No (\case Refl impossible)
  decEq Ok CarbonLimitExceeded = No (\case Refl impossible)
  decEq Ok CounterUnavailable = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error BudgetExceeded = No (\case Refl impossible)
  decEq Error CarbonLimitExceeded = No (\case Refl impossible)
  decEq Error CounterUnavailable = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam BudgetExceeded = No (\case Refl impossible)
  decEq InvalidParam CarbonLimitExceeded = No (\case Refl impossible)
  decEq InvalidParam CounterUnavailable = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory BudgetExceeded = No (\case Refl impossible)
  decEq OutOfMemory CarbonLimitExceeded = No (\case Refl impossible)
  decEq OutOfMemory CounterUnavailable = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer BudgetExceeded = No (\case Refl impossible)
  decEq NullPointer CarbonLimitExceeded = No (\case Refl impossible)
  decEq NullPointer CounterUnavailable = No (\case Refl impossible)
  decEq BudgetExceeded Ok = No (\case Refl impossible)
  decEq BudgetExceeded Error = No (\case Refl impossible)
  decEq BudgetExceeded InvalidParam = No (\case Refl impossible)
  decEq BudgetExceeded OutOfMemory = No (\case Refl impossible)
  decEq BudgetExceeded NullPointer = No (\case Refl impossible)
  decEq BudgetExceeded BudgetExceeded = Yes Refl
  decEq BudgetExceeded CarbonLimitExceeded = No (\case Refl impossible)
  decEq BudgetExceeded CounterUnavailable = No (\case Refl impossible)
  decEq CarbonLimitExceeded Ok = No (\case Refl impossible)
  decEq CarbonLimitExceeded Error = No (\case Refl impossible)
  decEq CarbonLimitExceeded InvalidParam = No (\case Refl impossible)
  decEq CarbonLimitExceeded OutOfMemory = No (\case Refl impossible)
  decEq CarbonLimitExceeded NullPointer = No (\case Refl impossible)
  decEq CarbonLimitExceeded BudgetExceeded = No (\case Refl impossible)
  decEq CarbonLimitExceeded CarbonLimitExceeded = Yes Refl
  decEq CarbonLimitExceeded CounterUnavailable = No (\case Refl impossible)
  decEq CounterUnavailable Ok = No (\case Refl impossible)
  decEq CounterUnavailable Error = No (\case Refl impossible)
  decEq CounterUnavailable InvalidParam = No (\case Refl impossible)
  decEq CounterUnavailable OutOfMemory = No (\case Refl impossible)
  decEq CounterUnavailable NullPointer = No (\case Refl impossible)
  decEq CounterUnavailable BudgetExceeded = No (\case Refl impossible)
  decEq CounterUnavailable CarbonLimitExceeded = No (\case Refl impossible)
  decEq CounterUnavailable CounterUnavailable = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle for library resources. It carries an erased proof that the
||| pointer is non-zero.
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
-- Energy and Carbon Domain Types
--------------------------------------------------------------------------------

||| Energy budget for a single function, measured in microjoules (uJ).
||| Using microjoules avoids floating-point imprecision at the ABI boundary.
||| A value of this type carries an erased proof that the budget is non-zero.
public export
record EnergyBudget where
  constructor MkEnergyBudget
  ||| Energy limit in microjoules (1 joule = 1_000_000 uJ)
  limitMicrojoules : Bits64
  ||| Proof that the budget is strictly positive
  {auto 0 positive : So (limitMicrojoules /= 0)}

||| Carbon intensity value: grams of CO2 per kilowatt-hour.
||| Intended to come from grid-level APIs (WattTime, Electricity Maps).
||| Stored as milligrams-CO2/kWh for integer precision.
public export
record CarbonIntensity where
  constructor MkCarbonIntensity
  ||| Carbon intensity in milligrams CO2 per kWh
  mgCO2PerKwh : Bits32
  ||| Grid zone identifier (e.g. "GB", "US-CAL-CISO")
  zoneId : Bits32

||| Joule annotation: a type-level tag linking a function identifier
||| to its energy budget. This is the core annotation of eclexiaiser.
public export
record JouleAnnotation where
  constructor MkJouleAnnotation
  ||| Function identifier (hash of fully-qualified name)
  functionId : Bits64
  ||| The energy budget for this function
  budget : EnergyBudget
  ||| Whether this annotation was measured or estimated
  measured : Bits32  -- 0 = estimated, 1 = measured

||| Composite resource bound: energy + carbon + time + memory.
||| It holds one limit per dimension; this type does not enforce any of them.
public export
record ResourceBound where
  constructor MkResourceBound
  ||| Energy limit in microjoules
  energyLimitUj : Bits64
  ||| Carbon limit in milligrams CO2
  carbonLimitMgCO2 : Bits64
  ||| Time limit in microseconds
  timeLimitUs : Bits64
  ||| Memory limit in bytes
  memoryLimitBytes : Bits64

||| Sustainability report: aggregated energy and carbon metrics
||| intended as input to EU CSRD reporting.
public export
record SustainabilityReport where
  constructor MkSustainabilityReport
  ||| Total energy consumed in microjoules
  totalEnergyUj : Bits64
  ||| Total carbon emissions in milligrams CO2
  totalCarbonMgCO2 : Bits64
  ||| Percentage of energy from renewable sources (0-10000 = 0.00%-100.00%)
  renewablePercentBps : Bits32
  ||| Number of functions that exceeded their budget
  budgetViolations : Bits32
  ||| Number of functions measured
  functionsMeasured : Bits32
  ||| Timestamp of report generation (Unix epoch seconds)
  timestampEpoch : Bits64

--------------------------------------------------------------------------------
-- Energy Budget Composition Proofs
--------------------------------------------------------------------------------

||| Evidence that each child budget, taken on its own, is no larger than the
||| parent budget. It does not bound the sum of the children.
public export
data BudgetComposition : EnergyBudget -> Vect n EnergyBudget -> Type where
  ||| Empty composition: any budget contains zero sub-budgets
  EmptyComposition : BudgetComposition parent []
  ||| Inductive step: a sub-budget may be added if it alone is no larger
  ||| than the parent (the So constraint)
  ConsComposition :
    (parent : EnergyBudget) ->
    (child : EnergyBudget) ->
    (rest : Vect n EnergyBudget) ->
    {auto 0 fits : So (parent.limitMicrojoules >= child.limitMicrojoules)} ->
    BudgetComposition parent rest ->
    BudgetComposition parent (child :: rest)

||| Evidence that all four limits of a resource bound are non-zero.
public export
data BoundSatisfiable : ResourceBound -> Type where
  SatProof :
    (b : ResourceBound) ->
    {auto 0 ePos : So (b.energyLimitUj /= 0)} ->
    {auto 0 cPos : So (b.carbonLimitMgCO2 /= 0)} ->
    {auto 0 tPos : So (b.timeLimitUs /= 0)} ->
    {auto 0 mPos : So (b.memoryLimitBytes /= 0)} ->
    BoundSatisfiable b

--------------------------------------------------------------------------------
-- C-Types Mapping
--------------------------------------------------------------------------------

||| Tagged types for C-FFI boundary
public export
data CType = CInt | CUInt | CLong | CULong | CPtrType

||| Pointer type for platform. It is Bits64 for every platform, WASM included.
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64

--------------------------------------------------------------------------------
-- FFI Declarations (energy-specific)
--------------------------------------------------------------------------------

namespace Foreign

  ||| Measure energy consumption (intended to return microjoules)
  export
  %foreign "C:eclexiaiser_measure_energy, libeclexiaiser"
  prim__measureEnergy : Bits64 -> PrimIO Bits64

  ||| Query carbon intensity for a grid zone
  export
  %foreign "C:eclexiaiser_query_carbon, libeclexiaiser"
  prim__queryCarbon : Bits32 -> PrimIO Bits32

  ||| Enforce a budget against a measurement
  export
  %foreign "C:eclexiaiser_enforce_budget, libeclexiaiser"
  prim__enforceBudget : Bits64 -> Bits64 -> PrimIO Bits32

  ||| Wrapper: measure energy for a handle. Always returns Right.
  export
  measureEnergy : Handle -> IO (Either Result Bits64)
  measureEnergy h = do
    result <- primIO (prim__measureEnergy h.ptr)
    pure (Right result)

  ||| Wrapper: query carbon intensity. Always returns Right.
  export
  queryCarbon : Bits32 -> IO (Either Result CarbonIntensity)
  queryCarbon zoneId = do
    intensity <- primIO (prim__queryCarbon zoneId)
    pure (Right (MkCarbonIntensity intensity zoneId))

  ||| Wrapper: enforce budget. Codes other than 0 and 5 are reported as Error.
  export
  enforceBudget : EnergyBudget -> (measuredUj : Bits64) -> IO (Either Result ())
  enforceBudget budget measured = do
    result <- primIO (prim__enforceBudget budget.limitMicrojoules measured)
    pure $ case result of
      0 => Right ()
      5 => Left BudgetExceeded
      _ => Left Error

--------------------------------------------------------------------------------
-- Stated Sizes
--------------------------------------------------------------------------------

namespace Verify

  ||| Print the intended struct sizes. This checks nothing.
  export
  verifySizes : IO ()
  verifySizes = do
    putStrLn "EnergyBudget: 8 bytes, align 8"
    putStrLn "CarbonIntensity: 8 bytes, align 4"
    putStrLn "JouleAnnotation: 24 bytes, align 8"
    putStrLn "ResourceBound: 32 bytes, align 8"
    putStrLn "SustainabilityReport: 40 bytes, align 8"

  ||| Say where the alignment checks are. This checks nothing itself.
  export
  verifyAlignments : IO ()
  verifyAlignments = do
    putStrLn "Field alignment: see the layouts in Abi.Layout"
