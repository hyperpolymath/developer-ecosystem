-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Idrisiser
|||
||| This module describes struct layout for C-compatible structs that cross the
||| FFI boundary, and the layout record for proof witness data. It defines no
||| concrete struct layout.
|||
||| @see Abi.Types for core type definitions
||| @see https://en.wikipedia.org/wiki/Data_structure_alignment

module Abi.Layout

import Abi.Types
import Data.Vect

%default total

--------------------------------------------------------------------------------
-- Alignment Utilities
--------------------------------------------------------------------------------

||| Predicate: n divides m
public export
data Divides : (n, m : Nat) -> Type where
  MkDivides : (k : Nat) -> (0 prf : m = k * n) -> Divides n m

||| Calculate padding bytes needed to reach the next alignment boundary.
||| Given a current byte offset and required alignment, returns 0 if already
||| aligned (or the alignment is 0), otherwise the gap to the next aligned
||| position.
public export
paddingFor : (offset : Nat) -> (alignment : Nat) -> Nat
paddingFor offset 0 = 0
paddingFor offset alignment =
  let m = offset `mod` alignment in
  if m == 0
    then 0
    else alignment `minus` m

||| Round up a byte size to the next alignment boundary.
public export
alignUp : (size : Nat) -> (alignment : Nat) -> Nat
alignUp size alignment =
  size + paddingFor size alignment

--------------------------------------------------------------------------------
-- Struct Field Layout
--------------------------------------------------------------------------------

||| A field in a C-compatible struct with its offset, size, and alignment
||| requirement.
public export
record Field where
  constructor MkField
  ||| Field name (from the interface definition)
  name : String
  ||| Byte offset from the start of the struct
  offset : Nat
  ||| Size in bytes of this field
  size : Nat
  ||| Alignment requirement in bytes
  alignment : Nat

--------------------------------------------------------------------------------
-- Proof Witness Layout
--------------------------------------------------------------------------------

||| Layout for proof witness data that accompanies a DependentWrapper.
||| This record holds the aggregate witness figures. Its erased field requires
||| the stated runtime size to be 0; it does not measure any compiled program.
public export
record ProofWitnessLayout where
  constructor MkProofWitnessLayout
  ||| Number of proof witnesses (one per obligation)
  witnessCount : Nat
  ||| Total elaboration-phase bytes
  elaborationSize : Nat
  ||| Runtime footprint, required to be 0
  runtimeSize : Nat
  ||| Evidence that the stated runtime size is zero
  0 erased : runtimeSize = 0

||| Construct a proof witness layout with runtime size 0.
public export
mkWitnessLayout : (count : Nat) -> (elabSize : Nat) -> ProofWitnessLayout
mkWitnessLayout count elabSize = MkProofWitnessLayout count elabSize 0 Refl

--------------------------------------------------------------------------------
-- Struct Layout
--------------------------------------------------------------------------------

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
-- C ABI Compliance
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

||| Predicate: every field offset is a multiple of the field's alignment.
||| It says nothing about overlap between fields or about field bounds.
public export
data CABICompliant : StructLayout -> Type where
  CABIOk : (l : StructLayout) ->
           (0 prf : FieldsAligned l.fields) ->
           CABICompliant l

--------------------------------------------------------------------------------
-- Interface Contract Struct Layouts
--------------------------------------------------------------------------------

||| The struct layouts for an InterfaceContract's data types.
||| Placeholder: it returns the empty list for every contract. A real
||| implementation would walk the clauses, extract struct definitions and
||| compute layouts per platform.
public export
contractStructLayout : InterfaceContract -> List StructLayout
contractStructLayout c = []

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
