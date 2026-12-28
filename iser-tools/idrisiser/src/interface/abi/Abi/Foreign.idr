-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Foreign Function Interface Declarations for Idrisiser
|||
||| This module declares the C FFI between the Idris2 side and the Zig
||| implementation in src/interface/ffi/src/main.zig. Every `C:` symbol bound
||| here has an `export fn` of the same name in that file. Nothing has been
||| linked or run.
|||
||| The FFI surface covers three concerns:
|||   1. Proof engine lifecycle (init, free, status)
|||   2. Interface parsing and proof generation (parse, prove, compile)
|||   3. Proof checking and result retrieval (check, query)
|||
||| @see Abi.Types for type definitions
||| @see Abi.Layout for struct layout definitions

module Abi.Foreign

import Abi.Types
import Abi.Layout

%default total

--------------------------------------------------------------------------------
-- Proof Engine Lifecycle
--------------------------------------------------------------------------------

||| Raw call to initialise the proof engine (Zig: null on failure).
export
%foreign "C:idrisiser_init, libidrisiser"
prim__init : PrimIO Bits64

||| Safe wrapper for engine initialisation: Nothing if the pointer is null
export
init : IO (Maybe Handle)
init = do
  ptr <- primIO prim__init
  pure (createHandle ptr)

||| Shut down the proof engine and release its state.
export
%foreign "C:idrisiser_free, libidrisiser"
prim__free : Bits64 -> PrimIO ()

||| Wrapper for engine cleanup. The handle can still be used afterwards.
export
free : Handle -> IO ()
free h = primIO (prim__free h.ptr)

||| Check whether the engine handle is initialised
export
%foreign "C:idrisiser_is_initialized, libidrisiser"
prim__isInitialized : Bits64 -> PrimIO Bits32

||| Wrapper for the initialisation check
export
isInitialized : Handle -> IO Bool
isInitialized h = do
  result <- primIO (prim__isInitialized h.ptr)
  pure (result /= 0)

--------------------------------------------------------------------------------
-- Interface Parsing
--------------------------------------------------------------------------------

||| Parse an interface definition file and load it into the engine.
||| The format parameter selects the parser. Returns 0 on success, a result
||| code otherwise. The Zig side does not parse anything yet.
export
%foreign "C:idrisiser_parse_interface, libidrisiser"
prim__parseInterface : Bits64 -> Bits64 -> Bits32 -> PrimIO Bits32

||| Wrapper for interface parsing.
||| Takes the engine handle, a pointer to the file path string, and the
||| interface format code (0 = OpenAPI, 1 = CHeader, 2 = ProtoBuf, 3 = TypeSig).
||| An unknown result code is reported as Error.
export
parseInterface : Handle -> (pathPtr : Bits64) -> (format : Bits32) -> IO (Either Result ())
parseInterface h pathPtr fmt = do
  result <- primIO (prim__parseInterface h.ptr pathPtr fmt)
  pure $ case fromCode result of
    Just Ok => Right ()
    Just r => Left r
    Nothing => Left Error

--------------------------------------------------------------------------------
-- Proof Generation
--------------------------------------------------------------------------------

||| Generate proof obligations from the currently loaded interface.
||| Must be called after a successful parseInterface call.
||| Returns the number of obligations generated, or 0 on failure.
||| The Zig side is a stub that always returns 0.
export
%foreign "C:idrisiser_generate_proofs, libidrisiser"
prim__generateProofs : Bits64 -> PrimIO Bits32

||| Wrapper for proof generation. A count of 0 is reported as Error.
export
generateProofs : Handle -> IO (Either Result Nat)
generateProofs h = do
  count <- primIO (prim__generateProofs h.ptr)
  if count == 0
    then pure (Left Error)
    else pure (Right (cast count))

||| Compile the generated proof obligations. Returns 0 on success, non-zero
||| otherwise. The Zig side does not yet run a type checker.
export
%foreign "C:idrisiser_compile_proofs, libidrisiser"
prim__compileProofs : Bits64 -> PrimIO Bits32

||| Wrapper for proof compilation. Every non-zero code becomes ProofFailure.
export
compileProofs : Handle -> IO (Either Result ())
compileProofs h = do
  result <- primIO (prim__compileProofs h.ptr)
  pure $ case result of
    0 => Right ()
    _ => Left ProofFailure

--------------------------------------------------------------------------------
-- Proof Checking and Results
--------------------------------------------------------------------------------

||| Query the number of discharged obligations.
export
%foreign "C:idrisiser_discharged_count, libidrisiser"
prim__dischargedCount : Bits64 -> PrimIO Bits32

||| Get the count of discharged proof obligations
export
dischargedCount : Handle -> IO Nat
dischargedCount h = do
  count <- primIO (prim__dischargedCount h.ptr)
  pure (cast count)

||| Query the number of remaining obligations.
export
%foreign "C:idrisiser_remaining_count, libidrisiser"
prim__remainingCount : Bits64 -> PrimIO Bits32

||| Get the count of remaining proof obligations
export
remainingCount : Handle -> IO Nat
remainingCount h = do
  count <- primIO (prim__remainingCount h.ptr)
  pure (cast count)

--------------------------------------------------------------------------------
-- Native Wrapper Output
--------------------------------------------------------------------------------

||| Emit the native wrapper to the specified output path.
||| Must be called after all proofs are compiled and discharged.
||| The Zig side does not write any output yet.
export
%foreign "C:idrisiser_emit_wrapper, libidrisiser"
prim__emitWrapper : Bits64 -> Bits64 -> PrimIO Bits32

||| Wrapper for native output emission. Every non-zero code becomes Error.
export
emitWrapper : Handle -> (outputPathPtr : Bits64) -> IO (Either Result ())
emitWrapper h outPtr = do
  result <- primIO (prim__emitWrapper h.ptr outPtr)
  pure $ case result of
    0 => Right ()
    _ => Left Error

--------------------------------------------------------------------------------
-- String Operations
--------------------------------------------------------------------------------

||| Convert C string pointer to Idris String
export
%foreign "support:idris2_getString, libidris2_support"
prim__getString : Bits64 -> String

||| Free a C string allocated by the engine
export
%foreign "C:idrisiser_free_string, libidrisiser"
prim__freeString : Bits64 -> PrimIO ()

||| Get a diagnostic or result string from the engine
export
%foreign "C:idrisiser_get_string, libidrisiser"
prim__getResult : Bits64 -> PrimIO Bits64

||| Retrieve a string result from the engine, then free the C string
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

--------------------------------------------------------------------------------
-- Error Handling
--------------------------------------------------------------------------------

||| Get the last error message from the engine
export
%foreign "C:idrisiser_last_error, libidrisiser"
prim__lastError : PrimIO Bits64

||| Retrieve last error as string. The C string is not freed here.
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
errorDescription Ok = "Success"
errorDescription Error = "Generic error"
errorDescription InvalidParam = "Invalid parameter"
errorDescription OutOfMemory = "Out of memory"
errorDescription NullPointer = "Null pointer"
errorDescription ProofFailure = "Proof obligation could not be discharged"

--------------------------------------------------------------------------------
-- Version Information
--------------------------------------------------------------------------------

||| Get engine version string
export
%foreign "C:idrisiser_version, libidrisiser"
prim__version : PrimIO Bits64

||| Get version as string
export
version : IO String
version = do
  ptr <- primIO prim__version
  pure (prim__getString ptr)

||| Get build information (the Zig side reports the Zig compiler version)
export
%foreign "C:idrisiser_build_info, libidrisiser"
prim__buildInfo : PrimIO Bits64

||| Get build information
export
buildInfo : IO String
buildInfo = do
  ptr <- primIO prim__buildInfo
  pure (prim__getString ptr)
