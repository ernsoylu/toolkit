# toolkit

Simulink project with shared fixed-point data types and math constants for
embedded code generation (Embedded Coder, ARM Cortex-M), plus MIL/SIL tests that
check every type against exact math.

Requires MATLAB/Simulink R2025b with Embedded Coder, Fixed-Point Designer and
Simulink Test, and a C compiler for SIL (`mex -setup C`).

## Layout

```
toolkit.prj                 Simulink project (open this first)
sldd/
  datatypes.sldd            264 fixed-point types  -> datatype.h
  externs.sldd              13 math constants      -> externs.h / externs.c
  enums.sldd                enumerations (empty)
  toolkit.sldd              references datatypes + externs + enums
tests/
  toolkit_test.sldd         references toolkit.sldd (used by both test models)
  toolkit_test.slx          arithmetic examples, MIL + SIL harnesses
  toolkit_types_test.slx    every type x {add, sub, mul, div, mulx, neg, abs} + externs
  toolkit_test.mldatx       Simulink Test file (suites Arithmetic, DataTypes)
  *.mat                     test inputs, baseline, oracle
  build_types_test.m        regenerates toolkit_types_test + input + oracle
  types_test_oracle.m       exact integer reference ("oracle")
  types_test_check.m        pass/fail rules used by the DataTypes suite
lib/, script/               reserved for libraries and scripts
work/                       cache + generated code (git-ignored)
```

Models link to dictionaries by file name. Link a model to `toolkit.sldd` (or a
dictionary that references it) to use all types and constants.

## Data types (`datatypes.sldd`)

All types are `Simulink.NumericType` with `IsAlias = true`, `DataScope = Exported`,
`HeaderFile = datatype.h`. Each family exists as `_u8 _s8 _u16 _s16 _u32 _s32`,
except `TimeScal` and `AbsTempScal` (unsigned only: `_u8 _u16 _u32`).

| Family          | Step    | Example range                          |
|-----------------|---------|----------------------------------------|
| `TimeScal0p1`   | 0.1 s   | `TimeScal0p1_u16`: 0 .. 6553.5 s       |
| `TimeScal0p01`  | 0.01 s  | `TimeScal0p01_u32`: 0 .. 42949672.95 s |
| `TimeScal0p001` | 0.001 s | `TimeScal0p001_u32`: 0 .. 4294967.295 s|
| `LenScal0p1`    | 0.1 m   | `LenScal0p1_s16`: -3276.8 .. 3276.7 m  |
| `LenScal0p01`   | 0.01 m  | `LenScal0p01_s16`: -327.68 .. 327.67 m |
| `LenScal0p001`  | 0.001 m | `LenScal0p001_s32`: -2147483.648 .. 2147483.647 m |
| `LenScal0p0001` | 0.0001 m | `LenScal0p0001_s32`: -214748.3648 .. 214748.3647 m |
| `LenScal0p00001`| 0.00001 m | `LenScal0p00001_s32`: -21474.83648 .. 21474.83647 m |
| `UScal0p1` / `0p01` / `0p001`  | 0.1 / 0.01 / 0.001 V  | `UScal0p01_s16`: -327.68 .. 327.67 V   |
| `uUScal0p1` / `0p01` / `0p001` | 0.1 / 0.01 / 0.001 mV | `uUScal0p1_s16`: -3276.8 .. 3276.7 mV  |
| `EScal0p1` / `0p01` / `0p001`  | 0.1 / 0.01 / 0.001 J  | `EScal0p1_s32`: -214748364.8 .. 214748364.7 J |
| `TempScal0p1` / `0p01` / `0p001`    | 0.1 / 0.01 / 0.001 degC | `TempScal0p01_s16`: -327.68 .. 327.67 degC |
| `AbsTempScal0p1` / `0p01` / `0p001` | 0.1 / 0.01 / 0.001 K    | `AbsTempScal0p01_u16`: 0 .. 655.35 K |
| `PresScal0p1` / `0p01` / `0p001`    | 0.1 / 0.01 / 0.001 Pa   | `PresScal0p1_u32`: 0 .. 429496729.5 Pa |
| `bPresScal0p1` / `0p01` / `0p001`   | 0.1 / 0.01 / 0.001 bar  | `bPresScal0p001_u16`: 0 .. 65.535 bar |
| `kPresScal0p1` / `0p01` / `0p001`   | 0.1 / 0.01 / 0.001 kPa  | `kPresScal0p1_u16`: 0 .. 6553.5 kPa |
| `MPresScal0p1` / `0p01` / `0p001`   | 0.1 / 0.01 / 0.001 MPa  | `MPresScal0p001_u16`: 0 .. 65.535 MPa |
| `CurScal0p1` / `0p01` / `0p001`     | 0.1 / 0.01 / 0.001 A    | `CurScal0p01_s16`: -327.68 .. 327.67 A |
| `mCurScal0p1` / `0p01` / `0p001`    | 0.1 / 0.01 / 0.001 mA   | `mCurScal0p1_s16`: -3276.8 .. 3276.7 mA |
| `IntScal`       | 1       | `IntScal_u8`: 0 .. 255                 |
| `NumScal0p1`    | 0.1     | `NumScal0p1_u8`: 0.0 .. 25.5           |
| `NumScal0p01`   | 0.01    | `NumScal0p01_s16`: -327.68 .. 327.67   |
| `NumScal0p001`  | 0.001   | `NumScal0p001_u16`: 0 .. 65.535        |
| `NumScal0p0001` | 0.0001  | `NumScal0p0001_u16`: 0 .. 6.5535       |
| `NumScal0p00001`| 0.00001 | `NumScal0p00001_u16`: 0 .. 0.65535     |

Generated code: `typedef int16_T NumScal0p01_s16;` etc. Only types a model uses
appear in its `datatype.h`.

## Constants (`externs.sldd`)

`Simulink.Parameter`, storage class `ExportToFile`, declared in `externs.h`,
defined in `externs.c`. Type rule: the most precise **16-bit** type if its relative
error is below 1e-4, otherwise 32-bit. A 16-bit constant keeps a 16x16 multiply in
32-bit arithmetic; a 32-bit constant forces 64-bit math on the target.

| Name        | Value       | Type                 | Stored       | Rel. error |
|-------------|-------------|----------------------|--------------|------------|
| `PI`        | 3.14159265  | `NumScal0p0001_u16`  | 3.1416       | 2.3e-6     |
| `TWO_PI`    | 6.28318531  | `NumScal0p0001_u16`  | 6.2832       | 2.3e-6     |
| `HALF_PI`   | 1.57079633  | `NumScal0p0001_u16`  | 1.5708       | 2.3e-6     |
| `INV_PI`    | 0.31830989  | `NumScal0p00001_u16` | 0.31831      | 3.6e-7     |
| `EULER`     | 2.71828183  | `NumScal0p0001_u16`  | 2.7183       | 6.7e-6     |
| `SQRT2`     | 1.41421356  | `NumScal0p0001_u16`  | 1.4142       | 9.6e-6     |
| `INV_SQRT2` | 0.70710678  | `NumScal0p0001_u16`  | 0.7071       | 9.6e-6     |
| `LN2`       | 0.69314718  | `NumScal0p0001_u16`  | 0.6931       | 6.8e-5     |
| `RAD2DEG`   | 57.2957795  | `NumScal0p001_u16`   | 57.296       | 3.8e-6     |
| `DEG2RAD`   | 0.01745329  | `NumScal0p00001_u16` | 0.01745      | 1.9e-4     |
| `SQRT3`     | 1.73205081  | `NumScal0p0001_u16`  | 1.7321       | 2.8e-5     |
| `INV_SQRT3` | 0.57735027  | `NumScal0p00001_u16` | 0.57735      | 4.7e-7     |
| `GRAVITY`   | 9.80665     | `NumScal0p001_u16`   | 9.807        | 3.6e-5     |

## Arithmetic rules

Tested for all 264 types, MIL and SIL bit-identical:

| Operation | Block setup | Result |
|-----------|-------------|--------|
| add, sub, neg, abs | output = same type, saturate on | exact |
| div | Divide, `RndMeth = Nearest`, saturate on | correctly rounded |
| **mul (default)** | Product, **`RndMeth = Simplest`**, saturate on | `trunc(x*y / 10^n)`, error < 1 step, one integer division in C |
| mul, rounded (`mulx`) | Product into exact wide type `fixdt(s, 2*wl, 10^-2n)` -> Data Type Conversion, `Nearest` | error <= 0.5 step |

- Use the default `mul` for one-shot calculations. Use `mulx` where many products
  are accumulated (integrators, filters, counters): truncation biases unsigned
  results by -0.5 step on average.
- Do not use a single Product block with `Nearest` for decimal types: Simulink
  approximates the 1/10^n rescale and the result can be off by up to 1.5 steps.
- Divide by zero saturates to max (x >= 0) or min (x < 0) without any flag.
- Model setting `UseDivisionForNetSlopeComputation =
  UseDivisionForReciprocalsOfIntegersOnly` is required for the `mul` behaviour above.

## Code generation settings

`ert.tlc`, ARM Cortex-M (`long long` enabled, portable word sizes for SIL),
fixed-step discrete 0.01 s, single-tasking, non-reusable function interface,
inlined parameters, no non-finites / continuous time / MAT-file logging,
MISRA-style parentheses and casts, shared utility functions.

## Running the tests

```matlab
openProject('toolkit.prj')
results = runtests('tests/toolkit_test.mldatx')
```

| Suite | Test case | Checks |
|-------|-----------|--------|
| Arithmetic | `MIL_baseline` | `toolkit_test` vs `toolkit_test_baseline.mat`, zero tolerance |
| Arithmetic | `SIL_vs_MIL_baseline` | generated code vs the same baseline |
| DataTypes | `MIL_vs_oracle` | `toolkit_types_test` vs exact oracle (`types_test_check`) |
| DataTypes | `SIL_vs_oracle` | generated code vs exact oracle |

Inputs run at 0.01 s for 2.55 s (DataTypes: 256 samples per type, edge values
min/max/0/+-1 step/+-1.0 crossed, plus random values).

After adding or changing a type or constant, regenerate the types test:

```matlab
run('tests/build_types_test.m')   % rebuilds model, harnesses, input and oracle
```

## Known gaps

- Exact .5 ties may round either way with decimal steps (affects `mulx` only).
- 38 types cannot represent 1.0 (8-bit `0p001`/`0p0001`/`0p00001`, 16-bit
  `0p00001`, in every family that has them, plus `TimeScal0p001_u8` and `AbsTempScal0p001_u8`);
  multiplying within these types only shrinks values.
- 32-bit decimal multiplication needs a 64-bit division (library call on Cortex-M).
- `DEG2RAD` would need a 0.000001 step for < 1e-4 relative error.
- `enums.sldd` is empty; mixed-family arithmetic (e.g. `0p1 x 0p01`) is not tested.
