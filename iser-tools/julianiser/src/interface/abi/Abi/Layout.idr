-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Julianiser
|||
||| Memory layouts for AST nodes, translation records and benchmark results,
||| with the field order of the `extern struct` declarations in
||| src/interface/ffi/src/main.zig.
|||
||| For each of the three layouts this module proves that every field ends
||| within the struct, and each layout carries a witness that its alignment
||| divides its total size.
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

||| A field in a C-compatible struct with its offset, size, and alignment
public export
record Field where
  constructor MkField
  name      : String
  offset    : Nat
  size      : Nat
  alignment : Nat

||| A struct layout: fields, total size and alignment, where the alignment
||| divides the total size
public export
record StructLayout where
  constructor MkStructLayout
  {n : Nat}
  fields    : Vect n Field
  totalSize : Nat
  alignment : Nat
  {auto 0 aligned : Divides alignment totalSize}

--------------------------------------------------------------------------------
-- AST Node Layout (Python/R parsed operations)
--------------------------------------------------------------------------------

||| Layout of a parsed AST node crossing the FFI boundary.
||| This struct represents one identified operation from the source code.
|||
||| Fields:
|||   opKind    : u32 — operation type tag (DataFrame op, Array pattern, etc.)
|||   sourceOff : u64 — byte offset in source file where this operation starts
|||   sourceLen : u32 — length of source region in bytes
|||   argCount  : u32 — number of arguments/sub-expressions
|||   argsPtr   : u64 — pointer to array of child AST node pointers
public export
astNodeLayout : StructLayout
astNodeLayout =
  MkStructLayout
    [ MkField "opKind"    0  4 4   -- u32 at offset 0
    , MkField "pad0"      4  4 4   -- 4 bytes padding for alignment
    , MkField "sourceOff" 8  8 8   -- u64 at offset 8
    , MkField "sourceLen" 16 4 4   -- u32 at offset 16
    , MkField "argCount"  20 4 4   -- u32 at offset 20
    , MkField "argsPtr"   24 8 8   -- u64 at offset 24
    ]
    32  -- Total size: 32 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 4 Refl}

--------------------------------------------------------------------------------
-- Translation Record Layout
--------------------------------------------------------------------------------

||| Layout of a translation record: one source-to-Julia mapping.
|||
||| Fields:
|||   sourceNodePtr : u64 — pointer to the source AST node
|||   juliaCodePtr  : u64 — pointer to generated Julia code string
|||   juliaCodeLen  : u32 — length of generated Julia code
|||   witnessTag    : u32 — equivalence witness type tag
public export
translationRecordLayout : StructLayout
translationRecordLayout =
  MkStructLayout
    [ MkField "sourceNodePtr" 0  8 8  -- u64 at offset 0
    , MkField "juliaCodePtr"  8  8 8  -- u64 at offset 8
    , MkField "juliaCodeLen"  16 4 4  -- u32 at offset 16
    , MkField "witnessTag"    20 4 4  -- u32 at offset 20
    ]
    24  -- Total size: 24 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 3 Refl}

--------------------------------------------------------------------------------
-- Benchmark Result Layout
--------------------------------------------------------------------------------

||| Layout of a benchmark comparison result. No bound function passes it.
|||
||| Fields:
|||   originalNs : u64 — original Python/R execution time in nanoseconds
|||   julianNs   : u64 — generated Julia execution time in nanoseconds
|||   speedup    : f64 — computed speedup factor (originalNs / julianNs)
|||   memOrigKB  : u32 — original peak memory in KB
|||   memJuliaKB : u32 — Julia peak memory in KB
|||   correct    : u32 — 1 if outputs match within tolerance, 0 otherwise
|||   pad        : u32 — padding for alignment
public export
benchmarkResultLayout : StructLayout
benchmarkResultLayout =
  MkStructLayout
    [ MkField "originalNs" 0  8 8  -- u64 at offset 0
    , MkField "julianNs"   8  8 8  -- u64 at offset 8
    , MkField "speedup"    16 8 8  -- f64 at offset 16
    , MkField "memOrigKB"  24 4 4  -- u32 at offset 24
    , MkField "memJuliaKB" 28 4 4  -- u32 at offset 28
    , MkField "correct"    32 4 4  -- u32 at offset 32
    , MkField "pad"        36 4 4  -- u32 padding
    ]
    40  -- Total size: 40 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 5 Refl}

--------------------------------------------------------------------------------
-- Compliance Predicates
--------------------------------------------------------------------------------

||| Every field offset in the list is a multiple of the field's alignment
public export
data FieldsAligned : Vect k Field -> Type where
  NoFields : FieldsAligned []
  ConsField :
    (f : Field) ->
    (rest : Vect k Field) ->
    (0 prf : Divides f.alignment f.offset) ->
    FieldsAligned rest ->
    FieldsAligned (f :: rest)

||| Predicate: every field of the struct is aligned
public export
data CABICompliant : StructLayout -> Type where
  CABIOk : (l : StructLayout) ->
           (0 prf : FieldsAligned l.fields) ->
           CABICompliant l

--------------------------------------------------------------------------------
-- Offset Lookup
--------------------------------------------------------------------------------

||| Look up a field by name, returning its index and the field
public export
fieldOffset : (layout : StructLayout) -> (fieldName : String) -> Maybe (n : Nat ** Field)
fieldOffset layout name =
  case findIndex (\f => f.name == name) layout.fields of
    Just idx => Just (finToNat idx ** index idx layout.fields)
    Nothing => Nothing

||| Every field of astNodeLayout ends within the struct
export
astNodeInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.astNodeLayout.totalSize))
      Abi.Layout.astNodeLayout.fields
astNodeInBounds = [Oh, Oh, Oh, Oh, Oh, Oh]

||| Every field of translationRecordLayout ends within the struct
export
translationRecordInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.translationRecordLayout.totalSize))
      Abi.Layout.translationRecordLayout.fields
translationRecordInBounds = [Oh, Oh, Oh, Oh]

||| Every field of benchmarkResultLayout ends within the struct
export
benchmarkResultInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.benchmarkResultLayout.totalSize))
      Abi.Layout.benchmarkResultLayout.fields
benchmarkResultInBounds = [Oh, Oh, Oh, Oh, Oh, Oh, Oh]
