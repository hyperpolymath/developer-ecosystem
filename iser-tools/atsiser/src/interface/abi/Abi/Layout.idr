-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts with Ownership Tracking
|||
||| This module describes memory layout, alignment, padding and per-field
||| ownership for C-compatible structs analysed by atsiser.
|||
||| For the two example layouts it proves that the struct alignment divides the
||| total size, that every field offset is a multiple of the field's alignment
||| and that every field ends within the struct.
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
-- Ownership-Annotated Fields
--------------------------------------------------------------------------------

||| Ownership annotation for a struct field.
||| Records which ATS2 viewtype a wrapper should use for this field.
public export
data FieldOwnership
  = FieldOwned       -- This field owns its pointer (viewtype, must free)
  | FieldBorrowed    -- This field borrows a pointer (&viewtype, no free)
  | FieldValue       -- This field is a value type (no ownership concerns)
  | FieldArray Nat   -- This field is an array with known length

||| A field in a C struct with its offset, size, and ownership annotation
public export
record Field where
  constructor MkField
  name : String
  offset : Nat
  size : Nat
  alignment : Nat
  ownership : FieldOwnership

||| Check if a field requires ownership tracking in the ATS2 wrapper
public export
requiresOwnershipTracking : Field -> Bool
requiresOwnershipTracking f = case f.ownership of
  FieldOwned     => True
  FieldBorrowed  => True
  FieldArray _   => True
  FieldValue     => False

--------------------------------------------------------------------------------
-- Struct Layout with Ownership
--------------------------------------------------------------------------------

||| A struct layout: name, fields, total size and alignment, where the
||| alignment divides the total size. The record does not by itself constrain
||| field offsets or sizes.
public export
record StructLayout where
  constructor MkStructLayout
  structName : String
  {n : Nat}
  fields : Vect n Field
  totalSize : Nat
  alignment : Nat
  {auto 0 aligned : Divides alignment totalSize}

||| Count fields that require ownership tracking
public export
ownedFieldCount : StructLayout -> Nat
ownedFieldCount layout = length (filter requiresOwnershipTracking (toList layout.fields))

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
-- Ownership Graph for Structs
--------------------------------------------------------------------------------

||| An ownership edge: one struct field owns or borrows from another location.
||| Used to build the ownership graph that atsiser analyses.
public export
record OwnershipEdge where
  constructor MkOwnershipEdge
  sourceStruct : String
  sourceField : String
  targetType : String
  edgeKind : FieldOwnership

||| A complete ownership graph for a set of analysed C structs
public export
record OwnershipGraph where
  constructor MkOwnershipGraph
  structs : List StructLayout
  edges : List OwnershipEdge

||| A tag naming an ownership graph as acyclic. The constructor accepts every
||| graph, cyclic ones included, so a value of this type establishes nothing.
public export
data Acyclic : OwnershipGraph -> Type where
  AcyclicProof : (g : OwnershipGraph) -> Acyclic g

--------------------------------------------------------------------------------
-- Example: C malloc/free Wrapper Layout
--------------------------------------------------------------------------------

||| Example: Layout for a struct with an owned pointer and a value field.
||| It models:
|||   struct foo { int *data; size_t len; };
||| where `data` is malloc'd and freed by the struct's lifecycle.
public export
exampleOwnedLayout : StructLayout
exampleOwnedLayout =
  MkStructLayout
    "foo"
    [ MkField "data" 0 8 8 FieldOwned           -- int *data (owned, must free)
    , MkField "len"  8 8 8 FieldValue            -- size_t len (value, no ownership)
    ]
    16  -- Total size: 16 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 2 Refl}

||| Example: Layout for a struct with a borrowed pointer.
||| It models:
|||   struct bar { const char *name; int flags; };
||| where `name` points to externally-owned storage.
public export
exampleBorrowedLayout : StructLayout
exampleBorrowedLayout =
  MkStructLayout
    "bar"
    [ MkField "name"  0 8 8 FieldBorrowed        -- const char *name (borrowed)
    , MkField "flags" 8 4 4 FieldValue            -- int flags (value)
    ]
    16  -- Total size: 16 bytes (with padding)
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 2 Refl}

||| Every field of the owned example is aligned
export
exampleOwnedLayoutValid : CABICompliant Abi.Layout.exampleOwnedLayout
exampleOwnedLayoutValid =
  CABIOk Abi.Layout.exampleOwnedLayout (
    ConsField (MkField "data" 0 8 8 FieldOwned) _ (MkDivides 0 Refl) (
    ConsField (MkField "len" 8 8 8 FieldValue) _ (MkDivides 1 Refl) (
    NoFields)))

||| Every field of the borrowed example is aligned
export
exampleBorrowedLayoutValid : CABICompliant Abi.Layout.exampleBorrowedLayout
exampleBorrowedLayoutValid =
  CABIOk Abi.Layout.exampleBorrowedLayout (
    ConsField (MkField "name" 0 8 8 FieldBorrowed) _ (MkDivides 0 Refl) (
    ConsField (MkField "flags" 8 4 4 FieldValue) _ (MkDivides 2 Refl) (
    NoFields)))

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

||| Every field of the owned example ends within the struct
export
exampleOwnedLayoutInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.exampleOwnedLayout.totalSize))
      Abi.Layout.exampleOwnedLayout.fields
exampleOwnedLayoutInBounds = [Oh, Oh]

||| Every field of the borrowed example ends within the struct
export
exampleBorrowedLayoutInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.exampleBorrowedLayout.totalSize))
      Abi.Layout.exampleBorrowedLayout.fields
exampleBorrowedLayoutInBounds = [Oh, Oh]
