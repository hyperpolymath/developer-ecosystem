-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Tlaiser
|||
||| Describes memory layouts for C-compatible structs used at the TLAiser FFI
||| boundary: the state space buffer, a counterexample trace step and the model
||| check request. The state space representation has to be laid out
||| identically on both sides of the FFI (Idris2/Zig); nothing here checks the
||| Zig side.
|||
||| Every layout has a total size that is a multiple of its alignment. For the
||| one fixed layout (model check request) it is also proved that every field
||| offset is a multiple of the field's alignment and that every field ends
||| within the struct. Neither is claimed for the two layouts that depend on the
||| number of variables.
|||
||| @see https://en.wikipedia.org/wiki/Data_structure_alignment

module Abi.Layout

import Abi.Types
import Data.Fin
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

||| A field in a C-compatible struct with its offset, size, and alignment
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

||| Proof that field offsets are correctly aligned within a struct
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
  CABIOk :
    (layout : StructLayout) ->
    (0 prf : FieldsAligned layout.fields) ->
    CABICompliant layout

--------------------------------------------------------------------------------
-- State Space Layout
--------------------------------------------------------------------------------

||| Layout of a state machine's state space for FFI transport.
||| Each state variable occupies a fixed-size slot in a contiguous buffer.
||| The buffer is passed across the FFI boundary as a pointer + length.
|||
||| Layout: [var0: 8 bytes][var1: 8 bytes]...[varN: 8 bytes]
||| All variables are Bits64 for uniformity (simplifies FFI).
public export
stateSpaceLayout : (numVars : Nat) -> StructLayout
stateSpaceLayout numVars =
  let fields = tabulate {len = numVars} (\i =>
        MkField ("var_" ++ show (finToNat i))
                (finToNat i * 8)   -- offset: each var is 8 bytes
                8                  -- size: Bits64
                8)                 -- alignment: 8 bytes
   in MkStructLayout fields (numVars * 8) 8 {aligned = MkDivides numVars Refl}

||| The state space buffer is 8 bytes per variable
public export
stateSpaceCorrectSize : (numVars : Nat) ->
  (stateSpaceLayout numVars).totalSize = numVars * 8
stateSpaceCorrectSize numVars = Refl

||| Layout for a counterexample trace step across FFI.
||| Contains: step number (8), state ID (4), padding (4), then variable values.
public export
traceStepLayout : (numVars : Nat) -> StructLayout
traceStepLayout numVars =
  MkStructLayout
    ([ MkField "step_number" 0 8 8      -- Bits64: step index
     , MkField "state_id" 8 4 4         -- Bits32: current state
     , MkField "padding" 12 4 4         -- 4 bytes padding for alignment
     ] ++ tabulate {len = numVars} (\i =>
        MkField ("var_" ++ show (finToNat i))
                (16 + finToNat i * 8)
                8 8))
    (16 + numVars * 8)
    8
    {aligned = MkDivides (2 + numVars) Refl}

--------------------------------------------------------------------------------
-- Model Check Request Layout
--------------------------------------------------------------------------------

||| Layout for the ModelCheckRequest FFI struct.
||| It is meant to match a C struct on the Zig side; the Zig source declares no
||| such struct at present.
public export
modelCheckRequestLayout : StructLayout
modelCheckRequestLayout =
  MkStructLayout
    [ MkField "spec_ptr" 0 8 8         -- Bits64: pointer to spec string
    , MkField "spec_len" 8 4 4         -- Bits32: spec string length
    , MkField "padding_0" 12 4 4       -- 4 bytes padding
    , MkField "config_ptr" 16 8 8      -- Bits64: pointer to TLC config
    , MkField "num_workers" 24 4 4     -- Bits32: worker thread count
    , MkField "padding_1" 28 4 4       -- 4 bytes padding
    , MkField "max_states" 32 8 8      -- Bits64: state space limit
    , MkField "max_depth" 40 4 4       -- Bits32: max trace depth
    , MkField "padding_2" 44 4 4       -- 4 bytes trailing padding
    ]
    48  -- Total size: 48 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 6 Refl}

||| Proof that every model check request field is aligned
export
modelCheckRequestCABI : CABICompliant Abi.Layout.modelCheckRequestLayout
modelCheckRequestCABI =
  CABIOk Abi.Layout.modelCheckRequestLayout (
    ConsField (MkField "spec_ptr" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "spec_len" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "padding_0" 12 4 4) _ (MkDivides 3 Refl) (
    ConsField (MkField "config_ptr" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "num_workers" 24 4 4) _ (MkDivides 6 Refl) (
    ConsField (MkField "padding_1" 28 4 4) _ (MkDivides 7 Refl) (
    ConsField (MkField "max_states" 32 8 8) _ (MkDivides 4 Refl) (
    ConsField (MkField "max_depth" 40 4 4) _ (MkDivides 10 Refl) (
    ConsField (MkField "padding_2" 44 4 4) _ (MkDivides 11 Refl) (
    NoFields))))))))))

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

||| Every model check request field ends within the struct
export
modelCheckRequestInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.modelCheckRequestLayout.totalSize))
      Abi.Layout.modelCheckRequestLayout.fields
modelCheckRequestInBounds = [Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh]
