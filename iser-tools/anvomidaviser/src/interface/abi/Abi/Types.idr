-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
--
||| ABI Type Definitions for Anvomidaviser
|||
||| This module defines the Application Binary Interface (ABI) types for the
||| anvomidaviser figure skating program formaliser: ISU element types, scoring
||| records, result codes and an opaque handle.
|||
||| What is checked here: the range bounds carried by JumpRotation, GOE and
||| PCSMark, and the Result code table (round trip and injectivity). The ISU
||| scoring rules themselves are not proved.
|||
||| @see https://idris2.readthedocs.io for Idris2 documentation
||| @see https://www.isu.org for ISU technical rules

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

||| Current target platform. A fixed value: nothing detects it.
public export
thisPlatform : Platform
thisPlatform = Linux

--------------------------------------------------------------------------------
-- ISU Element Types
--------------------------------------------------------------------------------

||| Jump types recognised by the ISU International Judging System (IJS)
||| Each jump has a base value and can receive Grade of Execution modifiers
public export
data JumpType
  = Toe       -- ^ Toe loop (T)
  | Salchow   -- ^ Salchow (S)
  | Loop       -- ^ Loop (Lo)
  | Flip       -- ^ Flip (F)
  | Lutz       -- ^ Lutz (Lz)
  | Axel       -- ^ Axel (A) — always has +0.5 rotation

||| Number of rotations for a jump (1–4)
||| Axel adds an implicit half rotation
public export
data JumpRotation : Type where
  MkRotation : (n : Nat) -> {auto 0 valid : So (n >= 1 && n <= 4)} -> JumpRotation

||| Spin types recognised by the IJS
public export
data SpinType
  = Upright      -- ^ Upright spin (USp)
  | Sit          -- ^ Sit spin (SSp)
  | Camel        -- ^ Camel spin (CSp)
  | Layback      -- ^ Layback spin (LSp)
  | Biellmann    -- ^ Biellmann spin
  | Combination  -- ^ Combination spin (CCoSp, FCoSp, etc.)

||| Spin level as assigned by the Technical Panel (B, 1–4)
public export
data SpinLevel
  = Base     -- ^ No features recognised
  | Level1   -- ^ One feature
  | Level2   -- ^ Two features
  | Level3   -- ^ Three features
  | Level4   -- ^ Four features

||| Step sequence types
public export
data StepSequenceType
  = Straight  -- ^ Straight line step sequence (StSq)
  | Circular  -- ^ Circular step sequence (CiSq)
  | Serpentine -- ^ Serpentine step sequence (SeSq)
  | Choreographic -- ^ Choreographic sequence (ChSq)

||| Pair/ice dance lift types
public export
data LiftType
  = PairLift    -- ^ Pair overhead lift (group 1–5)
  | TwistLift   -- ^ Pair twist lift
  | DanceLift   -- ^ Ice dance lift
  | Carry        -- ^ Ice dance carry lift

||| A single element in a skating program
public export
data ElementCode : Type where
  ||| Jump element with type, rotation count, and optional edge call
  Jump : JumpType -> JumpRotation -> ElementCode
  ||| Spin element with type and level
  Spin : SpinType -> SpinLevel -> ElementCode
  ||| Step sequence with type and level
  StepSeq : StepSequenceType -> SpinLevel -> ElementCode
  ||| Lift element (pairs/ice dance)
  Lift : LiftType -> SpinLevel -> ElementCode

--------------------------------------------------------------------------------
-- Scoring Types
--------------------------------------------------------------------------------

||| Grade of Execution — integer from -5 to +5 (ISU Communication 2472)
public export
data GOE : Type where
  MkGOE : (val : Int) -> {auto 0 valid : So (val >= -5 && val <= 5)} -> GOE

||| Program Component Score category (out of 10.00)
public export
data PCSCategory
  = SkatingSkills      -- ^ SS: edges, flow, power, speed
  | Transitions        -- ^ TR: linking footwork, movements
  | Performance        -- ^ PE: involvement, projection, carriage
  | Composition        -- ^ CO: pattern, purpose, choreographic concepts
  | Interpretation     -- ^ IN: timing, expression, musical interpretation

||| A single program component mark (0.00–10.00 in 0.25 increments)
public export
data PCSMark : Type where
  MkPCSMark : (val : Nat) -> {auto 0 valid : So (val <= 40)} -> PCSMark
  -- Stored as val * 0.25, so 40 = 10.00

||| Technical element score for one element: base value + GOE adjustment
public export
record TechnicalElement where
  constructor MkTechnicalElement
  element   : ElementCode
  baseValue : Bits32     -- ^ Base value in hundredths of a point
  goe       : GOE
  goeValue  : Bits32     -- ^ GOE adjustment in hundredths of a point

||| Complete technical score for a program
public export
record TechnicalScore where
  constructor MkTechnicalScore
  elements    : List TechnicalElement
  totalBase   : Bits32  -- ^ Sum of base values (hundredths)
  totalGOE    : Bits32  -- ^ Sum of GOE adjustments (hundredths)
  deductions  : Bits32  -- ^ Penalty deductions (hundredths)

||| Complete program score combining technical and components
public export
record ProgramScore where
  constructor MkProgramScore
  technicalScore    : TechnicalScore
  componentScores   : Vect 5 PCSMark  -- ^ One per PCS category
  componentFactor   : Bits32           -- ^ Multiplier (discipline-dependent)
  totalSegmentScore : Bits32           -- ^ TES + PCS - deductions

--------------------------------------------------------------------------------
-- Result Codes
--------------------------------------------------------------------------------

||| Result codes for FFI operations. One constructor per case of the Zig
||| `Result = enum(c_int)` in src/main.zig of the FFI directory.
public export
data Result : Type where
  ||| Operation succeeded
  Ok : Result
  ||| Generic error
  Error : Result
  ||| Invalid parameter provided
  InvalidParam : Result
  ||| Out of memory
  OutOfMemory : Result
  ||| Null pointer encountered
  NullPointer : Result
  ||| ISU rule violation detected
  RuleViolation : Result

||| The C integer each constructor crosses the seam as
public export
resultCode : Result -> Bits32
resultCode Ok = 0
resultCode Error = 1
resultCode InvalidParam = 2
resultCode OutOfMemory = 3
resultCode NullPointer = 4
resultCode RuleViolation = 5

||| Decode a C integer from the seam. Anything outside the table is Nothing:
||| the caller decides what an unknown code means.
public export
fromCode : Bits32 -> Maybe Result
fromCode 0 = Just Ok
fromCode 1 = Just Error
fromCode 2 = Just InvalidParam
fromCode 3 = Just OutOfMemory
fromCode 4 = Just NullPointer
fromCode 5 = Just RuleViolation
fromCode _ = Nothing

||| The code table round-trips: decoding an encoded value gives back the
||| constructor
export
fromCodeResultCode : (r : Result) -> fromCode (resultCode r) = Just r
fromCodeResultCode Ok = Refl
fromCodeResultCode Error = Refl
fromCodeResultCode InvalidParam = Refl
fromCodeResultCode OutOfMemory = Refl
fromCodeResultCode NullPointer = Refl
fromCodeResultCode RuleViolation = Refl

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
  decEq Ok RuleViolation = No (\case Refl impossible)
  decEq Error Ok = No (\case Refl impossible)
  decEq Error Error = Yes Refl
  decEq Error InvalidParam = No (\case Refl impossible)
  decEq Error OutOfMemory = No (\case Refl impossible)
  decEq Error NullPointer = No (\case Refl impossible)
  decEq Error RuleViolation = No (\case Refl impossible)
  decEq InvalidParam Ok = No (\case Refl impossible)
  decEq InvalidParam Error = No (\case Refl impossible)
  decEq InvalidParam InvalidParam = Yes Refl
  decEq InvalidParam OutOfMemory = No (\case Refl impossible)
  decEq InvalidParam NullPointer = No (\case Refl impossible)
  decEq InvalidParam RuleViolation = No (\case Refl impossible)
  decEq OutOfMemory Ok = No (\case Refl impossible)
  decEq OutOfMemory Error = No (\case Refl impossible)
  decEq OutOfMemory InvalidParam = No (\case Refl impossible)
  decEq OutOfMemory OutOfMemory = Yes Refl
  decEq OutOfMemory NullPointer = No (\case Refl impossible)
  decEq OutOfMemory RuleViolation = No (\case Refl impossible)
  decEq NullPointer Ok = No (\case Refl impossible)
  decEq NullPointer Error = No (\case Refl impossible)
  decEq NullPointer InvalidParam = No (\case Refl impossible)
  decEq NullPointer OutOfMemory = No (\case Refl impossible)
  decEq NullPointer NullPointer = Yes Refl
  decEq NullPointer RuleViolation = No (\case Refl impossible)
  decEq RuleViolation Ok = No (\case Refl impossible)
  decEq RuleViolation Error = No (\case Refl impossible)
  decEq RuleViolation InvalidParam = No (\case Refl impossible)
  decEq RuleViolation OutOfMemory = No (\case Refl impossible)
  decEq RuleViolation NullPointer = No (\case Refl impossible)
  decEq RuleViolation RuleViolation = Yes Refl

--------------------------------------------------------------------------------
-- Opaque Handles
--------------------------------------------------------------------------------

||| Opaque handle for library resources.
||| Carries an erased proof that the pointer is not null.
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
-- C-Types Mapping
--------------------------------------------------------------------------------

||| Tagged types for C-FFI boundary
public export
data CType = CInt | CUInt | CLong | CULong | CPtrType

||| Pointer type for platform. Bits64 for every platform, WASM included.
public export
CPtr : Platform -> CType -> Type
CPtr p _ = Bits64

--------------------------------------------------------------------------------
-- ISU Scoring Rule Predicates
--------------------------------------------------------------------------------

||| Marker pairing a jump type with a rotation count. The constructor imposes
||| no condition, so a value of this type establishes nothing about the pair.
||| The 1 to 4 rotation bound is carried by JumpRotation itself.
public export
data ValidJump : JumpType -> JumpRotation -> Type where
  ValidJumpProof : ValidJump jt jr

||| Marker for a GOE value. The constructor imposes no condition; the -5 to +5
||| bound is carried by GOE itself.
public export
data ValidGOE : GOE -> Type where
  ValidGOEProof : ValidGOE g

||| Marker for a PCS mark. The constructor imposes no condition; the bound of
||| 40 quarter points (10.00) is carried by PCSMark itself.
public export
data ValidPCS : PCSMark -> Type where
  ValidPCSProof : ValidPCS m

--------------------------------------------------------------------------------
-- FFI Declarations
--------------------------------------------------------------------------------

||| External C functions, exported by the Zig FFI. The same three symbols are
||| also bound in Abi.Foreign.
namespace Foreign

  ||| Parse an ISU element code string (e.g. "3Lz+3T") into internal representation
  export
  %foreign "C:anvomidaviser_parse_element, libanvomidaviser"
  prim__parseElement : String -> PrimIO Bits64

  ||| Score a complete program and return the total segment score
  export
  %foreign "C:anvomidaviser_score_program, libanvomidaviser"
  prim__scoreProgram : Bits64 -> PrimIO Bits32

  ||| Validate a program against ISU technical rules
  export
  %foreign "C:anvomidaviser_validate_program, libanvomidaviser"
  prim__validateProgram : Bits64 -> PrimIO Bits32

  ||| Wrapper around element parsing: Nothing when the pointer is null
  export
  parseElement : String -> IO (Maybe Handle)
  parseElement code = do
    ptr <- primIO (prim__parseElement code)
    pure (createHandle ptr)

  ||| Wrapper around program scoring: always Right, with the returned number
  export
  scoreProgram : Handle -> IO (Either Result Bits32)
  scoreProgram h = do
    result <- primIO (prim__scoreProgram h.ptr)
    pure (Right result)

  ||| Wrapper around program validation
  export
  validateProgram : Handle -> IO (Either Result Bool)
  validateProgram h = do
    result <- primIO (prim__validateProgram h.ptr)
    pure $ case result of
      0 => Right True   -- Program is valid
      1 => Right False  -- Program has rule violations
      _ => Left Error

--------------------------------------------------------------------------------
-- Verification
--------------------------------------------------------------------------------

||| Messages about the ABI. These actions only print; they check nothing.
namespace Verify

  ||| Print a note about sizes of the scoring types
  export
  verifySizes : IO ()
  verifySizes = do
    putStrLn "anvomidaviser: no size check is run for the scoring types"

  ||| Print a note about alignments of the scoring types
  export
  verifyAlignments : IO ()
  verifyAlignments = do
    putStrLn "anvomidaviser: no alignment check is run for the scoring types"
