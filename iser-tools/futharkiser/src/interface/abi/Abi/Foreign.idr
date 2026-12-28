-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Foreign Function Interface Declarations for Futharkiser
|||
||| Declares the C functions of the Zig FFI layer (src/main.zig of the FFI
||| directory) and wrappers around them, for:
|||   - Library lifecycle (init/free)
|||   - Futhark source compilation
|||   - Kernel execution
|||   - GPU buffer allocation and memory transfers (host <-> device)
|||   - Backend query
|||
||| Every `C:` symbol bound here is declared `export fn` in that file. Several of
||| them are stubs there: compilation always returns null, execution always
||| returns an error code, and transfer moves no data. Nothing here has been
||| linked or run.

module Abi.Foreign

import Abi.Types
import Abi.Layout

%default total

--------------------------------------------------------------------------------
-- Library Lifecycle
--------------------------------------------------------------------------------

||| Initialise the Futharkiser library with a GPU backend code
||| (0 OpenCL, 1 CUDA, 2 multicore, 3 sequential).
||| Returns a pointer to the library instance, or null on failure.
export
%foreign "C:futharkiser_init,libfutharkiser"
prim__init : Bits32 -> PrimIO Bits64

||| Wrapper for library initialisation.
||| Note: the argument is ignored. The code passed to the library is always 0
||| (OpenCL), whichever backend is given.
export
init : GPUBackend -> IO (Maybe Handle)
init backend = do
  ptr <- primIO (prim__init (resultCode (backendToResult backend)))
  pure (createHandle ptr)
  where
    backendToResult : GPUBackend -> Result
    backendToResult _ = Ok  -- every backend maps to code 0

||| Initialise with default backend (OpenCL)
export
initDefault : IO (Maybe Handle)
initDefault = init OpenCL

||| Release a library instance (Zig: accepts null)
export
%foreign "C:futharkiser_free,libfutharkiser"
prim__free : Bits64 -> PrimIO ()

||| Safe wrapper for cleanup
export
free : Handle -> IO ()
free h = primIO (prim__free h.ptr)

--------------------------------------------------------------------------------
-- Futhark Compilation
--------------------------------------------------------------------------------

||| Compile a Futhark source string to a GPU kernel.
||| Returns a kernel pointer, or null on failure. The Zig side is a stub that
||| always returns null.
export
%foreign "C:futharkiser_compile,libfutharkiser"
prim__compile : Bits64 -> String -> Bits32 -> PrimIO Bits64

||| Safe wrapper for Futhark compilation.
||| Takes the library handle, Futhark source code, and target backend.
export
compile : Handle -> (futharkSource : String) -> GPUBackend -> IO (Either Result Handle)
compile h source backend = do
  ptr <- primIO (prim__compile h.ptr source (backendToBits32 backend))
  case createHandle ptr of
    Just kernelHandle => pure (Right kernelHandle)
    Nothing           => pure (Left CompilationFailed)
  where
    backendToBits32 : GPUBackend -> Bits32
    backendToBits32 OpenCL     = 0
    backendToBits32 CUDA       = 1
    backendToBits32 Multicore  = 2
    backendToBits32 Sequential = 3

||| Compile a Futhark source file (path) to a GPU kernel.
||| The Zig side is a stub that always returns null.
export
%foreign "C:futharkiser_compile_file,libfutharkiser"
prim__compileFile : Bits64 -> String -> Bits32 -> PrimIO Bits64

||| Safe wrapper for file-based compilation
export
compileFile : Handle -> (filePath : String) -> GPUBackend -> IO (Either Result Handle)
compileFile h path backend = do
  ptr <- primIO (prim__compileFile h.ptr path (backendToBits32 backend))
  case createHandle ptr of
    Just kernelHandle => pure (Right kernelHandle)
    Nothing           => pure (Left CompilationFailed)
  where
    backendToBits32 : GPUBackend -> Bits32
    backendToBits32 OpenCL     = 0
    backendToBits32 CUDA       = 1
    backendToBits32 Multicore  = 2
    backendToBits32 Sequential = 3

--------------------------------------------------------------------------------
-- GPU Kernel Execution
--------------------------------------------------------------------------------

||| Execute a compiled GPU kernel by entry-point name. Returns a result code.
||| The Zig side is a stub that always returns an error code.
export
%foreign "C:futharkiser_execute,libfutharkiser"
prim__execute : Bits64 -> Bits64 -> String -> PrimIO Bits32

||| Safe wrapper for kernel execution. A code outside the table is reported
||| as Error.
export
execute : Handle -> (kernelHandle : Handle) -> (entryPoint : String) -> IO (Either Result ())
execute h kernel entry = do
  result <- primIO (prim__execute h.ptr kernel.ptr entry)
  pure $ case fromCode result of
    Just Ok  => Right ()
    Just err => Left err
    Nothing  => Left Error

--------------------------------------------------------------------------------
-- GPU Buffer Management
--------------------------------------------------------------------------------

||| Allocate a buffer for the given memory space.
||| Returns a pointer to the buffer descriptor, or null on failure. The Zig side
||| allocates ordinary host memory whichever space is named.
export
%foreign "C:futharkiser_alloc_buffer,libfutharkiser"
prim__allocBuffer : Bits64 -> Bits32 -> Bits64 -> Bits32 -> PrimIO Bits64

||| Safe wrapper for GPU buffer allocation
export
allocBuffer : Handle ->
              (elemBytes : Bits32) ->
              (numElements : Bits64) ->
              MemorySpace ->
              IO (Either Result Handle)
allocBuffer h elemBytes numElems space = do
  ptr <- primIO (prim__allocBuffer h.ptr elemBytes numElems (spaceToInt space))
  case createHandle ptr of
    Just bufHandle => pure (Right bufHandle)
    Nothing        => pure (Left OutOfMemory)
  where
    spaceToInt : MemorySpace -> Bits32
    spaceToInt Device = 0
    spaceToInt Host   = 1
    spaceToInt Shared = 2

||| Free a GPU buffer
export
%foreign "C:futharkiser_free_buffer,libfutharkiser"
prim__freeBuffer : Bits64 -> Bits64 -> PrimIO ()

||| Safe wrapper for GPU buffer deallocation
export
freeBuffer : Handle -> (bufferHandle : Handle) -> IO ()
freeBuffer h buf = primIO (prim__freeBuffer h.ptr buf.ptr)

||| Transfer data between memory spaces (host <-> device).
||| The Zig side is a stub that returns ok without moving data.
export
%foreign "C:futharkiser_transfer,libfutharkiser"
prim__transfer : Bits64 -> Bits64 -> Bits64 -> Bits64 -> PrimIO Bits32

||| Wrapper for memory transfer. The space arguments only select the
||| `ValidTransfer` value, which exists for every pair; they are not passed to
||| the library. Every non-zero code is reported as Error.
export
transfer : Handle ->
           (src : Handle) -> (srcSpace : MemorySpace) ->
           (dst : Handle) -> (dstSpace : MemorySpace) ->
           {auto valid : ValidTransfer srcSpace dstSpace} ->
           IO (Either Result ())
transfer h src _ dst _ = do
  result <- primIO (prim__transfer h.ptr src.ptr dst.ptr 0)
  pure $ if result == 0 then Right () else Left Error

--------------------------------------------------------------------------------
-- Error Handling
--------------------------------------------------------------------------------

||| Get last error message. The Zig side returns a newly allocated copy, or null.
export
%foreign "C:futharkiser_last_error,libfutharkiser"
prim__lastError : PrimIO Bits64

||| Convert C string pointer to Idris String
export
%foreign "support:idris2_getString, libidris2_support"
prim__getString : Bits64 -> String

||| Free a C string allocated by the library
export
%foreign "C:futharkiser_free_string,libfutharkiser"
prim__freeString : Bits64 -> PrimIO ()

||| Retrieve last error as string. The library's copy is not freed here.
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
errorDescription Ok                 = "Success"
errorDescription Error              = "Generic error"
errorDescription InvalidParam       = "Invalid parameter"
errorDescription OutOfMemory        = "Out of memory (host or device)"
errorDescription NullPointer        = "Null pointer"
errorDescription CompilationFailed  = "Futhark compilation failed"
errorDescription BackendUnavailable = "GPU backend not available"
errorDescription ShapeMismatch      = "Array shape mismatch"

--------------------------------------------------------------------------------
-- Version Information
--------------------------------------------------------------------------------

||| Get library version
export
%foreign "C:futharkiser_version,libfutharkiser"
prim__version : PrimIO Bits64

||| Get version as string
export
version : IO String
version = do
  ptr <- primIO prim__version
  pure (prim__getString ptr)

||| Get library build info (the Zig side reports the Zig version)
export
%foreign "C:futharkiser_build_info,libfutharkiser"
prim__buildInfo : PrimIO Bits64

||| Get build information
export
buildInfo : IO String
buildInfo = do
  ptr <- primIO prim__buildInfo
  pure (prim__getString ptr)

--------------------------------------------------------------------------------
-- GPU Backend Query
--------------------------------------------------------------------------------

||| Check if a GPU backend is available on this system. The Zig side answers
||| 1 for multicore and sequential and 0 for OpenCL and CUDA, without probing.
export
%foreign "C:futharkiser_backend_available,libfutharkiser"
prim__backendAvailable : Bits32 -> PrimIO Bits32

||| Query whether a specific GPU backend is available
export
backendAvailable : GPUBackend -> IO Bool
backendAvailable backend = do
  result <- primIO (prim__backendAvailable (backendToInt backend))
  pure (result /= 0)
  where
    backendToInt : GPUBackend -> Bits32
    backendToInt OpenCL     = 0
    backendToInt CUDA       = 1
    backendToInt Multicore  = 2
    backendToInt Sequential = 3

--------------------------------------------------------------------------------
-- Utility Functions
--------------------------------------------------------------------------------

||| Check if library is initialized
export
%foreign "C:futharkiser_is_initialized,libfutharkiser"
prim__isInitialized : Bits64 -> PrimIO Bits32

||| Check initialization status
export
isInitialized : Handle -> IO Bool
isInitialized h = do
  result <- primIO (prim__isInitialized h.ptr)
  pure (result /= 0)
