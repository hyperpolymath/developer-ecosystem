-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Eclexiaiser
|||
||| This module describes memory layouts for C-compatible energy measurement
||| structs.
|||
||| Key structs:
|||   - EnergyMeasurement: hardware counter reading with timestamp
|||   - CarbonQuery: carbon API request/response
|||   - BudgetEnforcement: budget vs measurement comparison result
|||
||| For each of these three layouts it proves that every field offset is a
||| multiple of the field's alignment and that every field ends within the
||| struct. It does not prove that the fields do not overlap, or that a C or
||| Zig compiler lays the struct out this way.
|||
||| @see https://en.wikipedia.org/wiki/Data_structure_alignment

module Abi.Layout

import Abi.Types
import Data.Vect
import Data.Vect.Quantifiers
import Data.So

%default total

--------------------------------------------------------------------------------
-- Alignment Utilities
--------------------------------------------------------------------------------

||| Predicate: n divides m
public export
data Divides : (n, m : Nat) -> Type where
  MkDivides : (k : Nat) -> (0 prf : m = k * n) -> Divides n m

||| Calculate padding required for an offset to meet alignment
public export
paddingFor : (offset : Nat) -> (alignment : Nat) -> Nat
paddingFor offset 0 = 0
paddingFor offset alignment =
  let m = offset `mod` alignment in
  if m == 0
    then 0
    else alignment `minus` m

||| Align a size up to the next multiple of alignment
public export
alignUp : (size : Nat) -> (alignment : Nat) -> Nat
alignUp size alignment =
  size + paddingFor size alignment

--------------------------------------------------------------------------------
-- Struct Field Layout
--------------------------------------------------------------------------------

||| A field in a struct with its offset and size
public export
record Field where
  constructor MkField
  name : String
  offset : Nat
  size : Nat
  alignment : Nat

||| A struct layout: fields, total size and alignment, where the alignment
||| divides the total size
public export
record StructLayout where
  constructor MkStructLayout
  {n : Nat}
  fields : Vect n Field
  totalSize : Nat
  alignment : Nat
  {auto 0 aligned : Divides alignment totalSize}

--------------------------------------------------------------------------------
-- Compliance Predicates
--------------------------------------------------------------------------------

||| Proof that all field offsets are multiples of the field alignments
public export
data FieldsAligned : Vect k Field -> Type where
  NoFields : FieldsAligned []
  ConsField :
    (f : Field) ->
    (rest : Vect k Field) ->
    (0 prf : Divides f.alignment f.offset) ->
    FieldsAligned rest ->
    FieldsAligned (f :: rest)

||| Predicate: every field offset is a multiple of the field's alignment
public export
data CABICompliant : StructLayout -> Type where
  CABIOk : (l : StructLayout) ->
           (0 prf : FieldsAligned l.fields) ->
           CABICompliant l

--------------------------------------------------------------------------------
-- EnergyMeasurement Layout
--------------------------------------------------------------------------------

||| Energy measurement struct: a single reading from hardware counters.
||| C layout:
|||   offset 0:  function_id   (Bits64, 8 bytes)  — hash of function name
|||   offset 8:  energy_uj     (Bits64, 8 bytes)  — measured microjoules
|||   offset 16: timestamp_ns  (Bits64, 8 bytes)  — nanosecond timestamp
|||   offset 24: counter_type  (Bits32, 4 bytes)  — 0=RAPL, 1=IPMI, 2=estimate
|||   offset 28: padding       (4 bytes)
|||   total: 32 bytes, alignment: 8 bytes
public export
energyMeasurementLayout : StructLayout
energyMeasurementLayout =
  MkStructLayout
    [ MkField "function_id" 0 8 8   -- Bits64 at offset 0
    , MkField "energy_uj" 8 8 8   -- Bits64 at offset 8
    , MkField "timestamp_ns" 16 8 8   -- Bits64 at offset 16
    , MkField "counter_type" 24 4 4   -- Bits32 at offset 24
    ]
    32  -- Total size: 32 bytes (28 data + 4 padding)
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 4 Refl}

||| Every EnergyMeasurement field offset is a multiple of its alignment
export
energyMeasurementValid : CABICompliant Abi.Layout.energyMeasurementLayout
energyMeasurementValid =
  CABIOk Abi.Layout.energyMeasurementLayout (
    ConsField (MkField "function_id" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "energy_uj" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "timestamp_ns" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "counter_type" 24 4 4) _ (MkDivides 6 Refl) (
    NoFields)))))

||| Every EnergyMeasurement field ends within the struct
export
energyMeasurementInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.energyMeasurementLayout.totalSize))
      Abi.Layout.energyMeasurementLayout.fields
energyMeasurementInBounds = [Oh, Oh, Oh, Oh]

--------------------------------------------------------------------------------
-- CarbonQuery Layout
--------------------------------------------------------------------------------

||| Carbon API query/response struct.
||| C layout:
|||   offset 0:  zone_id         (Bits32, 4 bytes)  — grid zone hash
|||   offset 4:  intensity_mg    (Bits32, 4 bytes)  — mg CO2/kWh
|||   offset 8:  timestamp_epoch (Bits64, 8 bytes)  — query timestamp
|||   offset 16: renewable_bps   (Bits32, 4 bytes)  — renewable % in basis points
|||   offset 20: api_source      (Bits32, 4 bytes)  — 0=WattTime, 1=ElectricityMaps, 2=static
|||   total: 24 bytes, alignment: 8 bytes
public export
carbonQueryLayout : StructLayout
carbonQueryLayout =
  MkStructLayout
    [ MkField "zone_id" 0 4 4   -- Bits32 at offset 0
    , MkField "intensity_mg" 4 4 4   -- Bits32 at offset 4
    , MkField "timestamp_epoch" 8 8 8   -- Bits64 at offset 8
    , MkField "renewable_bps" 16 4 4   -- Bits32 at offset 16
    , MkField "api_source" 20 4 4   -- Bits32 at offset 20
    ]
    24  -- Total size: 24 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 3 Refl}

||| Every CarbonQuery field offset is a multiple of its alignment
export
carbonQueryValid : CABICompliant Abi.Layout.carbonQueryLayout
carbonQueryValid =
  CABIOk Abi.Layout.carbonQueryLayout (
    ConsField (MkField "zone_id" 0 4 4) _ (MkDivides 0 Refl) (
    ConsField (MkField "intensity_mg" 4 4 4) _ (MkDivides 1 Refl) (
    ConsField (MkField "timestamp_epoch" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "renewable_bps" 16 4 4) _ (MkDivides 4 Refl) (
    ConsField (MkField "api_source" 20 4 4) _ (MkDivides 5 Refl) (
    NoFields))))))

||| Every CarbonQuery field ends within the struct
export
carbonQueryInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.carbonQueryLayout.totalSize))
      Abi.Layout.carbonQueryLayout.fields
carbonQueryInBounds = [Oh, Oh, Oh, Oh, Oh]

--------------------------------------------------------------------------------
-- BudgetEnforcement Layout
--------------------------------------------------------------------------------

||| Budget enforcement result struct.
||| C layout:
|||   offset 0:  function_id    (Bits64, 8 bytes)  — which function was checked
|||   offset 8:  budget_uj      (Bits64, 8 bytes)  — the budget limit
|||   offset 16: measured_uj    (Bits64, 8 bytes)  — actual measurement
|||   offset 24: carbon_mg_co2  (Bits64, 8 bytes)  — carbon cost of this measurement
|||   offset 32: result_code    (Bits32, 4 bytes)  — 0=pass, 5=budget_exceeded, 6=carbon_exceeded
|||   offset 36: padding        (4 bytes)
|||   total: 40 bytes, alignment: 8 bytes
public export
budgetEnforcementLayout : StructLayout
budgetEnforcementLayout =
  MkStructLayout
    [ MkField "function_id" 0 8 8   -- Bits64 at offset 0
    , MkField "budget_uj" 8 8 8   -- Bits64 at offset 8
    , MkField "measured_uj" 16 8 8   -- Bits64 at offset 16
    , MkField "carbon_mg_co2" 24 8 8
    , MkField "result_code" 32 4 4   -- Bits32 at offset 32
    ]
    40  -- Total size: 40 bytes (36 data + 4 padding)
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 5 Refl}

||| Every BudgetEnforcement field offset is a multiple of its alignment
export
budgetEnforcementValid : CABICompliant Abi.Layout.budgetEnforcementLayout
budgetEnforcementValid =
  CABIOk Abi.Layout.budgetEnforcementLayout (
    ConsField (MkField "function_id" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "budget_uj" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "measured_uj" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "carbon_mg_co2" 24 8 8) _ (MkDivides 3 Refl) (
    ConsField (MkField "result_code" 32 4 4) _ (MkDivides 8 Refl) (
    NoFields))))))

||| Every BudgetEnforcement field ends within the struct
export
budgetEnforcementInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.budgetEnforcementLayout.totalSize))
      Abi.Layout.budgetEnforcementLayout.fields
budgetEnforcementInBounds = [Oh, Oh, Oh, Oh, Oh]

--------------------------------------------------------------------------------
-- Offset Calculation
--------------------------------------------------------------------------------

||| Look a field up by name, returning its index and the field
public export
fieldOffset : (layout : StructLayout) -> (fieldName : String) -> Maybe (n : Nat ** Field)
fieldOffset layout name =
  case findIndex (\f => f.name == name) layout.fields of
    Just idx => Just (finToNat idx ** index idx layout.fields)
    Nothing => Nothing
