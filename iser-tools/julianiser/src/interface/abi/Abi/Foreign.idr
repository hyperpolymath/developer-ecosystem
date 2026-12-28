-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Foreign Function Interface Declarations for Julianiser
|||
||| Declares the C functions of the Zig FFI layer used for Python/R source
||| parsing and Julia code generation, with wrappers around them.
|||
||| Implementations live in src/interface/ffi/src/main.zig. Every "C:" symbol
||| bound here is an `export fn` there. Parsing, code generation and
||| benchmarking are placeholders on the Zig side at present.

module Abi.Foreign

import Abi.Types
import Abi.Layout

%default total

--------------------------------------------------------------------------------
-- String Operations (shared infrastructure)
--------------------------------------------------------------------------------

||| Convert C string to Idris String
export
%foreign "support:idris2_getString, libidris2_support"
prim__getString : Bits64 -> String

||| Free C string allocated by julianiser
export
%foreign "C:julianiser_free_string, libjulianiser"
prim__freeString : Bits64 -> PrimIO ()

--------------------------------------------------------------------------------
-- Library Lifecycle
--------------------------------------------------------------------------------

||| Initialize the julianiser session.
||| Allocates the session state. Returns a raw pointer, null on failure.
export
%foreign "C:julianiser_init, libjulianiser"
prim__init : PrimIO Bits64

||| Wrapper for session initialization; Nothing on a null pointer
export
init : IO (Maybe Handle)
init = do
  ptr <- primIO prim__init
  pure (createHandle ptr)

||| Tear down the julianiser session and free all resources
export
%foreign "C:julianiser_free, libjulianiser"
prim__free : Bits64 -> PrimIO ()

||| Wrapper for cleanup
export
free : Handle -> IO ()
free h = primIO (prim__free h.ptr)

--------------------------------------------------------------------------------
-- Source Parsing
--------------------------------------------------------------------------------

||| Parse a Python source file into AST nodes.
||| The Zig function is a placeholder: it records the language and does not
||| read the file or produce nodes. Returns 0 on success, an error code on
||| failure.
|||
||| Parameters:
|||   handle   — session handle
|||   pathPtr  — pointer to null-terminated file path string
|||   pathLen  — length of file path (excluding null terminator)
export
%foreign "C:julianiser_parse_python, libjulianiser"
prim__parsePython : Bits64 -> Bits64 -> Bits32 -> PrimIO Bits32

||| Wrapper for Python parsing: code 0 is Right, 5 is ParseError, any other
||| code is Error
export
parsePython : Handle -> (pathPtr : Bits64) -> (pathLen : Bits32) -> IO (Either Result ())
parsePython h pathPtr pathLen = do
  result <- primIO (prim__parsePython h.ptr pathPtr pathLen)
  pure $ case result of
    0 => Right ()
    5 => Left ParseError
    _ => Left Error

||| Parse an R source file into AST nodes.
||| Same behaviour as parsePython but for R scripts.
export
%foreign "C:julianiser_parse_r, libjulianiser"
prim__parseR : Bits64 -> Bits64 -> Bits32 -> PrimIO Bits32

||| Wrapper for R parsing: codes are mapped as in parsePython
export
parseR : Handle -> (pathPtr : Bits64) -> (pathLen : Bits32) -> IO (Either Result ())
parseR h pathPtr pathLen = do
  result <- primIO (prim__parseR h.ptr pathPtr pathLen)
  pure $ case result of
    0 => Right ()
    5 => Left ParseError
    _ => Left Error

--------------------------------------------------------------------------------
-- AST Query
--------------------------------------------------------------------------------

||| Get the number of parsed AST nodes (identified operations)
export
%foreign "C:julianiser_node_count, libjulianiser"
prim__nodeCount : Bits64 -> PrimIO Bits32

||| Node count query
export
nodeCount : Handle -> IO Bits32
nodeCount h = primIO (prim__nodeCount h.ptr)

||| Get a pointer to the array of AST nodes.
||| The pointer refers to the session's own node list, so it is not valid
||| after the session is freed.
||| Each node is laid out as astNodeLayout in Layout.idr.
export
%foreign "C:julianiser_get_nodes, libjulianiser"
prim__getNodes : Bits64 -> PrimIO Bits64

||| Node access; Nothing on a null pointer
export
getNodes : Handle -> IO (Maybe Bits64)
getNodes h = do
  ptr <- primIO (prim__getNodes h.ptr)
  pure $ if ptr == 0 then Nothing else Just ptr

--------------------------------------------------------------------------------
-- Julia Code Generation
--------------------------------------------------------------------------------

||| Generate Julia code from the parsed AST nodes.
||| The Zig function is a placeholder: it produces an empty module whatever
||| was parsed.
||| Returns 0 on success, error code on failure.
export
%foreign "C:julianiser_codegen, libjulianiser"
prim__codegen : Bits64 -> PrimIO Bits32

||| Wrapper for Julia code generation: code 0 is Right, 6 is CodegenError,
||| any other code is Error
export
codegen : Handle -> IO (Either Result ())
codegen h = do
  result <- primIO (prim__codegen h.ptr)
  pure $ case result of
    0 => Right ()
    6 => Left CodegenError
    _ => Left Error

||| Get the generated Julia code as a string.
||| Caller must free the returned string via julianiser_free_string.
export
%foreign "C:julianiser_get_julia_code, libjulianiser"
prim__getJuliaCode : Bits64 -> PrimIO Bits64

||| Retrieve the generated Julia source, then free the C copy
export
getJuliaCode : Handle -> IO (Maybe String)
getJuliaCode h = do
  ptr <- primIO (prim__getJuliaCode h.ptr)
  if ptr == 0
    then pure Nothing
    else do
      let str = prim__getString ptr
      primIO (prim__freeString ptr)
      pure (Just str)

--------------------------------------------------------------------------------
-- Benchmark Operations
--------------------------------------------------------------------------------

||| Benchmark the original source against the generated Julia.
||| The Zig function is a placeholder: it runs nothing and sets the speedup
||| to 1.0.
export
%foreign "C:julianiser_benchmark, libjulianiser"
prim__benchmark : Bits64 -> Bits32 -> PrimIO Bits32

||| Benchmark invocation: code 0 is Right, any other code is Error.
||| The iterations parameter is meant to set how many times each version
||| runs; the Zig function ignores it.
export
benchmark : Handle -> (iterations : Bits32) -> IO (Either Result ())
benchmark h iterations = do
  result <- primIO (prim__benchmark h.ptr iterations)
  pure $ case result of
    0 => Right ()
    _ => Left Error

||| Get the speedup factor from the last benchmark run
export
%foreign "C:julianiser_get_speedup, libjulianiser"
prim__getSpeedup : Bits64 -> PrimIO Double

||| Speedup query
export
getSpeedup : Handle -> IO Double
getSpeedup h = primIO (prim__getSpeedup h.ptr)

--------------------------------------------------------------------------------
-- Error Handling
--------------------------------------------------------------------------------

||| Get last error message
export
%foreign "C:julianiser_last_error, libjulianiser"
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
errorDescription Ok           = "Success"
errorDescription Error        = "Generic error"
errorDescription InvalidParam = "Invalid parameter"
errorDescription OutOfMemory  = "Out of memory"
errorDescription NullPointer  = "Null pointer"
errorDescription ParseError   = "Source parsing failed"
errorDescription CodegenError = "Julia code generation failed"

--------------------------------------------------------------------------------
-- Version Information
--------------------------------------------------------------------------------

||| Get library version
export
%foreign "C:julianiser_version, libjulianiser"
prim__version : PrimIO Bits64

||| Get version as string
export
version : IO String
version = do
  ptr <- primIO prim__version
  pure (prim__getString ptr)

--------------------------------------------------------------------------------
-- Utility Functions
--------------------------------------------------------------------------------

||| Check if session is initialized and ready
export
%foreign "C:julianiser_is_initialized, libjulianiser"
prim__isInitialized : Bits64 -> PrimIO Bits32

||| Check initialization status
export
isInitialized : Handle -> IO Bool
isInitialized h = do
  result <- primIO (prim__isInitialized h.ptr)
  pure (result /= 0)
