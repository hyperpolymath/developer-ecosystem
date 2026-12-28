-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
--
||| ABI Type Definitions for BQNiser
|||
||| This module defines the Application Binary Interface (ABI) for BQNiser's
||| interaction with the CBQN runtime: BQN array ranks, primitives, modifiers
||| and trains, value type tags, result codes and an opaque handle.
|||
||| A BQN array has a shape vector, and its rank is the length of that vector.
|||
||| Its Zig side is src/main.zig of the FFI directory: `resultCode` and
||| `bqnTypeToInt` use the same integers as the Zig `Result` and `BQNType`
||| enums there.
|||
||| @see https://mlochbaum.github.io/BQN/doc/array.html
||| @see https://github.com/dzaima/CBQN (runtime we target)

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
-- BQN Array Rank
--------------------------------------------------------------------------------

||| Array rank: the number of dimensions (axes) of a BQN array.
||| Scalars have rank 0, lists rank 1, tables rank 2, etc.
||| BQN's leading-axis theory means its primitives generalise across ranks.
|||
||| The Nat parameter is the rank itself, statically known.
public export
data ArrayRank : Nat -> Type where
  ||| Scalar (rank 0, shape [])
  Scalar : ArrayRank 0
  ||| List / vector (rank 1, shape [n])
  List   : ArrayRank 1
  ||| Table / matrix (rank 2, shape [r, c])
  Table  : ArrayRank 2
  ||| Higher-rank array (rank >= 3)
  Ranked : (r : Nat) -> {auto 0 prf : So (r >= 3)} -> ArrayRank r

||| The rank of an ArrayRank is at least 0 (true of every Nat)
public export
rankNonNeg : {r : Nat} -> ArrayRank r -> (r >= 0 = True)
rankNonNeg {r = Z} _ = Refl
rankNonNeg {r = S _} _ = Refl

--------------------------------------------------------------------------------
-- BQN Primitives
--------------------------------------------------------------------------------

||| Core BQN primitive functions that BQNiser targets.
||| Each constructor stands for a primitive glyph, with its monadic
||| and dyadic uses.
public export
data BQNPrimitive : Type where
  ||| ∾ Join — concatenate arrays along first axis (dyadic) / join an array of arrays (monadic)
  Join      : BQNPrimitive
  ||| ⌽ Reverse — reverse along first axis (monadic) / rotate (dyadic)
  Reverse   : BQNPrimitive
  ||| ⍋ Grade Up — indices that would sort ascending
  GradeUp   : BQNPrimitive
  ||| ⍒ Grade Down — indices that would sort descending
  GradeDown : BQNPrimitive
  ||| / Replicate — select elements by boolean/count mask
  Replicate : BQNPrimitive
  ||| ⊏ Select — index into array
  Select    : BQNPrimitive
  ||| ⥊ Reshape — change shape of array (monadic: deshape/ravel)
  Reshape   : BQNPrimitive
  ||| ⍉ Transpose — reorder axes
  Transpose : BQNPrimitive
  ||| + - × ÷ ⋆ etc. — arithmetic primitives
  Arith     : (glyph : Char) -> BQNPrimitive
  ||| = ≠ < > ≤ ≥ — comparison primitives
  Compare   : (glyph : Char) -> BQNPrimitive

||| Decidable equality for BQN primitives (one clause per pair)
public export
implementation DecEq BQNPrimitive where
  decEq Join Join = Yes Refl
  decEq Join Reverse = No (\case Refl impossible)
  decEq Join GradeUp = No (\case Refl impossible)
  decEq Join GradeDown = No (\case Refl impossible)
  decEq Join Replicate = No (\case Refl impossible)
  decEq Join Select = No (\case Refl impossible)
  decEq Join Reshape = No (\case Refl impossible)
  decEq Join Transpose = No (\case Refl impossible)
  decEq Join (Arith _) = No (\case Refl impossible)
  decEq Join (Compare _) = No (\case Refl impossible)
  decEq Reverse Join = No (\case Refl impossible)
  decEq Reverse Reverse = Yes Refl
  decEq Reverse GradeUp = No (\case Refl impossible)
  decEq Reverse GradeDown = No (\case Refl impossible)
  decEq Reverse Replicate = No (\case Refl impossible)
  decEq Reverse Select = No (\case Refl impossible)
  decEq Reverse Reshape = No (\case Refl impossible)
  decEq Reverse Transpose = No (\case Refl impossible)
  decEq Reverse (Arith _) = No (\case Refl impossible)
  decEq Reverse (Compare _) = No (\case Refl impossible)
  decEq GradeUp Join = No (\case Refl impossible)
  decEq GradeUp Reverse = No (\case Refl impossible)
  decEq GradeUp GradeUp = Yes Refl
  decEq GradeUp GradeDown = No (\case Refl impossible)
  decEq GradeUp Replicate = No (\case Refl impossible)
  decEq GradeUp Select = No (\case Refl impossible)
  decEq GradeUp Reshape = No (\case Refl impossible)
  decEq GradeUp Transpose = No (\case Refl impossible)
  decEq GradeUp (Arith _) = No (\case Refl impossible)
  decEq GradeUp (Compare _) = No (\case Refl impossible)
  decEq GradeDown Join = No (\case Refl impossible)
  decEq GradeDown Reverse = No (\case Refl impossible)
  decEq GradeDown GradeUp = No (\case Refl impossible)
  decEq GradeDown GradeDown = Yes Refl
  decEq GradeDown Replicate = No (\case Refl impossible)
  decEq GradeDown Select = No (\case Refl impossible)
  decEq GradeDown Reshape = No (\case Refl impossible)
  decEq GradeDown Transpose = No (\case Refl impossible)
  decEq GradeDown (Arith _) = No (\case Refl impossible)
  decEq GradeDown (Compare _) = No (\case Refl impossible)
  decEq Replicate Join = No (\case Refl impossible)
  decEq Replicate Reverse = No (\case Refl impossible)
  decEq Replicate GradeUp = No (\case Refl impossible)
  decEq Replicate GradeDown = No (\case Refl impossible)
  decEq Replicate Replicate = Yes Refl
  decEq Replicate Select = No (\case Refl impossible)
  decEq Replicate Reshape = No (\case Refl impossible)
  decEq Replicate Transpose = No (\case Refl impossible)
  decEq Replicate (Arith _) = No (\case Refl impossible)
  decEq Replicate (Compare _) = No (\case Refl impossible)
  decEq Select Join = No (\case Refl impossible)
  decEq Select Reverse = No (\case Refl impossible)
  decEq Select GradeUp = No (\case Refl impossible)
  decEq Select GradeDown = No (\case Refl impossible)
  decEq Select Replicate = No (\case Refl impossible)
  decEq Select Select = Yes Refl
  decEq Select Reshape = No (\case Refl impossible)
  decEq Select Transpose = No (\case Refl impossible)
  decEq Select (Arith _) = No (\case Refl impossible)
  decEq Select (Compare _) = No (\case Refl impossible)
  decEq Reshape Join = No (\case Refl impossible)
  decEq Reshape Reverse = No (\case Refl impossible)
  decEq Reshape GradeUp = No (\case Refl impossible)
  decEq Reshape GradeDown = No (\case Refl impossible)
  decEq Reshape Replicate = No (\case Refl impossible)
  decEq Reshape Select = No (\case Refl impossible)
  decEq Reshape Reshape = Yes Refl
  decEq Reshape Transpose = No (\case Refl impossible)
  decEq Reshape (Arith _) = No (\case Refl impossible)
  decEq Reshape (Compare _) = No (\case Refl impossible)
  decEq Transpose Join = No (\case Refl impossible)
  decEq Transpose Reverse = No (\case Refl impossible)
  decEq Transpose GradeUp = No (\case Refl impossible)
  decEq Transpose GradeDown = No (\case Refl impossible)
  decEq Transpose Replicate = No (\case Refl impossible)
  decEq Transpose Select = No (\case Refl impossible)
  decEq Transpose Reshape = No (\case Refl impossible)
  decEq Transpose Transpose = Yes Refl
  decEq Transpose (Arith _) = No (\case Refl impossible)
  decEq Transpose (Compare _) = No (\case Refl impossible)
  decEq (Arith _) Join = No (\case Refl impossible)
  decEq (Arith _) Reverse = No (\case Refl impossible)
  decEq (Arith _) GradeUp = No (\case Refl impossible)
  decEq (Arith _) GradeDown = No (\case Refl impossible)
  decEq (Arith _) Replicate = No (\case Refl impossible)
  decEq (Arith _) Select = No (\case Refl impossible)
  decEq (Arith _) Reshape = No (\case Refl impossible)
  decEq (Arith _) Transpose = No (\case Refl impossible)
  decEq (Arith x) (Arith y) = case decEq x y of
    Yes Refl => Yes Refl
    No contra => No (\case Refl => contra Refl)
  decEq (Arith _) (Compare _) = No (\case Refl impossible)
  decEq (Compare _) Join = No (\case Refl impossible)
  decEq (Compare _) Reverse = No (\case Refl impossible)
  decEq (Compare _) GradeUp = No (\case Refl impossible)
  decEq (Compare _) GradeDown = No (\case Refl impossible)
  decEq (Compare _) Replicate = No (\case Refl impossible)
  decEq (Compare _) Select = No (\case Refl impossible)
  decEq (Compare _) Reshape = No (\case Refl impossible)
  decEq (Compare _) Transpose = No (\case Refl impossible)
  decEq (Compare _) (Arith _) = No (\case Refl impossible)
  decEq (Compare x) (Compare y) = case decEq x y of
    Yes Refl => Yes Refl
    No contra => No (\case Refl => contra Refl)

--------------------------------------------------------------------------------
-- BQN Modifiers (1-modifiers and 2-modifiers)
--------------------------------------------------------------------------------

||| BQN 1-modifiers: take one operand (function or value).
public export
data Modifier1 : Type where
  ||| ¨ Each — apply function to each element
  Each   : Modifier1
  ||| ⌜ Table — apply function to all combinations (outer product)
  MTable : Modifier1
  ||| ´ Fold — reduce array with function
  Fold   : Modifier1
  ||| ` Scan — cumulative fold (prefix sums, etc.)
  Scan   : Modifier1
  ||| ˘ Cells — apply to major cells (rank-1 sub-arrays)
  Cells  : Modifier1
  ||| ˜ Self/Swap
  Swap   : Modifier1

||| BQN 2-modifiers: take two operands.
public export
data Modifier2 : Type where
  ||| ∘ Atop — (F∘G) x = F(G x);  x (F∘G) y = F(x G y)
  Atop   : Modifier2
  ||| ○ Over — (F○G) x = F(G x);  x (F○G) y = (G x) F (G y)
  Over   : Modifier2
  ||| ⊸ Before — (F⊸G) x = (F x) G x;  x (F⊸G) y = (F x) G y
  Before : Modifier2
  ||| ⟜ After — (F⟜G) x = x F (G x);  x (F⟜G) y = x F (G y)
  After  : Modifier2
  ||| ⌾ Under — structural-under: apply F under transformation G
  Under  : Modifier2

--------------------------------------------------------------------------------
-- BQN Trains
--------------------------------------------------------------------------------

||| A BQN train: point-free function composition.
||| 2-train (atop): (G H) x = G (H x)
||| 3-train (fork): (F G H) x = (F x) G (H x)
public export
data Train : Type where
  ||| 2-train (atop): compose two functions
  Train2 : (g : BQNPrimitive) -> (h : BQNPrimitive) -> Train
  ||| 3-train (fork): combine results of two functions with a third
  Train3 : (f : BQNPrimitive) -> (g : BQNPrimitive) -> (h : BQNPrimitive) -> Train

||| A tag on a train. `ForkOk` applies to every `Train`, 2-trains included,
||| so a value of this type says nothing about fork semantics.
public export
data ForkCorrect : Train -> Type where
  ForkOk : (t : Train) -> ForkCorrect t

--------------------------------------------------------------------------------
-- Under Combinator
--------------------------------------------------------------------------------

||| The Under combinator (⌾) requires that G can be undone:
||| F⌾G applies G, then F, then the inverse of G.
|||
||| This type records the two primitives. Its erased argument has type
||| `So True`, which imposes no condition: invertibility of G is not checked.
public export
data UnderCombinator : Type where
  MkUnder :
    (transform : BQNPrimitive) ->  -- G (the structural transform)
    (operation : BQNPrimitive) ->  -- F (the operation to apply)
    {auto 0 invertible : So True} ->  -- placeholder, always satisfiable
    UnderCombinator

||| Common transforms used with Under. The conditions in the notes below are
||| not checked by anything here.
public export
data InvertibleTransform : Type where
  ||| ⊏ Select — invertible when indices are a permutation
  SelectPerm   : InvertibleTransform
  ||| ⥊ Reshape — invertible when total element count is preserved
  ReshapeSafe  : InvertibleTransform
  ||| ⌽ Reverse — self-inverse
  ReverseSelf  : InvertibleTransform
  ||| ⍉ Transpose — invertible
  TransposeSelf : InvertibleTransform

--------------------------------------------------------------------------------
-- FFI Result Codes
--------------------------------------------------------------------------------

||| Result codes for CBQN FFI operations. One constructor per case of the Zig
||| `Result = enum(c_int)` in src/main.zig, in its order.
public export
data Result : Type where
  ||| Operation succeeded
  Ok : Result
  ||| Generic CBQN error
  Error : Result
  ||| Invalid parameter (bad rank, wrong type, etc.)
  InvalidParam : Result
  ||| Out of memory (CBQN heap exhausted)
  OutOfMemory : Result
  ||| Null pointer (uninitialised BQN value)
  NullPointer : Result
  ||| BQN evaluation error (syntax or runtime)
  EvalError : Result

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode EvalError = 5

||| Decode a C integer from the seam. Anything outside the table is Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just EvalError
fromCode _ = Nothing

||| Decoding what we encode gives back the constructor. This is about the
||| Idris2 code table only.
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl
fromCodeResultCode EvalError = Refl

||| `Just` is injective (local, so the proof below needs no extra import).
justInjective : {0 x, y : a} -> Just x = Just y -> x = y
justInjective Refl = Refl

||| No two constructors share a code.
export
resultCodeInjective : (a, b : Result) -> resultCode a = resultCode b -> a = b
resultCodeInjective a b prf =
  justInjective (trans (sym (fromCodeResultCode a))
                       (trans (cong fromCode prf) (fromCodeResultCode b)))

||| Results are decidably equal (one clause per pair)
public export
implementation DecEq Result where
  decEq Ok Ok = Yes Refl
  decEq Ok Error = No (\case Refl impossible)
  decEq Ok InvalidParam = No (\case Refl impossible)
  decEq Ok OutOfMemory = No (\case Refl impossible)
  decEq Ok NullPointer = No (\case Refl impossible)
  decEq Ok EvalError = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error EvalError = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam EvalError = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory EvalError = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer EvalError = No (\case Refl impossible)
  decEq EvalError Ok = No (\case Refl impossible)
  decEq EvalError Error = No (\case Refl impossible)
  decEq EvalError InvalidParam = No (\case Refl impossible)
  decEq EvalError OutOfMemory = No (\case Refl impossible)
  decEq EvalError NullPointer = No (\case Refl impossible)
  decEq EvalError EvalError = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle to a CBQN runtime instance.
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
-- BQN Value Types
--------------------------------------------------------------------------------

||| BQN value type tags used on this seam.
public export
data BQNType : Type where
  ||| IEEE 754 double-precision float (also used for integers that fit)
  BQNNumber    : BQNType
  ||| Unicode code point
  BQNCharacter : BQNType
  ||| Function (1-argument or 2-argument callable)
  BQNFunction  : BQNType
  ||| 1-modifier (takes one operand)
  BQN1Modifier : BQNType
  ||| 2-modifier (takes two operands)
  BQN2Modifier : BQNType
  ||| Namespace (collection of named values)
  BQNNamespace : BQNType
  ||| Array (the fundamental compound type)
  BQNArray     : BQNType

||| Convert BQN type to its type tag integer
public export
bqnTypeToInt : BQNType -> Bits32
bqnTypeToInt BQNNumber    = 0
bqnTypeToInt BQNCharacter = 1
bqnTypeToInt BQNFunction  = 2
bqnTypeToInt BQN1Modifier = 3
bqnTypeToInt BQN2Modifier = 4
bqnTypeToInt BQNNamespace = 5
bqnTypeToInt BQNArray     = 6

--------------------------------------------------------------------------------
-- C-Types Mapping
--------------------------------------------------------------------------------

||| Tagged types for C-FFI boundary
public export
data CType = CInt | CUInt | CLong | CULong | CPtrType

||| Pointer type for platform. Bits64 on every platform, WASM included.
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64

--------------------------------------------------------------------------------
-- Summaries
--------------------------------------------------------------------------------

namespace Verify

  ||| Print the BQN type tags. This prints text; it checks nothing.
  export
  verifyTypeTagCoverage : IO ()
  verifyTypeTagCoverage = do
    putStrLn "BQN type tags: 7 types (number, char, fn, 1mod, 2mod, ns, array)"

  ||| Print the result codes. This prints text; it checks nothing.
  export
  verifyResultCodes : IO ()
  verifyResultCodes = do
    putStrLn "Result codes: 6 codes (ok, error, invalid_param, oom, nullptr, eval_error)"
