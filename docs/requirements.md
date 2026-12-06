# Requirements and test index

Stable IDs for the behaviour consumers rely on, each mapped to the block, the independent
oracle and the test that checks it. Test cases are in `tests/toolkit_test.mldatx` (suite /
case, instance names in the suite's builder) or in `tests/toolkit_checks_test.m` (function).
All Test Manager cases compare with zero tolerance. MIL, SIL and PIL use the same baseline.

| ID | Requirement | Block(s) | Oracle | Tests |
|----|-------------|----------|--------|-------|
| TMR-001 | Q switches at the task step where ET >= PT, i.e. `ceil(PT / TaskRate)` steps after the triggering IN. A preset that is not a multiple of TaskRate is rounded up from its physical value. | `lib_timers/*` | `timer_oracle.m`; `ticks()` in `build_timers_test.m` (physical time) | Timers_MIL/SIL/PIL: `TON_4ms`, `TON_14ms`, `DEB_14ms`, `TON_ts2`, `TON_tsp`, `TON_cal` |
| TMR-002 | A preset that rounds above the time type maximum is rejected (`lib_timers:PTRange`). The largest representable preset still expires. | `lib_timers/*` (mask) | - | `testTimerPresetRoundsPastMax`; Timers: `TON_max` |
| TMR-003 | ET saturates at the type maximum (u16 at 0.01 s: 655.35 s) without an overflow or saturation diagnostic, and the timer still switches afterwards. | `lib_timers/*` (chart) | `timer_oracle.m` (`add` saturates) | Timers: `MOO_u16`, `*_u16` over the 656 s hold at the end of the input |
| TMR-004 | R wins over IN. While R is true the outputs are those of power-up. | `lib_timers/*` | `timer_oracle.m` | Timers: every `ShowR` instance |
| SIG-001 | RangeCheck / GradientCheck flag a value outside its limits or rate and output the substitute. | `lib_signal/RangeCheck`, `GradientCheck` | `rangechk`, `gradchk` in `build_signal_test.m` | Signal: `RC_*`, `GC_*` |
| SIG-002 | A gain is realised as n/d within 1e-4 relative error, or the configuration is rejected. | `lib_signal/PI`, `LimitedIntegrator`, `LinearScale` | `pictl`, `limint` with the expected n/d | Signal: `PI_k`, `LI_k`; `testSignalGainUnrepresentable` |
| SIG-004 | SignalQualifier: a good sample (fresh AND ok) is VALID at once, also when unchanged; without good samples the last good value stays VALID for Timeout, is held as SUBSTITUTED for Hold, then replaced by Subst (INVALID); NOT_AVAILABLE before the first good sample. | `lib_signal/SignalQualifier` | `qualify` in `build_signal_test.m` | Signal: `SQ_a`, `SQ_b`, `SQ_v`; `testQualifierTimes` |
| SIG-005 | A consumer model linking only `toolkit.sldd` with the strict `ToolkitERT` builds and runs: qualified temperature -> PI heater, heater off while the temperature is not usable. | `examples/temp_control` | oracle in `build_temp_control.m` | `testConsumerExample` (MIL, SIL) |
| SIG-003 | Invalid map and type configurations are rejected (repeated breakpoints, word length other than 8/16). | `lib_signal/*` (mask) | - | `testLookupRepeatedBreakpoint`, `testSignalWordLength` |
| ARI-001 | A decimal multiply is the exact `trunc(x * y / 10^n)` (Product, `Simplest`); `mulx` is correctly rounded. | `toolkit_types_test` cases | `types_test_oracle`, `mixed_test_oracle` (int64) | DataTypes: MIL/SIL_vs_oracle, `DataTypes_PIL` |
| ARI-002 | Division by zero saturates to the type limit. | `toolkit_test`, `toolkit_types_test` | MIL baseline / `types_test_oracle` | Arithmetic: MIL/SIL; DataTypes |
| ARI-003 | Cross-family arithmetic (`mixc` rows) gives the exact result in the target type. | `toolkit_types_test/mix_*` | `mixed_test_oracle` | DataTypes |
| CAN-001 | Intel / Motorola signals of 1..32 bits pack and unpack bit-exactly in frames of 1..64 bytes, up to the last bit of the frame. | `lib_can/CanSignalPack`, `CanSignalUnpack` | `fieldbits` in `build_bits_test.m` (bit by bit) | Bits: `CU_*`, `CP_*`, `CU_fd*`, `CP_fd*`; hand vector asserted in the builder |
| CAN-002 | A field extending past the frame is rejected (`lib_field:Range`). | `lib_can/*`, `lib_bits/BitField*` | - | `testCanFieldPastFrame` |
| MTH-001 | `Ln` rejects an InputStep that is zero, negative or not finite (`lib_math:InputStep`). | `lib_math/Ln` | - | `testLnInputStep` |
| MTH-002 | Each exp wrapper meets its error bound with both methods. | `lib_math/Exp2`, `Exp2U32`, `Exp`, `ExpU32` | `exp2_q30`, `exp_dec` | Math: `E2`, `E2_20`, `E2U`, `E2U_12`, `EX`, `EX_12`, `EXU`, `EXU_20` |
| INT-001 | The exported enums keep their literals, values and storage type (`sldd/enums_manifest.csv`). | `enums.sldd` | manifest | `testEnumManifest`, `testEnumOutputsMatchDictionary` |
| INT-002 | Library code is integer-only: no floating types, libm, 64-bit types or signed-shift helpers. | lib_math, lib_bits, lib_can, lib_signal, lib_timers, lib_logic | - | `testIntegerCode` |
| CFG-001 | Library tests run with overflow and saturation as errors. The documented exceptions hold in every harness copy. Consumers get the strict `ToolkitERT`. | test models, `toolkit.sldd` | README "Code generation settings" | `testDiagnostics`, `testStrictConsumerConfig` |

## Structural coverage

`toolkit_checks_test/testTimerCoverage` simulates `timers_test` on its test input (66410 steps)
with decision, condition and MC/DC coverage (Simulink Coverage). It fails if any figure drops
below the floor below. The Test Manager cases do not record coverage: collecting it from the
SIL harnesses errors in Test Manager (R2025b). The figures are the sum over the 38 `TimerChart`
instances, measured 2026-12-05:

| Metric | Covered | Total | % |
|--------|--------:|------:|--:|
| Decision | 793 | 1641 | 48 |
| Condition | 248 | 652 | 38 |
| MC/DC | 46 | 326 | 14 |

Each instance runs with fixed parameters, so instance-level coverage cannot reach 100%. A
constant PT never toggles `PT == 0`, and a constant mode leaves the other modes of a
`TimerCore` chart unreached. The lowest figures are in `CORE_tof` / `CORE_deb` (all eight
modes in one chart, two used) and in MC/DC of the PT comparisons. Raising MC/DC means
instances whose PT input port is driven across 0 / below ET / above ET in every mode. The
input-port instances (`*_in`) already reach the highest coverage per mode.
