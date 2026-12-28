-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Foreign Function Interface Declarations for Ponyiser
|||
||| This module declares the C-compatible functions exported by the Zig FFI
||| layer (src/main.zig of the FFI directory), with safe wrappers:
||| - Library lifecycle (init/free)
||| - Capability analysis (infer capabilities for data references)
||| - Actor codegen (the Zig functions are stubs that generate nothing)
||| - Capability validation (check subtyping and sendability)

module Abi.Foreign

import Abi.Types
import Abi.Layout

%default total

--------------------------------------------------------------------------------
-- Library Lifecycle
--------------------------------------------------------------------------------

||| Initialize the ponyiser library.
||| Returns a raw pointer, null on failure.
export
%foreign "C:ponyiser_init,libponyiser"
prim__init : PrimIO Bits64

||| Safe wrapper for library initialization
export
init : IO (Maybe Handle)
init = do
  ptr <- primIO prim__init
  pure (createHandle ptr)

||| Clean up library resources.
export
%foreign "C:ponyiser_free,libponyiser"
prim__free : Bits64 -> PrimIO ()

||| Safe wrapper for cleanup
export
free : Handle -> IO ()
free h = primIO (prim__free h.ptr)

--------------------------------------------------------------------------------
-- Capability Analysis
--------------------------------------------------------------------------------

||| Analyse a data reference and infer a capability.
|||
||| The second argument is a set of access-pattern flags (bit 0 written, bit 1
||| read, bit 2 sent, bit 3 aliased, bit 4 consumed), passed by value.
||| Returns the capability as a C integer:
||| 0=iso, 1=val, 2=ref, 3=box, 4=trn, 5=tag
export
%foreign "C:ponyiser_infer_capability,libponyiser"
prim__inferCapability : Bits64 -> Bits64 -> PrimIO Bits32

||| Safe wrapper for capability inference.
||| Takes a handle and the access-pattern flags.
export
inferCapability : Handle -> Bits64 -> IO (Maybe RefCapability)
inferCapability h pattern = do
  result <- primIO (prim__inferCapability h.ptr pattern)
  pure (intToCap result)

||| Check whether a capability assignment satisfies the subtyping rules.
|||
||| Given two capabilities (as C integers), checks if the first subtypes the second.
||| Returns 0 for success (valid subtyping), non-zero for error.
export
%foreign "C:ponyiser_check_subtyping,libponyiser"
prim__checkSubtyping : Bits64 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Safe wrapper for subtyping check. Every non-zero code is reported as
||| InvalidCapability.
export
checkSubtyping : Handle -> RefCapability -> RefCapability -> IO (Either Result ())
checkSubtyping h sub super = do
  result <- primIO (prim__checkSubtyping h.ptr (capToInt sub) (capToInt super))
  pure $ case result of
    0 => Right ()
    _ => Left InvalidCapability

||| Validate that a capability is sendable (can cross actor boundaries).
|||
||| Returns 0 if sendable, 6 (SendabilityViolation) if not.
export
%foreign "C:ponyiser_check_sendable,libponyiser"
prim__checkSendable : Bits64 -> Bits32 -> PrimIO Bits32

||| Safe wrapper for sendability check. Every non-zero code is reported as
||| SendabilityViolation.
export
checkSendable : Handle -> RefCapability -> IO (Either Result ())
checkSendable h cap = do
  result <- primIO (prim__checkSendable h.ptr (capToInt cap))
  pure $ case result of
    0 => Right ()
    _ => Left SendabilityViolation

--------------------------------------------------------------------------------
-- Actor Codegen
--------------------------------------------------------------------------------

||| Generate a Pony actor from a descriptor.
|||
||| Takes a handle, a descriptor pointer, an output buffer and its length.
||| The Zig side is a stub: it writes nothing and returns 0 for a live handle.
export
%foreign "C:ponyiser_generate_actor,libponyiser"
prim__generateActor : Bits64 -> Bits64 -> Bits64 -> Bits32 -> PrimIO Bits32

||| Safe wrapper for actor generation. An unknown code is reported as Error.
export
generateActor : Handle -> (descriptorPtr : Bits64) -> (outBuf : Bits64) -> (outLen : Bits32) -> IO (Either Result ())
generateActor h desc outBuf outLen = do
  result <- primIO (prim__generateActor h.ptr desc outBuf outLen)
  pure $ case fromCode result of
    Just Ok => Right ()
    Just r  => Left r
    Nothing => Left Error

||| Generate a Pony behaviour from a descriptor.
|||
||| Takes a handle, an actor name pointer, a behaviour descriptor, an output
||| buffer and its length. The Zig side is a stub: it does not inspect the
||| parameters, writes nothing and returns 0 for a live handle.
export
%foreign "C:ponyiser_generate_behaviour,libponyiser"
prim__generateBehaviour : Bits64 -> Bits64 -> Bits64 -> Bits64 -> Bits32 -> PrimIO Bits32

||| Safe wrapper for behaviour generation. Every non-zero code is reported as
||| Error.
export
generateBehaviour : Handle -> (actorNamePtr : Bits64) -> (behaviourDescPtr : Bits64) -> (outBuf : Bits64) -> (outLen : Bits32) -> IO (Either Result ())
generateBehaviour h actor beh outBuf outLen = do
  result <- primIO (prim__generateBehaviour h.ptr actor beh outBuf outLen)
  pure $ case result of
    0 => Right ()
    _ => Left Error

--------------------------------------------------------------------------------
-- Causal Message Generation
--------------------------------------------------------------------------------

||| Generate a causal message type for actor-to-actor communication.
|||
||| The Zig side rejects a payload capability that is not sendable. It does not
||| yet write any output.
export
%foreign "C:ponyiser_generate_message,libponyiser"
prim__generateMessage : Bits64 -> Bits64 -> Bits64 -> Bits32 -> Bits64 -> Bits32 -> PrimIO Bits32

||| Safe wrapper for message generation. Every non-zero code is reported as
||| Error.
export
generateMessage : Handle -> (senderPtr : Bits64) -> (receiverPtr : Bits64)
               -> (payloadCap : RefCapability) -> (outBuf : Bits64)
               -> (outLen : Bits32) -> IO (Either Result ())
generateMessage h sender receiver cap outBuf outLen = do
  result <- primIO (prim__generateMessage h.ptr sender receiver (capToInt cap) outBuf outLen)
  pure $ case result of
    0 => Right ()
    _ => Left Error

--------------------------------------------------------------------------------
-- String Operations
--------------------------------------------------------------------------------

||| Convert C string to Idris String
export
%foreign "support:idris2_getString, libidris2_support"
prim__getString : Bits64 -> String

||| Free C string
export
%foreign "C:ponyiser_free_string,libponyiser"
prim__freeString : Bits64 -> PrimIO ()

||| Get string result from library
export
%foreign "C:ponyiser_get_string,libponyiser"
prim__getResult : Bits64 -> PrimIO Bits64

||| String getter: Nothing on a null result, otherwise converts the string and
||| then frees the C copy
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

||| Get last error message
export
%foreign "C:ponyiser_last_error,libponyiser"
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
errorDescription InvalidCapability = "Invalid capability assignment"
errorDescription SendabilityViolation = "Capability is not sendable across actor boundaries"
errorDescription ActorNotFound = "Actor not found"

--------------------------------------------------------------------------------
-- Version Information
--------------------------------------------------------------------------------

||| Get library version
export
%foreign "C:ponyiser_version,libponyiser"
prim__version : PrimIO Bits64

||| Get version as string
export
version : IO String
version = do
  ptr <- primIO prim__version
  pure (prim__getString ptr)

||| Get library build info
export
%foreign "C:ponyiser_build_info,libponyiser"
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

||| Check if library is initialized
export
%foreign "C:ponyiser_is_initialized,libponyiser"
prim__isInitialized : Bits64 -> PrimIO Bits32

||| Check initialization status
export
isInitialized : Handle -> IO Bool
isInitialized h = do
  result <- primIO (prim__isInitialized h.ptr)
  pure (result /= 0)
