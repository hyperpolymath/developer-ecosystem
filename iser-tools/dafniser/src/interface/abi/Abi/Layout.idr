-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Dafniser
|||
||| This module describes memory layouts (64-bit pointers) for the SpecTree and
||| its constituent records (Precondition, Postcondition, LoopInvariant,
||| GhostVariable, Lemma, VerificationResult).
|||
||| For each of these seven layouts it proves that every field offset is a
||| multiple of the field's alignment and that every field ends within the
||| struct.
|||
||| The layouts are not compared with the Zig side (src/main.zig of the FFI
||| directory). Of these records it declares only `VerificationEntry`, the
||| counterpart of the VerificationResult layout.
|||
||| @see https://en.wikipedia.org/wiki/Data_structure_alignment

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
-- Dafniser-Specific Layouts
--------------------------------------------------------------------------------

||| Layout for the Precondition record.
||| Fields: functionName (ptr), expression (ptr), description (ptr)
||| All string pointers are 8 bytes on 64-bit platforms.
public export
preconditionLayout : StructLayout
preconditionLayout =
  MkStructLayout
    [ MkField "functionName" 0  8 8   -- String pointer at offset 0
    , MkField "expression"   8  8 8   -- String pointer at offset 8
    , MkField "description"  16 8 8   -- String pointer at offset 16
    ]
    24  -- Total size: 24 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 3 Refl}

||| Layout for the Postcondition record (identical to Precondition).
public export
postconditionLayout : StructLayout
postconditionLayout =
  MkStructLayout
    [ MkField "functionName" 0  8 8
    , MkField "expression"   8  8 8
    , MkField "description"  16 8 8
    ]
    24
    8
    {aligned = MkDivides 3 Refl}

||| Layout for the LoopInvariant record.
||| Fields: functionName (ptr), loopIndex (u64), expression (ptr), description (ptr)
public export
loopInvariantLayout : StructLayout
loopInvariantLayout =
  MkStructLayout
    [ MkField "functionName" 0  8 8   -- String pointer
    , MkField "loopIndex"    8  8 8   -- Nat as u64
    , MkField "expression"   16 8 8   -- String pointer
    , MkField "description"  24 8 8   -- String pointer
    ]
    32  -- Total size: 32 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 4 Refl}

||| Layout for the GhostVariable record.
||| Fields: name (ptr), dafnyType (ptr), initialiser (ptr), scope (ptr)
public export
ghostVariableLayout : StructLayout
ghostVariableLayout =
  MkStructLayout
    [ MkField "name"         0  8 8
    , MkField "dafnyType"    8  8 8
    , MkField "initialiser"  16 8 8
    , MkField "scope"        24 8 8
    ]
    32
    8
    {aligned = MkDivides 4 Refl}

||| Layout for the Lemma record.
||| Fields: name (ptr), requires (ptr to list), ensures (ptr to list),
|||         dependencies (ptr to list), proofHint (ptr)
public export
lemmaLayout : StructLayout
lemmaLayout =
  MkStructLayout
    [ MkField "name"         0  8 8
    , MkField "requires"     8  8 8   -- Pointer to string list
    , MkField "ensures"      16 8 8   -- Pointer to string list
    , MkField "dependencies" 24 8 8   -- Pointer to string list
    , MkField "proofHint"    32 8 8
    ]
    40
    8
    {aligned = MkDivides 5 Refl}

||| Layout for the VerificationResult tagged union.
||| Tag (u32) + padding + payload (function name ptr + detail ptr/u64)
public export
verificationResultLayout : StructLayout
verificationResultLayout =
  MkStructLayout
    [ MkField "tag"          0  4 4   -- Verified=0, Counterexample=1, Timeout=2, InternalError=3
    , MkField "_pad"         4  4 4   -- Padding to align next field
    , MkField "functionName" 8  8 8   -- String pointer
    , MkField "detail"       16 8 8   -- Union: timeMs (u64) / clause ptr / message ptr
    , MkField "witness"      24 8 8   -- Only valid when tag=1 (Counterexample)
    ]
    32
    8
    {aligned = MkDivides 4 Refl}

||| Layout for the SpecTree top-level record.
||| Fields: moduleName (ptr), target (u32), functions (ptr to list),
|||         moduleGhosts (ptr to list), moduleLemmas (ptr to list)
public export
specTreeLayout : StructLayout
specTreeLayout =
  MkStructLayout
    [ MkField "moduleName"    0  8 8   -- String pointer
    , MkField "target"        8  4 4   -- DafnyTarget enum (u32)
    , MkField "_pad"          12 4 4   -- Padding
    , MkField "functions"     16 8 8   -- Pointer to FunctionSpec list
    , MkField "moduleGhosts"  24 8 8   -- Pointer to GhostVariable list
    , MkField "moduleLemmas"  32 8 8   -- Pointer to Lemma list
    ]
    40
    8
    {aligned = MkDivides 5 Refl}

--------------------------------------------------------------------------------
-- Alignment Proofs
--------------------------------------------------------------------------------

||| Every preconditionLayout field offset is a multiple of its alignment
export
preconditionCABI : CABICompliant Abi.Layout.preconditionLayout
preconditionCABI =
  CABIOk Abi.Layout.preconditionLayout (
    ConsField (MkField "functionName" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "expression" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "description" 16 8 8) _ (MkDivides 2 Refl) (
    NoFields))))

||| Every postconditionLayout field offset is a multiple of its alignment
export
postconditionCABI : CABICompliant Abi.Layout.postconditionLayout
postconditionCABI =
  CABIOk Abi.Layout.postconditionLayout (
    ConsField (MkField "functionName" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "expression" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "description" 16 8 8) _ (MkDivides 2 Refl) (
    NoFields))))

||| Every loopInvariantLayout field offset is a multiple of its alignment
export
loopInvariantCABI : CABICompliant Abi.Layout.loopInvariantLayout
loopInvariantCABI =
  CABIOk Abi.Layout.loopInvariantLayout (
    ConsField (MkField "functionName" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "loopIndex" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "expression" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "description" 24 8 8) _ (MkDivides 3 Refl) (
    NoFields)))))

||| Every ghostVariableLayout field offset is a multiple of its alignment
export
ghostVariableCABI : CABICompliant Abi.Layout.ghostVariableLayout
ghostVariableCABI =
  CABIOk Abi.Layout.ghostVariableLayout (
    ConsField (MkField "name" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "dafnyType" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "initialiser" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "scope" 24 8 8) _ (MkDivides 3 Refl) (
    NoFields)))))

||| Every lemmaLayout field offset is a multiple of its alignment
export
lemmaCABI : CABICompliant Abi.Layout.lemmaLayout
lemmaCABI =
  CABIOk Abi.Layout.lemmaLayout (
    ConsField (MkField "name" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "requires" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "ensures" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "dependencies" 24 8 8) _ (MkDivides 3 Refl) (
    ConsField (MkField "proofHint" 32 8 8) _ (MkDivides 4 Refl) (
    NoFields))))))

||| Every verificationResultLayout field offset is a multiple of its alignment
export
verificationResultCABI : CABICompliant Abi.Layout.verificationResultLayout
verificationResultCABI =
  CABIOk Abi.Layout.verificationResultLayout (
    ConsField (MkField "tag" 0 4 4) _ (MkDivides 0 Refl) (
    ConsField (MkField "_pad" 4 4 4) _ (MkDivides 1 Refl) (
    ConsField (MkField "functionName" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "detail" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "witness" 24 8 8) _ (MkDivides 3 Refl) (
    NoFields))))))

||| Every specTreeLayout field offset is a multiple of its alignment
export
specTreeCABI : CABICompliant Abi.Layout.specTreeLayout
specTreeCABI =
  CABIOk Abi.Layout.specTreeLayout (
    ConsField (MkField "moduleName" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "target" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "_pad" 12 4 4) _ (MkDivides 3 Refl) (
    ConsField (MkField "functions" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "moduleGhosts" 24 8 8) _ (MkDivides 3 Refl) (
    ConsField (MkField "moduleLemmas" 32 8 8) _ (MkDivides 4 Refl) (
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

||| Every preconditionLayout field ends within the struct
export
preconditionInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.preconditionLayout.totalSize))
      Abi.Layout.preconditionLayout.fields
preconditionInBounds = [Oh, Oh, Oh]

||| Every postconditionLayout field ends within the struct
export
postconditionInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.postconditionLayout.totalSize))
      Abi.Layout.postconditionLayout.fields
postconditionInBounds = [Oh, Oh, Oh]

||| Every loopInvariantLayout field ends within the struct
export
loopInvariantInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.loopInvariantLayout.totalSize))
      Abi.Layout.loopInvariantLayout.fields
loopInvariantInBounds = [Oh, Oh, Oh, Oh]

||| Every ghostVariableLayout field ends within the struct
export
ghostVariableInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.ghostVariableLayout.totalSize))
      Abi.Layout.ghostVariableLayout.fields
ghostVariableInBounds = [Oh, Oh, Oh, Oh]

||| Every lemmaLayout field ends within the struct
export
lemmaInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.lemmaLayout.totalSize))
      Abi.Layout.lemmaLayout.fields
lemmaInBounds = [Oh, Oh, Oh, Oh, Oh]

||| Every verificationResultLayout field ends within the struct
export
verificationResultInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.verificationResultLayout.totalSize))
      Abi.Layout.verificationResultLayout.fields
verificationResultInBounds = [Oh, Oh, Oh, Oh, Oh]

||| Every specTreeLayout field ends within the struct
export
specTreeInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.specTreeLayout.totalSize))
      Abi.Layout.specTreeLayout.fields
specTreeInBounds = [Oh, Oh, Oh, Oh, Oh, Oh]
