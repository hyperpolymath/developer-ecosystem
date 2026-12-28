-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Wokelangiser
|||
||| Defines the consent, accessibility, internationalisation, and cultural
||| sensitivity types for the wokelangiser FFI layer. `Result` carries the same
||| integer codes as the Zig `Result` enum in the FFI directory's `src/main.zig`.
|||
||| @see https://idris2.readthedocs.io for Idris2 documentation

module Abi.Types

import Data.Bits
import Data.So
import Data.Vect
import Decidable.Equality

%default total

--------------------------------------------------------------------------------
-- Platform Model
--------------------------------------------------------------------------------

||| Target platforms for the FFI bridge
public export
data Platform = Linux | MacOS | Windows | WASM | RISCV

||| Pointer size in bits per platform
public export
ptrSize : Platform -> Nat
ptrSize Linux = 64
ptrSize MacOS = 64
ptrSize Windows = 64
ptrSize WASM = 32
ptrSize RISCV = 64

||| The platform assumed by this package. It is fixed to Linux; nothing
||| detects the real target.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- Consent Types
--------------------------------------------------------------------------------

||| Consent operation types for data-handling consent.
||| Each operation names a user-facing consent flow.
public export
data ConsentType : Type where
  ||| User must explicitly agree before data collection begins
  OptIn : ConsentType
  ||| User may decline; data collection proceeds unless refused
  OptOut : ConsentType
  ||| User revokes previously granted consent (GDPR Article 7(3))
  Withdraw : ConsentType
  ||| Record of consent grant/revocation, for audits
  AuditTrail : ConsentType

||| Convert ConsentType to C-compatible integer
public export
consentToInt : ConsentType -> Bits32
consentToInt OptIn = 0
consentToInt OptOut = 1
consentToInt Withdraw = 2
consentToInt AuditTrail = 3

||| Parse C integer back to ConsentType
public export
consentFromInt : Bits32 -> Maybe ConsentType
consentFromInt 0 = Just OptIn
consentFromInt 1 = Just OptOut
consentFromInt 2 = Just Withdraw
consentFromInt 3 = Just AuditTrail
consentFromInt _ = Nothing

||| ConsentType values are decidably equal
public export
DecEq ConsentType where
  decEq OptIn OptIn = Yes Refl
  decEq OptIn OptOut = No (\case Refl impossible)
  decEq OptIn Withdraw = No (\case Refl impossible)
  decEq OptIn AuditTrail = No (\case Refl impossible)
  decEq OptOut OptIn = No (\case Refl impossible)
  decEq OptOut OptOut = Yes Refl
  decEq OptOut Withdraw = No (\case Refl impossible)
  decEq OptOut AuditTrail = No (\case Refl impossible)
  decEq Withdraw OptIn = No (\case Refl impossible)
  decEq Withdraw OptOut = No (\case Refl impossible)
  decEq Withdraw Withdraw = Yes Refl
  decEq Withdraw AuditTrail = No (\case Refl impossible)
  decEq AuditTrail OptIn = No (\case Refl impossible)
  decEq AuditTrail OptOut = No (\case Refl impossible)
  decEq AuditTrail Withdraw = No (\case Refl impossible)
  decEq AuditTrail AuditTrail = Yes Refl

||| Consent state machine: tracks lifecycle of a consent grant.
||| The transitions are those of `ValidTransition`.
public export
data ConsentState : Type where
  ||| Consent has been requested but not yet responded to
  Pending : ConsentState
  ||| User has granted consent
  Granted : ConsentState
  ||| Consent is active and data processing is permitted
  Active : ConsentState
  ||| User has revoked consent; data processing must cease
  Revoked : ConsentState

||| The permitted consent state transitions: Pending->Granted,
||| Granted->Active, Active->Revoked, Granted->Revoked (withdraw before
||| activation).
public export
data ValidTransition : ConsentState -> ConsentState -> Type where
  GrantConsent    : ValidTransition Pending Granted
  ActivateConsent : ValidTransition Granted Active
  RevokeActive    : ValidTransition Active Revoked
  RevokeGranted   : ValidTransition Granted Revoked

--------------------------------------------------------------------------------
-- WCAG Accessibility Types
--------------------------------------------------------------------------------

||| WCAG 2.2 conformance levels.
||| The ordering between them is given by `Subsumes`.
public export
data WCAGLevel : Type where
  ||| Level A: minimum accessibility
  A   : WCAGLevel
  ||| Level AA: standard accessibility
  AA  : WCAGLevel
  ||| Level AAA: enhanced accessibility
  AAA : WCAGLevel

||| Convert WCAGLevel to C-compatible integer
public export
wcagToInt : WCAGLevel -> Bits32
wcagToInt A   = 0
wcagToInt AA  = 1
wcagToInt AAA = 2

||| Parse C integer back to WCAGLevel
public export
wcagFromInt : Bits32 -> Maybe WCAGLevel
wcagFromInt 0 = Just A
wcagFromInt 1 = Just AA
wcagFromInt 2 = Just AAA
wcagFromInt _ = Nothing

||| WCAGLevel values are decidably equal
public export
DecEq WCAGLevel where
  decEq A A = Yes Refl
  decEq A AA = No (\case Refl impossible)
  decEq A AAA = No (\case Refl impossible)
  decEq AA A = No (\case Refl impossible)
  decEq AA AA = Yes Refl
  decEq AA AAA = No (\case Refl impossible)
  decEq AAA A = No (\case Refl impossible)
  decEq AAA AA = No (\case Refl impossible)
  decEq AAA AAA = Yes Refl

||| Evidence that one WCAG level subsumes another.
||| AA subsumes A; AAA subsumes AA and A.
public export
data Subsumes : WCAGLevel -> WCAGLevel -> Type where
  AASubsumesA   : Subsumes AA A
  AAASubsumesAA : Subsumes AAA AA
  AAASubsumesA  : Subsumes AAA A
  SameLevel     : Subsumes l l

||| Accessibility annotation attached to a UI element.
||| The notes name the related WCAG 2.2 success criteria.
public export
record AccessibilityAnnotation where
  constructor MkAccessibilityAnnotation
  ||| ARIA label for screen readers (SC 1.1.1 Non-text Content)
  ariaLabel : String
  ||| ARIA role attribute (SC 4.1.2 Name, Role, Value)
  role : String
  ||| Tab order position for keyboard navigation (SC 2.4.3 Focus Order)
  focusOrder : Bits32
  ||| Contrast ratio (numerator * 100, e.g. 450 = 4.50:1) (SC 1.4.3 Contrast)
  contrastRatio : Bits32
  ||| Target WCAG conformance level
  targetLevel : WCAGLevel

||| Evidence that a contrast ratio meets the threshold used here for a level:
||| AA requires >= 4.5:1 (450); AAA requires >= 7:1 (700); A has no minimum.
public export
data ContrastMeetsLevel : Bits32 -> WCAGLevel -> Type where
  AnyContrastForA   : ContrastMeetsLevel ratio A
  AAContrast        : {auto 0 ok : So (ratio >= 450)} -> ContrastMeetsLevel ratio AA
  AAAContrast       : {auto 0 ok : So (ratio >= 700)} -> ContrastMeetsLevel ratio AAA

--------------------------------------------------------------------------------
-- Internationalisation Types
--------------------------------------------------------------------------------

||| Formatting categories for locale-aware value rendering
public export
data FormatKind : Type where
  ||| Date formatting (ISO 8601 -> locale-specific)
  DateFmt     : FormatKind
  ||| Number formatting (decimal separator, grouping)
  NumberFmt   : FormatKind
  ||| Currency formatting (symbol, position, decimals)
  CurrencyFmt : FormatKind

||| Internationalisation hook types for locale-aware string handling.
public export
data I18nHook : Type where
  ||| Bind a string to a BCP 47 locale tag (e.g. "en-GB", "ar-SA")
  Locale : (tag : String) -> I18nHook
  ||| Mark text as requiring right-to-left rendering
  RTL : I18nHook
  ||| Apply CLDR plural category rules (zero, one, two, few, many, other)
  Pluralise : I18nHook
  ||| Format a value according to locale conventions
  FormatSpec : (kind : FormatKind) -> I18nHook

||| Convert I18nHook to C-compatible integer (tag variant only)
public export
i18nHookToInt : I18nHook -> Bits32
i18nHookToInt (Locale _)    = 0
i18nHookToInt RTL           = 1
i18nHookToInt Pluralise     = 2
i18nHookToInt (FormatSpec _) = 3

--------------------------------------------------------------------------------
-- Cultural Sensitivity Types
--------------------------------------------------------------------------------

||| Cultural context markers for locale-appropriate content adaptation.
public export
data CulturalContext : Type where
  ||| Regional cultural norms (ISO 3166-1 alpha-2 region code)
  Cultural : (region : String) -> CulturalContext
  ||| Domain-specific terminology (e.g. "medical", "legal", "financial")
  Terminology : (domain : String) -> CulturalContext
  ||| Personal naming conventions (e.g. family-first, patronymic)
  NamingConvention : (convention : String) -> CulturalContext

||| Convert CulturalContext to C-compatible integer (variant tag only)
public export
culturalToInt : CulturalContext -> Bits32
culturalToInt (Cultural _)         = 0
culturalToInt (Terminology _)      = 1
culturalToInt (NamingConvention _) = 2

--------------------------------------------------------------------------------
-- Result Codes
--------------------------------------------------------------------------------

||| Return codes for FFI calls, one constructor per case of the Zig
||| `Result = enum(c_int)`, in its order.
public export
data Result : Type where
  ||| Operation succeeded
  Ok : Result
  ||| Generic error
  Error : Result
  ||| Invalid parameter provided
  InvalidParam : Result
  ||| Out of memory
  OutOfMemory : Result
  ||| Null pointer encountered
  NullPointer : Result
  ||| Consent not granted for this operation
  ConsentRequired : Result
  ||| Accessibility check failed (element does not meet target WCAG level)
  AccessibilityFailed : Result
  ||| Locale not supported or string extraction failed
  I18nError : Result

||| The C integer each constructor crosses the seam as (a 32-bit C `int`;
||| every code is non-negative)
public export
resultCode : Result -> Bits32
resultCode Ok                  = 0
resultCode Error               = 1
resultCode InvalidParam        = 2
resultCode OutOfMemory         = 3
resultCode NullPointer         = 4
resultCode ConsentRequired     = 5
resultCode AccessibilityFailed = 6
resultCode I18nError           = 7

||| Decode a C integer from the seam. Anything outside the table is Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just ConsentRequired
fromCode 6 = Just AccessibilityFailed
fromCode 7 = Just I18nError
fromCode _ = Nothing

||| The code table round-trips: decoding what we encode gives back the
||| constructor
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok                  = Refl
fromCodeResultCode Error               = Refl
fromCodeResultCode InvalidParam        = Refl
fromCodeResultCode OutOfMemory         = Refl
fromCodeResultCode NullPointer         = Refl
fromCodeResultCode ConsentRequired     = Refl
fromCodeResultCode AccessibilityFailed = Refl
fromCodeResultCode I18nError           = Refl

||| `Just` is injective (local, so the proof below needs no extra import)
justInjective : {0 x, y : a} -> Just x = Just y -> x = y
justInjective Refl = Refl

||| No two constructors share a code
export
resultCodeInjective : (a, b : Result) -> resultCode a = resultCode b -> a = b
resultCodeInjective a b prf =
  justInjective (trans (sym (fromCodeResultCode a))
                       (trans (cong fromCode prf) (fromCodeResultCode b)))

||| Results are decidably equal (one clause per pair)
public export
DecEq Result where
  decEq Ok Ok = Yes Refl
  decEq Ok Error = No (\case Refl impossible)
  decEq Ok InvalidParam = No (\case Refl impossible)
  decEq Ok OutOfMemory = No (\case Refl impossible)
  decEq Ok NullPointer = No (\case Refl impossible)
  decEq Ok ConsentRequired = No (\case Refl impossible)
  decEq Ok AccessibilityFailed = No (\case Refl impossible)
  decEq Ok I18nError = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error ConsentRequired = No (\case Refl impossible)
  decEq Error AccessibilityFailed = No (\case Refl impossible)
  decEq Error I18nError = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam ConsentRequired = No (\case Refl impossible)
  decEq InvalidParam AccessibilityFailed = No (\case Refl impossible)
  decEq InvalidParam I18nError = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory ConsentRequired = No (\case Refl impossible)
  decEq OutOfMemory AccessibilityFailed = No (\case Refl impossible)
  decEq OutOfMemory I18nError = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer ConsentRequired = No (\case Refl impossible)
  decEq NullPointer AccessibilityFailed = No (\case Refl impossible)
  decEq NullPointer I18nError = No (\case Refl impossible)
  decEq ConsentRequired Ok = No (\case Refl impossible)
  decEq ConsentRequired Error = No (\case Refl impossible)
  decEq ConsentRequired InvalidParam = No (\case Refl impossible)
  decEq ConsentRequired OutOfMemory = No (\case Refl impossible)
  decEq ConsentRequired NullPointer = No (\case Refl impossible)
  decEq ConsentRequired ConsentRequired = Yes Refl
  decEq ConsentRequired AccessibilityFailed = No (\case Refl impossible)
  decEq ConsentRequired I18nError = No (\case Refl impossible)
  decEq AccessibilityFailed Ok = No (\case Refl impossible)
  decEq AccessibilityFailed Error = No (\case Refl impossible)
  decEq AccessibilityFailed InvalidParam = No (\case Refl impossible)
  decEq AccessibilityFailed OutOfMemory = No (\case Refl impossible)
  decEq AccessibilityFailed NullPointer = No (\case Refl impossible)
  decEq AccessibilityFailed ConsentRequired = No (\case Refl impossible)
  decEq AccessibilityFailed AccessibilityFailed = Yes Refl
  decEq AccessibilityFailed I18nError = No (\case Refl impossible)
  decEq I18nError Ok = No (\case Refl impossible)
  decEq I18nError Error = No (\case Refl impossible)
  decEq I18nError InvalidParam = No (\case Refl impossible)
  decEq I18nError OutOfMemory = No (\case Refl impossible)
  decEq I18nError NullPointer = No (\case Refl impossible)
  decEq I18nError ConsentRequired = No (\case Refl impossible)
  decEq I18nError AccessibilityFailed = No (\case Refl impossible)
  decEq I18nError I18nError = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle for library resources.
||| It carries an erased proof that the pointer is non-null.
public export
record Handle where
  constructor MkHandle
  ptr : Bits64
  0 prf : So (ptr /= 0)

||| Returns Nothing if pointer is null
public export
createHandle : Bits64 -> Maybe Handle
createHandle 0 = Nothing
createHandle ptr = case decSo (ptr /= 0) of
  Yes p => Just (MkHandle ptr p)
  No _ => Nothing

--------------------------------------------------------------------------------
-- C-Types Mapping
--------------------------------------------------------------------------------

||| Tagged types for C-FFI boundary
public export
data CType = CInt | CUInt | CLong | CULong | CPtrType

||| Pointer type for platform. It is `Bits64` for every platform, including
||| WASM, whose `ptrSize` is 32.
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64

--------------------------------------------------------------------------------
-- Round-trip Lemmas
--------------------------------------------------------------------------------

namespace Verify

  ||| Consent type round-trips through integer encoding
  export
  consentRoundTrip : (ct : ConsentType) -> consentFromInt (consentToInt ct) = Just ct
  consentRoundTrip OptIn      = Refl
  consentRoundTrip OptOut     = Refl
  consentRoundTrip Withdraw   = Refl
  consentRoundTrip AuditTrail = Refl

  ||| WCAG level round-trips through integer encoding
  export
  wcagRoundTrip : (wl : WCAGLevel) -> wcagFromInt (wcagToInt wl) = Just wl
  wcagRoundTrip A   = Refl
  wcagRoundTrip AA  = Refl
  wcagRoundTrip AAA = Refl

  ||| Result code round-trips through integer encoding
  export
  resultRoundTrip : (r : Result) -> fromCode (resultCode r) = Just r
  resultRoundTrip r = fromCodeResultCode r
