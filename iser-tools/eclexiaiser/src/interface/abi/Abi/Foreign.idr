-- SPDX-License-Identifier: MPL-2.0
-- Copyright (c) 2026 Jonathan D.A. Jewell (hyperpolymath) <j.d.a.jewell@open.ac.uk>
--
||| Foreign Function Interface Declarations for Eclexiaiser
|||
||| This module declares C-compatible functions of the Zig FFI layer, with
||| wrappers. Functions cover:
|||   - Library lifecycle (init, free)
|||   - Energy measurement (only a software estimate is implemented)
|||   - Carbon intensity (static table; no API client yet)
|||   - Budget enforcement (check measurement against a bound)
|||   - Sustainability report generation
|||
||| Implementations live in src/interface/ffi/src/main.zig. Nothing here has
||| been linked or run against them.

module Abi.Foreign

import Abi.Types
import Abi.Layout

%default total

--------------------------------------------------------------------------------
-- Library Lifecycle
--------------------------------------------------------------------------------

||| Initialize the eclexiaiser library.
||| Returns a raw pointer to a new measurement context, null on failure. The Zig
||| side does not yet detect hardware counters (it always selects the software
||| estimate) and starts with static carbon data.
export
%foreign "C:eclexiaiser_init, libeclexiaiser"
prim__init : PrimIO Bits64

||| Wrapper for library initialization
export
init : IO (Maybe Handle)
init = do
  ptr <- primIO prim__init
  pure (createHandle ptr)

||| Clean up library resources.
||| Frees the measurement context. Pending measurements are discarded.
export
%foreign "C:eclexiaiser_free, libeclexiaiser"
prim__free : Bits64 -> PrimIO ()

||| Wrapper for cleanup
export
free : Handle -> IO ()
free h = primIO (prim__free h.ptr)

--------------------------------------------------------------------------------
-- Energy Measurement
--------------------------------------------------------------------------------

||| Start measuring energy for a function.
||| Reads the current counter value (at present a software estimate) and stores
||| it in the context.
||| The function_id is a hash of the fully-qualified function name.
export
%foreign "C:eclexiaiser_start_measurement, libeclexiaiser"
prim__startMeasurement : Bits64 -> Bits64 -> PrimIO Bits32

||| Wrapper: begin energy measurement for a function
export
startMeasurement : Handle -> (functionId : Bits64) -> IO (Either Result ())
startMeasurement h funcId = do
  result <- primIO (prim__startMeasurement h.ptr funcId)
  pure $ case result of
    0 => Right ()
    7 => Left CounterUnavailable
    _ => Left Error

||| Stop measuring energy for a function.
||| Returns the energy consumed in microjoules since startMeasurement was called.
export
%foreign "C:eclexiaiser_stop_measurement, libeclexiaiser"
prim__stopMeasurement : Bits64 -> Bits64 -> PrimIO Bits64

||| Wrapper: end energy measurement, get microjoules consumed
export
stopMeasurement : Handle -> (functionId : Bits64) -> IO (Either Result Bits64)
stopMeasurement h funcId = do
  result <- primIO (prim__stopMeasurement h.ptr funcId)
  if result == 0
    then pure (Left Error)
    else pure (Right result)

||| Read instantaneous power draw in milliwatts.
||| The Zig side does not yet read RAPL or IPMI: it returns a fixed estimate.
export
%foreign "C:eclexiaiser_read_power_mw, libeclexiaiser"
prim__readPowerMw : Bits64 -> PrimIO Bits64

||| Wrapper: read current power draw
export
readPowerMw : Handle -> IO (Either Result Bits64)
readPowerMw h = do
  result <- primIO (prim__readPowerMw h.ptr)
  if result == 0
    then pure (Left CounterUnavailable)
    else pure (Right result)

--------------------------------------------------------------------------------
-- Carbon Intensity API
--------------------------------------------------------------------------------

||| Query carbon intensity for a grid zone.
||| Returns milligrams CO2 per kWh for the specified zone.
||| The Zig side answers from a static table; it has no API client yet.
export
%foreign "C:eclexiaiser_query_carbon_intensity, libeclexiaiser"
prim__queryCarbonIntensity : Bits64 -> Bits32 -> PrimIO Bits32

||| Wrapper: query carbon intensity for a zone
export
queryCarbonIntensity : Handle -> (zoneId : Bits32) -> IO (Either Result CarbonIntensity)
queryCarbonIntensity h zoneId = do
  intensity <- primIO (prim__queryCarbonIntensity h.ptr zoneId)
  if intensity == 0
    then pure (Left Error)
    else pure (Right (MkCarbonIntensity intensity zoneId))

||| Query renewable energy percentage for a grid zone.
||| Returns basis points (0-10000 = 0.00%-100.00%), from a static table. The
||| wrapper does not treat 0 as a failure.
export
%foreign "C:eclexiaiser_query_renewable_pct, libeclexiaiser"
prim__queryRenewablePct : Bits64 -> Bits32 -> PrimIO Bits32

||| Wrapper: query renewable percentage
export
queryRenewablePct : Handle -> (zoneId : Bits32) -> IO (Either Result Bits32)
queryRenewablePct h zoneId = do
  pct <- primIO (prim__queryRenewablePct h.ptr zoneId)
  pure (Right pct)

||| Set the carbon API provider (0 = WattTime, 1 = Electricity Maps, 2 = static).
export
%foreign "C:eclexiaiser_set_carbon_api, libeclexiaiser"
prim__setCarbonApi : Bits64 -> Bits32 -> PrimIO Bits32

||| Wrapper: configure carbon API provider
export
setCarbonApi : Handle -> (apiSource : Bits32) -> IO (Either Result ())
setCarbonApi h api = do
  result <- primIO (prim__setCarbonApi h.ptr api)
  pure $ case result of
    0 => Right ()
    _ => Left InvalidParam

--------------------------------------------------------------------------------
-- Budget Enforcement
--------------------------------------------------------------------------------

||| Enforce an energy budget against a measurement.
||| Returns 0 (Ok) if within budget, 5 (BudgetExceeded) if over it; other codes
||| report a failed call.
export
%foreign "C:eclexiaiser_enforce_energy_budget, libeclexiaiser"
prim__enforceEnergyBudget : Bits64 -> Bits64 -> Bits64 -> PrimIO Bits32

||| Wrapper: check energy measurement against budget
export
enforceEnergyBudget : Handle -> EnergyBudget -> (measuredUj : Bits64) -> IO (Either Result ())
enforceEnergyBudget h budget measured = do
  result <- primIO (prim__enforceEnergyBudget h.ptr budget.limitMicrojoules measured)
  pure $ case result of
    0 => Right ()
    5 => Left BudgetExceeded
    _ => Left Error

||| Enforce a carbon limit against a measurement.
||| Returns 0 (Ok) if within limit, 6 (CarbonLimitExceeded) if over it; other
||| codes report a failed call.
export
%foreign "C:eclexiaiser_enforce_carbon_limit, libeclexiaiser"
prim__enforceCarbonLimit : Bits64 -> Bits64 -> Bits64 -> PrimIO Bits32

||| Wrapper: check carbon measurement against limit
export
enforceCarbonLimit : Handle -> (limitMgCO2 : Bits64) -> (measuredMgCO2 : Bits64) -> IO (Either Result ())
enforceCarbonLimit h limit measured = do
  result <- primIO (prim__enforceCarbonLimit h.ptr limit measured)
  pure $ case result of
    0 => Right ()
    6 => Left CarbonLimitExceeded
    _ => Left Error

||| Pass a composite resource bound (energy + carbon + time + memory) and the
||| measured values. The Zig side compares energy and carbon only; it ignores
||| time and memory.
export
%foreign "C:eclexiaiser_enforce_resource_bound, libeclexiaiser"
prim__enforceResourceBound : Bits64 -> Bits64 -> Bits64 -> Bits64 -> Bits64 -> Bits64 -> Bits64 -> Bits64 -> Bits64 -> PrimIO Bits32

||| Wrapper: pass all four dimensions (only energy and carbon are compared)
export
enforceResourceBound : Handle -> ResourceBound -> ResourceBound -> IO (Either Result ())
enforceResourceBound h bound measured = do
  result <- primIO (prim__enforceResourceBound
    h.ptr
    bound.energyLimitUj bound.carbonLimitMgCO2 bound.timeLimitUs bound.memoryLimitBytes
    measured.energyLimitUj measured.carbonLimitMgCO2 measured.timeLimitUs measured.memoryLimitBytes)
  pure $ case result of
    0 => Right ()
    5 => Left BudgetExceeded
    6 => Left CarbonLimitExceeded
    _ => Left Error

--------------------------------------------------------------------------------
-- Sustainability Report Generation
--------------------------------------------------------------------------------

||| Generate a sustainability report from all accumulated measurements.
||| The report struct is written to the provided buffer pointer. The Zig side
||| writes 0 as the renewable percentage.
export
%foreign "C:eclexiaiser_generate_report, libeclexiaiser"
prim__generateReport : Bits64 -> Bits64 -> PrimIO Bits32

||| Wrapper: generate sustainability report
export
generateReport : Handle -> (reportBufferPtr : Bits64) -> IO (Either Result ())
generateReport h buf = do
  result <- primIO (prim__generateReport h.ptr buf)
  pure $ case result of
    0 => Right ()
    4 => Left NullPointer
    _ => Left Error

||| Export a sustainability report as JSON string.
||| The C string is allocated by the library; the wrapper below frees it.
export
%foreign "C:eclexiaiser_report_to_json, libeclexiaiser"
prim__reportToJson : Bits64 -> PrimIO Bits64

||| Wrapper: get report as JSON
export
reportToJson : Handle -> IO (Maybe String)
reportToJson h = do
  ptr <- primIO (prim__reportToJson h.ptr)
  if ptr == 0
    then pure Nothing
    else do
      let str = prim__getString ptr
      primIO (prim__freeString ptr)
      pure (Just str)
  where
    %foreign "support:idris2_getString, libidris2_support"
    prim__getString : Bits64 -> String
    %foreign "C:eclexiaiser_free_string, libeclexiaiser"
    prim__freeString : Bits64 -> PrimIO ()

--------------------------------------------------------------------------------
-- Error Handling
--------------------------------------------------------------------------------

||| Get last error message
export
%foreign "C:eclexiaiser_last_error, libeclexiaiser"
prim__lastError : PrimIO Bits64

||| Retrieve last error as string
export
lastError : IO (Maybe String)
lastError = do
  ptr <- primIO prim__lastError
  if ptr == 0
    then pure Nothing
    else pure (Just (prim__getErrorString ptr))
  where
    %foreign "support:idris2_getString, libidris2_support"
    prim__getErrorString : Bits64 -> String

||| Get error description for result code
export
errorDescription : Result -> String
errorDescription Ok = "Success"
errorDescription Error = "Generic error"
errorDescription InvalidParam = "Invalid parameter"
errorDescription OutOfMemory = "Out of memory"
errorDescription NullPointer = "Null pointer"
errorDescription BudgetExceeded = "Energy budget exceeded"
errorDescription CarbonLimitExceeded = "Carbon intensity limit exceeded"
errorDescription CounterUnavailable = "Hardware energy counter not available"

--------------------------------------------------------------------------------
-- Version Information
--------------------------------------------------------------------------------

||| Get library version
export
%foreign "C:eclexiaiser_version, libeclexiaiser"
prim__version : PrimIO Bits64

||| Get version as string
export
version : IO String
version = do
  ptr <- primIO prim__version
  pure (prim__versionString ptr)
  where
    %foreign "support:idris2_getString, libidris2_support"
    prim__versionString : Bits64 -> String

--------------------------------------------------------------------------------
-- Utility Functions
--------------------------------------------------------------------------------

||| Check if the library handle is initialized
export
%foreign "C:eclexiaiser_is_initialized, libeclexiaiser"
prim__isInitialized : Bits64 -> PrimIO Bits32

||| Check initialization status
export
isInitialized : Handle -> IO Bool
isInitialized h = do
  result <- primIO (prim__isInitialized h.ptr)
  pure (result /= 0)

||| Check which energy counter type is available (0=RAPL, 1=IPMI, 2=estimate)
export
%foreign "C:eclexiaiser_counter_type, libeclexiaiser"
prim__counterType : Bits64 -> PrimIO Bits32

||| Get the available counter type
export
counterType : Handle -> IO Bits32
counterType h = primIO (prim__counterType h.ptr)
