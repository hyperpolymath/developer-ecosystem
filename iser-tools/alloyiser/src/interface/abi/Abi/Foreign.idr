-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Foreign Function Interface Declarations for Alloyiser
|||
||| This module declares the C functions intended to bridge alloyiser's Rust CLI
||| to the Alloy Analyzer (which runs on the JVM), with wrappers for:
|||
||| 1. Model lifecycle: create and dispose Alloy model handles
||| 2. Model construction: add signatures, fields, facts, assertions
||| 3. Analyzer invocation: run the analyzer, retrieve counterexamples
||| 4. Result extraction: read counterexample names, atom counts and
|||    descriptions
|||
||| NONE of the `alloyiser_*` symbols bound here is exported under that name by
||| the Zig source (src/main.zig of the FFI directory). That file still has an
||| unfilled template placeholder where the library name belongs, and has no
||| counterpart at all for the model, analyzer or counterexample functions.
||| The comments on the bindings below therefore describe the intended
||| behaviour of the C side, not behaviour that has been observed.

module Abi.Foreign

import Abi.Types
import Abi.Layout

%default total

--------------------------------------------------------------------------------
-- Model Lifecycle
--------------------------------------------------------------------------------

||| Create a new empty Alloy model.
||| Returns a handle to the model, or null on allocation failure.
export
%foreign "C:alloyiser_model_create, liballoyiser"
prim__modelCreate : String -> PrimIO Bits64

||| Wrapper: create a new Alloy model with the given module name
export
modelCreate : (moduleName : String) -> IO (Maybe Handle)
modelCreate name = do
  ptr <- primIO (prim__modelCreate name)
  pure (createHandle ptr)

||| Dispose of a model and free all associated memory.
||| After this call, the handle is invalid — do not reuse.
export
%foreign "C:alloyiser_model_free, liballoyiser"
prim__modelFree : Bits64 -> PrimIO ()

||| Wrapper: free a model handle
export
modelFree : Handle -> IO ()
modelFree h = primIO (prim__modelFree h.ptr)

--------------------------------------------------------------------------------
-- Signature Operations
--------------------------------------------------------------------------------

||| Add a signature to the model.
||| Parameters: model handle, sig name, is_abstract (0/1), parent name (or "")
||| Returns: 0 on success, error code on failure
export
%foreign "C:alloyiser_add_sig, liballoyiser"
prim__addSig : Bits64 -> String -> Bits32 -> String -> PrimIO Bits32

||| Wrapper: add a signature to the model
export
addSignature : Handle -> Signature -> IO (Either Result ())
addSignature h sig = do
  let abstractFlag : Bits32 = if sig.isAbstract then 1 else 0
  let parentStr = case sig.parent of
                    Nothing => ""
                    Just p  => p
  result <- primIO (prim__addSig h.ptr sig.name abstractFlag parentStr)
  pure $ case result of
    0 => Right ()
    2 => Left InvalidParam
    3 => Left OutOfMemory
    _ => Left Error

--------------------------------------------------------------------------------
-- Field Operations
--------------------------------------------------------------------------------

||| Add a field (relation) to a signature.
||| Parameters: model handle, owner sig name, field name, target sig name, multiplicity
||| Multiplicity encoding: 0=one, 1=lone, 2=set, 3=seq
export
%foreign "C:alloyiser_add_field, liballoyiser"
prim__addField : Bits64 -> String -> String -> String -> Bits32 -> PrimIO Bits32

||| Encode a multiplicity as a C integer for FFI
export
multToInt : Multiplicity -> Bits32
multToInt One  = 0
multToInt Lone = 1
multToInt Set  = 2
multToInt Seq  = 3

||| Wrapper: add a field to a signature
export
addField : Handle -> (ownerSig : String) -> AlloyField -> IO (Either Result ())
addField h owner f = do
  result <- primIO (prim__addField h.ptr owner f.name f.targetSig (multToInt f.multiplicity))
  pure $ case result of
    0 => Right ()
    2 => Left InvalidParam
    _ => Left Error

--------------------------------------------------------------------------------
-- Fact Operations
--------------------------------------------------------------------------------

||| Add a fact (invariant) to the model.
||| Parameters: model handle, fact name, fact body expression
export
%foreign "C:alloyiser_add_fact, liballoyiser"
prim__addFact : Bits64 -> String -> String -> PrimIO Bits32

||| Wrapper: add a fact to the model
export
addFact : Handle -> Fact -> IO (Either Result ())
addFact h f = do
  result <- primIO (prim__addFact h.ptr f.name f.body)
  pure $ case result of
    0 => Right ()
    2 => Left InvalidParam
    _ => Left Error

--------------------------------------------------------------------------------
-- Assertion Operations
--------------------------------------------------------------------------------

||| Add an assertion to the model.
||| Parameters: model handle, assertion name, assertion body expression
export
%foreign "C:alloyiser_add_assertion, liballoyiser"
prim__addAssertion : Bits64 -> String -> String -> PrimIO Bits32

||| Wrapper: add an assertion (property to verify) to the model
export
addAssertion : Handle -> Assertion -> IO (Either Result ())
addAssertion h a = do
  result <- primIO (prim__addAssertion h.ptr a.name a.body)
  pure $ case result of
    0 => Right ()
    2 => Left InvalidParam
    _ => Left Error

--------------------------------------------------------------------------------
-- Analyzer Invocation
--------------------------------------------------------------------------------

||| Run the Alloy Analyzer on the model, checking all assertions.
||| Parameters: model handle, default scope bound, timeout in milliseconds
||| Returns: 0 = all assertions pass, 7 = counterexample found, others = error
export
%foreign "C:alloyiser_analyze, liballoyiser"
prim__analyze : Bits64 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Wrapper: run the analyzer with a scope and timeout
export
analyze : Handle -> Scope -> (timeoutMs : Bits32) -> IO Result
analyze h scope timeout = do
  result <- primIO (prim__analyze h.ptr (cast scope.defaultBound) timeout)
  pure $ case result of
    0 => Ok
    5 => ModelParseError
    6 => SolverTimeout
    7 => CounterexampleFound
    _ => Error

--------------------------------------------------------------------------------
-- Counterexample Retrieval
--------------------------------------------------------------------------------

||| Get the number of counterexamples found in the last analysis run.
export
%foreign "C:alloyiser_counterexample_count, liballoyiser"
prim__counterexampleCount : Bits64 -> PrimIO Bits32

||| Wrapper: count counterexamples
export
counterexampleCount : Handle -> IO Nat
counterexampleCount h = do
  n <- primIO (prim__counterexampleCount h.ptr)
  pure (cast n)

||| Get the assertion name for a specific counterexample.
||| Parameters: model handle, counterexample index
export
%foreign "C:alloyiser_counterexample_assertion, liballoyiser"
prim__counterexampleAssertion : Bits64 -> Bits32 -> PrimIO Bits64

||| Convert C string pointer to Idris String
export
%foreign "support:idris2_getString, libidris2_support"
prim__getString : Bits64 -> String

||| Free a C string allocated by alloyiser
export
%foreign "C:alloyiser_free_string, liballoyiser"
prim__freeString : Bits64 -> PrimIO ()

||| Wrapper: get the assertion name for a counterexample
export
counterexampleAssertion : Handle -> (index : Nat) -> IO (Maybe String)
counterexampleAssertion h idx = do
  ptr <- primIO (prim__counterexampleAssertion h.ptr (cast idx))
  if ptr == 0
    then pure Nothing
    else do
      let str = prim__getString ptr
      primIO (prim__freeString ptr)
      pure (Just str)

||| Get atom count in a specific counterexample.
export
%foreign "C:alloyiser_counterexample_atom_count, liballoyiser"
prim__counterexampleAtomCount : Bits64 -> Bits32 -> PrimIO Bits32

||| Wrapper: count atoms in a counterexample
export
counterexampleAtomCount : Handle -> (index : Nat) -> IO Nat
counterexampleAtomCount h idx = do
  n <- primIO (prim__counterexampleAtomCount h.ptr (cast idx))
  pure (cast n)

||| Get a human-readable description of a counterexample.
||| Returns a formatted string showing all atoms and their field assignments.
export
%foreign "C:alloyiser_counterexample_describe, liballoyiser"
prim__counterexampleDescribe : Bits64 -> Bits32 -> PrimIO Bits64

||| Wrapper: describe a counterexample in human-readable form
export
describeCounterexample : Handle -> (index : Nat) -> IO (Maybe String)
describeCounterexample h idx = do
  ptr <- primIO (prim__counterexampleDescribe h.ptr (cast idx))
  if ptr == 0
    then pure Nothing
    else do
      let str = prim__getString ptr
      primIO (prim__freeString ptr)
      pure (Just str)

--------------------------------------------------------------------------------
-- Model Serialisation
--------------------------------------------------------------------------------

||| Serialise the model to an Alloy .als source string.
||| This is intended to be the primary output: an Alloy 6 model file.
export
%foreign "C:alloyiser_model_to_als, liballoyiser"
prim__modelToAls : Bits64 -> PrimIO Bits64

||| Wrapper: convert model to .als source code
export
modelToAls : Handle -> IO (Maybe String)
modelToAls h = do
  ptr <- primIO (prim__modelToAls h.ptr)
  if ptr == 0
    then pure Nothing
    else do
      let str = prim__getString ptr
      primIO (prim__freeString ptr)
      pure (Just str)

||| Serialise the model to JSON (for machine consumption).
export
%foreign "C:alloyiser_model_to_json, liballoyiser"
prim__modelToJson : Bits64 -> PrimIO Bits64

||| Wrapper: convert model to JSON
export
modelToJson : Handle -> IO (Maybe String)
modelToJson h = do
  ptr <- primIO (prim__modelToJson h.ptr)
  if ptr == 0
    then pure Nothing
    else do
      let str = prim__getString ptr
      primIO (prim__freeString ptr)
      pure (Just str)

--------------------------------------------------------------------------------
-- Version and Build Information
--------------------------------------------------------------------------------

||| Get alloyiser library version string
export
%foreign "C:alloyiser_version, liballoyiser"
prim__version : PrimIO Bits64

||| Wrapper: get version
export
version : IO String
version = do
  ptr <- primIO prim__version
  pure (prim__getString ptr)

||| Get alloyiser build information (commit, date, features)
export
%foreign "C:alloyiser_build_info, liballoyiser"
prim__buildInfo : PrimIO Bits64

||| Wrapper: get build info
export
buildInfo : IO String
buildInfo = do
  ptr <- primIO prim__buildInfo
  pure (prim__getString ptr)

--------------------------------------------------------------------------------
-- Error Handling
--------------------------------------------------------------------------------

||| Get the last error message from the library
export
%foreign "C:alloyiser_last_error, liballoyiser"
prim__lastError : PrimIO Bits64

||| Wrapper: retrieve last error
export
lastError : IO (Maybe String)
lastError = do
  ptr <- primIO prim__lastError
  if ptr == 0
    then pure Nothing
    else pure (Just (prim__getString ptr))

||| Human-readable description for each result code
export
errorDescription : Result -> String
errorDescription Ok                  = "Success"
errorDescription Error               = "Generic error"
errorDescription InvalidParam        = "Invalid parameter"
errorDescription OutOfMemory         = "Out of memory"
errorDescription NullPointer         = "Null pointer"
errorDescription ModelParseError     = "Alloy model parsing failed"
errorDescription SolverTimeout       = "SAT solver timed out"
errorDescription CounterexampleFound = "Counterexample found — assertion violated"
