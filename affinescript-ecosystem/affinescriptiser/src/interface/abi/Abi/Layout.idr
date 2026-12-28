-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
--
||| WASM Memory Layouts for Affinescriptiser
|||
||| This module describes WASM linear memory regions, a slot layout for tracked
||| resources and a table of such slots. WASM uses 32-bit addresses and a flat
||| linear memory model. The one concrete struct layout is `trackedFDLayout`.
||| Nothing here is compared with the Zig code, which declares no such struct.
|||
||| @see https://webassembly.github.io/spec/core/syntax/types.html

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
-- WASM Linear Memory Layout
--------------------------------------------------------------------------------

||| WASM page size: 64KiB (65536 bytes)
public export
wasmPageSize : Nat
wasmPageSize = 65536

||| Maximum WASM linear memory: 4GiB (65536 pages)
public export
wasmMaxPages : Nat
wasmMaxPages = 65536

||| Maximum WASM linear memory in bytes
public export
wasmMaxMemory : Nat
wasmMaxMemory = wasmPageSize * wasmMaxPages

||| A region in WASM linear memory
public export
record WASMRegion where
  constructor MkWASMRegion
  ||| Byte offset from start of linear memory
  offset : Nat
  ||| Size in bytes
  size : Nat
  ||| Required alignment
  alignment : Nat

||| Evidence that a WASM region fits within a memory of the given size
public export
data RegionInBounds : WASMRegion -> Nat -> Type where
  InBounds : (r : WASMRegion) -> (memSize : Nat) -> {auto 0 ok : So (r.offset + r.size <= memSize)} -> RegionInBounds r memSize

||| Evidence that two WASM regions do not overlap
public export
data NonOverlapping : WASMRegion -> WASMRegion -> Type where
  DisjointBefore : (a : WASMRegion) -> (b : WASMRegion) -> {auto 0 ok : So (a.offset + a.size <= b.offset)} -> NonOverlapping a b
  DisjointAfter  : (a : WASMRegion) -> (b : WASMRegion) -> {auto 0 ok : So (b.offset + b.size <= a.offset)} -> NonOverlapping a b

--------------------------------------------------------------------------------
-- Resource Memory Layout
--------------------------------------------------------------------------------

||| Size in bytes of one tracked resource slot:
||| - 4 bytes: resource kind tag (Bits32)
||| - 4 bytes: linearity tag (Bits32)
||| - 4 bytes: ownership state (Bits32)
||| - 4 bytes: padding (alignment to 8 bytes)
||| - 4/8 bytes: raw handle (Bits32 on WASM, Bits64 on native)
public export
resourceLayoutSize : Platform -> Nat
resourceLayoutSize WASM = 20  -- 4+4+4+4+4 = 20 bytes (handle is 32-bit on WASM)
resourceLayoutSize _    = 24  -- 4+4+4+4+8 = 24 bytes (handle is 64-bit on native)

||| Alignment requirement for resource layout
public export
resourceLayoutAlign : Platform -> Nat
resourceLayoutAlign WASM = 4  -- WASM native alignment
resourceLayoutAlign _    = 8  -- 64-bit native alignment

||| WASM resource region given a base offset
public export
resourceRegion : Platform -> Nat -> WASMRegion
resourceRegion p baseOffset =
  MkWASMRegion
    (alignUp baseOffset (resourceLayoutAlign p))
    (resourceLayoutSize p)
    (resourceLayoutAlign p)

--------------------------------------------------------------------------------
-- Struct Field Layout (for user types passed through FFI)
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
-- WASM-Specific Layout Predicates
--------------------------------------------------------------------------------

||| Evidence that a struct layout fits within a single WASM page
public export
data FitsInPage : StructLayout -> Type where
  PageFit : (layout : StructLayout) -> {auto 0 ok : So (layout.totalSize <= Abi.Layout.wasmPageSize)} -> FitsInPage layout

||| A resource table in WASM linear memory: a contiguous array of resource
||| slots starting at a base offset
public export
record ResourceTable where
  constructor MkResourceTable
  ||| Base offset in WASM linear memory
  baseOffset : Nat
  ||| Maximum number of tracked resources
  capacity : Nat
  ||| Platform (determines slot size)
  platform : Platform

||| Total size of a resource table in bytes
public export
tableSize : ResourceTable -> Nat
tableSize t = t.capacity * resourceLayoutSize t.platform

||| Evidence that a resource table fits in WASM linear memory (the bound is
||| `wasmPageSize * wasmMaxPages`, that is `wasmMaxMemory`). It is compared as
||| Integer: multiplying out the Nat exhausts the type checker.
public export
data TableInBounds : ResourceTable -> Type where
  TableOk : (t : ResourceTable) -> {auto 0 ok : So (natToInteger (t.baseOffset + tableSize t) <= natToInteger Abi.Layout.wasmPageSize * natToInteger Abi.Layout.wasmMaxPages)} -> TableInBounds t

||| Get the WASM region for the nth resource in a table.
||| Note: the `t` in the bound `index < capacity t` is a separate implicit
||| table, not the table passed as the first argument, so the bound does not
||| limit the index for that argument.
public export
slotRegion : ResourceTable -> (index : Nat) -> {auto 0 ok : So (index < capacity t)} -> WASMRegion
slotRegion table index =
  let slotSize = resourceLayoutSize table.platform
      slotOffset = table.baseOffset + (index * slotSize)
   in MkWASMRegion slotOffset slotSize (resourceLayoutAlign table.platform)

--------------------------------------------------------------------------------
-- C ABI Compatibility
--------------------------------------------------------------------------------

||| Predicate: every field of the struct is aligned
public export
data CABICompliant : StructLayout -> Type where
  CABIOk :
    (layout : StructLayout) ->
    (0 prf : FieldsAligned layout.fields) ->
    CABICompliant layout

--------------------------------------------------------------------------------
-- Example: Tracked File Descriptor Layout
--------------------------------------------------------------------------------

||| Layout of a tracked file descriptor in WASM linear memory
||| Fields: kind (4B) + linearity (4B) + ownership (4B) + padding (4B) + fd (4B)
public export
trackedFDLayout : StructLayout
trackedFDLayout =
  MkStructLayout
    [ MkField "kind"      0  4 4   -- ResourceKind tag at offset 0
    , MkField "linearity" 4  4 4   -- Linearity tag at offset 4
    , MkField "ownership" 8  4 4   -- Ownership state at offset 8
    , MkField "padding"   12 4 4   -- Alignment padding
    , MkField "fd"        16 4 4   -- File descriptor (Bits32 on WASM)
    ]
    20   -- Total size: 20 bytes
    4    -- Alignment: 4 bytes (WASM native)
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

||| Every field of `trackedFDLayout` ends within the struct
export
trackedFDLayoutInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.trackedFDLayout.totalSize))
      Abi.Layout.trackedFDLayout.fields
trackedFDLayoutInBounds = [Oh, Oh, Oh, Oh, Oh]
