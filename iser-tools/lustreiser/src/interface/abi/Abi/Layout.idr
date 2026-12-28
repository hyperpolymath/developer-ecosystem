-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Lustreiser
|||
||| This module describes stream buffer sizes, node state sizes, a static RAM
||| budget check and two C struct layouts (node port and execution context).
|||
||| Stream buffers hold the current and previous values needed by the temporal
||| operators (pre, fby).
|||
||| For the two struct layouts it proves that every field offset is a multiple
||| of the field's alignment and that every field ends within the struct.
|||
||| @see Lustre stream buffer semantics
||| @see https://en.wikipedia.org/wiki/Data_structure_alignment

module Abi.Layout

import Abi.Types
import Data.Nat
import Data.Vect
import Data.Vect.Quantifiers
import Data.So

%default total

--------------------------------------------------------------------------------
-- Alignment Invariants
--------------------------------------------------------------------------------

||| Predicate: n divides m
public export
data Divides : (n, m : Nat) -> Type where
  MkDivides : (k : Nat) -> (0 prf : m = k * n) -> Divides n m

||| Calculate padding required for an offset to meet alignment
public export
paddingFor : (offset : Nat) -> (alignment : Nat) -> Nat
paddingFor offset 0 = 0
paddingFor offset alignment =
  let m = offset `mod` alignment in
  if m == 0
    then 0
    else alignment `minus` m

||| Align a size up to the next multiple of alignment
public export
alignUp : (size : Nat) -> (alignment : Nat) -> Nat
alignUp size alignment =
  size + paddingFor size alignment

--------------------------------------------------------------------------------
-- Stream Buffer Layout
--------------------------------------------------------------------------------

||| A stream buffer holds current and historical values for a single
||| dataflow stream. The depth determines how many `pre` levels are
||| supported (depth 1 = current value only, depth 2 = current + pre).
|||
||| @elemSize   Size of each stream element in bytes
||| @depth      Number of elements buffered (1 + number of `pre` levels)
||| @alignment  Required alignment for the element type
public export
record StreamBuffer where
  constructor MkStreamBuffer
  streamName : String
  elemSize   : Nat
  depth      : Nat
  alignment  : Nat
  {auto 0 elemPositive : So (elemSize > 0)}
  {auto 0 depthPositive : So (depth > 0)}
  {auto 0 alignPositive : So (alignment > 0)}

||| Total bytes required for a stream buffer (including alignment padding)
public export
bufferBytes : StreamBuffer -> Nat
bufferBytes buf =
  alignUp (buf.elemSize * buf.depth) buf.alignment

||| Proof that a stream buffer fits within a given memory region
public export
data FitsInRegion : StreamBuffer -> Nat -> Type where
  BufferFits : (buf : StreamBuffer) ->
               (regionSize : Nat) ->
               So (bufferBytes buf <= regionSize) ->
               FitsInRegion buf regionSize

--------------------------------------------------------------------------------
-- Node State Layout
--------------------------------------------------------------------------------

||| Sum of the sizes of a vector of stream buffers
public export
totalBufferSize : Vect j StreamBuffer -> Nat
totalBufferSize = sum . map bufferBytes

||| The sizes of a node's state: input buffers, output buffers and internal
||| buffers for temporal operators, with a total size that is at least the sum
||| of the buffer sizes.
public export
record NodeLayout where
  constructor MkNodeLayout
  {n : Nat}
  {m : Nat}
  {k : Nat}
  nodeName      : String
  inputBuffers  : Vect n StreamBuffer
  outputBuffers : Vect m StreamBuffer
  stateBuffers  : Vect k StreamBuffer  -- for pre/fby internal state
  totalSize     : Nat
  alignment     : Nat
  {auto 0 sizeCorrect : So (totalSize >= totalBufferSize inputBuffers +
                                          totalBufferSize outputBuffers +
                                          totalBufferSize stateBuffers)}

||| Calculate the total memory footprint of a node layout
public export
layoutFootprint : NodeLayout -> Nat
layoutFootprint layout =
  alignUp layout.totalSize layout.alignment

--------------------------------------------------------------------------------
-- Struct Field Layout (for C interop)
--------------------------------------------------------------------------------

||| A field in a struct with its offset and size
public export
record Field where
  constructor MkField
  name      : String
  offset    : Nat
  size      : Nat
  alignment : Nat

||| A struct layout: fields, total size and alignment, where the alignment
||| divides the total size
public export
record StructLayout where
  constructor MkStructLayout
  {n : Nat}
  fields : Vect n Field
  totalSize : Nat
  alignment : Nat
  {auto 0 aligned : Divides alignment totalSize}

--------------------------------------------------------------------------------
-- Compliance Predicates
--------------------------------------------------------------------------------

||| Proof that all fields in a struct are correctly aligned
public export
data FieldsAligned : Vect k Field -> Type where
  NoFields : FieldsAligned []
  ConsField :
    (f : Field) ->
    (rest : Vect k Field) ->
    (0 prf : Divides f.alignment f.offset) ->
    FieldsAligned rest ->
    FieldsAligned (f :: rest)

||| Predicate: every field offset is a multiple of the field's alignment
public export
data CABICompliant : StructLayout -> Type where
  CABIOk : (l : StructLayout) ->
           (0 prf : FieldsAligned l.fields) ->
           CABICompliant l

--------------------------------------------------------------------------------
-- Lustre-Specific Layouts
--------------------------------------------------------------------------------

||| Layout for a Lustre node's I/O ports in C representation.
||| Each port is a pointer to a stream buffer plus a clock tick counter.
||| The `elemSize` argument does not change the layout.
public export
lustrePortLayout : (elemSize : Nat) -> StructLayout
lustrePortLayout elemSize =
  MkStructLayout
    [ MkField "buffer_ptr" 0 8 8       -- pointer to stream buffer
    , MkField "elem_size"  8 4 4       -- size of each element
    , MkField "buf_depth"  12 4 4      -- buffer depth (pre levels)
    , MkField "tick_count" 16 8 8      -- current tick counter
    , MkField "clock_period" 24 4 4    -- clock period in microseconds
    , MkField "clock_phase"  28 4 4    -- clock phase offset
    ]
    32  -- Total size: 32 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 4 Refl}

||| Layout for a Lustre node's execution context.
||| Meant for a node step function: timing information and a node handle.
public export
lustreContextLayout : StructLayout
lustreContextLayout =
  MkStructLayout
    [ MkField "node_handle"  0  8 8   -- opaque handle to node instance
    , MkField "current_tick" 8  8 8   -- monotonic tick counter
    , MkField "wcet_budget"  16 4 4   -- remaining WCET budget (microseconds)
    , MkField "deadline"     20 4 4   -- absolute deadline (microseconds)
    , MkField "status"       24 4 4   -- execution status (ok, overrun, etc.)
    , MkField "padding"      28 4 4   -- alignment padding
    ]
    32  -- Total size: 32 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 4 Refl}

||| Every field offset of the port layout is a multiple of its alignment
public export
lustrePortLayoutCABI : (elemSize : Nat) ->
                       CABICompliant (Abi.Layout.lustrePortLayout elemSize)
lustrePortLayoutCABI elemSize =
  CABIOk (Abi.Layout.lustrePortLayout elemSize) (
    ConsField (MkField "buffer_ptr" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "elem_size" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "buf_depth" 12 4 4) _ (MkDivides 3 Refl) (
    ConsField (MkField "tick_count" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "clock_period" 24 4 4) _ (MkDivides 6 Refl) (
    ConsField (MkField "clock_phase" 28 4 4) _ (MkDivides 7 Refl) (
    NoFields)))))))

||| Every field offset of the context layout is a multiple of its alignment
public export
lustreContextLayoutCABI : CABICompliant Abi.Layout.lustreContextLayout
lustreContextLayoutCABI =
  CABIOk Abi.Layout.lustreContextLayout (
    ConsField (MkField "node_handle" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "current_tick" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "wcet_budget" 16 4 4) _ (MkDivides 4 Refl) (
    ConsField (MkField "deadline" 20 4 4) _ (MkDivides 5 Refl) (
    ConsField (MkField "status" 24 4 4) _ (MkDivides 6 Refl) (
    ConsField (MkField "padding" 28 4 4) _ (MkDivides 7 Refl) (
    NoFields)))))))

||| Every field of the port layout ends within the struct
public export
lustrePortLayoutInBounds :
  (elemSize : Nat) ->
  All (\f => So (f.offset + f.size <= (Abi.Layout.lustrePortLayout elemSize).totalSize))
      (Abi.Layout.lustrePortLayout elemSize).fields
lustrePortLayoutInBounds elemSize = [Oh, Oh, Oh, Oh, Oh, Oh]

||| Every field of the context layout ends within the struct
public export
lustreContextLayoutInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.lustreContextLayout.totalSize))
      Abi.Layout.lustreContextLayout.fields
lustreContextLayoutInBounds = [Oh, Oh, Oh, Oh, Oh, Oh]

--------------------------------------------------------------------------------
-- Platform-Specific Alignment
--------------------------------------------------------------------------------

||| Buffer alignment requirement per platform
public export
platformAlignment : Platform -> Nat
platformAlignment ARMCortexM = 4
platformAlignment RISCV = 4
platformAlignment WASM = 4
platformAlignment Bare = 4
platformAlignment _ = 8

--------------------------------------------------------------------------------
-- Static Memory Budget
--------------------------------------------------------------------------------

||| Evidence that the summed footprints of the node layouts are no larger than
||| the given amount of RAM. `layoutFootprint` is written with its module name:
||| unqualified, a lower-case name in a constructor's type is bound as a fresh
||| implicit, and the evidence would then hold for any function at all.
public export
data FitsInRAM : Vect n NodeLayout -> Nat -> Type where
  AllNodesFit : (layouts : Vect n NodeLayout) ->
                (availableRAM : Nat) ->
                So (sum (map Abi.Layout.layoutFootprint layouts) <= availableRAM) ->
                FitsInRAM layouts availableRAM

||| Check that a set of node layouts fits within available RAM
public export
checkRAMBudget : (layouts : Vect n NodeLayout) -> (ram : Nat) ->
                 Either String (FitsInRAM layouts ram)
checkRAMBudget layouts ram =
  case decSo (sum (map layoutFootprint layouts) <= ram) of
    Yes prf => Right (AllNodesFit layouts ram prf)
    No _    => Left ("Total memory required (" ++
               show (sum (map layoutFootprint layouts)) ++
               " bytes) exceeds available RAM (" ++ show ram ++ " bytes)")
