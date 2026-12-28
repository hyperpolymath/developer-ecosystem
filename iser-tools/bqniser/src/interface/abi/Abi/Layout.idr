-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
--
||| Memory Layout of BQN Values
|||
||| The model used here for a BQN array in memory:
|||   [ header (type tag + flags) | shape vector | data cells ]
|||
||| It has not been compared with the CBQN sources. This module states sizes
||| and alignment for that model and for the array descriptor below.
|||
||| @see https://github.com/dzaima/CBQN/blob/master/src/h.h (CBQN internals)
||| @see https://mlochbaum.github.io/BQN/implementation/vm.html

module Abi.Layout

import Abi.Types
import Data.Vect
import Data.Vect.Quantifiers
import Data.So

%default total

--------------------------------------------------------------------------------
-- BQN Array Layout
--------------------------------------------------------------------------------

||| A BQN array in memory, in this model, consists of:
||| 1. Header: type tag (u8) + flags (u8) + reserved (u16) + refcount (u32) = 8 bytes
||| 2. Shape: rank * sizeof(size_t) bytes (one extent per axis), taking size_t as 8
||| 3. Data: product(shape) * element_size bytes
|||
||| The type makes the shape length equal the rank. It does not relate
||| `elemCount` to the shape.
public export
record BQNArrayLayout (rank : Nat) where
  constructor MkBQNArrayLayout
  ||| Type tag (matches BQNType enum)
  typeTag   : Bits8
  ||| Flags (e.g., whether data is owned or a view)
  flags     : Bits8
  ||| Shape vector: one extent per axis, length = rank
  shape     : Vect rank Bits64
  ||| Element size in bytes (8 for f64, 4 for i32, 1 for u8/char)
  elemSize  : Nat
  ||| Total element count (meant to be the product of the shape extents)
  elemCount : Nat

||| Calculate the total byte size of a BQN array in memory.
||| header (8) + shape (rank * 8) + data (elemCount * elemSize)
public export
arrayByteSize : {rank : Nat} -> BQNArrayLayout rank -> Nat
arrayByteSize layout =
  let headerSize = 8
      shapeSize  = rank * 8
      dataSize   = layout.elemCount * layout.elemSize
  in headerSize + shapeSize + dataSize

||| Eight plus any number is at least eight
atLeastEight : (n : Nat) -> So (8 + n >= 8)
atLeastEight Z = Oh
atLeastEight (S _) = Oh

||| Array byte size is at least 8 (the header)
public export
arraySizeMinHeader : {rank : Nat} -> (layout : BQNArrayLayout rank) ->
                     So (arrayByteSize layout >= 8)
arraySizeMinHeader layout =
  atLeastEight (rank * 8 + layout.elemCount * layout.elemSize)

||| Calculate element count from shape (product of extents)
public export
shapeProduct : Vect n Bits64 -> Nat
shapeProduct [] = 1
shapeProduct (x :: xs) = cast x * shapeProduct xs

||| The empty shape (rank 0) has element count 1
public export
scalarHasOneElement : shapeProduct [] = 1
scalarHasOneElement = Refl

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
-- BQN Value Header Layout
--------------------------------------------------------------------------------

||| The header at the start of a heap value, in this model: the fixed-size
||| prefix before shape and data. Its fields total 8 bytes.
public export
record BQNValueHeader where
  constructor MkBQNValueHeader
  ||| Type discriminant (0=number, 1=char, 2=fn, ..., 6=array)
  typeDisc  : Bits8
  ||| Flags byte (owned, readonly, etc.)
  flagsByte : Bits8
  ||| Reserved for future use (padding to 4-byte boundary)
  reserved  : Bits16
  ||| Reference count for garbage collection
  refCount  : Bits32

--------------------------------------------------------------------------------
-- Numeric Array Layout (f64)
--------------------------------------------------------------------------------

||| Layout for a BQN numeric array (f64 elements).
public export
record NumericArrayLayout (rank : Nat) where
  constructor MkNumericArrayLayout
  header : BQNValueHeader
  shape  : Vect rank Bits64
  ||| Offset of the data (elements are contiguous f64 values)
  dataOffset : Nat

||| Calculate data offset for numeric array:
||| header (8) + shape (rank * 8)
public export
numericDataOffset : (rank : Nat) -> Nat
numericDataOffset rank = 8 + rank * 8

||| The computed data offset is a multiple of 8 for every rank
public export
numericDataAligned : (rank : Nat) -> Divides 8 (numericDataOffset rank)
numericDataAligned rank = MkDivides (1 + rank) Refl

--------------------------------------------------------------------------------
-- Struct Field Layout (generic)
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
-- CBQN BQN_value Layout
--------------------------------------------------------------------------------

||| CBQN values are passed as a BQNV, which main.zig declares as u64. This is
||| the size in bytes of a pointer on each platform.
public export
bqnValuePtrSize : (p : Platform) -> Nat
bqnValuePtrSize Linux   = 8
bqnValuePtrSize MacOS   = 8
bqnValuePtrSize Windows = 8
bqnValuePtrSize WASM    = 4
bqnValuePtrSize RISCV   = 8

||| Array descriptor: pointer to data buffer + element count, with 8-byte
||| pointer and size_t
public export
cbqnArrayDescLayout : StructLayout
cbqnArrayDescLayout =
  MkStructLayout
    [ MkField "data_ptr"    0 8 8   -- pointer to contiguous element buffer
    , MkField "elem_count"  8 8 8   -- size_t number of elements
    ]
    16  -- Total size: 16 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 2 Refl}

--------------------------------------------------------------------------------
-- C ABI Compatibility
--------------------------------------------------------------------------------

||| Predicate: all fields in a struct are at offsets their alignment divides
public export
data FieldsAligned : Vect n Field -> Type where
  NoFields : FieldsAligned []
  ConsField :
    (f : Field) ->
    (rest : Vect n Field) ->
    (0 prf : Divides f.alignment f.offset) ->
    FieldsAligned rest ->
    FieldsAligned (f :: rest)

||| Predicate: every field of the struct is aligned
public export
data CABICompliant : StructLayout -> Type where
  CABIOk : (l : StructLayout) ->
           (0 prf : FieldsAligned l.fields) ->
           CABICompliant l

||| Both fields of the array descriptor are aligned
public export
cbqnArrayDescCABI : CABICompliant Abi.Layout.cbqnArrayDescLayout
cbqnArrayDescCABI =
  CABIOk Abi.Layout.cbqnArrayDescLayout (
    ConsField (MkField "data_ptr" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "elem_count" 8 8 8) _ (MkDivides 1 Refl) (
    NoFields)))

||| Every field of the array descriptor ends within the struct
export
cbqnArrayDescInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.cbqnArrayDescLayout.totalSize))
      Abi.Layout.cbqnArrayDescLayout.fields
cbqnArrayDescInBounds = [Oh, Oh]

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
