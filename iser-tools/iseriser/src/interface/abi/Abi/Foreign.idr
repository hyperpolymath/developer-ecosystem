-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Foreign Function Interface Declarations for Iseriser
|||
||| This module declares C-compatible functions of the Zig FFI layer, with
||| wrappers: creating a generation context, loading a language model,
||| expanding templates and generating a -iser repository.
|||
||| The Zig side is src/interface/ffi/src/main.zig. Its parsing, validation
||| and template expansion are stubs. Nothing here has been linked or run.

module Abi.Foreign

import Abi.Types
import Abi.Layout

%default total

--------------------------------------------------------------------------------
-- Library Lifecycle
--------------------------------------------------------------------------------

||| Initialize the iseriser generation engine.
||| Returns a raw pointer to the generation context, null on failure.
export
%foreign "C:iseriser_init,libiseriser"
prim__init : PrimIO Bits64

||| Wrapper for engine initialization
export
init : IO (Maybe Handle)
init = do
  ptr <- primIO prim__init
  pure (createHandle ptr)

||| Clean up generation engine resources
export
%foreign "C:iseriser_free,libiseriser"
prim__free : Bits64 -> PrimIO ()

||| Wrapper for cleanup
export
free : Handle -> IO ()
free h = primIO (prim__free h.ptr)

--------------------------------------------------------------------------------
-- Language Model Operations
--------------------------------------------------------------------------------

||| Load a language model from a TOML manifest file.
||| The manifest path is a null-terminated C string.
||| The Zig side does not read the file yet: it stores a placeholder model.
export
%foreign "C:iseriser_load_language,libiseriser"
prim__loadLanguage : Bits64 -> String -> PrimIO Bits32

||| Wrapper: load a language description into the generation context
export
loadLanguage : Handle -> String -> IO (Either Result ())
loadLanguage h manifestPath = do
  result <- primIO (prim__loadLanguage h.ptr manifestPath)
  pure $ case result of
    0 => Right ()
    1 => Left Error
    2 => Left InvalidLanguage
    _ => Left Error

||| Get the name of the loaded language model
export
%foreign "C:iseriser_language_name,libiseriser"
prim__languageName : Bits64 -> PrimIO Bits64

||| Wrapper: retrieve loaded language name
export
languageName : Handle -> IO (Maybe String)
languageName h = do
  ptr <- primIO (prim__languageName h.ptr)
  if ptr == 0
    then pure Nothing
    else pure (Just (prim__getString ptr))
  where
    %foreign "support:idris2_getString, libidris2_support"
    prim__getString : Bits64 -> String

||| Get the number of type features in the loaded language model
export
%foreign "C:iseriser_feature_count,libiseriser"
prim__featureCount : Bits64 -> PrimIO Bits32

||| Wrapper: retrieve feature count
export
featureCount : Handle -> IO Nat
featureCount h = do
  n <- primIO (prim__featureCount h.ptr)
  pure (cast n)

--------------------------------------------------------------------------------
-- Template Expansion
--------------------------------------------------------------------------------

||| Expand all templates for the loaded language model.
||| The Zig side writes nothing yet: it records a fixed artifact count of 17.
export
%foreign "C:iseriser_expand_templates,libiseriser"
prim__expandTemplates : Bits64 -> String -> PrimIO Bits32

||| Wrapper for template expansion
export
expandTemplates : Handle -> String -> IO (Either Result ())
expandTemplates h outputDir = do
  result <- primIO (prim__expandTemplates h.ptr outputDir)
  pure $ case result of
    0 => Right ()
    1 => Left Error
    3 => Left TemplateError
    4 => Left OutputError
    _ => Left Error

||| Get the number of artifacts generated in the last expansion
export
%foreign "C:iseriser_artifact_count,libiseriser"
prim__artifactCount : Bits64 -> PrimIO Bits32

||| Wrapper: retrieve generated artifact count
export
artifactCount : Handle -> IO Nat
artifactCount h = do
  n <- primIO (prim__artifactCount h.ptr)
  pure (cast n)

--------------------------------------------------------------------------------
-- Repo Generation (High-Level)
--------------------------------------------------------------------------------

||| Generate a complete -iser repository in one call.
||| The Zig side calls its load and expand functions, which are stubs: no
||| repository is written yet.
export
%foreign "C:iseriser_generate_repo,libiseriser"
prim__generateRepo : Bits64 -> String -> String -> PrimIO Bits32

||| Wrapper: one-shot repo generation
||| Takes the manifest path and output directory.
export
generateRepo : Handle -> (manifestPath : String) -> (outputDir : String) -> IO (Either Result ())
generateRepo h manifest outDir = do
  result <- primIO (prim__generateRepo h.ptr manifest outDir)
  pure $ case result of
    0 => Right ()
    1 => Left Error
    2 => Left InvalidLanguage
    3 => Left TemplateError
    4 => Left OutputError
    _ => Left Error

--------------------------------------------------------------------------------
-- Validation
--------------------------------------------------------------------------------

||| Validate a language model without generating output.
||| The Zig side does not read the file yet: with a live context and a
||| non-null path it returns 0.
export
%foreign "C:iseriser_validate_language,libiseriser"
prim__validateLanguage : Bits64 -> String -> PrimIO Bits32

||| Wrapper: validate a language description
export
validateLanguage : Handle -> String -> IO (Either Result ())
validateLanguage h manifestPath = do
  result <- primIO (prim__validateLanguage h.ptr manifestPath)
  pure $ case result of
    0 => Right ()
    2 => Left InvalidLanguage
    _ => Left Error

--------------------------------------------------------------------------------
-- Error Handling
--------------------------------------------------------------------------------

||| Get last error message
export
%foreign "C:iseriser_last_error,libiseriser"
prim__lastError : PrimIO Bits64

||| Retrieve last error as string
export
lastError : IO (Maybe String)
lastError = do
  ptr <- primIO prim__lastError
  if ptr == 0
    then pure Nothing
    else pure (Just (prim__getString ptr))
  where
    %foreign "support:idris2_getString, libidris2_support"
    prim__getString : Bits64 -> String

||| Get error description for result code
export
errorDescription : Result -> String
errorDescription Ok = "Success"
errorDescription Error = "Generic error"
errorDescription InvalidLanguage = "Invalid language description"
errorDescription TemplateError = "Template expansion failed"
errorDescription OutputError = "Output directory not writable"
errorDescription NullPointer = "Null pointer"

--------------------------------------------------------------------------------
-- Version Information
--------------------------------------------------------------------------------

||| Get library version
export
%foreign "C:iseriser_version,libiseriser"
prim__version : PrimIO Bits64

||| Get version as string
export
version : IO String
version = do
  ptr <- primIO prim__version
  pure (prim__getString ptr)
  where
    %foreign "support:idris2_getString, libidris2_support"
    prim__getString : Bits64 -> String

--------------------------------------------------------------------------------
-- Utility Functions
--------------------------------------------------------------------------------

||| Check if the generation context is initialized
export
%foreign "C:iseriser_is_initialized,libiseriser"
prim__isInitialized : Bits64 -> PrimIO Bits32

||| Check initialization status
export
isInitialized : Handle -> IO Bool
isInitialized h = do
  result <- primIO (prim__isInitialized h.ptr)
  pure (result /= 0)

||| Check if a language model is currently loaded
export
%foreign "C:iseriser_has_model,libiseriser"
prim__hasModel : Bits64 -> PrimIO Bits32

||| Check whether a language model is loaded in the context
export
hasModel : Handle -> IO Bool
hasModel h = do
  result <- primIO (prim__hasModel h.ptr)
  pure (result /= 0)
