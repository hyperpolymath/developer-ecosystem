-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| Memory Layouts and Model Structure for Alloyiser
|||
||| This module describes:
||| - two struct layouts for the C interface, with a proof for each that every
|||   field offset is a multiple of the field's alignment
||| - checks on the model graph (field targets, parent names, abstract
|||   singletons), which report errors as strings
|||
||| Signatures are the nodes of the model graph and fields its directed edges.
||| The proof-carrying types for the model graph (`FieldTargetExists`,
||| `ParentExists`, `WellFormedModel` and so on) do not carry evidence of the
||| property in their names: they can be built whether or not it holds. The
||| checking is done by the functions that return `Left`.

module Abi.Layout

import Abi.Types
import Data.Fin
import Data.List
import Data.Maybe
import Data.So
import Data.Vect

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

--------------------------------------------------------------------------------
-- Model Graph Structure
--------------------------------------------------------------------------------

||| Records an index for a field's target signature. The index is not tied to
||| the list, so this can be built for any field and any signatures.
public export
data FieldTargetExists : AlloyField -> List Signature -> Type where
  TargetFound : {f : AlloyField}
             -> {sigs : List Signature}
             -> (idx : Nat)
             -> FieldTargetExists f sigs

||| Check whether a field's target signature exists in the model
public export
checkFieldTarget : (f : AlloyField) -> (sigs : List Signature) -> Either String (FieldTargetExists f sigs)
checkFieldTarget f sigs =
  case findIndex (\s => s.name == f.targetSig) sigs of
    Just idx => Right (TargetFound (finToNat idx))
    Nothing  => Left ("Field '\{f.name}' references unknown signature '\{f.targetSig}'")

||| Gives a `FieldTargetExists` for every field of the model. Since that type
||| can always be built, this states nothing about dangling references.
public export
data AllFieldsResolved : AlloyModel -> Type where
  FieldsOk : {m : AlloyModel}
           -> ((ownerSig : String) -> (f : AlloyField)
              -> (elem (ownerSig, f) m.fields = True)
              -> FieldTargetExists f m.signatures)
           -> AllFieldsResolved m

||| Either the signature has no parent, or an index is recorded for one. The
||| second case can be built for any signature and any list.
public export
data ParentExists : Signature -> List Signature -> Type where
  NoParent : {sig : Signature} -> (sig.parent = Nothing) -> ParentExists sig sigs
  ParentFound : {sig : Signature}
             -> {sigs : List Signature}
             -> (idx : Nat)
             -> ParentExists sig sigs

||| Check whether a signature's parent exists
public export
checkParent : (sig : Signature) -> (sigs : List Signature) -> Either String (ParentExists sig sigs)
checkParent sig sigs with (sig.parent) proof eq
  _ | Nothing = Right (NoParent eq)
  _ | Just parentName =
    case findIndex (\s => s.name == parentName) sigs of
      Just idx => Right (ParentFound (finToNat idx))
      Nothing  => Left ("Signature '\{sig.name}' extends unknown parent '\{parentName}'")

--------------------------------------------------------------------------------
-- Model Well-Formedness
--------------------------------------------------------------------------------

||| Wraps `AllFieldsResolved`, and so states nothing about the model by itself
public export
data WellFormedModel : AlloyModel -> Type where
  ModelWF : {m : AlloyModel}
         -> AllFieldsResolved m
         -> WellFormedModel m

||| Validate a model. Returns a list of error messages if a field targets an
||| unknown signature, a signature extends an unknown parent, or a signature is
||| both abstract and singleton. Inheritance cycles are not checked.
public export
validateModel : (m : AlloyModel) -> Either (List String) (WellFormedModel m)
validateModel m =
  let fieldErrors = mapMaybe checkField m.fields
      parentErrors = mapMaybe checkSigParent m.signatures
      abstractErrors = mapMaybe checkAbstract m.signatures
      allErrors = fieldErrors ++ parentErrors ++ abstractErrors
   in case allErrors of
        [] => Right (ModelWF (FieldsOk (\_, f, _ => TargetFound (targetIndex f))))
        es => Left es
  where
    -- The index `findIndex` gives for the field's target; 0 where there is
    -- none. Nothing in the types ties this number to the list.
    targetIndex : AlloyField -> Nat
    targetIndex f = maybe 0 finToNat (findIndex (\s => s.name == f.targetSig) m.signatures)

    checkField : (String, AlloyField) -> Maybe String
    checkField (owner, f) =
      case checkFieldTarget f m.signatures of
        Right _ => Nothing
        Left err => Just err

    checkSigParent : Signature -> Maybe String
    checkSigParent sig =
      case checkParent sig m.signatures of
        Right _ => Nothing
        Left err => Just err

    checkAbstract : Signature -> Maybe String
    checkAbstract sig =
      if sig.isAbstract && sig.isSingleton
        then Just ("Signature '\{sig.name}' cannot be both abstract and singleton")
        else Nothing

--------------------------------------------------------------------------------
-- Scope Validation
--------------------------------------------------------------------------------

||| Holds when the scope's default bound is positive. The model is not
||| examined, so this does not show that the bound is large enough to find a
||| violation.
public export
data ScopeSufficient : Scope -> AlloyModel -> Type where
  ScopeCovers : {s : Scope}
             -> {m : AlloyModel}
             -> (So (s.defaultBound > 0))
             -> ScopeSufficient s m

||| Check scope validity for a model
public export
checkScope : (s : Scope) -> (m : AlloyModel) -> Either String (ScopeSufficient s m)
checkScope s m =
  case decSo (s.defaultBound > 0) of
    Yes prf => Right (ScopeCovers prf)
    No _    => Left "Scope default bound must be greater than 0"

--------------------------------------------------------------------------------
-- Alloy Model Layout (for .als generation)
--------------------------------------------------------------------------------

||| A tag for an emission order. It holds no order and can be built for any
||| model.
public export
data EmitOrder : AlloyModel -> Type where
  TopologicalOrder : {m : AlloyModel} -> EmitOrder m

||| Signature names, those without a parent first and then those with one.
||| Within each group the model's order is kept, so a child listed before its
||| own parent (where that parent also has a parent) is still emitted first.
public export
computeEmitOrder : (m : AlloyModel) -> List String
computeEmitOrder m =
  let roots = filter (\s => isNothing s.parent) m.signatures
      children = filter (\s => isJust s.parent) m.signatures
   in map (.name) roots ++ map (.name) children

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
-- Layouts
--------------------------------------------------------------------------------

||| Alloyiser model handle layout
public export
modelHandleLayout : StructLayout
modelHandleLayout =
  MkStructLayout
    [ MkField "model_ptr"   0  8 8    -- Pointer to AlloyModel (Rust heap)
    , MkField "sig_count"   8  4 4    -- Number of signatures
    , MkField "field_count" 12 4 4    -- Number of fields
    , MkField "fact_count"  16 4 4    -- Number of facts
    , MkField "assert_count" 20 4 4   -- Number of assertions
    , MkField "scope"       24 4 4    -- Default scope bound
    , MkField "padding"     28 4 4    -- Alignment padding
    ]
    32  -- Total: 32 bytes
    8   -- Alignment: 8 bytes (due to leading pointer)
    {aligned = MkDivides 4 Refl}

||| Counterexample result layout
public export
counterexampleLayout : StructLayout
counterexampleLayout =
  MkStructLayout
    [ MkField "assertion_name_ptr" 0  8 8  -- Pointer to assertion name string
    , MkField "atom_count"         8  4 4  -- Number of atoms in counterexample
    , MkField "field_value_count"  12 4 4  -- Number of field value assignments
    , MkField "atoms_ptr"          16 8 8  -- Pointer to atom array
    , MkField "field_values_ptr"   24 8 8  -- Pointer to field value array
    ]
    32  -- Total: 32 bytes
    8   -- Alignment: 8 bytes
    {aligned = MkDivides 4 Refl}

||| Every model handle field is aligned
export
modelHandleCABI : CABICompliant Abi.Layout.modelHandleLayout
modelHandleCABI =
  CABIOk Abi.Layout.modelHandleLayout (
    ConsField (MkField "model_ptr" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "sig_count" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "field_count" 12 4 4) _ (MkDivides 3 Refl) (
    ConsField (MkField "fact_count" 16 4 4) _ (MkDivides 4 Refl) (
    ConsField (MkField "assert_count" 20 4 4) _ (MkDivides 5 Refl) (
    ConsField (MkField "scope" 24 4 4) _ (MkDivides 6 Refl) (
    ConsField (MkField "padding" 28 4 4) _ (MkDivides 7 Refl) (
    NoFields))))))))

||| Every counterexample field is aligned
export
counterexampleCABI : CABICompliant Abi.Layout.counterexampleLayout
counterexampleCABI =
  CABIOk Abi.Layout.counterexampleLayout (
    ConsField (MkField "assertion_name_ptr" 0 8 8) _ (MkDivides 0 Refl) (
    ConsField (MkField "atom_count" 8 4 4) _ (MkDivides 2 Refl) (
    ConsField (MkField "field_value_count" 12 4 4) _ (MkDivides 3 Refl) (
    ConsField (MkField "atoms_ptr" 16 8 8) _ (MkDivides 2 Refl) (
    ConsField (MkField "field_values_ptr" 24 8 8) _ (MkDivides 3 Refl) (
    NoFields))))))
