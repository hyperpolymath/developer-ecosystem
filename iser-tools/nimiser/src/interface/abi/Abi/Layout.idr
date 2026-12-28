-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Nimiser
|||
||| This module describes memory layout, alignment and padding for Nim objects
||| exported as C-compatible structs. For the two fixed layouts (buffer and
||| result) it proves that every field offset is a multiple of the field's
||| alignment and that every field ends within the struct.
|||
||| Nim objects can have different layouts depending on pragmas:
||| - Default: Nim-managed layout (may reorder fields)
||| - {.packed.}: No padding, fields in declaration order
||| - {.exportc.}: C-compatible layout (fields in declaration order with padding)
||| - {.align: N.}: Override alignment
|||
||| @see https://nim-lang.org/docs/manual.html#types-object-types
||| @see https://en.wikipedia.org/wiki/Data_structure_alignment

module Abi.Layout

import Abi.Types
import Data.Nat
import Data.Vect
import Data.Vect.Quantifiers
import Data.So
import Decidable.Equality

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

||| Round up to next alignment boundary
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

||| Calculate the offset of the next field
public export
nextFieldOffset : Field -> Nat
nextFieldOffset f = alignUp (f.offset + f.size) f.alignment

||| A struct layout is a list of fields, a total size and an alignment, with
||| an erased proof that the alignment divides the total size.
public export
record StructLayout where
  constructor MkStructLayout
  {n : Nat}
  fields : Vect n Field
  totalSize : Nat
  alignment : Nat
  {auto 0 aligned : Divides alignment totalSize}

||| Calculate a struct size from the fields, rounded up to the alignment.
||| For two or more fields this is the end of the last field (rounded to that
||| field's alignment) plus the size of the second field, so it can be larger
||| than the struct needs.
public export
calcStructSize : Vect n Field -> Nat -> Nat
calcStructSize [] align = 0
calcStructSize (f :: fs) align =
  let lastOffset = foldl (\acc, field => nextFieldOffset field) f.offset fs
      lastSize = foldr (\field, _ => field.size) f.size fs
   in alignUp (lastOffset + lastSize) align

||| Proof that all fields in a struct are correctly aligned
public export
data FieldsAligned : Vect n Field -> Type where
  NoFields : FieldsAligned []
  ConsField :
    (f : Field) ->
    (rest : Vect n Field) ->
    (0 prf : Divides f.alignment f.offset) ->
    FieldsAligned rest ->
    FieldsAligned (f :: rest)

||| Build a layout from fields and an alignment. Returns Left if the alignment
||| is zero, if it does not divide the computed size, or if that size is less
||| than the sum of the field sizes. Field offsets are not checked.
public export
verifyLayout : {k : Nat} -> (fields : Vect k Field) -> (align : Nat) -> Either String StructLayout
verifyLayout fields 0 = Left "Invalid struct alignment"
verifyLayout fields align =
  case decSo (calcStructSize fields align >= sum (map (\f => f.size) fields)) of
    No _ => Left "Invalid struct size"
    Yes _ =>
      case decEq (calcStructSize fields align)
                 ((calcStructSize fields align `div` align) * align) of
        Yes prf => Right (MkStructLayout fields (calcStructSize fields align) align
                            {aligned = MkDivides (calcStructSize fields align `div` align) prf})
        No _ => Left "Struct size is not a multiple of its alignment"

--------------------------------------------------------------------------------
-- Nim Object Layout Rules
--------------------------------------------------------------------------------

||| Nim object layout mode, determined by pragmas
public export
data NimLayoutMode
  = NimDefault       -- Nim may reorder fields for efficiency
  | NimExportC       -- C-compatible layout (declaration order + padding)
  | NimPacked        -- No padding, declaration order
  | NimBitfield      -- Bit-level packing (via bitfields pragma)

||| Calculate field size in bytes from NimTypeKind
public export
nimFieldSize : Platform -> NimTypeKind -> Nat
nimFieldSize _ NimInt     = 8  -- Nim int is pointer-sized (64-bit on 64-bit)
nimFieldSize _ NimUint    = 8
nimFieldSize _ NimFloat   = 8  -- float64 by default
nimFieldSize _ NimBool    = 1
nimFieldSize _ NimChar    = 1
nimFieldSize p NimString  = ptrSize p `div` 8  -- pointer to string object
nimFieldSize p NimCString = ptrSize p `div` 8  -- raw char*
nimFieldSize p NimPtr     = ptrSize p `div` 8
nimFieldSize p NimRef     = ptrSize p `div` 8
nimFieldSize p NimArray   = 0  -- depends on N and T (computed elsewhere)
nimFieldSize p NimSeq     = ptrSize p `div` 8  -- pointer to seq data
nimFieldSize p NimObject  = 0  -- depends on fields (computed elsewhere)
nimFieldSize _ NimEnum    = 4  -- default enum size is int32
nimFieldSize p NimProc    = ptrSize p `div` 8  -- function pointer
nimFieldSize _ NimDistinct = 0 -- same as underlying type

||| Calculate field alignment from NimTypeKind
public export
nimFieldAlign : Platform -> NimTypeKind -> Nat
nimFieldAlign p ty = min (nimFieldSize p ty) (ptrSize p `div` 8)

||| Convert a NimObject to a StructLayout using exportc rules
||| (C-compatible: declaration order, natural alignment, trailing padding)
public export
nimObjectToLayout : Platform -> NimObject -> Either String StructLayout
nimObjectToLayout p obj =
  let fields = computeFields p 0 obj.fields
   in verifyLayout (fromList fields) (maxAlign p obj.fields)
  where
    computeFields : Platform -> Nat -> List NimField -> List Field
    computeFields _ _ [] = []
    computeFields p offset (f :: fs) =
      let align = case f.alignOverride of
                    Just a  => a
                    Nothing => if obj.isPacked then 1 else nimFieldAlign p f.fieldType
          padded = if obj.isPacked then offset else alignUp offset align
          size = f.bitWidth `div` 8
          field = MkField f.fieldName padded size align
       in field :: computeFields p (padded + size) fs

    maxAlign : Platform -> List NimField -> Nat
    maxAlign p [] = 1
    maxAlign p (f :: fs) =
      let a = case f.alignOverride of
                Just x  => x
                Nothing => nimFieldAlign p f.fieldType
       in max a (maxAlign p fs)

--------------------------------------------------------------------------------
-- C ABI Compatibility
--------------------------------------------------------------------------------

||| Predicate: every field of the struct is aligned
public export
data CABICompliant : StructLayout -> Type where
  CABIOk : (l : StructLayout) ->
           (0 prf : FieldsAligned l.fields) ->
           CABICompliant l

--------------------------------------------------------------------------------
-- Nim-Specific Layout Examples
--------------------------------------------------------------------------------

||| Example: Nim object exported as "nimiser_buffer"
||| type NimBuffer {.exportc: "nimiser_buffer", packed.} = object
|||   data: ptr uint8
|||   len: uint32
|||   cap: uint32
||| The layout below records alignment 8 although the Nim text says packed.
public export
nimBufferLayout : StructLayout
nimBufferLayout =
  MkStructLayout
    [ MkField "data" 0 8 8     -- ptr uint8 at offset 0
    , MkField "len"  8 4 4     -- uint32 at offset 8
    , MkField "cap" 12 4 4     -- uint32 at offset 12
    ]
    16  -- Total size: 16 bytes
    8   -- Alignment: 8 bytes (pointer)
    {aligned = MkDivides 2 Refl}

||| Example: Nim object with default alignment
||| type NimResult {.exportc: "nimiser_result".} = object
|||   code: int32
|||   padding: array[4, uint8]  (implicit)
|||   message: cstring
public export
nimResultLayout : StructLayout
nimResultLayout =
  MkStructLayout
    [ MkField "code"    0 4 4   -- int32 at offset 0
    , MkField "message" 8 8 8   -- cstring at offset 8 (4 bytes padding)
    ]
    16  -- Total size: 16 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 2 Refl}

||| Every buffer field offset is a multiple of the field's alignment
export
nimBufferLayoutValid : CABICompliant Abi.Layout.nimBufferLayout
nimBufferLayoutValid = CABIOk Abi.Layout.nimBufferLayout (
  ConsField (MkField "data" 0 8 8) _ (MkDivides 0 Refl) (
  ConsField (MkField "len" 8 4 4) _ (MkDivides 2 Refl) (
  ConsField (MkField "cap" 12 4 4) _ (MkDivides 3 Refl) (
  NoFields))))

||| Every result field offset is a multiple of the field's alignment
export
nimResultLayoutValid : CABICompliant Abi.Layout.nimResultLayout
nimResultLayoutValid = CABIOk Abi.Layout.nimResultLayout (
  ConsField (MkField "code" 0 4 4) _ (MkDivides 0 Refl) (
  ConsField (MkField "message" 8 8 8) _ (MkDivides 1 Refl) (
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

||| Every buffer field ends within the struct
export
nimBufferInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.nimBufferLayout.totalSize))
      Abi.Layout.nimBufferLayout.fields
nimBufferInBounds = [Oh, Oh, Oh]

||| Every result field ends within the struct
export
nimResultInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.nimResultLayout.totalSize))
      Abi.Layout.nimResultLayout.fields
nimResultInBounds = [Oh, Oh]
