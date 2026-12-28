-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Futharkiser
|||
||| Defines the Application Binary Interface types for the Futhark GPU
||| compilation pipeline.
|||
||| Key domain types:
|||   - SOAC: Second-Order Array Combinators (map, reduce, scan, scatter)
|||   - GPUBackend: Target compilation backend (OpenCL, CUDA, multicore, sequential)
|||   - ArrayShape: Dimensioned array descriptors with the rank in the type
|||   - ParallelPattern: Recognised parallelisable source patterns
|||   - MemorySpace: GPU memory hierarchy (Device, Host, Shared)
|||
||| @see https://futhark-lang.org for Futhark language documentation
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

||| The platform assumed by this package. It is fixed to Linux; nothing is
||| detected.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- GPU Backend Selection
--------------------------------------------------------------------------------

||| GPU compilation backends supported by Futhark
||| Each corresponds to a `futhark <backend>` compiler invocation
public export
data GPUBackend
  = ||| OpenCL — widest hardware support (AMD, Intel, NVIDIA)
    OpenCL
  | ||| CUDA — NVIDIA GPUs, best NVIDIA performance
    CUDA
  | ||| Multicore CPU — no GPU required, still parallel via pthreads
    Multicore
  | ||| Sequential C — single-threaded, for debugging and correctness testing
    Sequential

||| Convert backend to the Futhark compiler flag string
public export
backendFlag : GPUBackend -> String
backendFlag OpenCL     = "opencl"
backendFlag CUDA       = "cuda"
backendFlag Multicore  = "multicore"
backendFlag Sequential = "c"

||| GPUBackend is decidably equal
public export
DecEq GPUBackend where
  decEq OpenCL OpenCL = Yes Refl
  decEq OpenCL CUDA = No (\case Refl impossible)
  decEq OpenCL Multicore = No (\case Refl impossible)
  decEq OpenCL Sequential = No (\case Refl impossible)
  decEq CUDA OpenCL = No (\case Refl impossible)
  decEq CUDA CUDA = Yes Refl
  decEq CUDA Multicore = No (\case Refl impossible)
  decEq CUDA Sequential = No (\case Refl impossible)
  decEq Multicore OpenCL = No (\case Refl impossible)
  decEq Multicore CUDA = No (\case Refl impossible)
  decEq Multicore Multicore = Yes Refl
  decEq Multicore Sequential = No (\case Refl impossible)
  decEq Sequential OpenCL = No (\case Refl impossible)
  decEq Sequential CUDA = No (\case Refl impossible)
  decEq Sequential Multicore = No (\case Refl impossible)
  decEq Sequential Sequential = Yes Refl

--------------------------------------------------------------------------------
-- Second-Order Array Combinators (SOACs)
--------------------------------------------------------------------------------

||| Futhark's second-order array combinators.
||| These are the fundamental parallel operations that Futhark compiles to GPU kernels.
public export
data SOAC
  = ||| map f xs — apply f to every element in parallel
    Map
  | ||| reduce op ne xs — fold with associative operator and neutral element
    Reduce
  | ||| scan op ne xs — inclusive prefix scan (parallel prefix sums)
    Scan
  | ||| scatter dest indices values — irregular parallel writes
    Scatter
  | ||| flatten / unflatten — reshape between nested and flat arrays
    Reshape

||| Convert SOAC to its Futhark keyword representation
public export
soacKeyword : SOAC -> String
soacKeyword Map     = "map"
soacKeyword Reduce  = "reduce"
soacKeyword Scan    = "scan"
soacKeyword Scatter = "scatter"
soacKeyword Reshape = "flatten"

||| SOAC is decidably equal
public export
DecEq SOAC where
  decEq Map Map = Yes Refl
  decEq Map Reduce = No (\case Refl impossible)
  decEq Map Scan = No (\case Refl impossible)
  decEq Map Scatter = No (\case Refl impossible)
  decEq Map Reshape = No (\case Refl impossible)
  decEq Reduce Map = No (\case Refl impossible)
  decEq Reduce Reduce = Yes Refl
  decEq Reduce Scan = No (\case Refl impossible)
  decEq Reduce Scatter = No (\case Refl impossible)
  decEq Reduce Reshape = No (\case Refl impossible)
  decEq Scan Map = No (\case Refl impossible)
  decEq Scan Reduce = No (\case Refl impossible)
  decEq Scan Scan = Yes Refl
  decEq Scan Scatter = No (\case Refl impossible)
  decEq Scan Reshape = No (\case Refl impossible)
  decEq Scatter Map = No (\case Refl impossible)
  decEq Scatter Reduce = No (\case Refl impossible)
  decEq Scatter Scan = No (\case Refl impossible)
  decEq Scatter Scatter = Yes Refl
  decEq Scatter Reshape = No (\case Refl impossible)
  decEq Reshape Map = No (\case Refl impossible)
  decEq Reshape Reduce = No (\case Refl impossible)
  decEq Reshape Scan = No (\case Refl impossible)
  decEq Reshape Scatter = No (\case Refl impossible)
  decEq Reshape Reshape = Yes Refl

--------------------------------------------------------------------------------
-- Memory Space (GPU memory hierarchy)
--------------------------------------------------------------------------------

||| Where array data physically resides in the GPU memory model.
public export
data MemorySpace
  = ||| Device — GPU global memory; fastest for kernel access, not CPU-visible
    Device
  | ||| Host — CPU main memory; must be transferred to Device before kernel use
    Host
  | ||| Shared — Unified memory visible to both CPU and GPU (slower but convenient)
    Shared

||| MemorySpace is decidably equal
public export
DecEq MemorySpace where
  decEq Device Device = Yes Refl
  decEq Device Host = No (\case Refl impossible)
  decEq Device Shared = No (\case Refl impossible)
  decEq Host Device = No (\case Refl impossible)
  decEq Host Host = Yes Refl
  decEq Host Shared = No (\case Refl impossible)
  decEq Shared Device = No (\case Refl impossible)
  decEq Shared Host = No (\case Refl impossible)
  decEq Shared Shared = Yes Refl

||| Names the direction of a memory transfer.
||| Every pair of memory spaces has a constructor (`SameSpace` covers equal
||| ones), so this type does not rule out any transfer.
public export
data ValidTransfer : MemorySpace -> MemorySpace -> Type where
  HostToDevice   : ValidTransfer Host Device
  DeviceToHost   : ValidTransfer Device Host
  SharedFromHost : ValidTransfer Host Shared
  SharedToHost   : ValidTransfer Shared Host
  SharedFromDev  : ValidTransfer Device Shared
  SharedToDev    : ValidTransfer Shared Device
  SameSpace      : ValidTransfer s s

--------------------------------------------------------------------------------
-- Array Shape (dimensioned arrays)
--------------------------------------------------------------------------------

||| An array shape with its rank (number of dimensions) in the type.
||| Dimensions are stored as a Vect so the type system tracks the rank.
public export
record ArrayShape (rank : Nat) where
  constructor MkArrayShape
  ||| Dimension sizes; length of this vector equals the rank
  dims : Vect rank Nat

||| Total number of elements in an array (product of dimensions)
public export
totalElements : ArrayShape rank -> Nat
totalElements shape = foldr (*) 1 shape.dims

||| Evidence that two shapes are the same shape (as needed for element-wise
||| operations such as map): same rank and same dimensions
public export
data ShapesCompatible : ArrayShape r -> ArrayShape r -> Type where
  SameShape : (s : ArrayShape r) -> ShapesCompatible s s

||| Evidence that an array has at least one element
public export
data NonEmpty : ArrayShape rank -> Type where
  IsNonEmpty : {s : ArrayShape rank} -> So (totalElements s > 0) -> NonEmpty s

--------------------------------------------------------------------------------
-- Parallel Pattern (recognised source-level patterns)
--------------------------------------------------------------------------------

||| A recognised parallelisable pattern extracted from user source code.
||| Each records the SOAC it corresponds to in the generated Futhark program.
public export
record ParallelPattern where
  constructor MkParallelPattern
  {inputRank : Nat}
  {outputRank : Nat}
  ||| Which SOAC this pattern compiles to
  soac : SOAC
  ||| Shape of the input array
  inputShape : ArrayShape inputRank
  ||| Shape of the output array
  outputShape : ArrayShape outputRank
  ||| Where the input currently lives
  inputSpace : MemorySpace
  ||| Where the output should be placed
  outputSpace : MemorySpace

--------------------------------------------------------------------------------
-- Result Codes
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
  ||| Out of memory (host or device)
  OutOfMemory : Result
  ||| Null pointer encountered
  NullPointer : Result
  ||| Futhark compilation failed
  CompilationFailed : Result
  ||| GPU backend not available on this system
  BackendUnavailable : Result
  ||| Array shape mismatch
  ShapeMismatch : Result

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok                 = 0
resultCode Error              = 1
resultCode InvalidParam       = 2
resultCode OutOfMemory        = 3
resultCode NullPointer        = 4
resultCode CompilationFailed  = 5
resultCode BackendUnavailable = 6
resultCode ShapeMismatch      = 7

||| Decode a C integer from the seam. Anything outside the table is Nothing:
||| the caller decides what an unknown code means.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just CompilationFailed
fromCode 6 = Just BackendUnavailable
fromCode 7 = Just ShapeMismatch
fromCode _ = Nothing

||| The code table round-trips: decoding what we encode gives back the
||| constructor.
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl
fromCodeResultCode CompilationFailed = Refl
fromCodeResultCode BackendUnavailable = Refl
fromCodeResultCode ShapeMismatch = Refl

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
  decEq Ok BackendUnavailable = No (\case Refl impossible)
  decEq Ok ShapeMismatch = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error CompilationFailed = No (\case Refl impossible)
  decEq Error BackendUnavailable = No (\case Refl impossible)
  decEq Error ShapeMismatch = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam CompilationFailed = No (\case Refl impossible)
  decEq InvalidParam BackendUnavailable = No (\case Refl impossible)
  decEq InvalidParam ShapeMismatch = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory CompilationFailed = No (\case Refl impossible)
  decEq OutOfMemory BackendUnavailable = No (\case Refl impossible)
  decEq OutOfMemory ShapeMismatch = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer CompilationFailed = No (\case Refl impossible)
  decEq NullPointer BackendUnavailable = No (\case Refl impossible)
  decEq NullPointer ShapeMismatch = No (\case Refl impossible)
  decEq CompilationFailed Ok = No (\case Refl impossible)
  decEq CompilationFailed Error = No (\case Refl impossible)
  decEq CompilationFailed InvalidParam = No (\case Refl impossible)
  decEq CompilationFailed OutOfMemory = No (\case Refl impossible)
  decEq CompilationFailed NullPointer = No (\case Refl impossible)
  decEq CompilationFailed CompilationFailed = Yes Refl
  decEq CompilationFailed BackendUnavailable = No (\case Refl impossible)
  decEq CompilationFailed ShapeMismatch = No (\case Refl impossible)
  decEq BackendUnavailable Ok = No (\case Refl impossible)
  decEq BackendUnavailable Error = No (\case Refl impossible)
  decEq BackendUnavailable InvalidParam = No (\case Refl impossible)
  decEq BackendUnavailable OutOfMemory = No (\case Refl impossible)
  decEq BackendUnavailable NullPointer = No (\case Refl impossible)
  decEq BackendUnavailable CompilationFailed = No (\case Refl impossible)
  decEq BackendUnavailable BackendUnavailable = Yes Refl
  decEq BackendUnavailable ShapeMismatch = No (\case Refl impossible)
  decEq ShapeMismatch Ok = No (\case Refl impossible)
  decEq ShapeMismatch Error = No (\case Refl impossible)
  decEq ShapeMismatch InvalidParam = No (\case Refl impossible)
  decEq ShapeMismatch OutOfMemory = No (\case Refl impossible)
  decEq ShapeMismatch NullPointer = No (\case Refl impossible)
  decEq ShapeMismatch CompilationFailed = No (\case Refl impossible)
  decEq ShapeMismatch BackendUnavailable = No (\case Refl impossible)
  decEq ShapeMismatch ShapeMismatch = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle to a Futharkiser library object.
||| Invariant: the pointer is non-null.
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
-- GPU Buffer Descriptor
--------------------------------------------------------------------------------

||| Descriptor for a GPU buffer that tracks shape, element size, and memory space.
public export
record GPUBuffer (rank : Nat) where
  constructor MkGPUBuffer
  ||| Shape of the array in this buffer
  shape : ArrayShape rank
  ||| Size in bytes of each element
  elementBytes : Nat
  ||| Which memory space the buffer resides in
  space : MemorySpace
  ||| Pointer to the buffer data (opaque, managed by Futhark runtime)
  bufferPtr : Bits64

||| Total size in bytes of a GPU buffer
public export
bufferSizeBytes : GPUBuffer rank -> Nat
bufferSizeBytes buf = totalElements buf.shape * buf.elementBytes

||| Evidence that a buffer's pointer is non-null
public export
data BufferAllocated : GPUBuffer rank -> Type where
  IsAllocated : {buf : GPUBuffer rank} -> So (buf.bufferPtr /= 0) -> BufferAllocated buf

--------------------------------------------------------------------------------
-- C-Types Mapping
--------------------------------------------------------------------------------

||| Tagged types for C-FFI boundary
public export
data CType = CInt | CUInt | CLong | CULong | CPtrType

||| Pointer type for platform. It is `Bits64` for every platform, including
||| those whose `ptrSize` is 32.
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64

--------------------------------------------------------------------------------
-- Futhark Element Types
--------------------------------------------------------------------------------

||| Futhark primitive element types that can appear in arrays.
||| Each corresponds to a Futhark type keyword.
public export
data FutharkType
  = F32      -- 32-bit float
  | F64      -- 64-bit float
  | I8       -- 8-bit signed integer
  | I16      -- 16-bit signed integer
  | I32      -- 32-bit signed integer
  | I64      -- 64-bit signed integer
  | U8       -- 8-bit unsigned integer
  | U16      -- 16-bit unsigned integer
  | U32      -- 32-bit unsigned integer
  | U64      -- 64-bit unsigned integer
  | FBool    -- boolean

||| Size in bytes of a Futhark type
public export
futharkTypeSize : FutharkType -> Nat
futharkTypeSize F32   = 4
futharkTypeSize F64   = 8
futharkTypeSize I8    = 1
futharkTypeSize I16   = 2
futharkTypeSize I32   = 4
futharkTypeSize I64   = 8
futharkTypeSize U8    = 1
futharkTypeSize U16   = 2
futharkTypeSize U32   = 4
futharkTypeSize U64   = 8
futharkTypeSize FBool = 1

||| Convert to Futhark type keyword
public export
futharkTypeName : FutharkType -> String
futharkTypeName F32   = "f32"
futharkTypeName F64   = "f64"
futharkTypeName I8    = "i8"
futharkTypeName I16   = "i16"
futharkTypeName I32   = "i32"
futharkTypeName I64   = "i64"
futharkTypeName U8    = "u8"
futharkTypeName U16   = "u16"
futharkTypeName U32   = "u32"
futharkTypeName U64   = "u64"
futharkTypeName FBool = "bool"

--------------------------------------------------------------------------------
-- Run-time Checks
--------------------------------------------------------------------------------

||| Checks on buffer descriptors and transfers
namespace Verify

  ||| Check a GPU buffer descriptor against the rank and element size in bytes
  ||| expected by a Futhark entry point. The element type itself is not compared.
  export
  verifyBufferForEntry : (buf : GPUBuffer rank) ->
                         (expectedRank : Nat) ->
                         (expectedElemSize : Nat) ->
                         Either String ()
  verifyBufferForEntry buf expRank expElem =
    case decEq (length buf.shape.dims) expRank of
      Yes _ =>
        if buf.elementBytes == expElem
          then Right ()
          else Left "Element size mismatch"
      No _ => Left "Array rank mismatch"

  ||| Return the `ValidTransfer` constructor for a pair of memory spaces.
  ||| Every pair has one, so the result is always `Right`.
  export
  verifyTransfer : (from : MemorySpace) -> (to : MemorySpace) ->
                   Either String (ValidTransfer from to)
  verifyTransfer Host   Device = Right HostToDevice
  verifyTransfer Device Host   = Right DeviceToHost
  verifyTransfer Host   Shared = Right SharedFromHost
  verifyTransfer Shared Host   = Right SharedToHost
  verifyTransfer Device Shared = Right SharedFromDev
  verifyTransfer Shared Device = Right SharedToDev
  verifyTransfer Device Device = Right SameSpace
  verifyTransfer Host   Host   = Right SameSpace
  verifyTransfer Shared Shared = Right SameSpace
