-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Betlangiser
|||
||| This module describes the memory layout, alignment and padding of the
||| C structs of the betlangiser FFI: the distribution struct, the sample
||| buffer, the confidence interval and the ternary bool array.
|||
||| For each of these four layouts it proves that every field offset is a
||| multiple of the field's alignment and that every field ends within the
||| struct. It does not compare them with what a C or Zig compiler produces.
|||
||| @see https://en.wikipedia.org/wiki/Data_structure_alignment

module Abi.Layout

import Abi.Types
import Data.Vect
import Data.Vect.Quantifiers
import Data.So

%default total

--------------------------------------------------------------------------------
-- Alignment Invariants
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
-- Struct Model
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

||| Proof that all fields in a struct are correctly aligned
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
-- Distribution Struct Layout
--------------------------------------------------------------------------------

||| Memory layout for a Distribution in the C-ABI.
|||
||| C equivalent:
|||   struct BetlangDistribution {
|||     uint32_t tag;       // offset 0, size 4 (distribution type enum)
|||     uint32_t _pad0;     // offset 4, size 4 (padding for alignment)
|||     double param1;      // offset 8, size 8 (first parameter: mean/low/alpha/p)
|||     double param2;      // offset 16, size 8 (second parameter: stddev/high/beta/0)
|||     uint64_t custom_ptr; // offset 24, size 8 (pointer to custom PDF data, or 0)
|||     uint32_t custom_len; // offset 32, size 4 (length of custom data)
|||     uint32_t _pad1;     // offset 36, size 4 (trailing padding)
|||   };  // total: 40 bytes, alignment: 8
public export
distributionLayout : StructLayout
distributionLayout =
  MkStructLayout
    [ MkField "tag"        0  4 4     -- Distribution type tag
    , MkField "_pad0"      4  4 4     -- Alignment padding
    , MkField "param1"     8  8 8     -- First parameter (mean/low/alpha/p)
    , MkField "param2"    16  8 8     -- Second parameter (stddev/high/beta/0)
    , MkField "custom_ptr" 24 8 8     -- Pointer to custom PDF samples
    , MkField "custom_len" 32 4 4     -- Length of custom data
    , MkField "_pad1"     36  4 4     -- Trailing padding for 8-byte alignment
    ]
    40  -- Total size: 40 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 5 Refl}

--------------------------------------------------------------------------------
-- Sample Buffer Layout
--------------------------------------------------------------------------------

||| Memory layout for a sample buffer used by the Monte Carlo engine.
|||
||| C equivalent:
|||   struct BetlangSampleBuffer {
|||     uint64_t capacity;      // offset 0, size 8 (max samples)
|||     uint64_t count;         // offset 8, size 8 (current sample count)
|||     double*  samples;       // offset 16, size 8 (pointer to sample array)
|||     double   mean;          // offset 24, size 8 (running mean)
|||     double   variance;      // offset 32, size 8 (running variance)
|||     double   min_val;       // offset 40, size 8 (minimum sample)
|||     double   max_val;       // offset 48, size 8 (maximum sample)
|||   };  // total: 56 bytes, alignment: 8
public export
sampleBufferLayout : StructLayout
sampleBufferLayout =
  MkStructLayout
    [ MkField "capacity"  0  8 8     -- Maximum number of samples
    , MkField "count"     8  8 8     -- Current sample count
    , MkField "samples"  16  8 8     -- Pointer to double[] array
    , MkField "mean"     24  8 8     -- Running mean of samples
    , MkField "variance" 32  8 8     -- Running variance (Welford's method)
    , MkField "min_val"  40  8 8     -- Minimum observed sample
    , MkField "max_val"  48  8 8     -- Maximum observed sample
    ]
    56  -- Total size: 56 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 7 Refl}

--------------------------------------------------------------------------------
-- Confidence Interval Layout
--------------------------------------------------------------------------------

||| Memory layout for a confidence interval result.
|||
||| C equivalent:
|||   struct BetlangConfidenceInterval {
|||     double lower;       // offset 0, size 8
|||     double upper;       // offset 8, size 8
|||     double confidence;  // offset 16, size 8 (confidence level, 0.0-1.0)
|||   };  // total: 24 bytes, alignment: 8
public export
confidenceIntervalLayout : StructLayout
confidenceIntervalLayout =
  MkStructLayout
    [ MkField "lower"      0  8 8     -- Lower bound
    , MkField "upper"      8  8 8     -- Upper bound
    , MkField "confidence" 16 8 8     -- Confidence level
    ]
    24  -- Total size: 24 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 3 Refl}

--------------------------------------------------------------------------------
-- Ternary Bool Array Layout
--------------------------------------------------------------------------------

||| Memory layout for an array of ternary boolean values.
||| Each TernaryBool is stored as a uint8_t (0=False, 1=True, 2=Unknown).
|||
||| C equivalent:
|||   struct BetlangTernaryArray {
|||     uint64_t count;     // offset 0, size 8
|||     uint8_t* values;    // offset 8, size 8 (pointer to uint8_t[])
|||   };  // total: 16 bytes, alignment: 8
public export
ternaryArrayLayout : StructLayout
ternaryArrayLayout =
  MkStructLayout
    [ MkField "count"  0  8 8     -- Number of ternary values
    , MkField "values" 8  8 8     -- Pointer to uint8_t array
    ]
    16  -- Total size: 16 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 2 Refl}

--------------------------------------------------------------------------------
-- Alignment Proofs
--------------------------------------------------------------------------------

||| Every distribution field offset is a multiple of its alignment
export
distributionLayoutValid : CABICompliant Abi.Layout.distributionLayout
distributionLayoutValid = CABIOk Abi.Layout.distributionLayout (
  ConsField (MkField "tag" 0 4 4) _ (MkDivides 0 Refl) (
  ConsField (MkField "_pad0" 4 4 4) _ (MkDivides 1 Refl) (
  ConsField (MkField "param1" 8 8 8) _ (MkDivides 1 Refl) (
  ConsField (MkField "param2" 16 8 8) _ (MkDivides 2 Refl) (
  ConsField (MkField "custom_ptr" 24 8 8) _ (MkDivides 3 Refl) (
  ConsField (MkField "custom_len" 32 4 4) _ (MkDivides 8 Refl) (
  ConsField (MkField "_pad1" 36 4 4) _ (MkDivides 9 Refl) (
  NoFields))))))))

||| Every sample buffer field offset is a multiple of its alignment
export
sampleBufferLayoutValid : CABICompliant Abi.Layout.sampleBufferLayout
sampleBufferLayoutValid = CABIOk Abi.Layout.sampleBufferLayout (
  ConsField (MkField "capacity" 0 8 8) _ (MkDivides 0 Refl) (
  ConsField (MkField "count" 8 8 8) _ (MkDivides 1 Refl) (
  ConsField (MkField "samples" 16 8 8) _ (MkDivides 2 Refl) (
  ConsField (MkField "mean" 24 8 8) _ (MkDivides 3 Refl) (
  ConsField (MkField "variance" 32 8 8) _ (MkDivides 4 Refl) (
  ConsField (MkField "min_val" 40 8 8) _ (MkDivides 5 Refl) (
  ConsField (MkField "max_val" 48 8 8) _ (MkDivides 6 Refl) (
  NoFields))))))))

||| Every confidence interval field offset is a multiple of its alignment
export
confidenceIntervalLayoutValid : CABICompliant Abi.Layout.confidenceIntervalLayout
confidenceIntervalLayoutValid = CABIOk Abi.Layout.confidenceIntervalLayout (
  ConsField (MkField "lower" 0 8 8) _ (MkDivides 0 Refl) (
  ConsField (MkField "upper" 8 8 8) _ (MkDivides 1 Refl) (
  ConsField (MkField "confidence" 16 8 8) _ (MkDivides 2 Refl) (
  NoFields))))

||| Every ternary array field offset is a multiple of its alignment
export
ternaryArrayLayoutValid : CABICompliant Abi.Layout.ternaryArrayLayout
ternaryArrayLayoutValid = CABIOk Abi.Layout.ternaryArrayLayout (
  ConsField (MkField "count" 0 8 8) _ (MkDivides 0 Refl) (
  ConsField (MkField "values" 8 8 8) _ (MkDivides 1 Refl) (
  NoFields)))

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

||| Every distribution field ends within the struct
export
distributionInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.distributionLayout.totalSize))
      Abi.Layout.distributionLayout.fields
distributionInBounds = [Oh, Oh, Oh, Oh, Oh, Oh, Oh]

||| Every sample buffer field ends within the struct
export
sampleBufferInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.sampleBufferLayout.totalSize))
      Abi.Layout.sampleBufferLayout.fields
sampleBufferInBounds = [Oh, Oh, Oh, Oh, Oh, Oh, Oh]

||| Every confidence interval field ends within the struct
export
confidenceIntervalInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.confidenceIntervalLayout.totalSize))
      Abi.Layout.confidenceIntervalLayout.fields
confidenceIntervalInBounds = [Oh, Oh, Oh]

||| Every ternary array field ends within the struct
export
ternaryArrayInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.ternaryArrayLayout.totalSize))
      Abi.Layout.ternaryArrayLayout.fields
ternaryArrayInBounds = [Oh, Oh]
