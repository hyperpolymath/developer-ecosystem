-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
--
||| Memory Layouts for Oblibeniser
|||
||| This module describes memory layouts for the C-compatible structs of the
||| reversible computing pipeline: AuditEntry, StateSnapshot and UndoStack.
|||
||| For these three layouts it proves that the alignment divides the total
||| size, that every field offset is a multiple of the field's alignment and
||| that every field ends within the struct. It does not compare them with the
||| structs the Zig compiler produces.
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
-- AuditEntry Layout (oblibeniser-specific)
--------------------------------------------------------------------------------

||| AuditEntry C-ABI layout:
|||   sequenceNo : Bits64 @ offset 0  (8 bytes)
|||   timestamp  : Bits64 @ offset 8  (8 bytes)
|||   prevHash   : Bits64 @ offset 16 (8 bytes)
|||   entryHash  : Bits64 @ offset 24 (8 bytes)
|||   operationId: Bits64 @ offset 32 (8 bytes)
|||   actorPtr   : Bits64 @ offset 40 (8 bytes)
|||   authHash   : Bits64 @ offset 48 (8 bytes)
|||   isForward  : Bits32 @ offset 56 (4 bytes)
|||   _padding   :        @ offset 60 (4 bytes)
|||   Total: 64 bytes, alignment: 8
public export
auditEntryLayout : StructLayout
auditEntryLayout =
  MkStructLayout
    [ MkField "sequenceNo"  0  8 8
    , MkField "timestamp"   8  8 8
    , MkField "prevHash"   16  8 8
    , MkField "entryHash"  24  8 8
    , MkField "operationId" 32  8 8
    , MkField "actorPtr"   40  8 8
    , MkField "authHash"   48  8 8
    , MkField "isForward"  56  4 4
    ]
    64  -- Total size: 64 bytes (with 4 bytes trailing padding)
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 8 Refl}

||| Proof that every AuditEntry field is aligned
export
auditEntryLayoutValid : CABICompliant Abi.Layout.auditEntryLayout
auditEntryLayoutValid =
  CABIOk Abi.Layout.auditEntryLayout (
    ConsField (MkField "sequenceNo" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "timestamp" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "prevHash" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "entryHash" 24 8 8) _ (MkDivides 3 Refl) (
    ConsField (MkField "operationId" 32 8 8) _ (MkDivides 4 Refl) (
    ConsField (MkField "actorPtr" 40 8 8) _ (MkDivides 5 Refl) (
    ConsField (MkField "authHash" 48 8 8) _ (MkDivides 6 Refl) (
    ConsField (MkField "isForward" 56 4 4) _ (MkDivides 14 Refl) (
    NoFields)))))))))

--------------------------------------------------------------------------------
-- StateSnapshot Layout (oblibeniser-specific)
--------------------------------------------------------------------------------

||| StateSnapshot C-ABI layout:
|||   snapshotId : Bits64 @ offset 0  (8 bytes)
|||   timestamp  : Bits64 @ offset 8  (8 bytes)
|||   stateHash  : Bits64 @ offset 16 (8 bytes)
|||   stateSize  : Bits32 @ offset 24 (4 bytes)
|||   _padding   :        @ offset 28 (4 bytes)
|||   statePtr   : Bits64 @ offset 32 (8 bytes)
|||   Total: 40 bytes, alignment: 8
public export
stateSnapshotLayout : StructLayout
stateSnapshotLayout =
  MkStructLayout
    [ MkField "snapshotId"  0  8 8
    , MkField "timestamp"   8  8 8
    , MkField "stateHash"  16  8 8
    , MkField "stateSize"  24  4 4
    , MkField "statePtr"   32  8 8
    ]
    40  -- Total size: 40 bytes (with 4 bytes internal padding after stateSize)
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 5 Refl}

||| Proof that every StateSnapshot field is aligned
export
stateSnapshotLayoutValid : CABICompliant Abi.Layout.stateSnapshotLayout
stateSnapshotLayoutValid =
  CABIOk Abi.Layout.stateSnapshotLayout (
    ConsField (MkField "snapshotId" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "timestamp" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "stateHash" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "stateSize" 24 4 4) _ (MkDivides 6 Refl) (
    ConsField (MkField "statePtr" 32 8 8) _ (MkDivides 4 Refl) (
    NoFields))))))

--------------------------------------------------------------------------------
-- UndoStack Layout (oblibeniser-specific)
--------------------------------------------------------------------------------

||| UndoStack C-ABI layout:
|||   stackPtr : Bits64 @ offset 0  (8 bytes)
|||   depth    : Bits32 @ offset 8  (4 bytes)
|||   maxDepth : Bits32 @ offset 12 (4 bytes)
|||   topHash  : Bits64 @ offset 16 (8 bytes)
|||   Total: 24 bytes, alignment: 8
public export
undoStackLayout : StructLayout
undoStackLayout =
  MkStructLayout
    [ MkField "stackPtr"  0  8 8
    , MkField "depth"     8  4 4
    , MkField "maxDepth" 12  4 4
    , MkField "topHash"  16  8 8
    ]
    24  -- Total size: 24 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 3 Refl}

||| Proof that every UndoStack field is aligned
export
undoStackLayoutValid : CABICompliant Abi.Layout.undoStackLayout
undoStackLayoutValid =
  CABIOk Abi.Layout.undoStackLayout (
    ConsField (MkField "stackPtr" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "depth" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "maxDepth" 12 4 4) _ (MkDivides 3 Refl) (
    ConsField (MkField "topHash" 16 8 8) _ (MkDivides 2 Refl) (
    NoFields)))))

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

||| Every AuditEntry field ends within the struct
export
auditEntryInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.auditEntryLayout.totalSize))
      Abi.Layout.auditEntryLayout.fields
auditEntryInBounds = [Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh]

||| Every StateSnapshot field ends within the struct
export
stateSnapshotInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.stateSnapshotLayout.totalSize))
      Abi.Layout.stateSnapshotLayout.fields
stateSnapshotInBounds = [Oh, Oh, Oh, Oh, Oh]

||| Every UndoStack field ends within the struct
export
undoStackInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.undoStackLayout.totalSize))
      Abi.Layout.undoStackLayout.fields
undoStackInBounds = [Oh, Oh, Oh, Oh]
