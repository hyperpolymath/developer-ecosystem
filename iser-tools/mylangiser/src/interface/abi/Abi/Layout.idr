-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Mylangiser
|||
||| This module describes memory layouts for the C structs of the
||| progressive-disclosure layer generator.
|||
||| Key layout types:
|||   - APISurfaceDescriptor: API surface metadata
|||   - EndpointDescriptor: per-endpoint layout with complexity score
|||   - WrapperDescriptor: layout for generated layered wrapper metadata
|||
||| The offsets and sizes are for 64-bit pointers. For the API surface
||| descriptor it proves that every field offset is a multiple of the field's
||| alignment; for all three layouts it proves that every field ends within the
||| struct. Nothing here checks them against the Zig declarations.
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

||| A struct layout: its fields, total size and alignment, with an erased proof
||| that the alignment divides the total size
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
data FieldsAligned : Vect n Field -> Type where
  NoFields : FieldsAligned []
  ConsField :
    (f : Field) ->
    (rest : Vect n Field) ->
    (0 prf : Divides f.alignment f.offset) ->
    FieldsAligned rest ->
    FieldsAligned (f :: rest)

||| Predicate: every field offset of the struct is aligned
public export
data CABICompliant : StructLayout -> Type where
  CABIOk : (l : StructLayout) ->
           (0 prf : FieldsAligned l.fields) ->
           CABICompliant l

--------------------------------------------------------------------------------
-- API Surface Descriptor Layout
--------------------------------------------------------------------------------

||| Memory layout for API surface metadata. The Zig side declares a matching
||| extern struct, APISurfaceDescriptor; no binding in Abi.Foreign passes it.
|||
||| Fields:
|||   endpointCount : u32  -- number of endpoints in the API
|||   totalParams   : u32  -- sum of all parameters across endpoints
|||   maxTypeDepth  : u32  -- deepest type nesting encountered
|||   maxErrorCodes : u32  -- largest error surface among endpoints
|||   reserved      : u64  -- padding for future fields
public export
apiSurfaceLayout : StructLayout
apiSurfaceLayout =
  MkStructLayout
    [ MkField "endpointCount" 0  4 4   -- u32 at offset 0
    , MkField "totalParams"   4  4 4   -- u32 at offset 4
    , MkField "maxTypeDepth"  8  4 4   -- u32 at offset 8
    , MkField "maxErrorCodes" 12 4 4   -- u32 at offset 12
    , MkField "reserved"      16 8 8   -- u64 at offset 16 (for future use)
    ]
    24  -- Total size: 24 bytes
    8   -- Alignment: 8 bytes (due to u64 field)
    {aligned = MkDivides 3 Refl}

||| Every field offset of the API surface descriptor is aligned
export
apiSurfaceLayoutValid : CABICompliant Abi.Layout.apiSurfaceLayout
apiSurfaceLayoutValid = CABIOk Abi.Layout.apiSurfaceLayout (
  ConsField (MkField "endpointCount" 0 4 4) _ (MkDivides 0 Refl) (
  ConsField (MkField "totalParams" 4 4 4) _ (MkDivides 1 Refl) (
  ConsField (MkField "maxTypeDepth" 8 4 4) _ (MkDivides 2 Refl) (
  ConsField (MkField "maxErrorCodes" 12 4 4) _ (MkDivides 3 Refl) (
  ConsField (MkField "reserved" 16 8 8) _ (MkDivides 2 Refl) (
  NoFields))))))

--------------------------------------------------------------------------------
-- Endpoint Descriptor Layout
--------------------------------------------------------------------------------

||| Memory layout for a single endpoint's analysis result.
|||
||| Fields:
|||   namePtr       : ptr  -- pointer to endpoint name string
|||   nameLen       : u32  -- length of name string
|||   requiredParams: u32  -- number of required parameters
|||   optionalParams: u32  -- number of optional parameters
|||   typeDepth     : u32  -- type nesting depth
|||   errorSurface  : u32  -- number of distinct error codes
|||   complexityScore: u32 -- computed cognitive-load score (0-100)
|||   disclosureLevel: u32 -- assigned tier (0=beginner, 1=intermediate, 2=expert)
|||   padding       : u32  -- alignment padding
public export
endpointDescriptorLayout : StructLayout
endpointDescriptorLayout =
  MkStructLayout
    [ MkField "namePtr"         0  8 8   -- pointer at offset 0
    , MkField "nameLen"         8  4 4   -- u32 at offset 8
    , MkField "requiredParams"  12 4 4   -- u32 at offset 12
    , MkField "optionalParams"  16 4 4   -- u32 at offset 16
    , MkField "typeDepth"       20 4 4   -- u32 at offset 20
    , MkField "errorSurface"    24 4 4   -- u32 at offset 24
    , MkField "complexityScore" 28 4 4   -- u32 at offset 28
    , MkField "disclosureLevel" 32 4 4   -- u32 at offset 32
    , MkField "padding"         36 4 4   -- alignment padding
    ]
    40  -- Total size: 40 bytes
    8   -- Alignment: 8 bytes (due to pointer field)
    {aligned = MkDivides 5 Refl}

--------------------------------------------------------------------------------
-- Wrapper Descriptor Layout
--------------------------------------------------------------------------------

||| Memory layout for a generated layered wrapper's metadata.
|||
||| Fields:
|||   endpointNamePtr   : ptr  -- pointer to endpoint name
|||   endpointNameLen   : u32  -- name string length
|||   complexityScore   : u32  -- score 0-100
|||   beginnerParams    : u32  -- params visible at @beginner
|||   intermediateParams: u32  -- params visible at @intermediate
|||   expertParams      : u32  -- params visible at @expert (= total)
|||   defaultCount      : u32  -- number of smart defaults applied
|||   flags             : u32  -- bitfield (bit 0: has_error_simplification)
|||   padding           : u32  -- alignment padding
public export
wrapperDescriptorLayout : StructLayout
wrapperDescriptorLayout =
  MkStructLayout
    [ MkField "endpointNamePtr"    0  8 8   -- pointer
    , MkField "endpointNameLen"    8  4 4   -- u32
    , MkField "complexityScore"    12 4 4   -- u32
    , MkField "beginnerParams"     16 4 4   -- u32
    , MkField "intermediateParams" 20 4 4   -- u32
    , MkField "expertParams"       24 4 4   -- u32
    , MkField "defaultCount"       28 4 4   -- u32
    , MkField "flags"              32 4 4   -- u32 bitfield
    , MkField "padding"            36 4 4   -- alignment padding
    ]
    40  -- Total size: 40 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 5 Refl}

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

||| Every API surface descriptor field ends within the struct
export
apiSurfaceInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.apiSurfaceLayout.totalSize))
      Abi.Layout.apiSurfaceLayout.fields
apiSurfaceInBounds = [Oh, Oh, Oh, Oh, Oh]

||| Every endpoint descriptor field ends within the struct
export
endpointDescriptorInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.endpointDescriptorLayout.totalSize))
      Abi.Layout.endpointDescriptorLayout.fields
endpointDescriptorInBounds = [Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh]

||| Every wrapper descriptor field ends within the struct
export
wrapperDescriptorInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.wrapperDescriptorLayout.totalSize))
      Abi.Layout.wrapperDescriptorLayout.fields
wrapperDescriptorInBounds = [Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh]
