-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Nimiser
|||
||| This module defines the Application Binary Interface (ABI) for the
||| Nimiser code generation pipeline. Types model Nim's compile-time
||| metaprogramming constructs (templates, macros, generics) and the
||| C backend output.
|||
||| @see https://nim-lang.org/docs/manual.html for Nim documentation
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

||| Target platform. It is fixed to Linux; nothing detects it.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- Nim Metaprogramming Types
--------------------------------------------------------------------------------

||| Nim calling conventions supported for C export
public export
data NimCallingConvention = Cdecl | Stdcall | Safecall | Inline | Noconv

||| Convert calling convention to Nim pragma string
public export
conventionPragma : NimCallingConvention -> String
conventionPragma Cdecl    = "{.cdecl.}"
conventionPragma Stdcall  = "{.stdcall.}"
conventionPragma Safecall = "{.safecall.}"
conventionPragma Inline   = "{.inline.}"
conventionPragma Noconv   = ""

-- The kinds are in a namespace of their own because the constructor NimObject
-- would otherwise clash with the record NimObject below.
namespace NimTypeKind

  ||| Nim type categories relevant to C ABI export
  public export
  data NimTypeKind
    = NimInt         -- int, int8, int16, int32, int64
    | NimUint        -- uint, uint8, uint16, uint32, uint64
    | NimFloat       -- float32, float64
    | NimBool        -- bool (maps to C _Bool or int)
    | NimChar        -- char (maps to C char)
    | NimString      -- string (Nim GC-managed, exported as cstring)
    | NimCString     -- cstring (raw C pointer)
    | NimPtr         -- ptr T (untracked pointer)
    | NimRef         -- ref T (GC-tracked reference)
    | NimArray       -- array[N, T] (fixed-size)
    | NimSeq         -- seq[T] (dynamic, GC-managed)
    | NimObject      -- object (value type, C struct)
    | NimEnum        -- enum (maps to C enum or int)
    | NimProc        -- proc (function pointer)
    | NimDistinct    -- distinct T (newtype wrapper)

||| A Nim template definition: compile-time substitution.
||| Nim templates are hygienic and expanded inline at every call site.
public export
record NimTemplate where
  constructor MkNimTemplate
  ||| Template name (becomes an identifier in generated Nim)
  name : String
  ||| Number of type parameters
  typeParams : Nat
  ||| Number of value parameters
  valueParams : Nat
  ||| Whether the template is exported (`*` suffix in Nim)
  exported : Bool
  ||| Calling convention for exported C functions
  convention : NimCallingConvention

||| A Nim macro definition — AST-level compile-time code transformation
||| Macros receive and return NimNode (the Nim AST type).
public export
record NimMacro where
  constructor MkNimMacro
  ||| Macro name
  name : String
  ||| Number of AST parameters
  astParams : Nat
  ||| Whether this macro is a statement macro (vs expression macro)
  isStatementMacro : Bool
  ||| Whether the macro output should be {.exportc.} annotated
  generatesExport : Bool

||| Nim compile-time AST node kinds relevant to code generation
||| Mirrors a subset of Nim's NimNodeKind enum.
public export
data CompileTimeAST
  = ASTNone                        -- Empty node
  | ASTIdent String                -- Identifier
  | ASTIntLit Integer              -- Integer literal
  | ASTFloatLit Double             -- Float literal
  | ASTStrLit String               -- String literal
  | ASTCall String (List CompileTimeAST)    -- Function/template call
  | ASTPragma String               -- Pragma annotation
  | ASTStmtList (List CompileTimeAST)       -- Statement block
  | ASTTypeDef String CompileTimeAST        -- Type definition
  | ASTProcDef String (List (String, CompileTimeAST)) CompileTimeAST  -- Procedure
  | ASTExportC String              -- {.exportc: "name".} annotation

||| C backend configuration for Nim compilation
public export
record CBackend where
  constructor MkCBackend
  ||| Target: "c", "cpp", "objc"
  target : String
  ||| Optimisation level: "none", "speed", "size"
  optimisation : String
  ||| Whether to produce a static library (.a)
  staticLib : Bool
  ||| Whether to produce a shared library (.so/.dylib/.dll)
  sharedLib : Bool
  ||| Whether to generate C headers
  generateHeaders : Bool
  ||| Additional Nim compiler flags (e.g., "--gc:arc", "--panics:on")
  extraFlags : List String

||| A Nim generic type parameter with constraints
public export
record NimGenericParam where
  constructor MkNimGenericParam
  ||| Parameter name (e.g., "T")
  name : String
  ||| Optional concept constraint (e.g., "SomeInteger")
  constraint : Maybe String

||| A complete Nim generic definition — monomorphised at compile time
public export
record NimGeneric where
  constructor MkNimGeneric
  ||| Generic name
  name : String
  ||| Type parameters with optional constraints
  params : List NimGenericParam
  ||| Whether this generic is exported
  exported : Bool
  ||| Calling convention for instantiated exports
  convention : NimCallingConvention

--------------------------------------------------------------------------------
-- Result Codes
--------------------------------------------------------------------------------

||| Result codes for FFI operations. One constructor per case of the Zig
||| `Result = enum(c_int)` in src/interface/ffi/src/main.zig, in its order.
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
  ||| Nim compilation failed
  CompilationFailed : Result
  ||| Template instantiation error
  TemplateError : Result
  ||| Macro expansion error
  MacroError : Result

||| The C integer each constructor crosses the seam as.
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode CompilationFailed = 5
resultCode TemplateError = 6
resultCode MacroError = 7

||| Decode a C integer from the seam. Anything outside the table is Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just CompilationFailed
fromCode 6 = Just TemplateError
fromCode 7 = Just MacroError
fromCode _ = Nothing

||| Decoding an encoded constructor gives back that constructor.
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl
fromCodeResultCode CompilationFailed = Refl
fromCodeResultCode TemplateError = Refl
fromCodeResultCode MacroError = Refl

||| `Just` is injective (local, so the proof below needs no extra import).
justInjective : {0 x, y : a} -> Just x = Just y -> x = y
justInjective Refl = Refl

||| No two constructors share a code.
export
resultCodeInjective : (a, b : Result) -> resultCode a = resultCode b -> a = b
resultCodeInjective a b prf =
  justInjective (trans (sym (fromCodeResultCode a))
                       (trans (cong fromCode prf) (fromCodeResultCode b)))

||| Results are decidably equal
public export
DecEq Result where
  decEq Ok Ok = Yes Refl
  decEq Ok Error = No (\case Refl impossible)
  decEq Ok InvalidParam = No (\case Refl impossible)
  decEq Ok OutOfMemory = No (\case Refl impossible)
  decEq Ok NullPointer = No (\case Refl impossible)
  decEq Ok CompilationFailed = No (\case Refl impossible)
  decEq Ok TemplateError = No (\case Refl impossible)
  decEq Ok MacroError = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error CompilationFailed = No (\case Refl impossible)
  decEq Error TemplateError = No (\case Refl impossible)
  decEq Error MacroError = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam CompilationFailed = No (\case Refl impossible)
  decEq InvalidParam TemplateError = No (\case Refl impossible)
  decEq InvalidParam MacroError = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory CompilationFailed = No (\case Refl impossible)
  decEq OutOfMemory TemplateError = No (\case Refl impossible)
  decEq OutOfMemory MacroError = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer CompilationFailed = No (\case Refl impossible)
  decEq NullPointer TemplateError = No (\case Refl impossible)
  decEq NullPointer MacroError = No (\case Refl impossible)
  decEq CompilationFailed Ok = No (\case Refl impossible)
  decEq CompilationFailed Error = No (\case Refl impossible)
  decEq CompilationFailed InvalidParam = No (\case Refl impossible)
  decEq CompilationFailed OutOfMemory = No (\case Refl impossible)
  decEq CompilationFailed NullPointer = No (\case Refl impossible)
  decEq CompilationFailed CompilationFailed = Yes Refl
  decEq CompilationFailed TemplateError = No (\case Refl impossible)
  decEq CompilationFailed MacroError = No (\case Refl impossible)
  decEq TemplateError Ok = No (\case Refl impossible)
  decEq TemplateError Error = No (\case Refl impossible)
  decEq TemplateError InvalidParam = No (\case Refl impossible)
  decEq TemplateError OutOfMemory = No (\case Refl impossible)
  decEq TemplateError NullPointer = No (\case Refl impossible)
  decEq TemplateError CompilationFailed = No (\case Refl impossible)
  decEq TemplateError TemplateError = Yes Refl
  decEq TemplateError MacroError = No (\case Refl impossible)
  decEq MacroError Ok = No (\case Refl impossible)
  decEq MacroError Error = No (\case Refl impossible)
  decEq MacroError InvalidParam = No (\case Refl impossible)
  decEq MacroError OutOfMemory = No (\case Refl impossible)
  decEq MacroError NullPointer = No (\case Refl impossible)
  decEq MacroError CompilationFailed = No (\case Refl impossible)
  decEq MacroError TemplateError = No (\case Refl impossible)
  decEq MacroError MacroError = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle for library resources.
||| The record carries an erased proof that the pointer is not zero.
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
-- Nim Object Layout
--------------------------------------------------------------------------------

||| A field in a Nim object type (maps to C struct field)
public export
record NimField where
  constructor MkNimField
  fieldName : String
  fieldType : NimTypeKind
  bitWidth : Nat          -- Size in bits (e.g., 32 for int32)
  isPacked : Bool         -- Whether {.packed.} pragma applies
  alignOverride : Maybe Nat  -- Optional {.align: N.} pragma

||| A Nim object definition that will be exported as a C struct
public export
record NimObject where
  constructor MkNimObject
  objectName : String
  fields : List NimField
  isPacked : Bool         -- {.packed.} on the whole object
  isInheritable : Bool    -- Whether it uses `of RootObj`
  exportName : Maybe String  -- Optional {.exportc: "name".}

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
-- Nim-Specific Struct Layout
--------------------------------------------------------------------------------

||| A Nim object exported as C struct
||| Includes Nim-specific pragma information
public export
record NimExportedStruct where
  constructor MkNimExportedStruct
  ||| Nim object name
  nimName : String
  ||| C export name (from {.exportc.})
  cName : String
  ||| Fields with types and layout
  fields : List NimField
  ||| Whether {.packed.} is applied
  packed : Bool
  ||| Explicit alignment override
  alignment : Maybe Nat

--------------------------------------------------------------------------------
-- FFI Declarations
--------------------------------------------------------------------------------

||| External C functions of the Nimiser library (library lifecycle).
namespace Foreign

  ||| Initialise the Nim-generated library
  export
  %foreign "C:nimiser_init, libnimiser"
  prim__nimiserInit : PrimIO Bits64

  ||| Free the Nim-generated library resources
  export
  %foreign "C:nimiser_free, libnimiser"
  prim__nimiserFree : Bits64 -> PrimIO ()

  ||| Wrapper around library init
  export
  nimiserInit : IO (Maybe Handle)
  nimiserInit = do
    ptr <- primIO prim__nimiserInit
    pure (createHandle ptr)

  ||| Wrapper around library free
  export
  nimiserFree : Handle -> IO ()
  nimiserFree h = primIO (prim__nimiserFree h.ptr)

--------------------------------------------------------------------------------
-- Checks on definitions
--------------------------------------------------------------------------------

||| Runtime checks on the definitions above
namespace Verify

  ||| Reject a Nim template definition with an empty name. Nothing else is checked.
  export
  verifyTemplate : NimTemplate -> Either String ()
  verifyTemplate t =
    if t.name == ""
      then Left "Template name must not be empty"
      else Right ()

  ||| Reject a Nim macro definition with an empty name. Nothing else is checked.
  export
  verifyMacro : NimMacro -> Either String ()
  verifyMacro m =
    if m.name == ""
      then Left "Macro name must not be empty"
      else Right ()

  ||| Reject a backend target other than "c", "cpp" or "objc"
  export
  verifyCBackend : CBackend -> Either String ()
  verifyCBackend cb =
    if cb.target == "c" || cb.target == "cpp" || cb.target == "objc"
      then Right ()
      else Left ("Unknown Nim backend target: " ++ cb.target)

  ||| Print a message about struct sizes. Runs no check.
  export
  verifySizes : IO ()
  verifySizes = do
    putStrLn "Nimiser ABI sizes: no check is run here"

  ||| Print a message about struct alignments. Runs no check.
  export
  verifyAlignments : IO ()
  verifyAlignments = do
    putStrLn "Nimiser ABI alignments: no check is run here"
