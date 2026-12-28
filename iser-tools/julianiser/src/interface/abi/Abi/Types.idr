-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Julianiser
|||
||| Types for source language constructs (Python/R), the Julia types they are
||| to be translated to, records pairing a source construct with Julia text,
||| result codes and an opaque session handle.
|||
||| The Zig side is src/interface/ffi/src/main.zig: `resultCode` uses the same
||| integers as the `Result` enum there.
|||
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

||| Current target platform. Fixed to Linux; nothing detects it.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- Source Language Types
--------------------------------------------------------------------------------

||| Languages that julianiser is meant to translate from
public export
data SourceLanguage : Type where
  ||| Python source
  Python : SourceLanguage
  ||| R source
  RLang  : SourceLanguage

||| Decidable equality for SourceLanguage
public export
DecEq SourceLanguage where
  decEq Python Python = Yes Refl
  decEq RLang RLang   = Yes Refl
  decEq Python RLang  = No (\case Refl impossible)
  decEq RLang Python  = No (\case Refl impossible)

--------------------------------------------------------------------------------
-- DataFrame Operations
--------------------------------------------------------------------------------

||| Operations on tabular data (pandas DataFrame / R data.frame / DataFrames.jl)
||| Each constructor names one operation. The arrows in the comments show the
||| intended translation, which this module does not define.
public export
data DataFrameOperation : Type where
  ||| Select columns by name: df[["col1", "col2"]] -> select(df, :col1, :col2)
  SelectColumns : (columns : Vect n String) -> DataFrameOperation
  ||| Filter rows: df[df.x > 5] -> filter(:x => x -> x > 5, df)
  FilterRows    : (predicate : String) -> DataFrameOperation
  ||| Group by columns: df.groupby("col") -> groupby(df, :col)
  GroupBy       : (columns : Vect n String) -> DataFrameOperation
  ||| Aggregate: df.agg({"col": "sum"}) -> combine(gdf, :col => sum)
  Aggregate     : (column : String) -> (func : String) -> DataFrameOperation
  ||| Join: pd.merge(left, right) -> innerjoin(left, right, on=:key)
  Join          : (joinType : String) -> (onColumns : Vect n String) -> DataFrameOperation
  ||| Sort: df.sort_values("col") -> sort(df, :col)
  SortBy        : (columns : Vect n String) -> (ascending : Bool) -> DataFrameOperation
  ||| Mutate/assign: df["new"] = expr -> transform(df, :new => expr)
  Mutate        : (column : String) -> (expression : String) -> DataFrameOperation

--------------------------------------------------------------------------------
-- Array Patterns
--------------------------------------------------------------------------------

||| Patterns in numeric array code that julianiser is meant to translate.
||| The arrows in the comments show the intended mapping from numpy to Julia.
public export
data ArrayPattern : Type where
  ||| Element-wise broadcasting: a + b -> a .+ b
  Broadcasting     : ArrayPattern
  ||| Slicing: a[1:10] -> a[2:11] (0-based to 1-based index shift)
  Slicing          : (start : Nat) -> (stop : Nat) -> ArrayPattern
  ||| Matrix multiply: np.dot(a, b) -> a * b
  MatrixMultiply   : ArrayPattern
  ||| In-place operation: np.multiply(a, b, out=c) -> mul!(c, a, b)
  InPlaceOperation : (op : String) -> ArrayPattern
  ||| Reduction: np.sum(a, axis=0) -> sum(a, dims=1)
  Reduction        : (func : String) -> (axis : Nat) -> ArrayPattern
  ||| Reshape: a.reshape(m, n) -> reshape(a, m, n)
  Reshape          : (dims : Vect n Nat) -> ArrayPattern
  ||| Linear algebra: np.linalg.solve(A, b) -> A \ b
  LinearAlgebra    : (op : String) -> ArrayPattern

--------------------------------------------------------------------------------
-- Julia Types
--------------------------------------------------------------------------------

||| Julia types that julianiser targets. Each constructor corresponds to
||| a Julia type annotation.
public export
data JuliaType : Type where
  ||| Julia Int64 (default integer)
  JInt64       : JuliaType
  ||| Julia Float64 (default float)
  JFloat64     : JuliaType
  ||| Julia Bool
  JBool        : JuliaType
  ||| Julia String
  JString      : JuliaType
  ||| Julia Array{T, N} — N-dimensional typed array
  JArray       : (elemType : JuliaType) -> (ndims : Nat) -> JuliaType
  ||| Julia DataFrame (from DataFrames.jl)
  JDataFrame   : JuliaType
  ||| Julia Tuple{T...}
  JTuple       : (elements : Vect n JuliaType) -> JuliaType
  ||| Julia Dict{K, V}
  JDict        : (keyType : JuliaType) -> (valType : JuliaType) -> JuliaType
  ||| Julia Nothing (Unit/None equivalent)
  JNothing     : JuliaType
  ||| Julia Union{T...} (for Optional-like patterns)
  JUnion       : (alternatives : Vect n JuliaType) -> JuliaType

mutual
  ||| Structural equality decision for JuliaType, one clause per pair of
  ||| constructors
  public export
  decJuliaType : (a, b : JuliaType) -> Dec (a = b)
  decJuliaType JInt64 JInt64 = Yes Refl
  decJuliaType JInt64 JFloat64 = No (\case Refl impossible)
  decJuliaType JInt64 JBool = No (\case Refl impossible)
  decJuliaType JInt64 JString = No (\case Refl impossible)
  decJuliaType JInt64 (JArray e2 d2) = No (\case Refl impossible)
  decJuliaType JInt64 JDataFrame = No (\case Refl impossible)
  decJuliaType JInt64 (JTuple xs2) = No (\case Refl impossible)
  decJuliaType JInt64 (JDict k2 v2) = No (\case Refl impossible)
  decJuliaType JInt64 JNothing = No (\case Refl impossible)
  decJuliaType JInt64 (JUnion xs2) = No (\case Refl impossible)
  decJuliaType JFloat64 JInt64 = No (\case Refl impossible)
  decJuliaType JFloat64 JFloat64 = Yes Refl
  decJuliaType JFloat64 JBool = No (\case Refl impossible)
  decJuliaType JFloat64 JString = No (\case Refl impossible)
  decJuliaType JFloat64 (JArray e2 d2) = No (\case Refl impossible)
  decJuliaType JFloat64 JDataFrame = No (\case Refl impossible)
  decJuliaType JFloat64 (JTuple xs2) = No (\case Refl impossible)
  decJuliaType JFloat64 (JDict k2 v2) = No (\case Refl impossible)
  decJuliaType JFloat64 JNothing = No (\case Refl impossible)
  decJuliaType JFloat64 (JUnion xs2) = No (\case Refl impossible)
  decJuliaType JBool JInt64 = No (\case Refl impossible)
  decJuliaType JBool JFloat64 = No (\case Refl impossible)
  decJuliaType JBool JBool = Yes Refl
  decJuliaType JBool JString = No (\case Refl impossible)
  decJuliaType JBool (JArray e2 d2) = No (\case Refl impossible)
  decJuliaType JBool JDataFrame = No (\case Refl impossible)
  decJuliaType JBool (JTuple xs2) = No (\case Refl impossible)
  decJuliaType JBool (JDict k2 v2) = No (\case Refl impossible)
  decJuliaType JBool JNothing = No (\case Refl impossible)
  decJuliaType JBool (JUnion xs2) = No (\case Refl impossible)
  decJuliaType JString JInt64 = No (\case Refl impossible)
  decJuliaType JString JFloat64 = No (\case Refl impossible)
  decJuliaType JString JBool = No (\case Refl impossible)
  decJuliaType JString JString = Yes Refl
  decJuliaType JString (JArray e2 d2) = No (\case Refl impossible)
  decJuliaType JString JDataFrame = No (\case Refl impossible)
  decJuliaType JString (JTuple xs2) = No (\case Refl impossible)
  decJuliaType JString (JDict k2 v2) = No (\case Refl impossible)
  decJuliaType JString JNothing = No (\case Refl impossible)
  decJuliaType JString (JUnion xs2) = No (\case Refl impossible)
  decJuliaType (JArray e1 d1) JInt64 = No (\case Refl impossible)
  decJuliaType (JArray e1 d1) JFloat64 = No (\case Refl impossible)
  decJuliaType (JArray e1 d1) JBool = No (\case Refl impossible)
  decJuliaType (JArray e1 d1) JString = No (\case Refl impossible)
  decJuliaType (JArray e1 d1) (JArray e2 d2) =
    case decJuliaType e1 e2 of
      No ne => No (\case Refl => ne Refl)
      Yes Refl => case decEq d1 d2 of
        Yes Refl => Yes Refl
        No ne => No (\case Refl => ne Refl)
  decJuliaType (JArray e1 d1) JDataFrame = No (\case Refl impossible)
  decJuliaType (JArray e1 d1) (JTuple xs2) = No (\case Refl impossible)
  decJuliaType (JArray e1 d1) (JDict k2 v2) = No (\case Refl impossible)
  decJuliaType (JArray e1 d1) JNothing = No (\case Refl impossible)
  decJuliaType (JArray e1 d1) (JUnion xs2) = No (\case Refl impossible)
  decJuliaType JDataFrame JInt64 = No (\case Refl impossible)
  decJuliaType JDataFrame JFloat64 = No (\case Refl impossible)
  decJuliaType JDataFrame JBool = No (\case Refl impossible)
  decJuliaType JDataFrame JString = No (\case Refl impossible)
  decJuliaType JDataFrame (JArray e2 d2) = No (\case Refl impossible)
  decJuliaType JDataFrame JDataFrame = Yes Refl
  decJuliaType JDataFrame (JTuple xs2) = No (\case Refl impossible)
  decJuliaType JDataFrame (JDict k2 v2) = No (\case Refl impossible)
  decJuliaType JDataFrame JNothing = No (\case Refl impossible)
  decJuliaType JDataFrame (JUnion xs2) = No (\case Refl impossible)
  decJuliaType (JTuple xs1) JInt64 = No (\case Refl impossible)
  decJuliaType (JTuple xs1) JFloat64 = No (\case Refl impossible)
  decJuliaType (JTuple xs1) JBool = No (\case Refl impossible)
  decJuliaType (JTuple xs1) JString = No (\case Refl impossible)
  decJuliaType (JTuple xs1) (JArray e2 d2) = No (\case Refl impossible)
  decJuliaType (JTuple xs1) JDataFrame = No (\case Refl impossible)
  decJuliaType (JTuple xs1) (JTuple xs2) =
    case decJuliaTypes xs1 xs2 of
      Yes Refl => Yes Refl
      No ne => No (\case Refl => ne Refl)
  decJuliaType (JTuple xs1) (JDict k2 v2) = No (\case Refl impossible)
  decJuliaType (JTuple xs1) JNothing = No (\case Refl impossible)
  decJuliaType (JTuple xs1) (JUnion xs2) = No (\case Refl impossible)
  decJuliaType (JDict k1 v1) JInt64 = No (\case Refl impossible)
  decJuliaType (JDict k1 v1) JFloat64 = No (\case Refl impossible)
  decJuliaType (JDict k1 v1) JBool = No (\case Refl impossible)
  decJuliaType (JDict k1 v1) JString = No (\case Refl impossible)
  decJuliaType (JDict k1 v1) (JArray e2 d2) = No (\case Refl impossible)
  decJuliaType (JDict k1 v1) JDataFrame = No (\case Refl impossible)
  decJuliaType (JDict k1 v1) (JTuple xs2) = No (\case Refl impossible)
  decJuliaType (JDict k1 v1) (JDict k2 v2) =
    case decJuliaType k1 k2 of
      No ne => No (\case Refl => ne Refl)
      Yes Refl => case decJuliaType v1 v2 of
        Yes Refl => Yes Refl
        No ne => No (\case Refl => ne Refl)
  decJuliaType (JDict k1 v1) JNothing = No (\case Refl impossible)
  decJuliaType (JDict k1 v1) (JUnion xs2) = No (\case Refl impossible)
  decJuliaType JNothing JInt64 = No (\case Refl impossible)
  decJuliaType JNothing JFloat64 = No (\case Refl impossible)
  decJuliaType JNothing JBool = No (\case Refl impossible)
  decJuliaType JNothing JString = No (\case Refl impossible)
  decJuliaType JNothing (JArray e2 d2) = No (\case Refl impossible)
  decJuliaType JNothing JDataFrame = No (\case Refl impossible)
  decJuliaType JNothing (JTuple xs2) = No (\case Refl impossible)
  decJuliaType JNothing (JDict k2 v2) = No (\case Refl impossible)
  decJuliaType JNothing JNothing = Yes Refl
  decJuliaType JNothing (JUnion xs2) = No (\case Refl impossible)
  decJuliaType (JUnion xs1) JInt64 = No (\case Refl impossible)
  decJuliaType (JUnion xs1) JFloat64 = No (\case Refl impossible)
  decJuliaType (JUnion xs1) JBool = No (\case Refl impossible)
  decJuliaType (JUnion xs1) JString = No (\case Refl impossible)
  decJuliaType (JUnion xs1) (JArray e2 d2) = No (\case Refl impossible)
  decJuliaType (JUnion xs1) JDataFrame = No (\case Refl impossible)
  decJuliaType (JUnion xs1) (JTuple xs2) = No (\case Refl impossible)
  decJuliaType (JUnion xs1) (JDict k2 v2) = No (\case Refl impossible)
  decJuliaType (JUnion xs1) JNothing = No (\case Refl impossible)
  decJuliaType (JUnion xs1) (JUnion xs2) =
    case decJuliaTypes xs1 xs2 of
      Yes Refl => Yes Refl
      No ne => No (\case Refl => ne Refl)

  ||| The same for element lists, whose lengths may differ
  public export
  decJuliaTypes : (xs : Vect n JuliaType) -> (ys : Vect m JuliaType) -> Dec (xs = ys)
  decJuliaTypes [] [] = Yes Refl
  decJuliaTypes [] (y :: ys) = No (\case Refl impossible)
  decJuliaTypes (x :: xs) [] = No (\case Refl impossible)
  decJuliaTypes (x :: xs) (y :: ys) =
    case decJuliaType x y of
      No ne => No (\case Refl => ne Refl)
      Yes Refl => case decJuliaTypes xs ys of
        Yes Refl => Yes Refl
        No ne => No (\case Refl => ne Refl)

||| Decidable equality for JuliaType (structural)
public export
DecEq JuliaType where
  decEq = decJuliaType

--------------------------------------------------------------------------------
-- Equivalence Witnesses
--------------------------------------------------------------------------------

||| A record that a source construct in Python/R was paired with a Julia
||| translation. Nothing checks the translation: any string or Julia type is
||| accepted, so a value of this type is no evidence that the two behave alike.
|||
||| An EquivalenceWitness carries:
|||   - The source language (the type index, and the first argument)
|||   - The source operation, pattern or type name
|||   - The Julia code or Julia type paired with it
public export
data EquivalenceWitness : SourceLanguage -> Type where
  ||| A DataFrame operation and its Julia code
  DFEquiv   : (lang : SourceLanguage)
           -> (op : DataFrameOperation)
           -> (juliaCode : String)
           -> EquivalenceWitness lang
  ||| An array pattern and its Julia code
  ArrayEquiv : (lang : SourceLanguage)
            -> (pattern : ArrayPattern)
            -> (juliaCode : String)
            -> EquivalenceWitness lang
  ||| A source type name and a Julia type
  TypeEquiv  : (lang : SourceLanguage)
            -> (sourceType : String)
            -> (juliaType : JuliaType)
            -> EquivalenceWitness lang

||| Collection of equivalence witnesses for a full translation unit
public export
record TranslationUnit where
  constructor MkTranslationUnit
  sourceLang   : SourceLanguage
  sourceFile   : String
  witnesses    : List (EquivalenceWitness sourceLang)
  outputModule : String

--------------------------------------------------------------------------------
-- Index Remapping
--------------------------------------------------------------------------------

||| Relation between a 0-based index (Python) and the 1-based index (Julia)
||| of the same element. It says nothing about slice end points.
public export
data IndexRemapCorrect : Nat -> Nat -> Type where
  ||| ZeroToOne: Python index n maps to Julia index (n + 1)
  ZeroToOne : (pyIdx : Nat) -> IndexRemapCorrect pyIdx (S pyIdx)

||| Remap a 0-based index to 1-based
public export
remapIndex : (pyIdx : Nat) -> (juliaIdx : Nat ** IndexRemapCorrect pyIdx juliaIdx)
remapIndex n = (S n ** ZeroToOne n)

--------------------------------------------------------------------------------
-- Result Codes
--------------------------------------------------------------------------------

||| Result codes for FFI operations. One constructor per case of the Zig
||| `Result = enum(c_int)` in src/interface/ffi/src/main.zig, in its order.
public export
data Result : Type where
  Ok           : Result
  Error        : Result
  InvalidParam : Result
  OutOfMemory  : Result
  NullPointer  : Result
  ParseError   : Result
  CodegenError : Result

||| The C integer each constructor crosses the seam as. The Zig enum is
||| `enum(c_int)`, so the code is 32 bits wide.
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode ParseError = 5
resultCode CodegenError = 6

||| Decode a C integer from the seam. Anything outside the table is Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just ParseError
fromCode 6 = Just CodegenError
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
fromCodeResultCode ParseError = Refl
fromCodeResultCode CodegenError = Refl

||| `Just` is injective (local, so the proof below needs no extra import).
justInjective : {0 x, y : a} -> Just x = Just y -> x = y
justInjective Refl = Refl

||| No two constructors share a code: the table is injective.
export
resultCodeInjective : (a, b : Result) -> resultCode a = resultCode b -> a = b
resultCodeInjective a b prf =
  justInjective (trans (sym (fromCodeResultCode a))
                       (trans (cong fromCode prf) (fromCodeResultCode b)))

||| Results are decidably equal (one clause per pair)
public export
DecEq Result where
  decEq Ok Ok = Yes Refl
  decEq Ok Error = No (\case Refl impossible)
  decEq Ok InvalidParam = No (\case Refl impossible)
  decEq Ok OutOfMemory = No (\case Refl impossible)
  decEq Ok NullPointer = No (\case Refl impossible)
  decEq Ok ParseError = No (\case Refl impossible)
  decEq Ok CodegenError = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error ParseError = No (\case Refl impossible)
  decEq Error CodegenError = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam ParseError = No (\case Refl impossible)
  decEq InvalidParam CodegenError = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory ParseError = No (\case Refl impossible)
  decEq OutOfMemory CodegenError = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer ParseError = No (\case Refl impossible)
  decEq NullPointer CodegenError = No (\case Refl impossible)
  decEq ParseError Ok = No (\case Refl impossible)
  decEq ParseError Error = No (\case Refl impossible)
  decEq ParseError InvalidParam = No (\case Refl impossible)
  decEq ParseError OutOfMemory = No (\case Refl impossible)
  decEq ParseError NullPointer = No (\case Refl impossible)
  decEq ParseError ParseError = Yes Refl
  decEq ParseError CodegenError = No (\case Refl impossible)
  decEq CodegenError Ok = No (\case Refl impossible)
  decEq CodegenError Error = No (\case Refl impossible)
  decEq CodegenError InvalidParam = No (\case Refl impossible)
  decEq CodegenError OutOfMemory = No (\case Refl impossible)
  decEq CodegenError NullPointer = No (\case Refl impossible)
  decEq CodegenError ParseError = No (\case Refl impossible)
  decEq CodegenError CodegenError = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle to a julianiser session. The pointer is non-null.
public export
record Handle where
  constructor MkHandle
  ptr : Bits64
  0 prf : So (ptr /= 0)

||| Returns Nothing if the pointer is null
public export
createHandle : Bits64 -> Maybe Handle
createHandle 0 = Nothing
createHandle ptr = case decSo (ptr /= 0) of
  Yes p => Just (MkHandle ptr p)
  No _ => Nothing

--------------------------------------------------------------------------------
-- C-Types Mapping
--------------------------------------------------------------------------------

||| Tagged types for C-FFI boundary
public export
data CType = CInt | CUInt | CLong | CULong | CPtrType

||| Pointer type for platform (64 bits for every platform here, WASM included)
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64
