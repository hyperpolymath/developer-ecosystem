-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Dafniser
|||
||| This module defines the Application Binary Interface (ABI) types used
||| by Dafniser to represent Dafny verification concepts: preconditions,
||| postconditions, loop invariants, ghost variables, lemmas, and
||| verification results.
|||
||| These are descriptions of data. Nothing here runs Dafny or Z3, or states
||| that any specification has been verified. Of these types, the Zig side
||| (src/main.zig of the FFI directory) has its own counterparts of `Result`,
||| `DafnyTarget`, the tags of `VerificationResult` and the handle.
|||
||| This module also holds one FFI binding (namespace `Foreign`). Its symbol,
||| dafniser_compile, is not exported by the Zig side.
|||
||| @see https://dafny.org for Dafny language reference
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

||| Current target platform. Fixed to Linux; nothing detects it.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- Core Result Types
--------------------------------------------------------------------------------

||| Result codes for FFI operations. One constructor per case of the Zig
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

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4

||| Decode a C integer. Unknown codes give Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode _ = Nothing

||| Decoding the code of a constructor gives back that constructor
public export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl

public export
justInjective : {0 x, y : a} -> Just x = Just y -> x = y
justInjective Refl = Refl

||| No two constructors share a code
public export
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
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle for library resources.
||| It carries an erased proof that the pointer is not null. This says nothing
||| about whether the pointer is still live.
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

||| Pointer type for platform
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64 -- Always 64-bit here, including for WASM

--------------------------------------------------------------------------------
-- Dafny Verification Concepts
--------------------------------------------------------------------------------

||| A precondition (`requires` clause) bound to a named function.
||| The expression is stored as a string representation of the Dafny
||| boolean expression.  The `functionName` field identifies which
||| method this precondition guards.
public export
record Precondition where
  constructor MkPrecondition
  ||| Name of the function this precondition applies to
  functionName : String
  ||| The boolean expression (Dafny `requires` clause body)
  expression : String
  ||| Human-readable description of what the precondition means
  description : String


||| A postcondition (`ensures` clause) bound to a named function.
||| Dafny's task is to prove that if the preconditions hold on entry, then
||| all postconditions hold on exit.
public export
record Postcondition where
  constructor MkPostcondition
  ||| Name of the function this postcondition applies to
  functionName : String
  ||| The boolean expression (Dafny `ensures` clause body)
  expression : String
  ||| Human-readable description of what the postcondition states
  description : String

||| A loop invariant (`invariant` annotation on a while/for loop).
||| Dafny uses Z3 to check that the invariant holds on loop entry and is
||| preserved by every iteration.
public export
record LoopInvariant where
  constructor MkLoopInvariant
  ||| Name of the function containing this loop
  functionName : String
  ||| Zero-based index of the loop within the function body
  loopIndex : Nat
  ||| The boolean expression (Dafny `invariant` clause body)
  expression : String
  ||| Human-readable description
  description : String

||| A ghost variable — exists only for specification purposes.
||| Ghost variables appear in requires/ensures/invariant clauses
||| but are erased during compilation to the target language.
public export
record GhostVariable where
  constructor MkGhostVariable
  ||| Variable name
  name : String
  ||| Dafny type of the ghost variable (e.g. "seq<int>", "set<int>")
  dafnyType : String
  ||| Initialiser expression (Dafny syntax)
  initialiser : String
  ||| Scope: which function or module owns this ghost variable
  scope : String

||| A lemma — a proof obligation that Z3 discharges to establish
||| a property used by other proofs.  Lemmas have requires/ensures
||| but no runtime effect.
public export
record Lemma where
  constructor MkLemma
  ||| Lemma name (intended to be unique within the module; not checked here)
  name : String
  ||| Preconditions of the lemma
  requires : List String
  ||| What the lemma states
  ensures : List String
  ||| Names of lemmas this one depends on (intended to form a DAG; not checked
  ||| here)
  dependencies : List String
  ||| Human-readable explanation of the proof strategy
  proofHint : String

||| Outcome of Z3 verification for a single function or lemma.
public export
data VerificationResult : Type where
  ||| All contracts verified successfully
  Verified : (functionName : String) -> (timeMs : Nat) -> VerificationResult
  ||| Z3 found a counterexample violating a contract
  Counterexample : (functionName : String) -> (clause : String) -> (witness : String) -> VerificationResult
  ||| Z3 exceeded the time or resource limit
  Timeout : (functionName : String) -> (limitMs : Nat) -> VerificationResult
  ||| Dafny reported an internal error
  InternalError : (functionName : String) -> (message : String) -> VerificationResult

||| Check whether a verification result indicates success
public export
isVerified : VerificationResult -> Bool
isVerified (Verified _ _) = True
isVerified _ = False

||| Extract the function name from any verification result
public export
resultFunction : VerificationResult -> String
resultFunction (Verified fn _) = fn
resultFunction (Counterexample fn _ _) = fn
resultFunction (Timeout fn _) = fn
resultFunction (InternalError fn _) = fn

--------------------------------------------------------------------------------
-- Dafny Target Languages
--------------------------------------------------------------------------------

||| Languages that Dafny can compile to
public export
data DafnyTarget = CSharp | Java | Go | Python | JavaScript

||| String representation of target (for Dafny CLI flags)
public export
targetFlag : DafnyTarget -> String
targetFlag CSharp = "cs"
targetFlag Java = "java"
targetFlag Go = "go"
targetFlag Python = "py"
targetFlag JavaScript = "js"

||| Targets are decidably equal (one clause per pair)
public export
DecEq DafnyTarget where
  decEq CSharp CSharp = Yes Refl
  decEq CSharp Java = No (\case Refl impossible)
  decEq CSharp Go = No (\case Refl impossible)
  decEq CSharp Python = No (\case Refl impossible)
  decEq CSharp JavaScript = No (\case Refl impossible)
  decEq Java CSharp = No (\case Refl impossible)
  decEq Java Java = Yes Refl
  decEq Java Go = No (\case Refl impossible)
  decEq Java Python = No (\case Refl impossible)
  decEq Java JavaScript = No (\case Refl impossible)
  decEq Go CSharp = No (\case Refl impossible)
  decEq Go Java = No (\case Refl impossible)
  decEq Go Go = Yes Refl
  decEq Go Python = No (\case Refl impossible)
  decEq Go JavaScript = No (\case Refl impossible)
  decEq Python CSharp = No (\case Refl impossible)
  decEq Python Java = No (\case Refl impossible)
  decEq Python Go = No (\case Refl impossible)
  decEq Python Python = Yes Refl
  decEq Python JavaScript = No (\case Refl impossible)
  decEq JavaScript CSharp = No (\case Refl impossible)
  decEq JavaScript Java = No (\case Refl impossible)
  decEq JavaScript Go = No (\case Refl impossible)
  decEq JavaScript Python = No (\case Refl impossible)
  decEq JavaScript JavaScript = Yes Refl

--------------------------------------------------------------------------------
-- Specification Tree
--------------------------------------------------------------------------------

||| A complete specification for a single function, grouping all
||| Dafny verification annotations.
public export
record FunctionSpec where
  constructor MkFunctionSpec
  ||| Function name
  name : String
  ||| Return type (Dafny syntax)
  returnType : String
  ||| Parameter names and types (Dafny syntax). Not called `parameters`,
  ||| which is a reserved word in Idris 2.
  params : List (String, String)
  ||| Preconditions (`requires` clauses)
  preconditions : List Precondition
  ||| Postconditions (`ensures` clauses)
  postconditions : List Postcondition
  ||| Loop invariants (indexed by loop position)
  loopInvariants : List LoopInvariant
  ||| Ghost variables scoped to this function
  ghostVariables : List GhostVariable
  ||| Lemmas supporting this function's verification
  lemmas : List Lemma
  ||| Optional `decreases` annotation for termination proof
  decreasesAnnotation : Maybe String

||| A complete specification tree extracted from the manifest.
||| Contains all functions and their verification annotations.
public export
record SpecTree where
  constructor MkSpecTree
  ||| Module name for generated Dafny code
  moduleName : String
  ||| Target language for compilation
  target : DafnyTarget
  ||| All function specifications
  functions : List FunctionSpec
  ||| Module-level ghost variables
  moduleGhosts : List GhostVariable
  ||| Module-level lemmas (shared across functions)
  moduleLemmas : List Lemma


--------------------------------------------------------------------------------
-- FFI Declarations (bridging to Zig)
--------------------------------------------------------------------------------

namespace Foreign

  ||| External: compile a Dafny source file and return verification result.
  ||| The Zig side does not export this symbol.
  export
  %foreign "C:dafniser_compile, libdafniser"
  prim__compile : Bits64 -> PrimIO Bits32

  ||| Wrapper over `prim__compile`. It returns Right with whatever integer
  ||| comes back; no value is treated as an error.
  export
  compile : Handle -> IO (Either Result Bits32)
  compile h = do
    result <- primIO (prim__compile h.ptr)
    pure (Right result)

--------------------------------------------------------------------------------
-- Status Messages
--------------------------------------------------------------------------------

namespace Verify

  ||| Print a note about ABI sizes. Checks nothing.
  export
  verifySizes : IO ()
  verifySizes = do
    putStrLn "Dafniser ABI sizes: nothing is checked at run time"

  ||| Print a note about struct alignments. Checks nothing.
  export
  verifyAlignments : IO ()
  verifyAlignments = do
    putStrLn "Dafniser ABI alignments: nothing is checked at run time"
