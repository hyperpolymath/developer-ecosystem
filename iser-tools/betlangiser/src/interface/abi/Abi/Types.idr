-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
||| ABI Type Definitions for Betlangiser
|||
||| This module defines the Application Binary Interface (ABI) types of the
||| betlangiser probabilistic engine. Distribution parameters carry erased
||| evidence of their range constraints. For the ternary connectives, three
||| laws are proved: NOT is an involution, and AND and OR are commutative.
|||
||| Core types: Distribution, TernaryBool, ProbabilityValue,
|||   ConfidenceInterval, SamplingStrategy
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

||| Current target platform. A fixed value: nothing detects the platform.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- Result Codes
--------------------------------------------------------------------------------

||| Return codes for FFI calls, one constructor per case of the Zig
||| `Result = enum(c_int)` in src/main.zig of the FFI directory, in its order.
public export
data Result : Type where
  ||| Operation succeeded
  Ok : Result
  ||| Generic error
  Error : Result
  ||| Invalid parameter provided (e.g. negative stddev)
  InvalidParam : Result
  ||| Out of memory (sample buffer allocation failed)
  OutOfMemory : Result
  ||| Null pointer encountered
  NullPointer : Result
  ||| Distribution parameter out of valid range
  InvalidDistribution : Result
  ||| Sampling failed (e.g. rejection sampling exceeded max iterations)
  SamplingFailed : Result

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode InvalidDistribution = 5
resultCode SamplingFailed = 6

||| Decode a C integer from the seam. Anything outside the table is Nothing.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just InvalidDistribution
fromCode 6 = Just SamplingFailed
fromCode _ = Nothing

||| Decoding an encoded result gives back the constructor
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl
fromCodeResultCode InvalidDistribution = Refl
fromCodeResultCode SamplingFailed = Refl

||| `Just` is injective (local, so the proof below needs no extra import)
justInjective : {0 x, y : a} -> Just x = Just y -> x = y
justInjective Refl = Refl

||| No two constructors share a code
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
  decEq Ok InvalidDistribution = No (\case Refl impossible)
  decEq Ok SamplingFailed = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error InvalidDistribution = No (\case Refl impossible)
  decEq Error SamplingFailed = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam InvalidDistribution = No (\case Refl impossible)
  decEq InvalidParam SamplingFailed = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory InvalidDistribution = No (\case Refl impossible)
  decEq OutOfMemory SamplingFailed = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer InvalidDistribution = No (\case Refl impossible)
  decEq NullPointer SamplingFailed = No (\case Refl impossible)
  decEq InvalidDistribution Ok = No (\case Refl impossible)
  decEq InvalidDistribution Error = No (\case Refl impossible)
  decEq InvalidDistribution InvalidParam = No (\case Refl impossible)
  decEq InvalidDistribution OutOfMemory = No (\case Refl impossible)
  decEq InvalidDistribution NullPointer = No (\case Refl impossible)
  decEq InvalidDistribution InvalidDistribution = Yes Refl
  decEq InvalidDistribution SamplingFailed = No (\case Refl impossible)
  decEq SamplingFailed Ok = No (\case Refl impossible)
  decEq SamplingFailed Error = No (\case Refl impossible)
  decEq SamplingFailed InvalidParam = No (\case Refl impossible)
  decEq SamplingFailed OutOfMemory = No (\case Refl impossible)
  decEq SamplingFailed NullPointer = No (\case Refl impossible)
  decEq SamplingFailed InvalidDistribution = No (\case Refl impossible)
  decEq SamplingFailed SamplingFailed = Yes Refl

--------------------------------------------------------------------------------
-- Probability Value ([0,1] bounds)
--------------------------------------------------------------------------------

||| A probability value restricted to the interval [0, 1].
||| Construction requires erased evidence of both bounds.
public export
record ProbabilityValue where
  constructor MkProbability
  value : Double
  {auto 0 geZero : So (value >= 0.0)}
  {auto 0 leOne : So (value <= 1.0)}

||| Safely construct a ProbabilityValue, returning Nothing if out of range
public export
mkProbability : Double -> Maybe ProbabilityValue
mkProbability v =
  case (decSo (v >= 0.0), decSo (v <= 1.0)) of
    (Yes ge, Yes le) => Just (MkProbability v {geZero = ge} {leOne = le})
    _ => Nothing

||| Extract the raw double from a ProbabilityValue
public export
probValue : ProbabilityValue -> Double
probValue (MkProbability v) = v

--------------------------------------------------------------------------------
-- Ternary Boolean (Kleene three-valued logic)
--------------------------------------------------------------------------------

||| Ternary boolean: True, False, or Unknown.
||| Every boolean in uncertainty-aware code becomes a TernaryBool.
||| Follows Kleene's strong three-valued logic.
public export
data TernaryBool = TTrue | TFalse | TUnknown

||| Ternary NOT (Kleene)
||| NOT True = False, NOT False = True, NOT Unknown = Unknown
public export
ternaryNot : TernaryBool -> TernaryBool
ternaryNot TTrue = TFalse
ternaryNot TFalse = TTrue
ternaryNot TUnknown = TUnknown

||| Ternary AND (Kleene)
||| False AND anything = False (strong)
||| True AND x = x
||| Unknown AND True = Unknown, Unknown AND Unknown = Unknown
public export
ternaryAnd : TernaryBool -> TernaryBool -> TernaryBool
ternaryAnd TFalse _ = TFalse
ternaryAnd _ TFalse = TFalse
ternaryAnd TTrue x = x
ternaryAnd x TTrue = x
ternaryAnd TUnknown TUnknown = TUnknown

||| Ternary OR (Kleene)
||| True OR anything = True (strong)
||| False OR x = x
||| Unknown OR False = Unknown, Unknown OR Unknown = Unknown
public export
ternaryOr : TernaryBool -> TernaryBool -> TernaryBool
ternaryOr TTrue _ = TTrue
ternaryOr _ TTrue = TTrue
ternaryOr TFalse x = x
ternaryOr x TFalse = x
ternaryOr TUnknown TUnknown = TUnknown

||| Convert TernaryBool to C integer (0=False, 1=True, 2=Unknown)
public export
ternaryToInt : TernaryBool -> Bits32
ternaryToInt TFalse = 0
ternaryToInt TTrue = 1
ternaryToInt TUnknown = 2

||| Convert C integer to TernaryBool
public export
intToTernary : Bits32 -> Maybe TernaryBool
intToTernary 0 = Just TFalse
intToTernary 1 = Just TTrue
intToTernary 2 = Just TUnknown
intToTernary _ = Nothing

||| Proof: NOT is an involution (NOT (NOT x) = x)
public export
ternaryNotInvolution : (x : TernaryBool) -> ternaryNot (ternaryNot x) = x
ternaryNotInvolution TTrue = Refl
ternaryNotInvolution TFalse = Refl
ternaryNotInvolution TUnknown = Refl

||| Proof: AND is commutative
public export
ternaryAndCommutative : (x, y : TernaryBool) -> ternaryAnd x y = ternaryAnd y x
ternaryAndCommutative TTrue TTrue = Refl
ternaryAndCommutative TTrue TFalse = Refl
ternaryAndCommutative TTrue TUnknown = Refl
ternaryAndCommutative TFalse TTrue = Refl
ternaryAndCommutative TFalse TFalse = Refl
ternaryAndCommutative TFalse TUnknown = Refl
ternaryAndCommutative TUnknown TTrue = Refl
ternaryAndCommutative TUnknown TFalse = Refl
ternaryAndCommutative TUnknown TUnknown = Refl

||| Proof: OR is commutative
public export
ternaryOrCommutative : (x, y : TernaryBool) -> ternaryOr x y = ternaryOr y x
ternaryOrCommutative TTrue TTrue = Refl
ternaryOrCommutative TTrue TFalse = Refl
ternaryOrCommutative TTrue TUnknown = Refl
ternaryOrCommutative TFalse TTrue = Refl
ternaryOrCommutative TFalse TFalse = Refl
ternaryOrCommutative TFalse TUnknown = Refl
ternaryOrCommutative TUnknown TTrue = Refl
ternaryOrCommutative TUnknown TFalse = Refl
ternaryOrCommutative TUnknown TUnknown = Refl

--------------------------------------------------------------------------------
-- Distribution Types
--------------------------------------------------------------------------------

||| Probability distribution types supported by betlangiser.
||| Each variant carries its parameters with type-level constraints.
public export
data Distribution : Type where
  ||| Normal (Gaussian) distribution: mean and standard deviation.
  ||| Constraint: stddev > 0
  Normal : (mean : Double) -> (stddev : Double) ->
           {auto 0 valid : So (stddev > 0.0)} -> Distribution
  ||| Uniform distribution over [low, high].
  ||| Constraint: low < high
  Uniform : (low : Double) -> (high : Double) ->
            {auto 0 valid : So (low < high)} -> Distribution
  ||| Beta distribution: alpha and beta shape parameters.
  ||| Constraint: alpha > 0, beta > 0
  Beta : (alpha : Double) -> (beta : Double) ->
         {auto 0 validA : So (alpha > 0.0)} ->
         {auto 0 validB : So (beta > 0.0)} -> Distribution
  ||| Bernoulli distribution: probability of success.
  ||| The bounds on p are carried by ProbabilityValue.
  Bernoulli : ProbabilityValue -> Distribution
  ||| Custom distribution defined by user-provided PDF samples.
  ||| The sample count must be positive.
  Custom : (name : String) -> (samples : Vect (S n) Double) -> Distribution

||| Distribution tag for C-ABI encoding
public export
distributionTag : Distribution -> Bits32
distributionTag (Normal _ _) = 0
distributionTag (Uniform _ _) = 1
distributionTag (Beta _ _) = 2
distributionTag (Bernoulli _) = 3
distributionTag (Custom _ _) = 4

--------------------------------------------------------------------------------
-- Confidence Interval
--------------------------------------------------------------------------------

||| A confidence interval carrying erased evidence that lower <= upper,
||| with a confidence level in [0,1].
public export
record ConfidenceInterval where
  constructor MkConfidenceInterval
  lower : Double
  upper : Double
  confidence : ProbabilityValue
  {auto 0 ordered : So (lower <= upper)}

||| Width of the confidence interval
public export
intervalWidth : ConfidenceInterval -> Double
intervalWidth ci = ci.upper - ci.lower

||| Midpoint of the confidence interval
public export
intervalMidpoint : ConfidenceInterval -> Double
intervalMidpoint ci = (ci.lower + ci.upper) / 2.0

--------------------------------------------------------------------------------
-- Sampling Strategy
--------------------------------------------------------------------------------

||| Sampling strategy for uncertainty propagation.
||| Names how a distribution would be evaluated. No FFI binding takes one.
public export
data SamplingStrategy : Type where
  ||| Monte Carlo sampling with a given number of samples.
  ||| Constraint: sample count must be positive.
  MonteCarlo : (sampleCount : Nat) ->
               {auto 0 positive : So (sampleCount > 0)} ->
               SamplingStrategy
  ||| Analytical computation where closed-form solutions exist
  ||| (e.g. sum of normals is normal).
  Analytical : SamplingStrategy
  ||| Hybrid: try analytical first, fall back to Monte Carlo.
  Hybrid : (fallbackSamples : Nat) ->
           {auto 0 positive : So (fallbackSamples > 0)} ->
           SamplingStrategy

||| Sampling strategy tag for C-ABI encoding
public export
strategyTag : SamplingStrategy -> Bits32
strategyTag (MonteCarlo _) = 0
strategyTag Analytical = 1
strategyTag (Hybrid _) = 2

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle to a betlangiser engine instance.
||| Invariant: the pointer is non-null.
public export
record Handle where
  constructor MkHandle
  ptr : Bits64
  0 prf : So (ptr /= 0)

||| Safely create a handle from a pointer value
||| Returns Nothing if pointer is null
public export
createHandle : Bits64 -> Maybe Handle
createHandle 0 = Nothing
createHandle ptr = case decSo (ptr /= 0) of
  Yes p => Just (MkHandle ptr p)
  No _ => Nothing

||| Opaque handle to a distribution instance in the FFI layer
public export
data DistributionHandle : Type where
  MkDistHandle : (ptr : Bits64) -> {auto 0 nonNull : So (ptr /= 0)} -> DistributionHandle

||| Safely create a distribution handle
public export
createDistHandle : Bits64 -> Maybe DistributionHandle
createDistHandle 0 = Nothing
createDistHandle ptr = case decSo (ptr /= 0) of
  Yes p => Just (MkDistHandle ptr {nonNull = p})
  No _ => Nothing

||| Extract pointer from distribution handle
public export
distHandlePtr : DistributionHandle -> Bits64
distHandlePtr (MkDistHandle ptr) = ptr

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
-- Kolmogorov Axiom Tags
--------------------------------------------------------------------------------

||| A tag for Kolmogorov's first axiom (P(E) >= 0), with one constructor per
||| Distribution variant. It contains no arithmetic: it does not show that any
||| probability is non-negative.
public export
data NonNegative : Distribution -> Type where
  NormalNonNeg : {0 ok : So (s > 0.0)} -> NonNegative (Normal m s {valid = ok})
  UniformNonNeg : {0 ok : So (l < h)} -> NonNegative (Uniform l h {valid = ok})
  BetaNonNeg : {0 okA : So (a > 0.0)} -> {0 okB : So (b > 0.0)} ->
               NonNegative (Beta a b {validA = okA} {validB = okB})
  BernoulliNonNeg : NonNegative (Bernoulli p)
  CustomNonNeg : NonNegative (Custom n xs)

||| A tag for Kolmogorov's second axiom (P(Omega) = 1), for the built-in
||| variants. It contains no arithmetic. There is no constructor for Custom,
||| and nothing in this ABI checks that custom samples are normalised.
public export
data Normalised : Distribution -> Type where
  NormalNorm : {0 ok : So (s > 0.0)} -> Normalised (Normal m s {valid = ok})
  UniformNorm : {0 ok : So (l < h)} -> Normalised (Uniform l h {valid = ok})
  BetaNorm : {0 okA : So (a > 0.0)} -> {0 okB : So (b > 0.0)} ->
             Normalised (Beta a b {validA = okA} {validB = okB})
  BernoulliNorm : Normalised (Bernoulli p)

--------------------------------------------------------------------------------
-- Status Messages
--------------------------------------------------------------------------------

||| Printed notes on what these modules contain. Running them checks nothing.
namespace Verify

  ||| Say what the Kolmogorov tag types are
  export
  verifyKolmogorov : IO ()
  verifyKolmogorov = do
    putStrLn "Kolmogorov axioms: tag types only, no arithmetic is checked"

  ||| Say which ternary logic laws have proofs
  export
  verifyTernaryLogic : IO ()
  verifyTernaryLogic = do
    putStrLn "Ternary logic: NOT involution and AND/OR commutativity have proofs"

  ||| Say what is stated about struct sizes
  export
  verifySizes : IO ()
  verifySizes = do
    putStrLn "ABI sizes: field bounds are stated in Abi.Layout for four layouts"

  ||| Say what is stated about struct alignments
  export
  verifyAlignments : IO ()
  verifyAlignments = do
    putStrLn "ABI alignments: field offsets are stated in Abi.Layout for four layouts"
