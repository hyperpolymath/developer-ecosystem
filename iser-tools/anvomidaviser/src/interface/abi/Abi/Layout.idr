-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
--
||| Memory Layouts for Anvomidaviser
|||
||| This module describes memory layouts for C-compatible structs for the ISU
||| scoring engine and program element representation.
|||
||| For the two fixed layouts (technical element, program score) it proves that
||| the alignment divides the total size, that every field offset is a multiple
||| of the field's alignment, that every field ends within the struct, and that
||| the field sizes add up to no more than the total size. The layouts are not
||| compared with any Zig or C definition.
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
-- ISU Element Layouts
--------------------------------------------------------------------------------

||| Layout for a TechnicalElement struct in the C ABI
||| Fields: element_type (u8), jump_type (u8), rotation (u8), level (u8),
|||         base_value (u32), goe (i8), padding (3 bytes), goe_value (i32)
public export
technicalElementLayout : StructLayout
technicalElementLayout =
  MkStructLayout
    [ MkField "element_type" 0 1 1   -- ElementCode tag (Jump/Spin/StepSeq/Lift)
    , MkField "subtype"      1 1 1   -- JumpType / SpinType / etc.
    , MkField "rotation"     2 1 1   -- JumpRotation or unused
    , MkField "level"        3 1 1   -- SpinLevel
    , MkField "base_value"   4 4 4   -- Base value in hundredths
    , MkField "goe"          8 1 1   -- GOE (-5 to +5)
    , MkField "padding"      9 3 1   -- Alignment padding
    , MkField "goe_value"   12 4 4   -- GOE adjustment in hundredths
    ]
    16  -- Total size: 16 bytes
    4   -- Alignment: 4 bytes
    {aligned = MkDivides 4 Refl}

||| Proof that every TechnicalElement field is aligned
export
technicalElementLayoutValid : CABICompliant Abi.Layout.technicalElementLayout
technicalElementLayoutValid =
  CABIOk Abi.Layout.technicalElementLayout (
    ConsField (MkField "element_type" 0 1 1) _ (MkDivides 0 Refl) (
    ConsField (MkField "subtype" 1 1 1) _ (MkDivides 1 Refl) (
    ConsField (MkField "rotation" 2 1 1) _ (MkDivides 2 Refl) (
    ConsField (MkField "level" 3 1 1) _ (MkDivides 3 Refl) (
    ConsField (MkField "base_value" 4 4 4) _ (MkDivides 1 Refl) (
    ConsField (MkField "goe" 8 1 1) _ (MkDivides 8 Refl) (
    ConsField (MkField "padding" 9 3 1) _ (MkDivides 9 Refl) (
    ConsField (MkField "goe_value" 12 4 4) _ (MkDivides 3 Refl) (
    NoFields)))))))))

||| Layout for ProgramScore struct in the C ABI
||| Fields: total_base (u32), total_goe (i32), deductions (u32),
|||         pcs_marks (5 x u8), padding (3 bytes), component_factor (u32),
|||         total_segment_score (u32)
public export
programScoreLayout : StructLayout
programScoreLayout =
  MkStructLayout
    [ MkField "total_base"          0  4 4   -- Sum of base values
    , MkField "total_goe"           4  4 4   -- Sum of GOE adjustments
    , MkField "deductions"          8  4 4   -- Penalty deductions
    , MkField "pcs_skating_skills" 12  1 1   -- SS mark (x 0.25)
    , MkField "pcs_transitions"    13  1 1   -- TR mark (x 0.25)
    , MkField "pcs_performance"    14  1 1   -- PE mark (x 0.25)
    , MkField "pcs_composition"    15  1 1   -- CO mark (x 0.25)
    , MkField "pcs_interpretation" 16  1 1   -- IN mark (x 0.25)
    , MkField "padding"            17  3 1   -- Alignment padding
    , MkField "component_factor"   20  4 4   -- PCS multiplier
    , MkField "total_segment"      24  4 4   -- TES + PCS - deductions
    ]
    28  -- Total size: 28 bytes
    4   -- Alignment: 4 bytes
    {aligned = MkDivides 7 Refl}

||| Proof that every ProgramScore field is aligned
export
programScoreLayoutValid : CABICompliant Abi.Layout.programScoreLayout
programScoreLayoutValid =
  CABIOk Abi.Layout.programScoreLayout (
    ConsField (MkField "total_base" 0 4 4) _ (MkDivides 0 Refl) (
    ConsField (MkField "total_goe" 4 4 4) _ (MkDivides 1 Refl) (
    ConsField (MkField "deductions" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "pcs_skating_skills" 12 1 1) _ (MkDivides 12 Refl) (
    ConsField (MkField "pcs_transitions" 13 1 1) _ (MkDivides 13 Refl) (
    ConsField (MkField "pcs_performance" 14 1 1) _ (MkDivides 14 Refl) (
    ConsField (MkField "pcs_composition" 15 1 1) _ (MkDivides 15 Refl) (
    ConsField (MkField "pcs_interpretation" 16 1 1) _ (MkDivides 16 Refl) (
    ConsField (MkField "padding" 17 3 1) _ (MkDivides 17 Refl) (
    ConsField (MkField "component_factor" 20 4 4) _ (MkDivides 5 Refl) (
    ConsField (MkField "total_segment" 24 4 4) _ (MkDivides 6 Refl) (
    NoFields))))))))))))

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

||| Every TechnicalElement field ends within the struct
export
technicalElementInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.technicalElementLayout.totalSize))
      Abi.Layout.technicalElementLayout.fields
technicalElementInBounds = [Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh]

||| Every ProgramScore field ends within the struct
export
programScoreInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.programScoreLayout.totalSize))
      Abi.Layout.programScoreLayout.fields
programScoreInBounds = [Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh]

||| The TechnicalElement field sizes add up to no more than the total size
export
technicalElementSizesFit :
  So (Abi.Layout.technicalElementLayout.totalSize >=
      sum (map (\f => f.size) Abi.Layout.technicalElementLayout.fields))
technicalElementSizesFit = Oh

||| The ProgramScore field sizes add up to no more than the total size
export
programScoreSizesFit :
  So (Abi.Layout.programScoreLayout.totalSize >=
      sum (map (\f => f.size) Abi.Layout.programScoreLayout.fields))
programScoreSizesFit = Oh
