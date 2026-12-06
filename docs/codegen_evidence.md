# Generated-code and Model Advisor evidence

## Build settings

All test models copy the `toolkit_test` configuration (`ToolkitERT`). Consumers use the strict
`ToolkitERT` in `toolkit.sldd`, which differs only in the two diagnostics.

| Setting | Value |
|---------|-------|
| System target | `ert.tlc` |
| Device | ARM Compatible -> ARM Cortex-M (int / long 32 bit, long long on) |
| Signed integer division rounds to | Zero |
| Arithmetic right shift of signed integers | on (but signed shifts are not used, MISRA) |
| Portable word sizes | on (SIL); off in `ToolkitERT_PIL` |
| Non-finite support | off |
| Code interface | Nonreusable function |
| Solver | fixed-step discrete 0.01 s, single-tasking |
| Default parameter behaviour | Inlined |
| Integer overflow / saturation diagnostics | per model, see README "Code generation settings" (`testDiagnostics`) |

## Automated audit (`tests/toolkit_checks_test.m`, `testIntegerCode`)

Built for: `math_test` (lib_math), `bits_test` (lib_bits, lib_can), `signal_test` (lib_signal),
`timers_test` (lib_timers) and `lib_test` (lib_logic). The audit reads every generated
`.c` / `.h` of the model plus each `_sharedutils` file it includes, except `rtwtypes.h`, which
only declares the platform typedefs. Comments and string literals are removed first, so
names in comments and blocks do not match. No file may contain any of these:

| Pattern | Catches |
|---------|---------|
| `float`, `double`, `real_T`, `real32_T`, `real64_T`, `creal_T` | floating-point types |
| `int64_T`, `uint64_T`, `long long` | 64-bit arithmetic |
| `#include <math.h>`, `sin(` `cos(` `sqrt(` `exp(` `log(` `pow(` `floor(` ... (+ `f` variants) | libm calls |
| `asr_s<n>` | signed-shift helpers (MISRA config: signed shifts off) |

Result 2026-12-05, R2025b, clean `work/codegen`: no matches in any of the five models
(`buildtool check`).

## Model Advisor (MAB / MISRA / high-integrity)

Model Advisor skips the contents of masked subsystems. Library blocks are therefore checked in a
harness copy with links broken and masks deleted (CLAUDE.md "Pitfalls"). It was not re-run for
this change. These dispositions were recorded when the libraries were built:

| Check | Status | Disposition |
|-------|--------|-------------|
| hisl_0019 | flagged | False positive on `bitsra` loops in the CORDIC (`SinCosCordic`, `Atan2Cordic`) and exp2 / exp cores (`exp2_q30`, `to_u32`). Every operand is `uint32` and the code is a plain unsigned `>>`. Reported to MathWorks; not fixable by renaming or retyping. |
| hisl_0073 | incomplete | The check cannot resolve dictionary types. |
| db_0112 | not met | Zero-based indexing cannot be met by a MATLAB Function block. |
| hisl_0003 / 0028 / 0067 / 0101 | need an atomic subsystem | Run in a harness with the block in an atomic subsystem (Design Verifier). |
| jc_0903 / db_0032 / db_0042 | layout | Checked on a copy with links broken (`mab_attributes` spread step, forced Goto/From list). |

Open item: a scripted Advisor run (broken-link copies of each library, results per check ID)
whose report replaces this table.
