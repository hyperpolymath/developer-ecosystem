-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Phronesiser
|||
||| Offsets, sizes and alignments of the C structs used by the Phronesiser
||| ethical constraint engine, with proofs about those numbers. The numbers are
||| written by hand; nothing connects them to the Idris records or the Zig
||| structs.
|||
||| Key layouts:
||| - ConstraintStruct: 16 bytes (id + modality + harm domain + threshold)
||| - AuditResultStruct: 16 bytes (id + decision + severity + reserved)
||| - ConstraintSetHeader: 8 bytes (count + flags)
|||
||| @see https://en.wikipedia.org/wiki/Data_structure_alignment

module Abi.Layout

import Abi.Types
import Data.So
import Data.Vect
import Data.Vect.Quantifiers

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

||| A struct layout: fields, a total size and an alignment that divides it
public export
record StructLayout where
  constructor MkStructLayout
  {n : Nat}
  fields : Vect n Field
  totalSize : Nat
  alignment : Nat
  {auto 0 aligned : Divides alignment totalSize}

--------------------------------------------------------------------------------
-- C ABI Compatibility
--------------------------------------------------------------------------------

||| Every field offset is a multiple of that field's alignment
public export
data FieldsAligned : Vect n Field -> Type where
  NoFields : FieldsAligned []
  ConsField :
    (f : Field) ->
    (rest : Vect n Field) ->
    (0 prf : Divides f.alignment f.offset) ->
    FieldsAligned rest ->
    FieldsAligned (f :: rest)

||| A layout whose field offsets are all aligned. This is the only C ABI rule
||| stated here; field overlap and bounds are not part of it.
public export
data CABICompliant : StructLayout -> Type where
  CABIOk : (l : StructLayout) ->
           (0 prf : FieldsAligned l.fields) ->
           CABICompliant l

--------------------------------------------------------------------------------
-- Phronesiser Constraint Struct Layout
--------------------------------------------------------------------------------

||| Layout for ConstraintStruct (16 bytes, 4-byte aligned)
||| Fields: constraintId(u32) + modality(u32) + harmDomain(u32) + harmThreshold(u32)
public export
constraintLayout : StructLayout
constraintLayout =
  MkStructLayout
    [ MkField "constraintId"   0  4 4   -- Bits32 at offset 0
    , MkField "modality"       4  4 4   -- Bits32 at offset 4
    , MkField "harmDomain"     8  4 4   -- Bits32 at offset 8
    , MkField "harmThreshold" 12  4 4   -- Bits32 at offset 12
    ]
    16  -- Total size: 16 bytes
    4   -- Alignment: 4 bytes
    {aligned = MkDivides 4 Refl}

||| Every ConstraintStruct field offset is aligned
export
constraintLayoutValid : CABICompliant Abi.Layout.constraintLayout
constraintLayoutValid =
  CABIOk Abi.Layout.constraintLayout (
    ConsField (MkField "constraintId" 0 4 4) _ (MkDivides 0 Refl) (
    ConsField (MkField "modality" 4 4 4) _ (MkDivides 1 Refl) (
    ConsField (MkField "harmDomain" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "harmThreshold" 12 4 4) _ (MkDivides 3 Refl) (
    NoFields)))))

--------------------------------------------------------------------------------
-- Phronesiser Audit Result Struct Layout
--------------------------------------------------------------------------------

||| Layout for AuditResultStruct (16 bytes, 4-byte aligned)
||| Fields: constraintId(u32) + decision(u32) + severity(u32) + reserved(u32)
public export
auditResultLayout : StructLayout
auditResultLayout =
  MkStructLayout
    [ MkField "constraintId"  0  4 4   -- Bits32 at offset 0
    , MkField "decision"      4  4 4   -- Bits32 at offset 4
    , MkField "severity"      8  4 4   -- Bits32 at offset 8
    , MkField "reserved"     12  4 4   -- Bits32 at offset 12
    ]
    16  -- Total size: 16 bytes
    4   -- Alignment: 4 bytes
    {aligned = MkDivides 4 Refl}

||| Every AuditResultStruct field offset is aligned
export
auditResultLayoutValid : CABICompliant Abi.Layout.auditResultLayout
auditResultLayoutValid =
  CABIOk Abi.Layout.auditResultLayout (
    ConsField (MkField "constraintId" 0 4 4) _ (MkDivides 0 Refl) (
    ConsField (MkField "decision" 4 4 4) _ (MkDivides 1 Refl) (
    ConsField (MkField "severity" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "reserved" 12 4 4) _ (MkDivides 3 Refl) (
    NoFields)))))

--------------------------------------------------------------------------------
-- Constraint Set Header Layout
--------------------------------------------------------------------------------

||| Layout for ConstraintSetHeader (8 bytes, 4-byte aligned)
||| Intended to precede an array of ConstraintStructs in memory.
public export
constraintSetHeaderLayout : StructLayout
constraintSetHeaderLayout =
  MkStructLayout
    [ MkField "count" 0 4 4    -- Number of constraints (Bits32)
    , MkField "flags" 4 4 4    -- Evaluation flags (Bits32)
    ]
    8   -- Total size: 8 bytes
    4   -- Alignment: 4 bytes
    {aligned = MkDivides 2 Refl}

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

||| Every ConstraintStruct field ends within the struct
export
constraintLayoutInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.constraintLayout.totalSize))
      Abi.Layout.constraintLayout.fields
constraintLayoutInBounds = [Oh, Oh, Oh, Oh]

||| Every AuditResultStruct field ends within the struct
export
auditResultLayoutInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.auditResultLayout.totalSize))
      Abi.Layout.auditResultLayout.fields
auditResultLayoutInBounds = [Oh, Oh, Oh, Oh]

||| Every ConstraintSetHeader field ends within the struct
export
constraintSetHeaderInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.constraintSetHeaderLayout.totalSize))
      Abi.Layout.constraintSetHeaderLayout.fields
constraintSetHeaderInBounds = [Oh, Oh]

||| The ConstraintStruct layout records a total size of 16 bytes
export
constraintLayoutTotalSize : Abi.Layout.constraintLayout.totalSize = 16
constraintLayoutTotalSize = Refl

||| The AuditResultStruct layout records a total size of 16 bytes
export
auditResultLayoutTotalSize : Abi.Layout.auditResultLayout.totalSize = 16
auditResultLayoutTotalSize = Refl

--------------------------------------------------------------------------------
-- Constraint Array Layout
--------------------------------------------------------------------------------

||| Size in bytes of a header followed by a contiguous constraint array:
||| header (8 bytes) + count * sizeof(ConstraintStruct) (16 bytes)
public export
constraintArraySize : (count : Nat) -> Nat
constraintArraySize count = 8 + (count * 16)

||| The array size does not decrease as the count grows
public export
constraintArrayMonotonic : (n : Nat) -> (m : Nat) -> So (n <= m) ->
                           So (constraintArraySize n <= constraintArraySize m)
constraintArrayMonotonic Z Z _ = Oh
constraintArrayMonotonic Z (S k) _ = Oh
constraintArrayMonotonic (S j) Z prf = absurd prf
constraintArrayMonotonic (S j) (S k) prf = constraintArrayMonotonic j k prf
