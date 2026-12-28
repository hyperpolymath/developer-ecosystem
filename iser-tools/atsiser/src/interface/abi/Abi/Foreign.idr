-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Foreign Function Interface Declarations for Atsiser
|||
||| This module declares the C-compatible functions of the atsiser FFI layer,
||| with wrappers: C source analysis, ATS2 wrapper generation, ownership graph
||| construction and compilation (ATS2 → C). The implementations live in
||| src/interface/ffi/; the analysis, generation and compilation functions
||| there are stubs.

module Abi.Foreign

import Abi.Types
import Abi.Layout

%default total

--------------------------------------------------------------------------------
-- Library Lifecycle
--------------------------------------------------------------------------------

||| Initialize the atsiser analysis engine.
||| Returns a raw pointer, null on failure.
export
%foreign "C:atsiser_init, libatsiser"
prim__init : PrimIO Bits64

||| Wrapper for engine initialization
export
init : IO (Maybe Handle)
init = do
  ptr <- primIO prim__init
  pure (createHandle ptr)

||| Clean up engine resources and free all analysis state
export
%foreign "C:atsiser_free, libatsiser"
prim__free : Bits64 -> PrimIO ()

||| Wrapper for cleanup
export
free : Handle -> IO ()
free h = primIO (prim__free h.ptr)

--------------------------------------------------------------------------------
-- C Source Analysis
--------------------------------------------------------------------------------

||| Parse a C header file. Returns 0 on success, error code on failure.
||| The Zig function is a stub: it checks its arguments and parses nothing.
export
%foreign "C:atsiser_parse_header, libatsiser"
prim__parseHeader : Bits64 -> String -> PrimIO Bits32

||| Wrapper for C header parsing. Codes other than 0 and 2 become Error.
export
parseHeader : Handle -> (headerPath : String) -> IO (Either Result ())
parseHeader h path = do
  result <- primIO (prim__parseHeader h.ptr path)
  pure $ case result of
    0 => Right ()
    2 => Left InvalidParam
    _ => Left Error

||| Analyse allocation patterns in parsed C sources.
||| Returns the number of allocation sites. The Zig function is a stub that
||| analyses nothing, so the count stays 0.
export
%foreign "C:atsiser_analyse_allocations, libatsiser"
prim__analyseAllocations : Bits64 -> PrimIO Bits32

||| Wrapper for allocation analysis. A count of 0 is reported as Left Error.
export
analyseAllocations : Handle -> IO (Either Result Nat)
analyseAllocations h = do
  result <- primIO (prim__analyseAllocations h.ptr)
  pure $ case result of
    0 => Left Error  -- No allocations found (might be valid)
    n => Right (cast n)

||| Build the pointer ownership graph from analysed sources.
||| The Zig function is a stub that builds nothing.
export
%foreign "C:atsiser_build_ownership_graph, libatsiser"
prim__buildOwnershipGraph : Bits64 -> PrimIO Bits32

||| Wrapper for ownership graph construction
export
buildOwnershipGraph : Handle -> IO (Either Result ())
buildOwnershipGraph h = do
  result <- primIO (prim__buildOwnershipGraph h.ptr)
  pure $ case result of
    0 => Right ()
    _ => Left Error

||| Detect buffer access patterns (array indexing, pointer arithmetic).
||| Returns the number of buffer access sites. The Zig function is a stub that
||| detects nothing.
export
%foreign "C:atsiser_detect_buffers, libatsiser"
prim__detectBuffers : Bits64 -> PrimIO Bits32

||| Wrapper for buffer detection
export
detectBuffers : Handle -> IO (Either Result Nat)
detectBuffers h = do
  result <- primIO (prim__detectBuffers h.ptr)
  pure $ Right (cast result)

--------------------------------------------------------------------------------
-- ATS2 Wrapper Generation
--------------------------------------------------------------------------------

||| Generate ATS2 viewtype wrappers for all tracked pointers.
||| The Zig function is a stub: it writes no files.
export
%foreign "C:atsiser_generate_viewtypes, libatsiser"
prim__generateViewtypes : Bits64 -> String -> PrimIO Bits32

||| Wrapper for viewtype generation
export
generateViewtypes : Handle -> (outputDir : String) -> IO (Either Result ())
generateViewtypes h dir = do
  result <- primIO (prim__generateViewtypes h.ptr dir)
  pure $ case result of
    0 => Right ()
    _ => Left Error

||| Generate ATS2 proof obligations (praxi/prfun) for ownership transfer.
||| The Zig function is a stub that generates nothing.
export
%foreign "C:atsiser_generate_proofs, libatsiser"
prim__generateProofs : Bits64 -> String -> PrimIO Bits32

||| Wrapper for proof generation
export
generateProofs : Handle -> (outputDir : String) -> IO (Either Result ())
generateProofs h dir = do
  result <- primIO (prim__generateProofs h.ptr dir)
  pure $ case result of
    0 => Right ()
    _ => Left Error

||| Generate array bounds proofs for detected buffer accesses.
||| The Zig function is a stub that generates nothing.
export
%foreign "C:atsiser_generate_bounds_proofs, libatsiser"
prim__generateBoundsProofs : Bits64 -> String -> PrimIO Bits32

||| Wrapper for bounds proof generation
export
generateBoundsProofs : Handle -> (outputDir : String) -> IO (Either Result ())
generateBoundsProofs h dir = do
  result <- primIO (prim__generateBoundsProofs h.ptr dir)
  pure $ case result of
    0 => Right ()
    _ => Left Error

--------------------------------------------------------------------------------
-- ATS2 Compilation (Round-Trip)
--------------------------------------------------------------------------------

||| Compile ATS2 wrappers to C. Returns 0 on success, error code on failure.
||| The Zig function is a stub: it does not invoke patsopt.
export
%foreign "C:atsiser_compile_ats2, libatsiser"
prim__compileAts2 : Bits64 -> String -> String -> PrimIO Bits32

||| Wrapper for ATS2 → C compilation
export
compileAts2 : Handle -> (ats2Dir : String) -> (cOutputDir : String) -> IO (Either Result ())
compileAts2 h atsDir cDir = do
  result <- primIO (prim__compileAts2 h.ptr atsDir cDir)
  pure $ case result of
    0 => Right ()
    _ => Left Error

||| Check that generated C code links against the original library.
||| The Zig function is a stub: it returns 0 without checking any linkage.
export
%foreign "C:atsiser_verify_linkage, libatsiser"
prim__verifyLinkage : Bits64 -> String -> String -> PrimIO Bits32

||| Wrapper for linkage verification
export
verifyLinkage : Handle -> (generatedC : String) -> (originalLib : String) -> IO (Either Result ())
verifyLinkage h cPath libPath = do
  result <- primIO (prim__verifyLinkage h.ptr cPath libPath)
  pure $ case result of
    0 => Right ()
    _ => Left Error

--------------------------------------------------------------------------------
-- Analysis Results
--------------------------------------------------------------------------------

||| Get the number of allocation sites found
export
%foreign "C:atsiser_allocation_count, libatsiser"
prim__allocationCount : Bits64 -> PrimIO Bits32

||| Get allocation site count
export
allocationCount : Handle -> IO Nat
allocationCount h = do
  n <- primIO (prim__allocationCount h.ptr)
  pure (cast n)

||| Get the number of ownership edges in the graph
export
%foreign "C:atsiser_ownership_edge_count, libatsiser"
prim__ownershipEdgeCount : Bits64 -> PrimIO Bits32

||| Get ownership edge count
export
ownershipEdgeCount : Handle -> IO Nat
ownershipEdgeCount h = do
  n <- primIO (prim__ownershipEdgeCount h.ptr)
  pure (cast n)

||| Get the number of proof obligations generated
export
%foreign "C:atsiser_proof_count, libatsiser"
prim__proofCount : Bits64 -> PrimIO Bits32

||| Get proof obligation count
export
proofCount : Handle -> IO Nat
proofCount h = do
  n <- primIO (prim__proofCount h.ptr)
  pure (cast n)

--------------------------------------------------------------------------------
-- String Operations
--------------------------------------------------------------------------------

||| Convert C string to Idris String
export
%foreign "support:idris2_getString, libidris2_support"
prim__getString : Bits64 -> String

||| Free C string
export
%foreign "C:atsiser_free_string, libatsiser"
prim__freeString : Bits64 -> PrimIO ()

||| Get analysis report as JSON string
export
%foreign "C:atsiser_analysis_report, libatsiser"
prim__analysisReport : Bits64 -> PrimIO Bits64

||| Get analysis report
export
analysisReport : Handle -> IO (Maybe String)
analysisReport h = do
  ptr <- primIO (prim__analysisReport h.ptr)
  if ptr == 0
    then pure Nothing
    else do
      let str = prim__getString ptr
      primIO (prim__freeString ptr)
      pure (Just str)

--------------------------------------------------------------------------------
-- Error Handling
--------------------------------------------------------------------------------

||| Get last error message
export
%foreign "C:atsiser_last_error, libatsiser"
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
errorDescription OwnershipViolation = "Ownership violation (double-free or use-after-free)"
errorDescription BoundsViolation = "Buffer bounds exceeded"

--------------------------------------------------------------------------------
-- Version Information
--------------------------------------------------------------------------------

||| Get library version
export
%foreign "C:atsiser_version, libatsiser"
prim__version : PrimIO Bits64

||| Get version as string
export
version : IO String
version = do
  ptr <- primIO prim__version
  pure (prim__getString ptr)

||| Get library build info
export
%foreign "C:atsiser_build_info, libatsiser"
prim__buildInfo : PrimIO Bits64

||| Get build information
export
buildInfo : IO String
buildInfo = do
  ptr <- primIO prim__buildInfo
  pure (prim__getString ptr)

--------------------------------------------------------------------------------
-- Utility Functions
--------------------------------------------------------------------------------

||| Check if engine is initialized
export
%foreign "C:atsiser_is_initialized, libatsiser"
prim__isInitialized : Bits64 -> PrimIO Bits32

||| Check initialization status
export
isInitialized : Handle -> IO Bool
isInitialized h = do
  result <- primIO (prim__isInitialized h.ptr)
  pure (result /= 0)
