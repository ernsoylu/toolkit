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
  enums.sldd                5 enumerations         -> enums.h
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
  bits_test.slx             lib_bits / lib_can blocks in many configurations, MIL + SIL harnesses
  build_bits_test.m         regenerates bits_test + input + baseline (bit-by-bit oracle) + "Bits" suite
  types_test_key.m          scaling identity (signedness, word length, slope, bias)
script/
  add_type_family.m         creates a type family in datatypes.sldd
  build_lib_logic.m         rebuilds the contents of the lib_logic blocks
  build_lib_timers.m        recreates lib_timers + lib_timers_core
  build_lib_bits.m          recreates lib_bits + its entry in lib.slx
  build_lib_can.m           recreates lib_can + its entry in lib.slx
  add_masked_block.m        masked library block helper (build_lib_bits / build_lib_can)
lib/
  lib.slx                   top block library (Library Browser: "toolkit"), opens:
  lib_logic.slx               edge detection, SR latch
  lib_timers.slx              timer blocks (masked, link to lib_timers_core)
  lib_timers_core.slx         TimerChart Stateflow charts (one per mode set)
  lib_bits.slx                bits: pack/unpack, join/split, write, byte swap, sticky flags, fields, rotate, popcount, parity, find first set
  lib_can.slx                 CAN: CanSignalUnpack/Pack (DBC layout), Crc8, Crc16, AliveCounter, AliveCheck
  crc_table.m                 CRC lookup table for Crc8 / Crc16
  timer_mask_init.m         shared mask initialization of the timer blocks
  bits_mask_init.m          shared mask initialization of the bits blocks (builds the ports)
  field_mask_init.m         shared bit-field engine (BitField*, CanSignal*): builds the contents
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
| `AliveStatus` | FIRST_MESSAGE=0, OK, OK_SOME_LOST, REPEATED, NO_NEW_DATA, WRONG_SEQUENCE=5 (lib_can AliveCheck; created by `build_lib_can`) |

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
only holds the sub-libraries **Logic** (`lib_logic.slx`), **Timers**
(`lib_timers.slx`), **Bits** (`lib_bits.slx`) and **CAN** (`lib_can.slx`); its forwarding table redirects old `lib/RisingEdge` ... links to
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

### Bits (`lib_bits.slx`)

Pack booleans / bytes / 16-bit words into unsigned integers and back. Words use
`IntScal_u8 / IntScal_u16 / IntScal_u32`; part 0 (`bit0`, `byte0`, `word0`) is the least
significant. Inherited sample time; integer-only code (shift and OR / AND).

| Block | Ports | Mask | Function |
|-------|-------|------|----------|
| `BitPack` | `bit0 .. bit(N-1)` (boolean) -> `y` | Word length 8/16/32, N (default 32) | `y = OR of bit_k << k`; bits N.. are 0 |
| `BitUnpack` | `u` -> `bit0 .. bit(N-1)` (boolean) | Word length 8/16/32, N | `bit_k = (u >> k) AND 1`; bits N.. ignored |
| `WordJoin` | `byte0..` / `word0..` -> `y` | 4 x u8 -> u32, 2 x u16 -> u32, 2 x u8 -> u16 | `y = OR of part_k << (w*k)` |
| `WordSplit` | `u` -> `byte0..` / `word0..` | u32 -> 4 x u8, u32 -> 2 x u16, u16 -> 2 x u8 | `part_k = (u >> w*k) AND (2^w - 1)` |

The ports follow the mask: changing the word length, N or the format rebuilds the block
contents (`lib/bits_mask_init.m`) and resizes the block. Inside: Mux -> Data Type
Conversion -> Shift Arithmetic (shift vector `w*k`) -> Bitwise OR across the elements
(unpack: Shift -> Bitwise AND -> Data Type Conversion -> Demux).

| Block | Ports | Mask | Function |
|-------|-------|------|----------|
| `BitWrite` | `u`, `v` (boolean) -> `y` | bit index k | `y = v ? (u OR 2^k) : (u AND NOT 2^k)` (Bit Set / Bit Clear + Switch) |
| `ByteSwap` | `u` -> `y` | Word length 16/32 | byte k -> byte n-1-k (Intel <-> Motorola) |
| `StickyFlags` | `flags_set`, `flags_clr` -> `F` | Word length, IC | `F = (F(k-1) OR flags_set) AND NOT flags_clr`; clear wins; fault / status words |
| `BitFieldExtract` | `u` -> `y` | Word length, start, length, signed, output type | bits start..start+len-1, sign-extended if signed |
| `BitFieldInsert` | `u`, `value` -> `y` | Word length, start, length, signed | writes the value's bits, other bits unchanged |
| `Rotate` | `u` -> `y` | Word length 8/16/32, left/right, bits r (0 .. n-1) | left: `((u AND (2^(n-r)-1)) << r) OR (u >> (n-r))`; right by r = left by n-r |
| `PopCount` | `u` -> `bit_count` (IntScal_u8) | Word length | number of set bits |
| `Parity` | `u` -> `odd` (boolean) | Word length | XOR of all bits (true = odd number of set bits) |
| `FindFirstSet` | `u` -> `idx` (IntScal_u8) | Word length | index of the lowest set bit (= trailing zeros); n when u = 0 |

`Rotate`, `PopCount`, `Parity` and `FindFirstSet` repeat u into a u32 vector (Selector),
then shift and mask each copy (bit k = `(u >> k) AND 1`) and combine the copies with a
Bitwise OR / XOR, a Sum of Elements or a Switch + MinMax: no loops, no MATLAB Function.

### CAN (`lib_can.slx`)

Signals of a CAN / CAN FD frame (`IntScal_u8` vector, 8 bytes up to 64) laid out as in a
DBC file, plus the CRC and alive counter building blocks of AUTOSAR E2E protection.

| Block | Ports | Function |
|-------|-------|----------|
| `CanSignalUnpack` | `frame` -> `value` | reads the signal |
| `CanSignalPack` | `frame`, `value` -> `frame_out` | writes the signal, other bits of the frame unchanged |

Mask: frame length (bytes), start bit, length (1..32), byte order, signed; unpack also the
output type.

- **Byte order:** *Intel* (little-endian): start bit = LSB, frame bit f = 8*byte + bit.
  *Motorola* (big-endian): start bit = **MSB** in DBC (Vector) numbering, the signal runs
  down within a byte and continues at bit 7 of the next byte. Values copy straight from
  the DBC.
- **Physical value:** output type *auto* = smallest `IntScal` holding the raw value. Any
  other type receives the raw value as its stored integer, so a type whose step equals the
  DBC factor gives the physical value with no arithmetic (factor 0.01 -> `NumScal0p01_u16`).
  DBC offsets are not applied. Pack writes the stored integer of `value` the same way.
- **Engine** (`lib/field_mask_init.m`, shared with `BitFieldExtract` / `BitFieldInsert`):
  per frame element, AND the field bits, then shift (Bidirectional Shift Arithmetic,
  positive = right), then OR. Bits are masked *before* a left shift, so nothing is shifted
  out. Signed values use integer subtraction only: `y = sign ? -1 - (s32)(~v AND m) :
  (s32)(v AND m)` with `m = 2^(len-1) - 1` (insert: `v < 0 ? ~(u32)(-(v+1)) : (u32)v`).
  There are no signed shifts, no bitwise operations on signed values and no stored-integer
  reinterpretation: the MISRA configuration reports all three as overflow.
  Changing the mask rebuilds the contents; the signature that decides "rebuild?" is kept
  in the contents (output port Description), so a library link that reverts on load is
  rebuilt.

**CRC and alive counter** (building blocks for AUTOSAR E2E; full E2E profiles later, as
their own library):

| Block | Ports | Mask | Function |
|-------|-------|------|----------|
| `Crc8` | `bytes` -> `crc` (uint8) | polynomial SAE J1850 `0x1D` / 8H2F `0x2F`, start value, XorOut | CRC-8 over all input bytes, MSB first; defaults start value = XorOut = `0xFF` = AUTOSAR `Crc_CalculateCRC8` (check `0x4B`) / `Crc_CalculateCRC8H2F` (check `0xDF`) |
| `Crc16` | `bytes` -> `crc` (uint16) | start value, XorOut | CRC-16 CCITT-FALSE `0x1021`; defaults start `0xFFFF`, XorOut 0 = `Crc_CalculateCRC16` (check `0x29B1`) |
| `AliveCounter` | -> `counter` (uint8) | CounterMax (1..255), sample time | 0, 1, .., CounterMax, 0, .. one step per execution, starts at 0 |
| `AliveCheck` | `counter`, `rx` (boolean) -> `status` (`AliveStatus`) | CounterMax, MaxDelta | see below |

- CRC: one table lookup per byte (`lib/crc_table.m`, 256 entries, constant in the code),
  in a MATLAB Function block, computed in `uint32` (no signed shifts). The CRC covers the
  whole input vector: pick bytes (e.g. all but the CRC byte) with a Selector first.
- `AliveCheck`, per step: `rx` false -> `NO_NEW_DATA`; counter > CounterMax ->
  `WRONG_SEQUENCE` (reference kept); first message -> `FIRST_MESSAGE`; otherwise
  `d = (counter - previous) mod (CounterMax + 1)`: 0 `REPEATED`, 1 `OK`, 2..MaxDelta `OK_SOME_LOST`, larger `WRONG_SEQUENCE`
  (resynchronises to the new counter). Debouncing the status over several messages is up to
  the user (a later E2E state machine).

## Code generation settings

`ert.tlc`, ARM Cortex-M (`long long` enabled, portable word sizes for SIL),
fixed-step discrete 0.01 s, single-tasking, non-reusable function interface,
inlined parameters, no non-finites / continuous time / MAT-file logging,
MISRA-style parentheses and casts, shared utility functions.

Set to the values recommended by the MAB, MISRA Simulink/Stateflow and MISRA C:2012
Model Advisor checks (jc_0021, jc_0806, na_0010, hisl_0047/0053/0074/0311/0314,
`misra.CodeGenSettings`):

- diagnostics as **error**: integer overflow and saturation, Inf/NaN, signal range,
  matrix singularity, under-specified data types, unconnected inputs/outputs/lines,
  duplicate data stores, variant condition mismatch, bus treated as vector, and the
  Stateflow diagnostics (unreachable paths, transitions outside the natural parent,
  self transitions, execute at initialization, undirected broadcasts ...);
- code: **no signed shifts** (`EnableSignedLeftShifts`/`EnableSignedRightShifts` off), no
  recursion, asserts disabled, default cases kept (`SuppressUnreachableDefaultCases`
  off), no shared constants, expression order preserved, MATLAB Function comments on.

The master copy is the `toolkit_test` configuration; every test model copies it when it
is built. One deliberate exception: `toolkit_test` and `toolkit_types_test` keep
`IntegerOverflowMsg` and `IntegerSaturationMsg` at `warning`, because their divide-by-zero
and saturating-arithmetic cases overflow and saturate on purpose. The library test models
(`lib_test`, `timers_test`, `bits_test`) set both back to `error`, so every library block is
simulated with overflow and saturation as errors. Production models
should use `error`.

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
| Bits | `Bits_MIL` | `bits_test` (57 instances: pack/unpack/join/split in every word length and format with N = 20 and 1, BitWrite, ByteSwap 16/32, StickyFlags, Rotate left/right 8/16/32 by 0 / 3 / 5 / 31, PopCount / Parity / FindFirstSet in every word length, field extract/insert unsigned / signed / 32-bit signed / scaled output, CAN unpack/pack Intel and Motorola, unsigned / signed / 32-bit, Crc8 J1850 / 8H2F / custom start value, Crc16 default / custom, AliveCounter CounterMax 14 / 255, AliveCheck MaxDelta 3 / 1 on a counter stream with gaps, repeats, jumps and out-of-range values; pack -> unpack round trip; inputs 0, max, walking 1/0, alternating, random) vs a bit-by-bit integer oracle, zero tolerance |
| Bits | `Bits_SIL` | generated code vs the same baseline |

Inputs run at 0.01 s for 2.55 s (DataTypes: 256 samples per distinct scaling, edge values
min/max/0/+-1 step/+-1.0 crossed, plus random values).

After adding or changing a type or constant, regenerate the types test:

```matlab
run('tests/build_types_test.m')   % rebuilds model, harnesses, input and oracle
run('script/build_lib_logic.m')   % after changing a lib_logic block
run('tests/build_lib_test.m')     % ... then its test
run('script/build_lib_timers.m')  % after changing a timer block or the chart
run('tests/build_timers_test.m')  % ... then its test
run('script/build_lib_bits.m')    % after changing a bits block
run('script/build_lib_can.m')     % after changing a CAN block
run('tests/build_bits_test.m')    % ... then the bits + CAN test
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
