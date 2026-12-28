-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Iseriser
|||
||| This module defines the core types for the iseriser meta-framework: the
||| language description input, the templates and generated -iser artifacts,
||| result codes and an opaque handle.
|||
||| Its Zig side is src/interface/ffi/src/main.zig: `resultCode` uses the same
||| integers as the Zig `Result` enum there.

module Abi.Types

import Data.Bits
import Data.List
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

||| Current target platform. Fixed to Linux; nothing detects it.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- Language Model Types
--------------------------------------------------------------------------------

||| Type system features that a target language may have.
public export
data TypeSystemFeature : Type where
  ||| Dependent types (Idris2, Lean, Agda)
  DependentTypes : TypeSystemFeature
  ||| Linear/affine types (Rust, Pony, ATS)
  LinearTypes : TypeSystemFeature
  ||| Refinement types (Dafny, Liquid Haskell)
  RefinementTypes : TypeSystemFeature
  ||| Session types (concurrent protocol safety)
  SessionTypes : TypeSystemFeature
  ||| Algebraic data types (most ML-family languages)
  AlgebraicTypes : TypeSystemFeature
  ||| Array/tensor types (BQN, Futhark, Julia)
  ArrayTypes : TypeSystemFeature
  ||| Simple types (basic type checking only)
  SimpleTypes : TypeSystemFeature
  ||| Gradual types (optional type annotations)
  GradualTypes : TypeSystemFeature

||| Compilation targets for the target language.
||| Determines the calling convention and FFI shape.
public export
data CompilationTarget : Type where
  ||| Compiles to native code via C ABI
  NativeC : CompilationTarget
  ||| Runs on the BEAM VM (Erlang, Elixir, Gleam)
  BEAM : CompilationTarget
  ||| Runs on the JVM
  JVM : CompilationTarget
  ||| Compiles to WebAssembly
  WASMTarget : CompilationTarget
  ||| Compiles to JavaScript
  JavaScript : CompilationTarget
  ||| Interpreted language with C extension API
  Interpreted : CompilationTarget
  ||| GPU-targeted (Futhark, Halide)
  GPU : CompilationTarget

||| The description of a target language that iseriser takes as input.
public export
record LanguageModel where
  constructor MkLanguageModel
  ||| The name of the target language (e.g., "Chapel", "Julia", "BQN")
  name : String
  ||| Type system features the language supports
  typeFeatures : List TypeSystemFeature
  ||| Primary compilation target
  target : CompilationTarget
  ||| Key primitives that need FFI bindings
  primitives : List String
  ||| Calling convention identifier (e.g., "c", "system", "beam_nif")
  callingConvention : String

||| Proof that a language model has at least one type feature.
||| It can only be built when `typeFeatures` is not the empty list.
public export
data HasTypeFeatures : LanguageModel -> Type where
  NonEmptyFeatures : {model : LanguageModel} ->
    NonEmpty (typeFeatures model) ->
    HasTypeFeatures model

--------------------------------------------------------------------------------
-- Template Types
--------------------------------------------------------------------------------

||| An iser template represents a single file to be generated.
public export
record IserTemplate where
  constructor MkIserTemplate
  ||| Relative path in the generated repo (e.g., "src/main.rs")
  outputPath : String
  ||| Template source (Handlebars template content)
  templateContent : String
  ||| Whether this template is language-specific or universal
  isLanguageSpecific : Bool

||| Proof that a template has a non-empty output path
public export
data ValidTemplate : IserTemplate -> Type where
  TemplateOk : {tmpl : IserTemplate} ->
    So (length (outputPath tmpl) > 0) ->
    ValidTemplate tmpl

||| A generated artifact is a resolved template with concrete content.
public export
record GeneratedArtifact where
  constructor MkGeneratedArtifact
  ||| Relative path in the generated repo
  outputPath : String
  ||| Rendered content (all placeholders resolved)
  content : String
  ||| Size in bytes of the rendered content
  sizeBytes : Nat

||| A marker for an artifact with all placeholders resolved. It places no
||| condition on the content: it can be built for any artifact, including one
||| that still contains `{{` or `}}`.
public export
data FullyResolved : GeneratedArtifact -> Type where
  Resolved : {art : GeneratedArtifact} ->
    -- Nothing here searches for unresolved markers
    FullyResolved art

--------------------------------------------------------------------------------
-- Result Codes
--------------------------------------------------------------------------------

||| Result codes for FFI operations. One constructor per case of the Zig
||| `Result = enum(c_int)`, in its order.
public export
data Result : Type where
  ||| Operation succeeded
  Ok : Result
  ||| Generic error
  Error : Result
  ||| Invalid language description
  InvalidLanguage : Result
  ||| Template expansion failed
  TemplateError : Result
  ||| Output directory not writable
  OutputError : Result
  ||| Null pointer encountered
  NullPointer : Result

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidLanguage = 2
resultCode TemplateError = 3
resultCode OutputError = 4
resultCode NullPointer = 5

||| Decode a C integer from the seam. Anything outside the table is Nothing:
||| the caller decides what an unknown code means.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidLanguage
fromCode 3 = Just TemplateError
fromCode 4 = Just OutputError
fromCode 5 = Just NullPointer
fromCode _ = Nothing

||| The code table round-trips: decoding what we encode gives back the
||| constructor.
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidLanguage = Refl
fromCodeResultCode TemplateError = Refl
fromCodeResultCode OutputError = Refl
fromCodeResultCode NullPointer = Refl

||| `Just` is injective (local, so the proof below needs no extra import).
justInjective : {0 x, y : a} -> Just x = Just y -> x = y
justInjective Refl = Refl

||| No two constructors share a code.
export
resultCodeInjective : (a, b : Result) -> resultCode a = resultCode b -> a = b
resultCodeInjective a b prf =
  justInjective (trans (sym (fromCodeResultCode a))
                       (trans (cong fromCode prf) (fromCodeResultCode b)))

||| Results are decidably equal (one clause per pair)
public export
implementation DecEq Result where
  decEq Ok Ok = Yes Refl
  decEq Ok Error = No (\case Refl impossible)
  decEq Ok InvalidLanguage = No (\case Refl impossible)
  decEq Ok TemplateError = No (\case Refl impossible)
  decEq Ok OutputError = No (\case Refl impossible)
  decEq Ok NullPointer = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidLanguage = No (\case Refl impossible)
  decEq Error TemplateError = No (\case Refl impossible)
  decEq Error OutputError = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq InvalidLanguage Ok = No (\case Refl impossible)
  decEq InvalidLanguage Error = No (\case Refl impossible)
  decEq InvalidLanguage InvalidLanguage = Yes Refl
  decEq InvalidLanguage TemplateError = No (\case Refl impossible)
  decEq InvalidLanguage OutputError = No (\case Refl impossible)
  decEq InvalidLanguage NullPointer = No (\case Refl impossible)
  decEq TemplateError Ok = No (\case Refl impossible)
  decEq TemplateError Error = No (\case Refl impossible)
  decEq TemplateError InvalidLanguage = No (\case Refl impossible)
  decEq TemplateError TemplateError = Yes Refl
  decEq TemplateError OutputError = No (\case Refl impossible)
  decEq TemplateError NullPointer = No (\case Refl impossible)
  decEq OutputError Ok = No (\case Refl impossible)
  decEq OutputError Error = No (\case Refl impossible)
  decEq OutputError InvalidLanguage = No (\case Refl impossible)
  decEq OutputError TemplateError = No (\case Refl impossible)
  decEq OutputError OutputError = Yes Refl
  decEq OutputError NullPointer = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidLanguage = No (\case Refl impossible)
  decEq NullPointer TemplateError = No (\case Refl impossible)
  decEq NullPointer OutputError = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle to an iseriser generation context
||| Invariant: Handle pointer must be non-null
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

||| Pointer type for platform. It is Bits64 for every platform, including
||| those where `ptrSize` is 32.
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64

--------------------------------------------------------------------------------
-- Generation Completeness
--------------------------------------------------------------------------------

||| The set of artifact categories that a generated -iser must contain.
public export
data ArtifactCategory : Type where
  CargoToml : ArtifactCategory
  RustSource : ArtifactCategory
  Idris2ABI : ArtifactCategory
  ZigFFI : ArtifactCategory
  CIWorkflows : ArtifactCategory
  Documentation : ArtifactCategory
  RSRGovernance : ArtifactCategory

||| A marker for a generation that produced all required artifact categories.
||| It places no condition on the list: it can be built for any list,
||| including the empty one.
public export
data GenerationComplete : List ArtifactCategory -> Type where
  AllCategoriesPresent :
    (cats : List ArtifactCategory) ->
    -- Nothing here checks membership of the 7 categories
    GenerationComplete cats

--------------------------------------------------------------------------------
-- Input and Output Checks
--------------------------------------------------------------------------------

namespace Verify

  ||| Check that a language model has a non-empty name and at least one
  ||| primitive
  export
  verifyLanguageModel : LanguageModel -> Either String ()
  verifyLanguageModel model =
    if length (name model) == 0
      then Left "Language name must not be empty"
      else if length (primitives model) == 0
        then Left "Language must declare at least one primitive"
        else Right ()

  ||| Check that every artifact has a non-empty output path. Content and
  ||| placeholders are not looked at.
  export
  verifyArtifacts : List GeneratedArtifact -> Either String ()
  verifyArtifacts [] = Right ()
  verifyArtifacts (a :: as) =
    -- Only the path is checked
    if length (outputPath a) == 0
      then Left "Artifact has empty output path"
      else verifyArtifacts as
