-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Ephapaxiser
|||
||| Layouts, with alignment and bounds proofs, for the resource tracking
||| struct and the consume witness struct.
|||
||| resourceTrackerLayout describes a resource handle stored alongside its
||| lifecycle state and usage count. It was written to match
||| `TrackedResource` in src/main.zig of the Zig side; nothing here checks
||| that the two agree.
|||
||| @see Abi.Types for the type definitions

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

||| A struct layout: fields, total size and alignment, with an erased proof
||| that the alignment divides the total size
public export
record StructLayout where
  constructor MkStructLayout
  {n : Nat}
  fields : Vect n Field
  totalSize : Nat
  alignment : Nat
  {auto 0 aligned : Divides alignment totalSize}

||| Proof that field offsets are correctly aligned
public export
data FieldsAligned : Vect n Field -> Type where
  NoFields : FieldsAligned []
  ConsField :
    (f : Field) ->
    (rest : Vect n Field) ->
    (0 prf : Divides f.alignment f.offset) ->
    FieldsAligned rest ->
    FieldsAligned (f :: rest)

||| Every field offset is a multiple of that field's alignment
public export
data CABICompliant : StructLayout -> Type where
  CABIOk : (l : StructLayout) ->
           (0 prf : FieldsAligned l.fields) ->
           CABICompliant l

--------------------------------------------------------------------------------
-- Resource Tracker Layout
--------------------------------------------------------------------------------

||| Layout for the ResourceTracker struct.
|||
||| Fields:
|||   handle    : Bits64  (8 bytes, offset 0)  — opaque pointer to the resource
|||   kind      : Bits32  (4 bytes, offset 8)  — ResourceKind enum discriminant
|||   lifecycle : Bits32  (4 bytes, offset 12) — ResourceLifecycle enum discriminant
|||   usage     : Bits32  (4 bytes, offset 16) — UsageCount enum discriminant
|||   _padding  : Bits32  (4 bytes, offset 20) — alignment padding
|||   Total: 24 bytes, 8-byte aligned
public export
resourceTrackerLayout : StructLayout
resourceTrackerLayout =
  MkStructLayout
    [ MkField "handle"    0  8 8   -- Bits64 at offset 0
    , MkField "kind"      8  4 4   -- Bits32 at offset 8
    , MkField "lifecycle" 12 4 4   -- Bits32 at offset 12
    , MkField "usage"     16 4 4   -- Bits32 at offset 16
    , MkField "_padding"  20 4 4   -- Alignment padding to 24
    ]
    24  -- Total size: 24 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 3 Refl}

||| Every field of the resource tracker layout is aligned
public export
resourceTrackerCABI : CABICompliant Abi.Layout.resourceTrackerLayout
resourceTrackerCABI = CABIOk Abi.Layout.resourceTrackerLayout (
  ConsField (MkField "handle" 0 8 8) _ (MkDivides 0 Refl) (
  ConsField (MkField "kind" 8 4 4) _ (MkDivides 2 Refl) (
  ConsField (MkField "lifecycle" 12 4 4) _ (MkDivides 3 Refl) (
  ConsField (MkField "usage" 16 4 4) _ (MkDivides 4 Refl) (
  ConsField (MkField "_padding" 20 4 4) _ (MkDivides 5 Refl) (
  NoFields))))))

--------------------------------------------------------------------------------
-- Linearity Proof Layout
--------------------------------------------------------------------------------

||| Layout for a C struct recording a ConsumeProof. src/main.zig of the Zig
||| side declares no matching struct.
|||
||| Fields:
|||   handle_ptr     : Bits64  (8 bytes, offset 0)  — which resource was consumed
|||   lifecycle_from : Bits32  (4 bytes, offset 8)  — InUse
|||   lifecycle_to   : Bits32  (4 bytes, offset 12) — Consumed
|||   usage_count    : Bits32  (4 bytes, offset 16) — intended to be 1
|||   _padding       : Bits32  (4 bytes, offset 20) — alignment padding
|||   Total: 24 bytes, 8-byte aligned
public export
consumeProofLayout : StructLayout
consumeProofLayout =
  MkStructLayout
    [ MkField "handle_ptr"     0  8 8
    , MkField "lifecycle_from" 8  4 4
    , MkField "lifecycle_to"   12 4 4
    , MkField "usage_count"    16 4 4
    , MkField "_padding"       20 4 4
    ]
    24
    8
    {aligned = MkDivides 3 Refl}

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

||| Every resource tracker field ends within the struct
export
resourceTrackerInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.resourceTrackerLayout.totalSize))
      Abi.Layout.resourceTrackerLayout.fields
resourceTrackerInBounds = [Oh, Oh, Oh, Oh, Oh]

||| Every consume witness field ends within the struct
export
consumeProofInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.consumeProofLayout.totalSize))
      Abi.Layout.consumeProofLayout.fields
consumeProofInBounds = [Oh, Oh, Oh, Oh, Oh]
