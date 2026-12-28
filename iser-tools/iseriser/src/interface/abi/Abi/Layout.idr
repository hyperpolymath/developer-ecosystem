-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Iseriser
|||
||| This module describes memory layouts for the data that flows through the
||| iseriser generation pipeline: LanguageModelData (the parsed language
||| description), TemplateData (the expanded template before writing) and
||| GenerationContext (the state held during a generation run).
|||
||| For each of the three it proves that every field offset is a multiple of
||| the field's alignment and that every field ends within the struct.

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

||| Representation of a single field in a struct
public export
record Field where
  constructor MkField
  name : String
  offset : Nat
  size : Nat
  alignment : Nat

||| Valid memory layout for a C struct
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

||| Predicate: every field offset is a multiple of the field's alignment
public export
data CABICompliant : StructLayout -> Type where
  CABIOk : (l : StructLayout) ->
           (0 prf : FieldsAligned l.fields) ->
           CABICompliant l

--------------------------------------------------------------------------------
-- LanguageModelData Layout
--------------------------------------------------------------------------------

||| C-compatible layout for the language model data passed through FFI.
||| main.zig of the FFI directory declares no struct with this layout.
|||
||| Fields:
|||   name_ptr:    pointer to language name string (8 bytes, offset 0)
|||   name_len:    length of language name (4 bytes, offset 8)
|||   num_features: count of type system features (4 bytes, offset 12)
|||   features_ptr: pointer to features array (8 bytes, offset 16)
|||   target:      compilation target enum (4 bytes, offset 24)
|||   padding:     alignment padding (4 bytes, offset 28)
public export
languageModelDataLayout : StructLayout
languageModelDataLayout =
  MkStructLayout
    [ MkField "name_ptr" 0 8 8        -- Pointer to name string
    , MkField "name_len" 8 4 4        -- Length of name
    , MkField "num_features" 12 4 4   -- Feature count
    , MkField "features_ptr" 16 8 8   -- Pointer to features array
    , MkField "target" 24 4 4         -- CompilationTarget enum value
    , MkField "padding" 28 4 4        -- Alignment padding to 32 bytes
    ]
    32   -- Total size: 32 bytes
    8    -- Alignment: 8 bytes (pointer-aligned)
    {aligned = MkDivides 4 Refl}

--------------------------------------------------------------------------------
-- TemplateData Layout
--------------------------------------------------------------------------------

||| C-compatible layout for template data passed to the expansion engine.
|||
||| Fields:
|||   template_ptr:  pointer to template content (8 bytes, offset 0)
|||   template_len:  length of template content (4 bytes, offset 8)
|||   padding1:      alignment padding (4 bytes, offset 12)
|||   output_ptr:    pointer to output path string (8 bytes, offset 16)
|||   output_len:    length of output path (4 bytes, offset 24)
|||   is_lang_spec:  boolean: language-specific template (4 bytes, offset 28)
public export
templateDataLayout : StructLayout
templateDataLayout =
  MkStructLayout
    [ MkField "template_ptr" 0 8 8    -- Pointer to template content
    , MkField "template_len" 8 4 4    -- Template content length
    , MkField "padding1" 12 4 4       -- Alignment padding
    , MkField "output_ptr" 16 8 8     -- Pointer to output path
    , MkField "output_len" 24 4 4     -- Output path length
    , MkField "is_lang_spec" 28 4 4   -- Language-specific flag (0 or 1)
    ]
    32   -- Total size: 32 bytes
    8    -- Alignment: 8 bytes
    {aligned = MkDivides 4 Refl}

--------------------------------------------------------------------------------
-- GenerationContext Layout
--------------------------------------------------------------------------------

||| C-compatible layout for the generation context handle.
||| It is not the layout of the `GenerationContext` struct in main.zig of the
||| FFI directory, which has different fields.
|||
||| Fields:
|||   model_ptr:      pointer to parsed LanguageModelData (8 bytes, offset 0)
|||   templates_ptr:  pointer to template array (8 bytes, offset 8)
|||   num_templates:  count of templates (4 bytes, offset 16)
|||   artifacts_count: number of artifacts generated so far (4 bytes, offset 20)
|||   output_dir_ptr: pointer to output directory path (8 bytes, offset 24)
|||   output_dir_len: length of output directory path (4 bytes, offset 32)
|||   initialized:    whether context is ready (4 bytes, offset 36)
|||   error_code:     last error code (4 bytes, offset 40)
|||   padding:        alignment padding (4 bytes, offset 44)
public export
generationContextLayout : StructLayout
generationContextLayout =
  MkStructLayout
    [ MkField "model_ptr" 0 8 8         -- Pointer to language model
    , MkField "templates_ptr" 8 8 8      -- Pointer to template array
    , MkField "num_templates" 16 4 4     -- Template count
    , MkField "artifacts_count" 20 4 4   -- Generated artifact count
    , MkField "output_dir_ptr" 24 8 8    -- Output directory path
    , MkField "output_dir_len" 32 4 4    -- Output directory path length
    , MkField "initialized" 36 4 4       -- Initialization flag
    , MkField "error_code" 40 4 4        -- Last error code
    , MkField "padding" 44 4 4           -- Alignment padding
    ]
    48   -- Total size: 48 bytes
    8    -- Alignment: 8 bytes
    {aligned = MkDivides 6 Refl}

--------------------------------------------------------------------------------
-- Alignment and Bounds Proofs
--------------------------------------------------------------------------------

||| Every language model data field offset is a multiple of its alignment
export
languageModelDataCABI : CABICompliant Abi.Layout.languageModelDataLayout
languageModelDataCABI =
  CABIOk Abi.Layout.languageModelDataLayout (
    ConsField (MkField "name_ptr" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "name_len" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "num_features" 12 4 4) _ (MkDivides 3 Refl) (
    ConsField (MkField "features_ptr" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "target" 24 4 4) _ (MkDivides 6 Refl) (
    ConsField (MkField "padding" 28 4 4) _ (MkDivides 7 Refl) (
    NoFields)))))))

||| Every language model data field ends within the struct
export
languageModelDataInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.languageModelDataLayout.totalSize))
      Abi.Layout.languageModelDataLayout.fields
languageModelDataInBounds = [Oh, Oh, Oh, Oh, Oh, Oh]

||| Every template data field offset is a multiple of its alignment
export
templateDataCABI : CABICompliant Abi.Layout.templateDataLayout
templateDataCABI =
  CABIOk Abi.Layout.templateDataLayout (
    ConsField (MkField "template_ptr" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "template_len" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "padding1" 12 4 4) _ (MkDivides 3 Refl) (
    ConsField (MkField "output_ptr" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "output_len" 24 4 4) _ (MkDivides 6 Refl) (
    ConsField (MkField "is_lang_spec" 28 4 4) _ (MkDivides 7 Refl) (
    NoFields)))))))

||| Every template data field ends within the struct
export
templateDataInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.templateDataLayout.totalSize))
      Abi.Layout.templateDataLayout.fields
templateDataInBounds = [Oh, Oh, Oh, Oh, Oh, Oh]

||| Every generation context field offset is a multiple of its alignment
export
generationContextCABI : CABICompliant Abi.Layout.generationContextLayout
generationContextCABI =
  CABIOk Abi.Layout.generationContextLayout (
    ConsField (MkField "model_ptr" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "templates_ptr" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "num_templates" 16 4 4) _ (MkDivides 4 Refl) (
    ConsField (MkField "artifacts_count" 20 4 4) _ (MkDivides 5 Refl) (
    ConsField (MkField "output_dir_ptr" 24 8 8) _ (MkDivides 3 Refl) (
    ConsField (MkField "output_dir_len" 32 4 4) _ (MkDivides 8 Refl) (
    ConsField (MkField "initialized" 36 4 4) _ (MkDivides 9 Refl) (
    ConsField (MkField "error_code" 40 4 4) _ (MkDivides 10 Refl) (
    ConsField (MkField "padding" 44 4 4) _ (MkDivides 11 Refl) (
    NoFields))))))))))

||| Every generation context field ends within the struct
export
generationContextInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.generationContextLayout.totalSize))
      Abi.Layout.generationContextLayout.fields
generationContextInBounds = [Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh, Oh]

--------------------------------------------------------------------------------
-- Field Offset Queries
--------------------------------------------------------------------------------

||| Look a field up by name, returning its index and the field
public export
fieldOffset : (layout : StructLayout) -> (fieldName : String) -> Maybe (n : Nat ** Field)
fieldOffset layout name =
  case findIndex (\f => f.name == name) layout.fields of
    Just idx => Just (finToNat idx ** index idx layout.fields)
    Nothing => Nothing
