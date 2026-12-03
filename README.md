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
  datatypes.sldd            873 fixed-point types  -> datatype.h
  externs.sldd              20 constants           -> externs.h / externs.c
  enums.sldd                4 enumerations         -> enums.h
  toolkit.sldd              references datatypes + externs + enums
tests/
  toolkit_test.sldd         references toolkit.sldd (used by both test models)
  toolkit_test.slx          arithmetic examples, MIL + SIL harnesses
  toolkit_types_test.slx    every distinct scaling x {add, sub, mul, div, mulx, neg, abs} + externs
  toolkit_test.mldatx       Simulink Test file (suites Arithmetic, DataTypes, Library, Timers)
  *.mat                     test inputs, baseline, oracle
  build_types_test.m        regenerates toolkit_types_test + input + oracle
  types_test_oracle.m       exact integer reference ("oracle"), same-type arithmetic
  mixed_test_oracle.m       exact reference for cross-family arithmetic
  types_test_check.m        pass/fail rules used by the DataTypes suite
  lib_test.slx              every lib_logic block, MIL + SIL harnesses
  build_lib_test.m          regenerates lib_test + input + baseline + "Library" suite
  timers_test.slx           lib_timers blocks in all modes/options, MIL + SIL harnesses
  build_timers_test.m       regenerates timers_test + input + baseline + "Timers" suite
  timer_oracle.m            independent reference of every timer mode
  types_test_key.m          scaling identity (signedness, word length, slope, bias)
script/
  add_type_family.m         creates a type family in datatypes.sldd
  build_lib_logic.m         rebuilds the contents of the lib_logic blocks
  build_lib_timers.m        recreates lib_timers + lib_timers_core
lib/
  lib.slx                   top block library (Library Browser: "toolkit"), opens:
  lib_logic.slx               edge detection, SR latch
  lib_timers.slx              timer blocks (masked, link to lib_timers_core)
  lib_timers_core.slx         TimerChart Stateflow charts (one per mode set)
  timer_mask_init.m         shared mask initialization of the timer blocks
  slblocks.m                registers lib.slx in the Library Browser
work/                       cache + generated code (git-ignored)
```

Models link to dictionaries by file name. Link a model to `toolkit.sldd` (or a
dictionary that references it) to use all types and constants.

## Data types (`datatypes.sldd`)

All types are `Simulink.NumericType` with `IsAlias = true`, `DataScope = Exported`,
`HeaderFile = datatype.h`, and a Description with unit, step and range. Name:
`<Family>0p<digits>_<u|s><8|16|32>`, e.g. `kPowScal0p01_s16` = kW, step 0.01, int16
(-327.68 .. 327.67 kW). Steps are 0p1 / 0p01 / 0p001 unless noted. "u" = unsigned
variants only (`_u8 _u16 _u32`); otherwise all six (`_u8 _s8 _u16 _s16 _u32 _s32`).

| Quantity | Families (unit) |
|----------|-----------------|
| Generic | `IntScal` (step 1), `NumScal` (0p1 .. 0p00001) |
| Time | `TimeScal` (s) u |
| Length | `LenScal` (m, 0p1 .. 0p00001) |
| Angle | `AngScal` (rad, 0p1 .. 0p00001), `degAngScal` (deg) |
| Angular speed | `AngVelScal` (rad/s), `rpmScal` (rpm) |
| Speed | `VelScal` (m/s), `kmhVelScal` (km/h) |
| Acceleration | `AccScal` (m/s^2) |
| Force / torque | `ForceScal` (N), `kForceScal` (kN), `TrqScal` (Nm) |
| Frequency | `FreqScal` (Hz) u, `kFreqScal` (kHz) u |
| Ratio | `PctScal` (%) |
| Voltage | `UScal` (V), `mUScal` (mV) |
| Current | `CurScal` (A), `mCurScal` (mA) |
| Resistance | `ResScal` (Ohm) u, `mResScal` (mOhm) u |
| Inductance | `uIndScal` (uH) u, `mIndScal` (mH) u |
| Charge | `ChgScal` (C = A*s, for coulomb counting), `AhChgScal` (Ah), `mAhChgScal` (mAh) |
| Power | `mPowScal` (mW), `PowScal` (W), `kPowScal` (kW), `MegaPowScal` (MW) |
| Energy | `mEScal` (mJ), `EScal` (J), `kEScal` (kJ), `MegaEScal` (MJ), `WhEScal` (Wh), `kWhEScal` (kWh) |
| Temperature | `TempScal` (degC), `AbsTempScal` (K) u |
| Pressure | `PresScal` (Pa), `kPresScal` (kPa), `MegaPresScal` (MPa), `bPresScal` (bar) |
| Mass | `MassScal` (kg) u, `gMassScal` (g) u |
| Volume / flow | `VolScal` (L) u, `FlowScal` (L/min), `m3sFlowScal` (m^3/s, 0p1 .. 0p00001) |
| Mass flow / density | `MFlowScal` (kg/s), `gMFlowScal` (g/s), `DensScal` (kg/m^3) u |
| Humidity | `HumScal` (%RH) u |

Add a family with `add_type_family(family, quantity, unit, digits, signs)` from
`script/`, e.g. `add_type_family('TrqScal','Torque','Nm',1:3)` or
`add_type_family('FreqScal','Frequency','Hz',1:3,0)` (unsigned only).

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
| `WH2J`      | 3600        | `NumScal0p1_u16`     | 3600         | 0          |
| `AH2C`      | 3600        | `NumScal0p1_u16`     | 3600         | 0          |
| `KMH2MS`    | 0.27777778  | `NumScal0p00001_u16` | 0.27778      | 8.0e-6     |
| `MS2KMH`    | 3.6         | `NumScal0p0001_u16`  | 3.6          | 0          |
| `RPM2RADS`  | 0.10471976  | `NumScal0p00001_u16` | 0.10472      | 2.3e-6     |
| `RADS2RPM`  | 9.54929659  | `NumScal0p001_u16`   | 9.549        | 3.1e-5     |
| `DEGC2K`    | 273.15      | `NumScal0p01_u16`    | 273.15       | 0          |

Unit conversion: multiply by the factor (`v_ms = v_kmh * KMH2MS`), except
temperature, which is an offset: `T_K = T_degC + DEGC2K`, `T_degC = T_K - DEGC2K`.

## Enumerations (`enums.sldd`)

`Simulink.data.dictionary.EnumTypeDefinition`, storage `uint8`, exported to
`enums.h`, C names prefixed with the type (`OpMode_RUN`). Default = first value.

| Type | Values |
|------|--------|
| `OpMode` | OFF=0, INIT, STANDBY, RUN, DEGRADED, FAULT, SHUTDOWN=6 |
| `SigQual` | INVALID=0, VALID, SUBSTITUTED, NOT_AVAILABLE=3 |
| `FaultLevel` | NONE=0, INFO, WARNING, ERROR, FATAL=4 |
| `TimerMode` | TON=0, TOF, TP, TPR, TONR, DEB, BLINK, MINONOFF=7 (lib_timers chart mode) |

Project-specific fault codes belong in their own enum, not in `FaultLevel`.

## Arithmetic rules

Tested on the 36 distinct scalings (`IntScal`, `NumScal`), MIL and SIL bit-identical.
Unit families are aliases of the same scalings, so the same rules apply to all 873
types; `types_test_check` fails if any type has a scaling that is not tested.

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

### Cross-family arithmetic

The same block setups work when operands and result have different units and steps
(output type = the result family). Tested bit-exact, MIL and SIL, against
`mixed_test_oracle` (`mixc` table in `build_types_test.m`):

| Case | Operation | Types (x, y -> z) |
|------|-----------|-------------------|
| `P_UI`, `P_UIx` | W = V * A (`mul`, `mulx`) | `UScal0p01_s16`, `CurScal0p01_s16` -> `PowScal0p1_s32` |
| `E_Pt` | kJ = kW * s | `kPowScal0p01_s16`, `TimeScal0p01_u16` -> `kEScal0p01_s32` |
| `Q_It` | C = A * s (coulomb counting step) | `CurScal0p01_s16`, `TimeScal0p001_u16` -> `ChgScal0p001_s32` |
| `s_vt` | m = m/s * s (`mulx`) | `VelScal0p01_s16`, `TimeScal0p01_u16` -> `LenScal0p001_s32` |
| `I_UR` | A = V / Ohm (`div`) | `UScal0p01_s16`, `ResScal0p001_u16` -> `CurScal0p01_s16` |
| `L_add` | m + m, different steps | `LenScal0p001_s16`, `LenScal0p01_s16` -> `LenScal0p01_s16` |
| `v_kmh`, `w_rpm` | km/h -> m/s, rpm -> rad/s (`mulx`) | x * `KMH2MS` / `RPM2RADS` |
| `E_Wh`, `Q_Ah` | Wh -> J, Ah -> C | x * `WH2J` / `AH2C` |
| `T_K`, `T_C` | degC <-> K | x +/- `DEGC2K` |

Results that need rounding (`mulx`, `div`, `add`) may resolve an exact .5 tie either
way; everything else is bit-exact.

## Block library (`lib/lib.slx`)

Drag blocks from the Library Browser entry **toolkit** (links stay updated). `lib.slx`
only holds the two sub-libraries **Logic** (`lib_logic.slx`) and **Timers**
(`lib_timers.slx`); its forwarding table redirects old `lib/RisingEdge` ... links to
`lib_logic`.

Blocks follow MAB: inports left / outports right, orthogonal named lines (lines from
inports and chart outputs show the propagated name), descriptive block names, Unit
Delay `IC`/`Ts` shown, a Description on every block and chart, and a description
annotation in every block (`Input:` / `Description:` / `Output:`, in that order).

### Logic (`lib_logic.slx`)

Boolean in, boolean out, inherited sample time. Contents are rebuilt by
`script/build_lib_logic.m` (masks are kept).

**Edge detection**

| Block | Output | Mask parameter |
|-------|--------|----------------|
| `RisingEdge` | `u AND NOT u(k-1)`: true for one step on false -> true | `IC` |
| `FallingEdge` | `NOT u AND u(k-1)`: true for one step on true -> false | `IC` |
| `Edge` | `u XOR u(k-1)`: true for one step on any change | `IC` |

`IC` is the input value assumed before the first step (default 0). With `IC = 0`, an
input that starts true gives a rising edge at t = 0; use `IC = 1` to suppress it.

**Latch: `SRLatch`** (inputs S, R; output Q, optional Q_not)

| Parameter | Options | Meaning |
|-----------|---------|---------|
| Dominance | **Reset dominant** (default), Set dominant | result when S and R are both true |
| IC | 0 (default) / 1 | initial Q |
| Show Q_not output | off (default) / on | adds output port `Q_not = NOT Q` |

- Set dominant: `Q = S OR (Q(k-1) AND NOT R)`; reset dominant: `Q = NOT R AND (S OR Q(k-1))`.
- Icon: inputs `S`/`R`, title **SR**, caption "set dominant" / "reset dominant".
- Reset dominant is the default because "off wins" is the safe choice for most
  enable/run latches. The selected variant is fixed at code generation: the code
  contains only that equation.

### Timers (`lib_timers.slx`)

Discrete timers on one Stateflow design (`TimerChart`, mode `TimerMode`). Boolean `IN`,
boolean `Q`; optional reset input `R`, elapsed-time output `ET`, and `PT`/`PT_off` as
input ports.

| Block | Mode | Behaviour |
|-------|------|-----------|
| `TON` | TON | on-delay: Q = 1 once IN has been true for PT; IN false clears Q and ET |
| `TOF` | TOF | off-delay: Q = 1 while IN and for PT after IN falls |
| `TP` | TP / TPR | pulse of exactly PT on a rising IN; *Retriggerable*: a rising IN restarts it |
| `TONR` | TONR | retentive on-delay: ET counts while IN, kept while not; Q until R (R always shown) |
| `Debounce` | DEB | Q takes IN's value after IN kept it for PT (false->true) / PT_off (true->false); Q starts at IC |
| `Blinker` | BLINK | while IN: Q = 1 for PT, 0 for PT_off, repeated (on first) |
| `MinOnOff` | MINONOFF | Q follows IN, but stays on >= PT and off >= PT_off; *Min off-time at start* applies them from power-up |
| `Watchdog` | TON on `IN == IN(k-1)` | Q = 1 when IN (any type) has not changed for PT |
| `TimerCore` | selectable | the full chart, mode chosen in the mask |

**Common mask parameters**

| Parameter | Default | Meaning |
|-----------|---------|---------|
| PT (`PT_off`) | 1 s | preset time: literal or `Simulink.Parameter` (appears as a global in the code) |
| TaskRate | 0.01 s | chart sample time; positive multiple of 1 ms (literal or `Simulink.Parameter`) |
| Time word length | 32 | 16 or 32 bit for ET/PT/PT_off |
| PT source | Parameter | *Input port*: PT (and PT_off) become inputs and may change at run time |
| Show reset input R | off | adds input `R` |
| Show elapsed time output ET | off | adds output `ET` |

- **Time type:** `TimeScal<step>_u<wl>` with the coarsest step (0.1 / 0.01 / 0.001 s)
  that divides TaskRate. ET grows by TaskRate per step (integer add) and saturates at
  the type maximum (u16 at 0.01 s: 655.35 s). PT outside the range is an error
  (`lib_timers:PTRange`); PT not a multiple of TaskRate is rounded up with a warning
  (`lib_timers:PTRounded`).
- **Timing:** IN is read at every task step including the first. Q switches at the step
  where ET >= PT, i.e. `ceil(PT/TaskRate)` steps after the triggering IN.
- **Reset:** R wins over IN. While R is true the outputs are those of power-up (Q = IC for
  Debounce/MinOnOff, else 0; ET = 0); the step after R is evaluated like power-up.
- **Chart structure** (MAB jc_0712 / db_0137): top-level `Reset` state plus one state per
  mode; each mode is entered through a junction path that evaluates the same conditions as
  its initial state. *Execute at initialization* is off.
- **Code:** each block links to a chart that contains only its mode(s)
  (`lib_timers_core/TimerChart_<mode>`; `TimerCore` uses the full `TimerChart`), inlined at
  the call site. Mask changes go in `lib/timer_mask_init.m`; the library is recreated by
  `script/build_lib_timers.m`.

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
| Library | `Lib_MIL` | `lib_test` (edge blocks with IC 0/1, SR latch in all dominance/IC variants, Q_not shown and hidden) vs `lib_test_baseline.mat` (definitions above), zero tolerance |
| Library | `Lib_SIL` | generated code vs the same baseline |
| Timers | `Timers_MIL` | `timers_test` (27 instances: every mode, PT literal / `Simulink.Parameter` / input port, TaskRate 0.01/0.02/0.1 and parameter, 16/32-bit, IC, start lock, R) vs `timer_oracle`, zero tolerance |
| Timers | `Timers_SIL` | generated code vs the same baseline |

Inputs run at 0.01 s for 2.55 s (DataTypes: 256 samples per distinct scaling, edge values
min/max/0/+-1 step/+-1.0 crossed, plus random values).

After adding or changing a type or constant, regenerate the types test:

```matlab
run('tests/build_types_test.m')   % rebuilds model, harnesses, input and oracle
run('script/build_lib_logic.m')   % after changing a lib_logic block
run('tests/build_lib_test.m')     % ... then its test
run('script/build_lib_timers.m')  % after changing a timer block or the chart
run('tests/build_timers_test.m')  % ... then its test
```

## Known gaps

- Exact .5 ties may round either way with decimal steps (affects rounded results only).
- Types whose maximum is below 1.0 (8-bit `0p001` and finer, 16-bit `0p00001`)
  cannot represent 1.0; multiplying within these types only shrinks values.
- 32-bit decimal multiplication needs a 64-bit division (library call on Cortex-M).
- `DEG2RAD` would need a 0.000001 step for < 1e-4 relative error.
- Cross-family arithmetic is tested for the cases above only; add a row to `mixc`
  for any new combination a model relies on.
- `Watchdog` compares IN with `==`: with a floating-point IN, tiny changes count as changes.
- `build_lib_timers` arranges the charts with `applySFAutolayout` (MATLAB Agentic Toolkit);
  without it the charts keep the generated geometry (correct, but crowded to read).
- Units are not checked: `UScal0p01_s16` and `CurScal0p01_s16` are the same type to
  Simulink, so V + A compiles.
