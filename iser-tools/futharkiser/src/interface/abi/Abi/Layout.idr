-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Futharkiser
|||
||| Describes memory layouts for GPU buffers and the C-compatible buffer
||| descriptor struct used in the Futhark FFI.
|||
||| For the one fixed struct layout (the GPU buffer descriptor) it proves that
||| every field offset is a multiple of the field's alignment and that every
||| field ends within the struct. Nothing is proved about the computed GPU
||| buffer layouts.
|||
||| @see https://futhark-lang.org/blog.html for Futhark memory model details
||| @see https://en.wikipedia.org/wiki/Data_structure_alignment

module Abi.Layout

import Abi.Types
import Data.Nat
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

||| Calculate padding needed for alignment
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
-- GPU Buffer Layout
--------------------------------------------------------------------------------

||| Layout descriptor for a GPU buffer.
||| Captures the relationship between logical array shape and physical memory layout.
public export
record GPUBufferLayout where
  constructor MkGPUBufferLayout
  ||| Number of dimensions (rank)
  rank : Nat
  ||| Size in bytes of each element
  elementBytes : Nat
  ||| Total number of elements (product of dimensions)
  numElements : Nat
  ||| Total allocated bytes (may include padding for alignment)
  allocatedBytes : Nat
  ||| Alignment requirement in bytes (typically 128 or 256 for GPU)
  alignment : Nat

||| Compute the GPU buffer layout from an ArrayShape and element size.
||| GPU buffers typically require 128-byte or 256-byte alignment.
public export
gpuBufferLayout : ArrayShape rank -> (elemBytes : Nat) -> (gpuAlignment : Nat) -> GPUBufferLayout
gpuBufferLayout shape elemBytes gpuAlign =
  let numElems = totalElements shape
      rawBytes = numElems * elemBytes
      aligned  = alignUp rawBytes gpuAlign
  in MkGPUBufferLayout (length shape.dims) elemBytes numElems aligned gpuAlign

||| Evidence that the allocated bytes are sufficient for all elements
public export
data LayoutSufficient : GPUBufferLayout -> Type where
  IsSufficient : {layout : GPUBufferLayout} ->
                 So (layout.allocatedBytes >= layout.numElements * layout.elementBytes) ->
                 LayoutSufficient layout

||| Evidence that a layout respects its alignment requirement
public export
data LayoutAligned : GPUBufferLayout -> Type where
  IsAligned : {layout : GPUBufferLayout} ->
              Divides layout.alignment layout.allocatedBytes ->
              LayoutAligned layout

||| Compute a GPU buffer layout from an ArrayShape and Futhark element type, and
||| test at run time that the allocation is at least elements times element size.
||| The alignment of the result is not tested.
public export
verifyGPULayout : ArrayShape rank -> FutharkType -> (gpuAlignment : Nat) ->
                  Either String GPUBufferLayout
verifyGPULayout shape elemType gpuAlign =
  let layout = gpuBufferLayout shape (futharkTypeSize elemType) gpuAlign
  in if layout.allocatedBytes >= layout.numElements * layout.elementBytes
       then Right layout
       else Left "Buffer layout verification failed: insufficient allocation"

--------------------------------------------------------------------------------
-- Struct Field Layout (for FFI bridge structs)
--------------------------------------------------------------------------------

||| A field in a C-compatible struct with its offset and size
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

||| Evidence that every field offset is a multiple of the field's alignment
public export
data FieldsAligned : Vect n Field -> Type where
  NoFields : FieldsAligned []
  ConsField :
    (f : Field) ->
    (rest : Vect n Field) ->
    (0 prf : Divides f.alignment f.offset) ->
    FieldsAligned rest ->
    FieldsAligned (f :: rest)

--------------------------------------------------------------------------------
-- Futhark Context Layout (opaque struct passed through FFI)
--------------------------------------------------------------------------------

||| Alignment assumed for the Futhark runtime context struct, which is the
||| opaque handle returned by futhark_context_new(). Its fields are internal to
||| Futhark and are not defined here.
public export
futharkContextAlignment : Nat
futharkContextAlignment = 8  -- Pointer-aligned

||| Layout of a Futhark opaque array handle.
||| Futhark generates one of these per entry-point array parameter.
public export
record FutharkArrayHandle where
  constructor MkFutharkArrayHandle
  ||| Rank of the array this handle represents
  rank : Nat
  ||| Element type
  elemType : FutharkType
  ||| Memory space where the array data resides
  space : MemorySpace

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
-- GPU Buffer Descriptor (FFI struct)
--------------------------------------------------------------------------------

||| C-compatible struct layout for a GPU buffer descriptor passed through FFI.
||| The Zig FFI layer declares the matching `GPUBufferDescriptor` extern struct.
public export
gpuBufferDescriptorLayout : StructLayout
gpuBufferDescriptorLayout =
  MkStructLayout
    [ MkField "data_ptr"      0  8 8   -- Pointer to GPU buffer data
    , MkField "num_elements"   8  8 8   -- Number of elements
    , MkField "element_bytes" 16  4 4   -- Size per element
    , MkField "rank"          20  4 4   -- Number of dimensions
    , MkField "space"         24  4 4   -- MemorySpace enum value
    , MkField "padding"       28  4 4   -- Padding for 8-byte alignment
    ]
    32  -- Total size: 32 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 4 Refl}

||| Every GPU buffer descriptor field is aligned
export
gpuBufferDescriptorCABI : CABICompliant Abi.Layout.gpuBufferDescriptorLayout
gpuBufferDescriptorCABI =
  CABIOk Abi.Layout.gpuBufferDescriptorLayout (
    ConsField (MkField "data_ptr" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "num_elements" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "element_bytes" 16 4 4) _ (MkDivides 4 Refl) (
    ConsField (MkField "rank" 20 4 4) _ (MkDivides 5 Refl) (
    ConsField (MkField "space" 24 4 4) _ (MkDivides 6 Refl) (
    ConsField (MkField "padding" 28 4 4) _ (MkDivides 7 Refl) (
    NoFields)))))))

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

||| Every GPU buffer descriptor field ends within the struct
export
gpuBufferDescriptorInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.gpuBufferDescriptorLayout.totalSize))
      Abi.Layout.gpuBufferDescriptorLayout.fields
gpuBufferDescriptorInBounds = [Oh, Oh, Oh, Oh, Oh, Oh]
