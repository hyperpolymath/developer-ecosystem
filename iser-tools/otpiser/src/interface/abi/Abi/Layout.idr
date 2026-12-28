-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for OTP Supervision Tree Nodes
|||
||| This module describes memory layouts for C-compatible structures meant to
||| carry supervision trees across the FFI boundary.
|||
||| For the supervisor node and child spec layouts it proves that every field
||| offset is a multiple of the field's alignment. For those two and the
||| GenServer callback layout it proves that every field ends within the struct.
||| The Zig side declares none of these structs, so agreement with it is not
||| checked.
|||
||| @see Abi.Types for the core OTP type definitions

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

||| A struct layout: fields, total size and alignment, with a witness that the
||| alignment divides the total size
public export
record StructLayout where
  constructor MkStructLayout
  {n : Nat}
  fields : Vect n Field
  totalSize : Nat
  alignment : Nat
  {auto 0 aligned : Divides alignment totalSize}

--------------------------------------------------------------------------------
-- Supervision Tree Node Layout
--------------------------------------------------------------------------------

||| Layout of a serialised SupervisorNode for FFI transport.
|||
||| Memory layout:
|||   offset 0:  nodeType    (u32)  — 0 = supervisor, 1 = worker
|||   offset 4:  strategy    (u32)  — SupervisorStrategy enum
|||   offset 8:  maxRestarts (u32)  — restart intensity count
|||   offset 12: maxSeconds  (u32)  — restart intensity window
|||   offset 16: childCount  (u32)  — number of direct children
|||   offset 20: nameLen     (u32)  — length of name string (bytes)
|||   offset 24: namePtr     (u64)  — pointer to name string (8-byte aligned)
|||   Total: 32 bytes, alignment: 8 bytes
public export
supervisorNodeLayout : StructLayout
supervisorNodeLayout =
  MkStructLayout
    [ MkField "nodeType"    0  4 4   -- Bits32 at offset 0
    , MkField "strategy"    4  4 4   -- Bits32 at offset 4
    , MkField "maxRestarts" 8  4 4   -- Bits32 at offset 8
    , MkField "maxSeconds"  12 4 4   -- Bits32 at offset 12
    , MkField "childCount"  16 4 4   -- Bits32 at offset 16
    , MkField "nameLen"     20 4 4   -- Bits32 at offset 20
    , MkField "namePtr"     24 8 8   -- Bits64 at offset 24 (8-byte aligned)
    ]
    32  -- Total size: 32 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 4 Refl}

||| Layout of a serialised ChildSpec for FFI transport.
|||
||| Memory layout:
|||   offset 0:  childIdLen   (u32) — length of child ID string
|||   offset 4:  restartType  (u32) — ChildRestartType enum
|||   offset 8:  shutdownMs   (u32) — shutdown timeout (0xFFFFFFFF = infinity)
|||   offset 12: childType    (u32) — 0 = worker, 1 = supervisor
|||   offset 16: childIdPtr   (u64) — pointer to child ID string
|||   offset 24: modulePtr    (u64) — pointer to start module name
|||   Total: 32 bytes, alignment: 8 bytes
public export
childSpecLayout : StructLayout
childSpecLayout =
  MkStructLayout
    [ MkField "childIdLen"  0  4 4   -- Bits32 at offset 0
    , MkField "restartType" 4  4 4   -- Bits32 at offset 4
    , MkField "shutdownMs"  8  4 4   -- Bits32 at offset 8
    , MkField "childType"   12 4 4   -- Bits32 at offset 12
    , MkField "childIdPtr"  16 8 8   -- Bits64 at offset 16 (8-byte aligned)
    , MkField "modulePtr"   24 8 8   -- Bits64 at offset 24
    ]
    32  -- Total size: 32 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 4 Refl}

||| Layout of a GenServerCallback specification for FFI transport.
|||
||| Memory layout:
|||   offset 0:  moduleNameLen  (u32)
|||   offset 4:  stateTypeLen   (u32)
|||   offset 8:  callTypeCount  (u32)
|||   offset 12: castTypeCount  (u32)
|||   offset 16: infoTypeCount  (u32)
|||   offset 20: padding        (u32) — alignment padding
|||   offset 24: moduleNamePtr  (u64)
|||   offset 32: stateTypePtr   (u64)
|||   Total: 40 bytes, alignment: 8 bytes
public export
genServerCallbackLayout : StructLayout
genServerCallbackLayout =
  MkStructLayout
    [ MkField "moduleNameLen" 0  4 4
    , MkField "stateTypeLen"  4  4 4
    , MkField "callTypeCount" 8  4 4
    , MkField "castTypeCount" 12 4 4
    , MkField "infoTypeCount" 16 4 4
    , MkField "padding"       20 4 4
    , MkField "moduleNamePtr" 24 8 8
    , MkField "stateTypePtr"  32 8 8
    ]
    40  -- Total size: 40 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 5 Refl}

--------------------------------------------------------------------------------
-- C ABI Compatibility
--------------------------------------------------------------------------------

||| Evidence that all fields in a struct are aligned
public export
data FieldsAligned : Vect n Field -> Type where
  NoFields : FieldsAligned []
  ConsField :
    (f : Field) ->
    (rest : Vect n Field) ->
    (0 prf : Divides f.alignment f.offset) ->
    FieldsAligned rest ->
    FieldsAligned (f :: rest)

||| Predicate: every field of the layout is aligned
public export
data CABICompliant : StructLayout -> Type where
  CABIOk : (l : StructLayout) ->
           (0 prf : FieldsAligned l.fields) ->
           CABICompliant l

||| Proof that every supervisor node field is aligned
export
supervisorNodeCABI : CABICompliant Abi.Layout.supervisorNodeLayout
supervisorNodeCABI =
  CABIOk Abi.Layout.supervisorNodeLayout (
    ConsField (MkField "nodeType" 0 4 4) _ (MkDivides 0 Refl) (
    ConsField (MkField "strategy" 4 4 4) _ (MkDivides 1 Refl) (
    ConsField (MkField "maxRestarts" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "maxSeconds" 12 4 4) _ (MkDivides 3 Refl) (
    ConsField (MkField "childCount" 16 4 4) _ (MkDivides 4 Refl) (
    ConsField (MkField "nameLen" 20 4 4) _ (MkDivides 5 Refl) (
    ConsField (MkField "namePtr" 24 8 8) _ (MkDivides 3 Refl) (
    NoFields))))))))

||| Proof that every child spec field is aligned
export
childSpecCABI : CABICompliant Abi.Layout.childSpecLayout
childSpecCABI =
  CABIOk Abi.Layout.childSpecLayout (
    ConsField (MkField "childIdLen" 0 4 4) _ (MkDivides 0 Refl) (
    ConsField (MkField "restartType" 4 4 4) _ (MkDivides 1 Refl) (
    ConsField (MkField "shutdownMs" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "childType" 12 4 4) _ (MkDivides 3 Refl) (
    ConsField (MkField "childIdPtr" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "modulePtr" 24 8 8) _ (MkDivides 3 Refl) (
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

||| Every supervisor node field ends within the struct
export
supervisorNodeInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.supervisorNodeLayout.totalSize))
      Abi.Layout.supervisorNodeLayout.fields
supervisorNodeInBounds = [Oh, Oh, Oh, Oh, Oh, Oh, Oh]

||| Every child spec field ends within the struct
export
childSpecInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.childSpecLayout.totalSize))
      Abi.Layout.childSpecLayout.fields
childSpecInBounds = [Oh, Oh, Oh, Oh, Oh, Oh]

||| Every GenServer callback field ends within the struct
export
genServerCallbackInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.genServerCallbackLayout.totalSize))
      Abi.Layout.genServerCallbackLayout.fields
genServerCallbackInBounds = [Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh]
