-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
--
||| Foreign Function Interface Declarations for Tlaiser
|||
||| Declares the C-compatible functions exported by the Zig FFI layer
||| (src/main.zig of the FFI directory), with wrappers. These functions form the
||| bridge between the Rust CLI / Idris2 ABI and the Zig side, which is to hold
||| the state extraction engine, the TLA+ code generator and the TLC model
||| checker process manager. At present most of the Zig functions are stubs:
||| nothing parses source code, writes a specification or runs TLC.
|||
||| One further binding, to `idris2_getString` in the Idris2 support library,
||| reads a C string. Nothing has been linked or run.

module Abi.Foreign

import Abi.Types
import Abi.Layout

%default total

--------------------------------------------------------------------------------
-- Library Lifecycle
--------------------------------------------------------------------------------

||| Initialize the TLAiser engine.
||| Allocates internal state for state machine extraction and TLC management.
||| Returns a raw pointer, null on failure.
export
%foreign "C:tlaiser_init, libtlaiser"
prim__init : PrimIO Bits64

||| Wrapper for engine initialization
export
init : IO (Maybe Handle)
init = do
  ptr <- primIO prim__init
  pure (createHandle ptr)

||| Free the engine state, with its generated spec, trace string and property
||| lists.
export
%foreign "C:tlaiser_free, libtlaiser"
prim__free : Bits64 -> PrimIO ()

||| Wrapper for cleanup
export
free : Handle -> IO ()
free h = primIO (prim__free h.ptr)

--------------------------------------------------------------------------------
-- State Machine Extraction
--------------------------------------------------------------------------------

||| Extract a state machine from source code.
||| Meant to parse the source file at the given path and extract
||| state/transition patterns (enum + match arms, state tables, etc.). The Zig
||| function is a stub: it checks its arguments and sets both counts to 0.
|||
||| @param handle Engine handle
||| @param sourcePtr Pointer to null-terminated source file path
||| @return 0 on success, error code on failure
export
%foreign "C:tlaiser_extract_state_machine, libtlaiser"
prim__extractStateMachine : Bits64 -> Bits64 -> PrimIO Bits32

||| Wrapper for state machine extraction
export
extractStateMachine : Handle -> (sourcePath : Bits64) -> IO (Either Result ())
extractStateMachine h sourcePath = do
  result <- primIO (prim__extractStateMachine h.ptr sourcePath)
  pure $ case result of
    0 => Right ()
    n => Left (intToResult n)
  where
    intToResult : Bits32 -> Result
    intToResult 1 = Error
    intToResult 2 = InvalidParam
    intToResult 3 = OutOfMemory
    intToResult 4 = NullPointer
    intToResult _ = Error

||| Get the number of states in the most recently extracted state machine.
export
%foreign "C:tlaiser_get_state_count, libtlaiser"
prim__getStateCount : Bits64 -> PrimIO Bits32

||| Wrapper: get state count
export
getStateCount : Handle -> IO Nat
getStateCount h = do
  count <- primIO (prim__getStateCount h.ptr)
  pure (cast count)

||| Get the number of transitions in the most recently extracted state machine.
export
%foreign "C:tlaiser_get_transition_count, libtlaiser"
prim__getTransitionCount : Bits64 -> PrimIO Bits32

||| Wrapper: get transition count
export
getTransitionCount : Handle -> IO Nat
getTransitionCount h = do
  count <- primIO (prim__getTransitionCount h.ptr)
  pure (cast count)

--------------------------------------------------------------------------------
-- TLA+ Specification Generation
--------------------------------------------------------------------------------

||| Generate a TLA+ specification from the extracted state machine.
||| It is to include VARIABLES, Init, Next, and any declared safety/liveness
||| properties. The Zig function is a stub: it checks its arguments and writes
||| nothing.
|||
||| @param handle Engine handle
||| @param outputPtr Pointer to null-terminated output file path
||| @return 0 on success, error code on failure
export
%foreign "C:tlaiser_generate_tlaplus, libtlaiser"
prim__generateTlaPlus : Bits64 -> Bits64 -> PrimIO Bits32

||| Wrapper for TLA+ generation
export
generateTlaPlus : Handle -> (outputPath : Bits64) -> IO (Either Result ())
generateTlaPlus h outputPath = do
  result <- primIO (prim__generateTlaPlus h.ptr outputPath)
  pure $ case result of
    0 => Right ()
    n => Left Error

||| Generate a PlusCal algorithm from the extracted state machine.
||| PlusCal is an imperative-style front-end to TLA+ that is often
||| easier to read for developers. The Zig function is a stub that writes
||| nothing.
export
%foreign "C:tlaiser_generate_pluscal, libtlaiser"
prim__generatePlusCal : Bits64 -> Bits64 -> PrimIO Bits32

||| Wrapper for PlusCal generation
export
generatePlusCal : Handle -> (outputPath : Bits64) -> IO (Either Result ())
generatePlusCal h outputPath = do
  result <- primIO (prim__generatePlusCal h.ptr outputPath)
  pure $ case result of
    0 => Right ()
    n => Left Error

||| Add a safety property (invariant) to the generated specification.
||| A safety property means □ P (P holds in every reachable state). The Zig
||| function stores the name only; the expression is not kept or checked.
export
%foreign "C:tlaiser_add_safety_property, libtlaiser"
prim__addSafetyProperty : Bits64 -> Bits64 -> Bits64 -> PrimIO Bits32

||| Wrapper: add a safety property by name and TLA+ expression
export
addSafetyProperty : Handle -> (namePtr : Bits64) -> (exprPtr : Bits64) -> IO (Either Result ())
addSafetyProperty h namePtr exprPtr = do
  result <- primIO (prim__addSafetyProperty h.ptr namePtr exprPtr)
  pure $ case result of
    0 => Right ()
    n => Left Error

||| Add a liveness property to the generated specification.
||| A liveness property means ◇ P or P ↝ Q. The Zig function stores the name
||| only; the expression is not kept or checked.
export
%foreign "C:tlaiser_add_liveness_property, libtlaiser"
prim__addLivenessProperty : Bits64 -> Bits64 -> Bits64 -> PrimIO Bits32

||| Wrapper: add a liveness property
export
addLivenessProperty : Handle -> (namePtr : Bits64) -> (exprPtr : Bits64) -> IO (Either Result ())
addLivenessProperty h namePtr exprPtr = do
  result <- primIO (prim__addLivenessProperty h.ptr namePtr exprPtr)
  pure $ case result of
    0 => Right ()
    n => Left Error

--------------------------------------------------------------------------------
-- TLC Model Checker Execution
--------------------------------------------------------------------------------

||| Run the TLC model checker on the generated specification.
||| Meant to invoke TLC as a subprocess, parse its output, and store the result
||| (pass, safety violation, liveness violation, or deadlock). The Zig function
||| is a stub: it runs nothing, leaves the result type at 255 (not run) and
||| ignores `numWorkers` and `maxStates`.
|||
||| @param handle Engine handle
||| @param specPtr Pointer to null-terminated path to the .tla file
||| @param numWorkers Number of TLC worker threads (0 = auto)
||| @param maxStates Maximum number of states to explore (0 = unlimited)
||| @return 0 on success (check completed), error code on failure
export
%foreign "C:tlaiser_run_tlc, libtlaiser"
prim__runTlc : Bits64 -> Bits64 -> Bits32 -> Bits64 -> PrimIO Bits32

||| Wrapper for TLC execution
export
runTlc : Handle -> (specPath : Bits64) -> (numWorkers : Bits32) -> (maxStates : Bits64) -> IO (Either Result ())
runTlc h specPath workers maxSt = do
  result <- primIO (prim__runTlc h.ptr specPath workers maxSt)
  pure $ case result of
    0 => Right ()
    5 => Left TlcError
    6 => Left SpecSyntaxError
    7 => Left StateSpaceExhausted
    n => Left Error

||| Get the model check result type after a TLC run.
||| Returns: 0 = all properties hold, 1 = safety violation, 2 = liveness violation,
||| 3 = deadlock, 4 = interrupted, 255 = not run.
export
%foreign "C:tlaiser_get_result_type, libtlaiser"
prim__getResultType : Bits64 -> PrimIO Bits32

||| Wrapper: get result type
export
getResultType : Handle -> IO Bits32
getResultType h = primIO (prim__getResultType h.ptr)

||| Get the number of states explored during the last TLC run.
export
%foreign "C:tlaiser_get_states_explored, libtlaiser"
prim__getStatesExplored : Bits64 -> PrimIO Bits64

||| Wrapper: get states explored count
export
getStatesExplored : Handle -> IO Nat
getStatesExplored h = do
  count <- primIO (prim__getStatesExplored h.ptr)
  pure (cast count)

||| Get the counterexample trace length (0 if no violation).
export
%foreign "C:tlaiser_get_trace_length, libtlaiser"
prim__getTraceLength : Bits64 -> PrimIO Bits32

||| Wrapper: get trace length
export
getTraceLength : Handle -> IO Nat
getTraceLength h = do
  len <- primIO (prim__getTraceLength h.ptr)
  pure (cast len)

--------------------------------------------------------------------------------
-- String Operations
--------------------------------------------------------------------------------

||| Convert C string to Idris String
export
%foreign "support:idris2_getString, libidris2_support"
prim__getString : Bits64 -> String

||| Free C string allocated by TLAiser
export
%foreign "C:tlaiser_free_string, libtlaiser"
prim__freeString : Bits64 -> PrimIO ()

||| Get string result (generated spec content). Nothing on the Zig side
||| produces that content at present.
export
%foreign "C:tlaiser_get_string, libtlaiser"
prim__getResult : Bits64 -> PrimIO Bits64

||| String getter
export
getString : Handle -> IO (Maybe String)
getString h = do
  ptr <- primIO (prim__getResult h.ptr)
  if ptr == 0
    then pure Nothing
    else do
      let str = prim__getString ptr
      primIO (prim__freeString ptr)
      pure (Just str)

||| Get the counterexample trace as a formatted string.
export
%foreign "C:tlaiser_get_trace_string, libtlaiser"
prim__getTraceString : Bits64 -> PrimIO Bits64

||| Wrapper: get counterexample trace as formatted string
export
getTraceString : Handle -> IO (Maybe String)
getTraceString h = do
  ptr <- primIO (prim__getTraceString h.ptr)
  if ptr == 0
    then pure Nothing
    else do
      let str = prim__getString ptr
      primIO (prim__freeString ptr)
      pure (Just str)

--------------------------------------------------------------------------------
-- Error Handling
--------------------------------------------------------------------------------

||| Get last error message from the engine
export
%foreign "C:tlaiser_last_error, libtlaiser"
prim__lastError : PrimIO Bits64

||| Retrieve last error as string
export
lastError : IO (Maybe String)
lastError = do
  ptr <- primIO prim__lastError
  if ptr == 0
    then pure Nothing
    else pure (Just (prim__getString ptr))

||| Get error description for result code
export
errorDescription : Result -> String
errorDescription Ok = "Success"
errorDescription Error = "Generic error"
errorDescription InvalidParam = "Invalid parameter"
errorDescription OutOfMemory = "Out of memory"
errorDescription NullPointer = "Null pointer"
errorDescription TlcError = "TLC model checker error"
errorDescription SpecSyntaxError = "Generated TLA+ spec has syntax errors"
errorDescription StateSpaceExhausted = "State space exhausted — too many states to explore"

--------------------------------------------------------------------------------
-- Version Information
--------------------------------------------------------------------------------

||| Get library version string
export
%foreign "C:tlaiser_version, libtlaiser"
prim__version : PrimIO Bits64

||| Get version as string
export
version : IO String
version = do
  ptr <- primIO prim__version
  pure (prim__getString ptr)

||| Get library build info (compiler version, build date, etc.)
export
%foreign "C:tlaiser_build_info, libtlaiser"
prim__buildInfo : PrimIO Bits64

||| Get build information
export
buildInfo : IO String
buildInfo = do
  ptr <- primIO prim__buildInfo
  pure (prim__getString ptr)

--------------------------------------------------------------------------------
-- Callback Support
--------------------------------------------------------------------------------

||| Progress callback type (C ABI).
||| Meant to be called during TLC execution to report progress; the Zig side
||| neither stores nor calls it.
||| Arguments: (statesExplored : u64, depth : u32) -> shouldContinue : u32
public export
ProgressCallback : Type
ProgressCallback = Bits64 -> Bits32 -> Bits32

||| Register a progress callback for TLC runs
export
%foreign "C:tlaiser_register_progress_callback, libtlaiser"
prim__registerProgressCallback : Bits64 -> AnyPtr -> PrimIO Bits32

-- TODO: Implement safe callback registration.
-- The callback must be wrapped via a proper FFI callback mechanism.
-- Do NOT use cast — it is banned per project safety standards.
-- See: https://idris2.readthedocs.io/en/latest/ffi/ffi.html#callbacks

--------------------------------------------------------------------------------
-- Utility Functions
--------------------------------------------------------------------------------

||| Check if engine handle is initialized and ready
export
%foreign "C:tlaiser_is_initialized, libtlaiser"
prim__isInitialized : Bits64 -> PrimIO Bits32

||| Check initialization status
export
isInitialized : Handle -> IO Bool
isInitialized h = do
  result <- primIO (prim__isInitialized h.ptr)
  pure (result /= 0)
