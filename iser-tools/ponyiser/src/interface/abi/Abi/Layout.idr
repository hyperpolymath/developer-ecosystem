-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts for Ponyiser
|||
||| This module describes memory layouts for Pony actors, mailbox messages and
||| capability-annotated fields. Each actor in Pony has a private heap with a
||| message queue (mailbox).
|||
||| For the two fixed layouts (mailbox message, actor header) it proves that
||| every field offset is a multiple of the field's alignment and that every
||| field ends within the struct.
|||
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
-- Struct Model
--------------------------------------------------------------------------------

||| A field in a struct with its offset and size
public export
record Field where
  constructor MkField
  name : String
  offset : Nat
  size : Nat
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

||| The largest `offset + size` over the fields (0 when there are none)
public export
fieldsEnd : Vect k Field -> Nat
fieldsEnd [] = 0
fieldsEnd (f :: fs) = max (f.offset + f.size) (fieldsEnd fs)

||| Total struct size with trailing padding: the end of the furthest field,
||| rounded up to a multiple of the alignment (unrounded for alignment 0)
public export
calcStructSize : Vect k Field -> Nat -> Nat
calcStructSize fs 0 = fieldsEnd fs
calcStructSize fs (S j) = divNatNZ (fieldsEnd fs + j) (S j) ItIsSucc * S j

||| A non-zero alignment divides the size computed by `calcStructSize`
public export
calcStructSizeAligned : (fs : Vect k Field) -> (j : Nat) ->
                        Divides (S j) (calcStructSize fs (S j))
calcStructSizeAligned fs j =
  MkDivides (divNatNZ (fieldsEnd fs + j) (S j) ItIsSucc) Refl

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
-- Capability-Annotated Field Layout
--------------------------------------------------------------------------------

||| A field annotated with a Pony reference capability.
||| The capability determines how the field can be accessed and shared.
public export
record CapField where
  constructor MkCapField
  fieldName   : String
  fieldCap    : RefCapability
  fieldOffset : Nat
  fieldSize   : Nat
  fieldAlign  : Nat

||| Convert a CapField to a plain Field (dropping capability info for layout calc)
public export
capFieldToField : CapField -> Field
capFieldToField cf = MkField cf.fieldName cf.fieldOffset cf.fieldSize cf.fieldAlign

--------------------------------------------------------------------------------
-- Actor Mailbox Layout
--------------------------------------------------------------------------------

||| Pony actor mailbox message layout.
|||
||| Each actor has a message queue (mailbox). Messages are delivered in causal
||| (FIFO) order. The mailbox is a linked list of message nodes, each modelled
||| here as:
||| - A pointer to the next message (8 bytes, 8-align)
||| - The behaviour index to invoke (4 bytes, 4-align)
||| - The payload size (4 bytes, 4-align)
||| - A payload slot (8 bytes, 8-align)
public export
mailboxMessageLayout : StructLayout
mailboxMessageLayout =
  MkStructLayout
    [ MkField "next"           0  8 8   -- Pointer to next message
    , MkField "behaviour_id"   8  4 4   -- Which behaviour to invoke
    , MkField "payload_size"  12  4 4   -- Size of payload data
    , MkField "payload"       16  8 8   -- Payload data (pointer or inline)
    ]
    24  -- Total size: 24 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 3 Refl}

||| Pony actor header layout.
|||
||| Modelled as a header of runtime metadata:
||| - Pointer to the actor's type descriptor (vtable-like)
||| - Pointer to the mailbox head
||| - Pointer to the mailbox tail
||| - Actor state flags (running, blocked, GC pending, etc.)
||| - Four bytes of padding
public export
actorHeaderLayout : StructLayout
actorHeaderLayout =
  MkStructLayout
    [ MkField "type_desc"      0  8 8   -- Type descriptor pointer
    , MkField "mailbox_head"   8  8 8   -- First message in queue
    , MkField "mailbox_tail"  16  8 8   -- Last message in queue
    , MkField "flags"         24  4 4   -- Actor state flags
    , MkField "pad"           28  4 4   -- Padding for alignment
    ]
    32  -- Total size: 32 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 4 Refl}

||| Actor state flags bitfield
||| Bit 0: running (actor is currently executing a behaviour)
||| Bit 1: blocked (actor has no messages to process)
||| Bit 2: gc_pending (actor's heap needs collection)
||| Bit 3: system (actor is a system/runtime actor)
public export
data ActorFlag : Nat -> Type where
  FlagRunning   : ActorFlag 0
  FlagBlocked   : ActorFlag 1
  FlagGCPending : ActorFlag 2
  FlagSystem    : ActorFlag 3

--------------------------------------------------------------------------------
-- Actor Field Layout with Capabilities
--------------------------------------------------------------------------------

||| Layout for an actor's user-defined fields (after the header), 8-aligned.
|||
||| Each field's offset is shifted by `headerSize`. The field offsets are taken
||| as given: this function does not check them against the field alignments.
||| With no fields the total size is 0.
public export
actorFieldsLayout : {k : Nat} -> (fields : Vect k CapField) -> (headerSize : Nat) -> StructLayout
actorFieldsLayout fields headerSize =
  let plainFields = map (\cf => MkField cf.fieldName
                                        (headerSize + cf.fieldOffset)
                                        cf.fieldSize
                                        cf.fieldAlign)
                        fields
   in MkStructLayout plainFields (calcStructSize plainFields 8) 8
        {aligned = calcStructSizeAligned plainFields 7}

--------------------------------------------------------------------------------
-- Mailbox and Header Layout Proofs
--------------------------------------------------------------------------------

||| Proof that every mailbox message field is aligned
export
mailboxMessageCABI : CABICompliant Abi.Layout.mailboxMessageLayout
mailboxMessageCABI =
  CABIOk Abi.Layout.mailboxMessageLayout (
    ConsField (MkField "next" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "behaviour_id" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "payload_size" 12 4 4) _ (MkDivides 3 Refl) (
    ConsField (MkField "payload" 16 8 8) _ (MkDivides 2 Refl) (
    NoFields)))))

||| Proof that every actor header field is aligned
export
actorHeaderCABI : CABICompliant Abi.Layout.actorHeaderLayout
actorHeaderCABI =
  CABIOk Abi.Layout.actorHeaderLayout (
    ConsField (MkField "type_desc" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "mailbox_head" 8 8 8) _ (MkDivides 1 Refl) (
    ConsField (MkField "mailbox_tail" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "flags" 24 4 4) _ (MkDivides 6 Refl) (
    ConsField (MkField "pad" 28 4 4) _ (MkDivides 7 Refl) (
    NoFields))))))

--------------------------------------------------------------------------------
-- Offset Calculation
--------------------------------------------------------------------------------

||| Look a field up by name, returning its index and the field
public export
fieldOffset : (layout : StructLayout) -> (fieldName : String) -> Maybe (n : Nat ** Field)
fieldOffset layout name =
  case findIndex (\f => f.name == name) layout.fields of
    Just idx => Just (finToNat idx ** index idx layout.fields)
    Nothing => Nothing

||| Every mailbox message field ends within the struct
export
mailboxMessageInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.mailboxMessageLayout.totalSize))
      Abi.Layout.mailboxMessageLayout.fields
mailboxMessageInBounds = [Oh, Oh, Oh, Oh]

||| Every actor header field ends within the struct
export
actorHeaderInBounds :
  All (\f => So (f.offset + f.size <= Abi.Layout.actorHeaderLayout.totalSize))
      Abi.Layout.actorHeaderLayout.fields
actorHeaderInBounds = [Oh, Oh, Oh, Oh, Oh]
