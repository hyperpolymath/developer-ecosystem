-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Wokelangiser
|||
||| Describes the layouts of the consent record, accessibility annotation and
||| i18n hook structures. The Zig `extern struct`s in the FFI directory's
||| `src/main.zig` list the same fields; that agreement is not checked here.
|||
||| For these three layouts the module proves that every field offset is a
||| multiple of the field's alignment and that every field ends within the
||| struct. It does not prove that fields do not overlap.
|||
||| @see Abi.Types for type definitions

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
-- Consent Record Layout
--------------------------------------------------------------------------------

||| Memory layout for a consent record.
|||
||| C-equivalent struct:
|||   struct ConsentRecord {
|||     uint32_t consent_type;   // 0: OptIn, 1: OptOut, 2: Withdraw, 3: AuditTrail
|||     uint32_t state;          // 0: Pending, 1: Granted, 2: Active, 3: Revoked
|||     uint64_t timestamp;      // Unix epoch seconds (consent event time)
|||     uint64_t subject_id;     // Opaque identifier for the data subject
|||   };
public export
consentRecordLayout : StructLayout
consentRecordLayout =
  MkStructLayout
    [ MkField "consent_type" 0  4 4   -- Bits32 at offset 0
    , MkField "state"        4  4 4   -- Bits32 at offset 4 (no padding)
    , MkField "timestamp"    8  8 8   -- Bits64 at offset 8 (naturally aligned)
    , MkField "subject_id"   16 8 8   -- Bits64 at offset 16
    ]
    24  -- Total size: 24 bytes
    8   -- Alignment: 8 bytes (max field alignment)
    {aligned = MkDivides 3 Refl}

||| Every consent record field is aligned
export
consentRecordValid : CABICompliant Abi.Layout.consentRecordLayout
consentRecordValid =
  CABIOk Abi.Layout.consentRecordLayout (
    ConsField (MkField "consent_type" 0 4 4) _ (MkDivides 0 Refl) (
    ConsField (MkField "state" 4 4 4) _ (MkDivides 1 Refl) (
    ConsField (MkField "timestamp" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "subject_id" 16 8 8) _ (MkDivides 2 Refl) (
    NoFields)))))

--------------------------------------------------------------------------------
-- Accessibility Annotation Layout
--------------------------------------------------------------------------------

||| Memory layout for an accessibility annotation.
|||
||| C-equivalent struct:
|||   struct AccessibilityRecord {
|||     uint32_t wcag_level;     // 0: A, 1: AA, 2: AAA
|||     uint32_t focus_order;    // Tab order position
|||     uint32_t contrast_ratio; // Ratio * 100 (e.g. 450 = 4.50:1)
|||     uint32_t _padding;       // Alignment padding
|||     uint64_t aria_label_ptr; // Pointer to ARIA label string
|||     uint64_t role_ptr;       // Pointer to role string
|||   };
public export
accessibilityRecordLayout : StructLayout
accessibilityRecordLayout =
  MkStructLayout
    [ MkField "wcag_level"     0  4 4   -- Bits32 at offset 0
    , MkField "focus_order"    4  4 4   -- Bits32 at offset 4
    , MkField "contrast_ratio" 8  4 4   -- Bits32 at offset 8
    , MkField "_padding"       12 4 4   -- Bits32 padding for 8-byte alignment
    , MkField "aria_label_ptr" 16 8 8   -- Bits64 at offset 16
    , MkField "role_ptr"       24 8 8   -- Bits64 at offset 24
    ]
    32  -- Total size: 32 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 4 Refl}

||| Every accessibility record field is aligned
export
accessibilityRecordValid : CABICompliant Abi.Layout.accessibilityRecordLayout
accessibilityRecordValid =
  CABIOk Abi.Layout.accessibilityRecordLayout (
    ConsField (MkField "wcag_level" 0 4 4) _ (MkDivides 0 Refl) (
    ConsField (MkField "focus_order" 4 4 4) _ (MkDivides 1 Refl) (
    ConsField (MkField "contrast_ratio" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "_padding" 12 4 4) _ (MkDivides 3 Refl) (
    ConsField (MkField "aria_label_ptr" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "role_ptr" 24 8 8) _ (MkDivides 3 Refl) (
    NoFields)))))))

--------------------------------------------------------------------------------
-- I18n Hook Layout
--------------------------------------------------------------------------------

||| Memory layout for an i18n hook record.
|||
||| C-equivalent struct:
|||   struct I18nRecord {
|||     uint32_t hook_type;      // 0: Locale, 1: RTL, 2: Pluralise, 3: FormatSpec
|||     uint32_t format_kind;    // 0: Date, 1: Number, 2: Currency (if hook_type == 3)
|||     uint64_t locale_tag_ptr; // Pointer to BCP 47 tag string (if hook_type == 0)
|||     uint64_t source_ptr;     // Pointer to source string being localised
|||   };
public export
i18nRecordLayout : StructLayout
i18nRecordLayout =
  MkStructLayout
    [ MkField "hook_type"      0  4 4   -- Bits32 at offset 0
    , MkField "format_kind"    4  4 4   -- Bits32 at offset 4
    , MkField "locale_tag_ptr" 8  8 8   -- Bits64 at offset 8
    , MkField "source_ptr"     16 8 8   -- Bits64 at offset 16
    ]
    24  -- Total size: 24 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 3 Refl}

||| Every i18n record field is aligned
export
i18nRecordValid : CABICompliant Abi.Layout.i18nRecordLayout
i18nRecordValid =
  CABIOk Abi.Layout.i18nRecordLayout (
    ConsField (MkField "hook_type" 0 4 4) _ (MkDivides 0 Refl) (
    ConsField (MkField "format_kind" 4 4 4) _ (MkDivides 1 Refl) (
    ConsField (MkField "locale_tag_ptr" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "source_ptr" 16 8 8) _ (MkDivides 2 Refl) (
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

||| Every consent record field ends within the struct
export
consentRecordInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.consentRecordLayout.totalSize))
      Abi.Layout.consentRecordLayout.fields
consentRecordInBounds = [Oh, Oh, Oh, Oh]

||| Every accessibility record field ends within the struct
export
accessibilityRecordInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.accessibilityRecordLayout.totalSize))
      Abi.Layout.accessibilityRecordLayout.fields
accessibilityRecordInBounds = [Oh, Oh, Oh, Oh, Oh, Oh]

||| Every i18n record field ends within the struct
export
i18nRecordInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.i18nRecordLayout.totalSize))
      Abi.Layout.i18nRecordLayout.fields
i18nRecordInBounds = [Oh, Oh, Oh, Oh]
