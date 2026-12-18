# toolkit

Simulink project with shared fixed-point data types and math constants for
embedded code generation (Embedded Coder, ARM Cortex-M), plus MIL/SIL tests that
check every type against exact math.

Requires MATLAB/Simulink R2025b with Embedded Coder, Fixed-Point Designer and
Simulink Test, and a C compiler for SIL (`mex -setup C`).

| Component | Tested with |
|-----------|-------------|
| MATLAB / Simulink | R2025b (Stateflow, Fixed-Point Designer, MATLAB Coder, Simulink Coder, Embedded Coder, Simulink Test) |
| Host C compiler (SIL) | GCC 15.2 (Ubuntu), GNU gmake toolchain |
| RP2040 PIL | Pico SDK 2.1.1, xPack arm-none-eabi-gcc 12.3.1, CMake 4.2 |
| ESP8266 PIL | ESP8266_RTOS_SDK v3.4, xtensa-lx106-elf-gcc 8.4.0 (esp-2020r3), Python 3.12 venv |

Changes: `CHANGELOG.md`. Third-party files and SDK licences: `THIRD_PARTY_NOTICES.md`.

## Licence

PolyForm Noncommercial License 1.0.0 (`LICENSE.md`). Use, change and share the toolkit, models
built with its blocks and the code generated from them for any noncommercial purpose (personal
use, research, education, charities, public bodies). Commercial use needs a separate licence:
contact the author. When passing the toolkit on, include `LICENSE.md` with its
`Required Notice:` line.

## Layout

```
toolkit.prj                 Simulink project (open this first)
buildfile.m                 buildtool tasks: check (default), ci, pil, firmware, regenerate
manager/                    project manager: toolkit.m (commands), +tk/ (logic), templates/ (generated project files)
.github/workflows/ci.yml    runs buildtool ci on push
examples/
  temp_control.slx          consumer example: RangeCheck + SignalQualifier + PI heater control (links toolkit.sldd only)
  build_temp_control.m      regenerates temp_control + its trace and expected outputs (temp_control_io.mat)
docs/
  requirements.md           requirement IDs -> block, oracle, test
  interface_catalogue.md    every public block: description, parameters, ports, tests (script/make_catalogue.m)
  codegen_evidence.md       build settings, generated-code audit, Model Advisor dispositions
sldd/
  datatypes.sldd            879 fixed-point types  -> datatype.h
  externs.sldd              20 constants           -> externs.h / externs.c
  enums.sldd                5 enumerations         -> enums.h
  toolkit.sldd              references datatypes + externs + enums; strict configuration ToolkitERT
  enums_manifest.csv        exported enum interface (literal, value, storage type), checked by toolkit_checks_test
tests/
  toolkit_test.sldd         references toolkit.sldd (used by both test models)
  toolkit_test.slx          arithmetic examples, MIL + SIL harnesses
  toolkit_types_test.slx    every distinct scaling x {add, sub, mul, div, mulx, neg, abs} + externs
  toolkit_test.mldatx       Simulink Test file (suites Arithmetic, DataTypes, Library, Timers, Bits, Math, Signal; MIL, SIL, PIL)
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
  math_test.slx             lib_math blocks over 2^16 inputs each, MIL + SIL harnesses
  build_math_test.m         regenerates math_test + input + baseline (integer oracle) + "Math" suite
  signal_test.slx           lib_signal blocks on scaled / unsigned / int8 / vector signals, TaskRate 0.02, MIL + SIL harnesses
  build_signal_test.m       regenerates signal_test + input + baseline (integer oracle) + "Signal" suite
  add_pil_case.m            PIL test case + ToolkitERT_PIL configuration set (called by the library builders)
  toolkit_checks_test.m     mask rejection, enum, configuration, project and generated-code checks
  types_test_key.m          scaling identity (signedness, word length, slope, bias)
script/
  project_startup.m         project startup: PIL target selection, reloads the coder target registry
  pil_target.m              PIL target None / RP2040 / ESP8266 (stub): get, set, ask, check
  add_type_family.m         creates a type family in datatypes.sldd
  build_lib_logic.m         rebuilds the contents of the lib_logic blocks
  build_lib_timers.m        recreates lib_timers + lib_timers_core
  build_lib_bits.m          recreates lib_bits + its entry in lib.slx
  build_lib_can.m           recreates lib_can + its entry in lib.slx
  build_lib_math.m          recreates lib_math + its entry in lib.slx
  build_lib_signal.m        recreates lib_signal + its entry in lib.slx
  mab_attributes.m          MAB block settings + layout of the lib_logic / lib_signal block contents
  add_masked_block.m        masked library block helper (build_lib_bits / build_lib_can)
  pil_stamp.m               fingerprint of a PIL platform build (SDK, compiler, MATLAB, sources)
  make_catalogue.m          writes docs/interface_catalogue.md from the library masks
lib/
  lib.slx                   top block library (Library Browser: "toolkit"), opens:
  lib_logic.slx               edge detection, SR latch, hysteresis, fault/up-down counters, toggle, sample-hold, voting, median
  lib_timers.slx              timer blocks (masked, link to lib_timers_core)
  lib_timers_core.slx         TimerChart Stateflow charts (one per mode set)
  lib_bits.slx                bits: pack/unpack, join/split, write, byte swap, sticky flags, fields, rotate, popcount, parity, find first set
  lib_can.slx                 CAN: CanSignalUnpack/Pack (DBC layout), Crc8, Crc16, AliveCounter, AliveCheck
  lib_math.slx                integer math without libm: sin/cos/tan, atan2, asin/acos, angle <-> phase, sqrt, 1/sqrt, log2/ln, exp2/exp
  lib_signal.slx              signal conditioning and control: PT1, rate limiter, moving average, 1-D/2-D lookup, scaling, range/gradient checks, PI, integrator
  crc_table.m                 CRC lookup table for Crc8 / Crc16
  timer_mask_init.m         shared mask initialization of the timer blocks
  bits_mask_init.m          shared mask initialization of the bits blocks (builds the ports)
  field_mask_init.m         shared bit-field engine (BitField*, CanSignal*): builds the contents
  signal_mask_init.m        shared mask initialization of the lib_signal blocks and lib_logic/Hysteresis
  slblocks.m                registers lib.slx in the Library Browser
pil/rp2040/                 PIL target for an RP2040 board (Raspberry Pi Pico or compatible) over USB
  setup_rp2040_pil.m          builds the Pico SDK platform library, registers the RP2040 toolchain
  rtwTargetInfo.m             registers the toolchain and the PIL connectivity
  +rp2040pil/                 connectivity config, launcher (flash), target application framework, paths, findBoard
  rtiostream_pico_usb.c       rtiostream over the USB CDC port (target side)
  flash_uf2.sh                finds the board by USB id, flashes a .uf2 without BOOTSEL
  CMakeLists.txt, rtio_echo.c Pico SDK project (echo firmware: link bring-up + source of the link flags)
pil/esp8266/                PIL target for an ESP8266 board (NodeMCU / ESP-12 with a USB-serial bridge)
  setup_esp8266_pil.m         builds the ESP8266_RTOS_SDK platform (idf.py), registers the ESP8266 toolchain
  rtwTargetInfo.m             registers the toolchain and the PIL connectivity
  +esp8266pil/                connectivity config, launcher (esptool flash), paths, findBoard
  components/pil_rtio/        rtiostream over UART0 + app_main running the PIL main (target side)
  CMakeLists.txt, main/, sdkconfig.defaults  SDK project (echo firmware: link bring-up + source of the link line)
work/                       cache + generated code (git-ignored; work/pil_<target>: SDK builds,
                            work/codegen_pil_<target>/<model>: PIL code, work/esp8266_py: SDK Python)
```

Models link to dictionaries by file name. Link a model to `toolkit.sldd` (or a
dictionary that references it) to use all types and constants.

## Starting a project (project manager)

`toolkit` (folder `manager/`) creates and maintains a project that uses the toolkit: a MATLAB
project with the toolkit as a git submodule and referenced project, module models that hold your
logic, board-independent I/O interfaces, a generated multitasking wrapper and FreeRTOS firmware for
the RP2040. Design, decisions and phase results: `docs/manager_design.md`.

Linux only. Each command checks the tools of its own level, so model work and CI need no SDK:

| Level | Needs | Commands |
|-------|-------|----------|
| Model | MATLAB R2025b with the products above, git | `new`, `module`, `io`, `connect`, `generate`, `build NoFirmware true` |
| Firmware | + CMake, make, Pico SDK (`PICO_SDK_PATH`, default `~/pico/pico-sdk`), arm-none-eabi-gcc (`RP2040_GCC_BIN`), FreeRTOS kernel, Raspberry Pi fork with the RP2040 SMP port (`FREERTOS_KERNEL_PATH`, default `~/pico/FreeRTOS-Kernel`), picotool (`PICOTOOL_FETCH_FROM_GIT_PATH`, default `~/pico/picotool-cache`: built there on first use, which needs network once) | `build` |
| Flash | + `udevadm`, `lsblk`, `udisksctl`, one RP2040 on USB | `flash` |

```matlab
% once, with no project open: addpath('<this repository>/manager')
toolkit new ~/work/heater Board pico Tasks 'fast:0.01, slow:0.1'
% in the new project (it opens by itself):
toolkit io add temp_in AIN                      % interfaces: what the application needs
toolkit io add heater_pwm PWMO Freq 1000 Safe 0
toolkit module add temp_scale Task slow In 'temp_in:mUScal0p1_u16' Out 'temp:TempScal0p01_s16'
toolkit module add heater_ctrl Task fast In 'temp:TempScal0p01_s16' Out 'heater_pwm:PctScal0p01_u16'
toolkit connect auto      % proposes connections by matching names, saves them after confirmation
toolkit generate          % wrapper + wiring table: simulate and test before any pin is chosen
toolkit io list           % interfaces, their pins, the free pins that fit each one
toolkit io assign temp_in GP26
toolkit io assign heater_pwm GP15
toolkit build             % checks, target code, firmware and its manifest in work/fw
toolkit flash             % flashes the last build if it still matches the project, checks the build id
```

`help toolkit` lists every command and option. Values with spaces or commas need single quotes
(MATLAB command syntax). Every command that changes the project is one transaction: after an
error nothing has changed.

- Boards: `pico`, `rp2040_zero`, `rp2040` (bare chip: every GPIO, generic boot stage 2);
  `esp8266`, `esp32_wroom_32d`, `hw394` hold interfaces, models and wrapper only (`io assign`,
  `build`, `flash`: toolkit:notImplemented; `generate` sets their device in `ProjectERT`). Every
  board is listed in Model Settings > Hardware board, and `ProjectERT` names the project's board.
  `toolkit board set <name>` switches boards: each board keeps its own pins (`assign.<board>`), the
  old board's pins that fit the new one are carried over and the others reported. A custom PCB:
  `toolkit board new mypcb From rp2040`, then edit `target/boards/mypcb.json` (`gpio`,
  `resources`). On-board parts (the Pico LED, the HW-394 LED and BOOT button) are resources: assign
  them by name, `toolkit io assign status_led onboard:led`; their pins are refused as plain pins.
  Model Settings > Code Generation > Toolkit shows the board and the watchdog timeout
  (`toolkit set watchdog_ms 1000`); Apply there runs the same commands. Its "Pin mapping..." button
  (or `toolkit io window`) lists every interface with the free pins that fit it; a choice there runs
  `toolkit io assign` / `io unassign`. Interface kinds: `DI`, `DO`, `AIN` (pin voltage in mV), `PWMO` (duty in
  %), `PWMI` (duty, frequency and a valid flag; edge interrupts on core1), `CNT` (pulses since the
  previous run of its task; rising / falling / both edges), `ENC` (quadrature A/B on two adjacent
  pins, x4, counts since the previous run, positive = A leads B). `CNT` and `ENC` use one PIO state
  machine each (8 per board, 7 on the `rp2040_zero`). `AOUT` can be declared and wired; no board
  has a DAC yet.
- `PWMI`: no edge for `timeout` (or no complete period yet) gives frequency 0, duty 0 or 100 % by
  the pin level and `_ok` false. An edge-rate guard protects core1: more than
  `ceil(2 x max_freq / 1000) + 2` edges in one 1 ms window switch the input's interrupt off (`_ok`
  false; coarse for a low `max_freq`: never below 3 edges per ms); it is retried after 100 ms, and
  still over its limit `timeout` after it first went over latches the fault `PWMI over limit`.
  All `PWMI` together stay within 40 000 edges/s (2 x `max_freq` each).
- Tasks have harmonic periods in whole ms. A module runs in one task at the rate `Ts_<module>`
  (generated): set `TaskRate = Ts_<module>` on every lib_signal / lib_timers block of a module
  (they default to the literal 0.01); `generate` rejects a module that compiles at another rate.
  Data between tasks goes through deterministic Rate Transitions: fast -> slow gets the value of
  the same release, slow -> fast is one slow period late. MIL, SIL and the board give the same
  sequences.
- Firmware: FreeRTOS SMP, model tasks on core0 (fastest = highest priority, one epoch), a monitor
  and USB diagnostics on core1. A missed deadline, low stack, a HardFault, a failed FreeRTOS
  `configASSERT` (always on, also in Release builds) or a clock mismatch latches a fault: every output goes to its `safe` value until reset; the hardware watchdog
  (`watchdog_ms`) resets a hung core1. The project's `target/rp2040/README.md` lists each output's
  init and safe state. Until the firmware starts, pins are not driven: an output that must stay
  safe through reset needs an external pull resistor.
- Toolkit version: the project pins one toolkit commit (`project.json` `toolkit`, the submodule).
  `toolkit update [Ref v0.2.0]` (default: the newest release tag) needs a committed project; it
  moves the submodule and builds the project with the new toolkit in a fresh MATLAB (firmware when
  the SDK is there, `NoFirmware true` skips it). On success the changes are staged for you to
  commit; on any failure git puts the project back as it was.
- USB serial: `d` prints the fault state, reset cause and per task runs / execution time /
  lateness / free stack; `v` prints the build id (also checked by `toolkit flash`); `i` prints
  every assigned interface's value as the model last saw / wrote it (`CNT` / `ENC` also the sum
  since boot and the number of reads); `g` prints the raw pin levels, 16 samples 50 us apart
  (wiring checks).
- The firmware links FreeRTOS (MIT) and the Pico SDK (BSD 3-Clause); the toolkit itself is
  PolyForm Noncommercial (see Licence).

## Data types (`datatypes.sldd`)

All types are `Simulink.NumericType` with `IsAlias = true`, `DataScope = Exported`,
`HeaderFile = datatype.h`, and a Description with unit, step and range. Name:
`<Family>0p<digits>_<u|s><8|16|32>`, e.g. `kPowScal0p01_s16` = kW, step 0.01, int16
(-327.68 .. 327.67 kW). Steps are 0p1 / 0p01 / 0p001 unless noted. "u" = unsigned
variants only (`_u8 _u16 _u32`); otherwise all six (`_u8 _s8 _u16 _s16 _u32 _s32`).

| Quantity | Families (unit) |
|----------|-----------------|
| Generic | `IntScal` (step 1), `NumScal` (0p1 .. 0p000001) |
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
| `DEG2RAD`   | 0.01745329  | `NumScal0p000001_u16` | 0.017453    | 1.7e-5     |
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
Unit families are aliases of the same scalings, so the same rules apply to all 879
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
(`lib_timers.slx`), **Bits** (`lib_bits.slx`), **CAN** (`lib_can.slx`), **Math**
(`lib_math.slx`) and **Signal** (`lib_signal.slx`); its forwarding table redirects old `lib/RisingEdge` ... links to
`lib_logic`.

Blocks follow MAB: inports left / outports right, orthogonal named lines (lines from
inports and chart outputs show the propagated name), descriptive block names, Unit
Delay `IC`/`Ts` shown, a Description on every block and chart, and a description
annotation in every block (`Input:` / `Description:` / `Output:`, in that order).
In lib_logic and lib_signal (`script/mab_attributes.m`): every block shows its parameters,
Sum blocks are rectangular, logical / relational blocks require inputs of the same type,
type-converting blocks saturate on integer overflow with rounding `Simplest`, and feedback
lines (plus the few crossings layout cannot avoid) are local Goto / From pairs. Model Advisor
jc_0903 / db_0032 / db_0042 / jc_0651 / db_0140 / jc_0645 report nothing inside these blocks.

### Logic (`lib_logic.slx`)

Boolean in, boolean out unless noted (Hysteresis, ValueChange, SampleHold, Median3: any
integer / fixed-point signal; FaultCounter, Counter: also a count out), inherited sample time.
Contents are rebuilt by `script/build_lib_logic.m` (masks are kept).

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

**Hysteresis** (input u, output y)

`y = (u > On) OR (y(k-1) AND u >= Off)`: on above `On`, off below `Off`, holds in between
(at `u = On` / `u = Off` too). `u` has type `T` (mask; 8/16-bit integer / fixed point, the
input port gets it); `On` and `Off` must be exact in `T` and in its range, `Off <= On`
(mask error `lib_signal:param`, checked by `lib/signal_mask_init.m`), so a threshold is never
rounded silently (the comparisons are Relational Operators against constants of type `T`).
`IC` = initial y (default 0).

**FaultCounter** (input fault; outputs Failed, cnt `IntScal_u16`)

Counts events, not time: a fault step adds `Inc` (saturating at `Max`), a fault-free step
subtracts `Dec` (saturating at 0). `Failed` is set when `cnt >= Max` (confirmed) and cleared
when `cnt <= Heal` (healed), held in between. Starts at cnt = 0, Failed = 0.

| Parameter | Default | Meaning |
|-----------|---------|---------|
| Inc / Dec | 1 / 1 | step up per fault / down per fault-free step (1 .. 65535) |
| Max | 10 | confirm threshold and upper limit (1 .. 65535) |
| Heal | 0 | heal threshold (0 .. Max-1) |

The sum is done in u32, so the code has no overflow; a fault is confirmed after
`ceil(Max/Inc)` consecutive fault steps.

**Toggle** (inputs T, R; output Q)

`Q = (Q(k-1) XOR rise) AND NOT R`, `rise = T AND NOT T(k-1)`: Q flips on each rising edge of
T (push button on/off); R resets Q and wins over T. `T(k-1) = 0` before the first step,
so T true at start toggles. `IC` = initial Q.

**Counter** (inputs CU, CD, R; outputs Q, CV `IntScal_u16`)

Up/down event counter after IEC 61131 CTUD: CV + 1 on a rising edge of CU, CV - 1 on a
rising edge of CD, no change when both rise in the same step; CV saturates at 0 and
65535 (sums in u32). R sets CV = 0 and wins. `Q = CV >= PV` (`PV` 1 .. 65535, default 10).
Starts at CV = 0; CU and CD count as 0 before the first step. Tie CD to false for an
up counter (CTU).

**SampleHold** (inputs u, trig; output y)

`y = trig ? u : y(k-1)`: follows u while trig is true, then keeps the last value. Any type;
`IC` = y before the first sample. The loop gets u's type through a Data Type Duplicate.
Put a `RisingEdge` before trig to sample once per event.

**ValueChange** (input u; output y)

`y = u ~= u(k-1)` for any type: the `Edge` counterpart for integer / fixed-point signals.
`IC` = u before the first step.

**Vote2oo3** (inputs a, b, c; output y) and **Median3** (inputs a, b, c; output y)

`Vote2oo3`: `y = (a AND b) OR (b AND c) OR (a AND c)`, the majority of three boolean channels.
`Median3`: `y = max(min(a, b), min(max(a, b), c))`, the mid value of three redundant
sensors of one type; only MinMax blocks, so there is no arithmetic and no overflow.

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

### Math (`lib_math.slx`)

Integer math for targets without (or not wanting) `math.h`: no floating point, no library
calls, unsigned 32-bit arithmetic only (no signed shifts, no 64-bit types). Recreated by
`script/build_lib_math.m`.

| Block | Ports | Function |
|-------|-------|----------|
| `SinCosLut` | `phi` (IntScal_u16) -> `y_sin`, `y_cos` (NumScal0p0001_s16) | quarter-wave table, 256 segments + linear interpolation |
| `SinCosCordic` | `phi` (IntScal_u16) -> `y_sin`, `y_cos` (NumScal0p0001_s16) | 18-iteration rotation CORDIC, shift and add only |
| `AngleToPhase` | `x_rad` (AngScal0p0001_s16) -> `phi` (IntScal_u16) | `phi = round(x * 2^16 / (2*pi)) mod 2^16` |
| `PhaseToAngle` | `phi` (IntScal_u16) -> `y_rad` (AngScal0p0001_s16) | angle in [-pi, pi): `phi >= 2^15` is negative |
| `Atan2Lut` | `y`, `x` (same 16-bit signed type, any scaling) -> `phi` (IntScal_u16) | one u32 division + first-octant atan table (128 segments) |
| `Atan2Cordic` | `y`, `x` -> `phi` | 16-iteration vectoring CORDIC, no multiplication or division |
| `SqrtBit` | `x` (unsigned, 16 or 32 bits: mask) -> `y` (IntScal_u16) | `round(sqrt(x))`, digit by digit, 8 / 16 steps, no multiplication |
| `SqrtLut` | `x` (unsigned, up to 32 bits) -> `y` (IntScal_u16) | `round(sqrt(x))`, normalisation + 192-segment table + one correction step |
| `RsqrtLut` | `x` (unsigned, up to 32 bits) -> `m` (IntScal_u16), `e` (IntScal_u8) | `1/sqrt(x) = m * 2^(-15 - e)`, normalisation + 384-segment table |
| `RsqrtLutU32` | `x` (unsigned, up to 32 bits) -> `y` (IntScal_u32) | `1/sqrt(x) = y / 2^31` (Q31), same core, `y = m << (16 - e)` |
| `Log2` | `x` (unsigned, up to 32 bits) -> `y` (IntScal_u32) | `round(log2(x) * 2^16)` (Q16), shift-add; `x = 0` -> 0 |
| `Ln` | `x` (unsigned, up to 32 bits; mask `InputStep`) -> `y` (NumScal0p0001_s32) | `ln(x * InputStep)`, `Log2` core + constant multiply; `x = 0` -> int32 min |
| `Exp2` | `u` (IntScal_s32, Q16) -> `m` (IntScal_u16), `e` (IntScal_s16) | `2^u = m * 2^(e - 15)`, shift-add |
| `Exp2U32` | `u` (IntScal_s32, Q16) -> `y` (IntScal_u32) | `round(2^u * 2^16)` (Q16), clamped to `2^32 - 1` |
| `Exp` | `x` (NumScal0p0001_s32) -> `m` (IntScal_u16), `e` (IntScal_s16) | `e^x = m * 2^(e - 15)` via `2^(x log2 e)` |
| `ExpU32` | `x` (NumScal0p0001_s32) -> `y` (NumScal0p0001_u32) | `round(e^x * 1e4)`, clamped to 429496.7295 |
| `Tan` | `phi` (IntScal_u16) -> `y_tan` (NumScal0p0001_s32) | `SinCosLut` front + one u32 division; +-90 deg -> +-max |
| `Asin`, `Acos` | `x` (NumScal0p0001_s16) -> `y_rad` (AngScal0p0001_s16) | `atan2(x, sqrt(1 - x^2))` from linked `SqrtLut`, `Atan2Lut`, `PhaseToAngle` |

- **Phase:** `phi` is a fraction of a turn, `2^16` = 2*pi. The quadrant is `phi >> 14`, the
  angle in the quadrant `r = phi AND 0x3FFF`, and any phase sum wraps correctly with no
  range reduction. Use `AngleToPhase` when the angle is in radians.
- **sin/cos core:** unsigned Q15 magnitudes `|sin r|` and `|cos r|` (0 .. 32768).
  `SinCosLut`: `i = z >> 6`, `f = z AND 63`, `m = T[i] + round((T[i+1] - T[i]) * f / 64)`
  on `z = r` and `z = 2^14 - r`, table `T` = 257 x u16 (+1 copy of the last entry: 516 bytes).
  `SinCosCordic`: x, y and the angle residual in offset binary (`X = x + 2^30`), so the
  arithmetic shift of a signed value is `(X >> i) - (2^30 >> i)`: exact, unsigned only; a
  MATLAB Function with a constant 18-iteration loop, 72-byte angle table.
- **Sign and output:** the quadrant picks `sin = (q odd ? |cos r| : |sin r|)` and
  `cos = (q odd ? |sin r| : |cos r|)`; the magnitude is rounded to 1e-4 (`(m*625 + 1024) >> 11`)
  and the sign applied last, so `sin(-x) = -sin(x)` exactly. Outputs at 0, 90, 180, 270 deg
  are exact (0 / +-10000).
- **atan2:** `num = min(|x|, |y|)`, `den = max(|x|, |y|)` fold the vector into the first
  octant; the core gives `a = atan(num / den)`; then `a -> 2^14 - a` when `|y| > |x|`,
  `-> 2^15 - a` when `x < 0`, rounding, and `-> 2^16 - a` when `y < 0`, so
  `atan2(-y, x) = -atan2(y, x)` exactly. `atan2(0, 0) = 0`. Only the ratio matters, so the
  inputs may be any 16-bit signed type (both the same; the stored integers are used). Sign
  tests use `|x| - x ~= 0` (no relational block, no sign bit of a signed value).
  `Atan2Lut`: `t = round(num * 2^16 / den)` with `den >= 1` (plain `/` on u32, no helper),
  `i = t >> 9`, `f = t AND 511`, table of atan in quarter phase steps (129 x u16 + 1 = 260 B).
  `Atan2Cordic`: `x = den << 13`, `y = num << 13` rotated to `y = 0`, y and the angle in
  offset binary; 16 iterations, 64-byte table. 32-bit inputs are not supported (they would
  need a normalisation shift first).
- **PhaseToAngle:** magnitude `m = phi` or `2^16 - phi`, `y = m - ((m * 43266 + 529996) >> 20)`
  (the factor 2*pi / 2^16 / 1e-4 = 0.9587380 split as 1 - 43266 / 2^20), sign applied last.
- **AngleToPhase:** `u = x + 32768` (stored integers), `phi = (u + ((u * 45128 + 1296272) >> 20)
  + 31357) AND 0xFFFF`. The factor 2^16 / (2*pi) * 1e-4 = 1.0430378 is split into
  1 + 45128 / 2^20 so a 32-bit product keeps 20 fraction bits (one multiply by 34178 / 2^15
  is 1.03 LSB off).
- **sqrt input/output types:** the stored integer of `x` is used, so a decimal type works when
  the output step is the square root of the input step: `NumScal0p0001_u32` in ->
  `NumScal0p01_u16` out (Data Type Conversion "Stored Integer" on `y`). Signed inputs are not
  supported (a negative value is an overflow error in simulation). `round(sqrt(x))` above
  65535 (`x >= 4294901761`) is clamped to 65535.
- **SqrtBit:** restoring digit-by-digit method on u32: `t = root + bit`, `root >>= 1`, if
  `rem >= t`: `rem -= t`, `root += bit`; `bit` = 4^15 .. 1 (16 steps) or 4^7 .. 1 with
  `InputBits = 16` (8 steps, the input goes through a `fixdt(0,16,0)` stored-integer
  conversion: a value above 65535 is an overflow error in simulation). Rounding: `+1` when
  `rem > root` (`x > root^2 + root`). Exact, MATLAB Function with a constant loop bound.
- **Normalisation (SqrtLut, RsqrtLut):** `x1 = max(x, 1)`, then 4 stages (16, 8, 4, 2 bits): if
  the top bits are 0, shift left and add to `h`, so `xn = x1 << 2h` is in `[2^30, 2^32)`,
  `h = 0 .. 15` (an even shift keeps `sqrt` exact: `sqrt(x) = sqrt(xn) >> h`).
- **SqrtLut:** `v = sqrt(xn / 2^32)` (Q16) from 193 x u16 points (386 B), `i = (xn >> 24) - 64`,
  `f = (xn >> 8) AND 0xFFFF`; `y0 = (v + 2^h / 2) >> h` (variable unsigned shifts), then
  `y = y0 + (x > y0^2 + y0) - (y0 > 0 and x <= y0^2 - y0)`: within 1.47 LSB before, exact
  after the correction (2 extra multiplications).
- **RsqrtLut:** `r - 1 = 1/sqrt(xn / 2^32) - 1` (Q16) from 385 x u16 points (770 B),
  `i = (xn >> 23) - 128`, `f = (xn >> 7) AND 0xFFFF`; `m = 32768 + round((r - 1) * 2^15)`,
  `e = 16 - h`; `m = 65536` (powers of 4) becomes `32768` with `e - 1`, so 1, 4, 16 ... are
  exact. For an input type with step `s`, `1/sqrt(real x) = m * 2^(-15 - e) / sqrt(s)`.
  `x = 0` saturates to `m = 65535, e = 0` (about 2.0, larger than any other result, which is
  at most 1.0). Use: `v / |v|` = `(v * m) >> (15 + e)` with a u32 product.
  `RsqrtLutU32` returns the same value as one Q31 word, `y = m << (16 - e)` (`x = 0`: `65535 << 16`).
- **Two output forms (1/sqrt, exp2, exp):** mantissa/exponent (`m`, `e`) keeps the relative
  precision over the whole range; the `U32` variant gives one fixed-point word, clamped to
  `2^32 - 1` above and rounding to 0 below, so it is only exact inside its range.
- **Method mask (Log2, Ln, Exp2, Exp2U32, Exp, ExpU32):** `12 steps + 1 multiply` (default) or
  `20 steps, no multiply`. Both use the table `A_k = round(log2(1 + 2^-k) * 2^24)`, k = 1..20
  (80 B), in a MATLAB Function with a constant loop bound (non-tunable parameters `NSTEPS`, `KQ`).
  The 12-step method corrects the residual with one multiplication (`KQ = 2^16 / ln2` for log,
  `ln2 * 2^16` for exp); with `KQ = 0` the 20-step method needs none.
- **Log2:** msb `p` by 5 compare/shift stages, mantissa `m` in `[1, 2)` (Q30); each step
  `t = m + (m >> k)` is kept while `t < 2` and adds `A_k` to `s`, so `s = 1 - log2(m0)`;
  `y = p * 2^16 + ((2^24 + 2^7 - s - residual) >> 8)`. The stored integer is used: for a type
  with step `s`, add `log2(s) * 2^16`.
- **Ln:** `L = Log2(x)`, `L = Lh * 2^16 + Ll`,
  `y = (Lh * 14195654 + ((Ll * 55452) >> 8) + 1024) >> 11 + round(ln(InputStep) * 1e4)`
  (ln2 * 1e4 split into Q11 integer and fraction parts, u32 only).
- **Exp2:** `u = I * 2^16 + F`; negative `u` uses `2^(-I - 1) * 2^(1 - F / 2^16)` (no signed
  shift); `r = F << 8` (Q24), `m = 2^30`: each step with `r >= A_k` does `r -= A_k`,
  `m += m >> k`. Mantissa rounded to Q15 (`65536` -> `32768`, `e + 1`), `e` saturated to int16.
  `Exp2U32`: `y = round(m * 2^(e - 14))` with a variable shift, clamped.
- **Exp / ExpU32:** `u = |x| * log2(e) * 2^16 / 1e4` with the constant 9.4548 split into
  `9 + 29807 / 2^16 + KR / 2^32` (u32 partial products, `|x|` clamped to 44000), then the
  Exp2 core. `ExpU32` scales by `1e4 / 2^16 = 625 / 2^12` before the clamp.
- **Tan:** the `SinCosLut` front (Q15 `|sin r|`, `|cos r|`), `num`/`den` swapped for odd
  quadrants, `t = (num * 1e4 + den / 2) / den` (one u32 division, `den >= 1` by MinMax), sign
  negative for odd quadrants; `den = 0` (exactly +-90 deg) gives `+-214748.3647`. The error grows
  as `1 + tan^2` (table error divided by the smaller of sin and cos).
- **Asin / Acos:** `xc` clamped to `[-1, 1]`, `c3 = SqrtLut(9 * (1e8 - xc^2))`
  (= `3 * sqrt(1 - x^2) * 1e4`, the factor 3 keeps `Atan2Lut` precise), `Atan2Lut(3 xc, c3)`,
  `PhaseToAngle`. Acos = `pi/2 - asin`. These blocks link to the library blocks above, so the
  library is saved before they are built.

**Accuracy** (against double `sin`/`cos`/`tan`/`atan2`/`asin`/`acos`/`sqrt`/`log2`/`log`/`exp`, checked by `build_math_test`):

| Block | Max error, core (Q15 LSB) | Max error, output | Cost per call (sin + cos) |
|-------|---------------------------|-------------------|---------------------------|
| `SinCosLut` | 1.00 | 0.77e-4 | 2 mul, 4 table reads, 516 B table |
| `SinCosCordic` | 0.73 | 0.70e-4 | 0 mul, 18 iterations x (3 shifts, 6 add/sub), 72 B table |
| `AngleToPhase` | - | 0.53 phase LSB (5.1e-5 rad) | 1 mul |
| `AngleToPhase` -> `SinCosLut` | - | 1.22e-4 | the 16-bit phase step (9.6e-5 rad) dominates |
| `PhaseToAngle` | - | 0.505e-4 rad | 1 mul |
| `Atan2Lut` | - | 0.84 phase LSB (8.0e-5 rad) | 1 u32 division, 1 mul, 260 B table |
| `Atan2Cordic` | - | 1.00 phase LSB (9.6e-5 rad) | 0 mul / div, 16 iterations x (3 shifts, 4 add/sub), 64 B table |
| `SqrtBit` | - | 0.50 LSB (exact rounding) | 0 mul, 16 (8) iterations x (2 add/sub, 1 compare, 2 shifts) |
| `SqrtLut` | - | 0.50 LSB (exact rounding) | 4 normalisation stages, 3 mul, 2 variable shifts, 386 B table |
| `RsqrtLut` | - | 1.28 mantissa LSB (3.0e-5 relative) | 4 normalisation stages, 1 mul, 770 B table |
| `Log2` 12 / 20 steps | - | 0.51 / 0.59 Q16 LSB | 5 stages + 12 steps + 1 mul / 20 steps, 80 B table |
| `Ln` | - | 0.58 LSB (step 1, 20 steps), 0.97 LSB (step 1e-4, 12 steps) | `Log2` + 2 mul |
| `Exp2` (12 steps) | - | 0.51 mantissa LSB (Q15) | 12 steps + 2 mul, 80 B table |
| `Exp2U32` (20 steps) | - | 0.50 LSB + 8e-6 relative | 20 steps + variable shift |
| `Exp` (20 steps) | - | 0.86 mantissa LSB (Q15) | 4 mul (x log2 e) + `Exp2` core |
| `ExpU32` (12 steps) | - | 0.50 LSB + 1.2e-5 relative | 4 + 2 + 2 mul, variable shift |
| `Tan` | - | 0.6 LSB + 3e-5 * (1 + tan^2) | `SinCosLut` core + 1 u32 division |
| `Asin` / `Acos` | - | 1.25e-4 / 1.29e-4 rad | `SqrtLut` + `Atan2Lut` + `PhaseToAngle` + 2 mul |

(atan2: over 65536 test pairs = edge cases, all pairs in -64..64 and random pairs; the
investigation swept 1.08 million pairs with the same maxima. A correctly rounded phase
would be 0.5 LSB. sqrt / 1/sqrt: all 2^16 values for the 16-bit `SqrtBit`, 65536 u32 values
(edges, powers of 2 and 4 +- 1, squares and the rounding boundaries `k^2 +- k`, random) in the
test; the investigation swept 1.375 million inputs with the same maxima.)

Plus one `* 625` per output for the 1e-4 rounding. Choose `SinCosLut` with a hardware
multiplier, `SinCosCordic` without one; likewise `Atan2Lut` with a hardware divider
(Cortex-M3/M4), `Atan2Cordic` without (Cortex-M0, 8/16-bit) (the CORDIC's variable shifts are slow on cores
without a barrel shifter). Not used: the Simulink `Sine` / `Trigonometric Function` blocks
(their code uses `asr_s32`/`asr_s64` and 64-bit types under this configuration, up to
19 LSB error with `Lookup`), the n-D Lookup Table block (`asr_s64` helper) and a degree-7
minimax polynomial (8-byte ROM but 10 multiplications and 1.36 LSB); for atan2 a degree-9
polynomial after the division (0.95 LSB, 6 multiplications) and the 64-segment table (0.97 LSB).
sqrt: `SqrtLut` with a hardware multiplier (no loop), `SqrtBit` without one (no multiply, no
ROM); `RsqrtLut` for both (one 16 x 16 multiply). Not used: Newton-Raphson with a 48-entry seed
table (2 iterations, 6 multiplications: 2.76 LSB for 1/sqrt, 1.72 LSB for sqrt before the
correction), the 192-segment 1/sqrt table (1.91 LSB, 386 B) and a 768-segment one (1.03 LSB,
1.5 kB, over a 1 kB budget).
log2/exp2: shift-add with the default 12 steps + 1 multiply (within 0.52 LSB, near correct
rounding) when a multiplier is present, 20 steps without one (0.61 LSB). Not used: a 256-segment
log2 table (1.03 LSB, 514 B), the exp2 table (1.46 LSB, clamped last entry) and its chord form
(1.04 LSB), degree 5-7 polynomials (>= 2.06 LSB, 5-7 mul), log2 by repeated squaring (3.14 LSB,
16 mul) and 16-step shift-add (1.95 / 2.47 LSB).

### Signal (`lib_signal.slx`)

Signal conditioning and control for 8- and 16-bit integer / fixed-point signals (bias 0).
Blocks with a `TaskRate` (LowPassPT1, RateLimiter, GradientCheck, PI, LimitedIntegrator) run at
it (input ports and states have that sample time, like the timers), so the time constants always
match the step; the others inherit their sample time. All blocks work element-wise on vectors
(`R` scalar or as wide as the input). Built by `script/build_lib_signal.m` (recreates the library).

- **Types in the mask:** `T` (input) and, where the output differs, `Ty`: a dictionary alias
  (`NumScal0p01_s16`, `IntScal_u16` ...), `int8/uint8/int16/uint16` or `fixdt(...)`. The input
  port gets type `T`, so a wrong type is a compile error.
- **Arithmetic:** the input's stored integer in int32 (Data Type Conversion, Stored Integer),
  integer math, back to the output type; no float, no 64-bit, no libm. Divisions are C `/`
  (int32 rounds toward zero, uint32 floor). Type-converting blocks saturate on integer overflow
  (a safety clamp; the values are in range by construction).
- **Parameters** are real-world values. `lib/signal_mask_init.m` converts them to stored
  integers and rejects (mask error, id `lib_signal:param`) values that are not a multiple of the
  type's step, outside its range, or would overflow. Rates are per second with `TaskRate` (the
  block's sample time), rounded to whole steps per task step. Gains in stored integers are used as
  fractions n/d (best continued-fraction approximation, relative error < 1e-4, else an error that
  asks for other types).

| Block | Ports | Output | Parameters |
|-------|-------|--------|------------|
| `LowPassPT1` | u -> y | `y(k) = y(k-1) + (u - y(k-1))/N`, `N = round(Tau/TaskRate) + 1`, kept as `x = N*y`: `x += u - x/N`, `y = x/N` (toward zero); constant u gives y = u exactly | Tau (N <= 16384), TaskRate, IC |
| `RateLimiter` | u -> y | `y(k) = y(k-1) + min(max(u - y(k-1), -Fall*TaskRate), Rise*TaskRate)`; a setpoint ramp is Rise = Fall | Rise, Fall [unit/s], TaskRate, IC |
| `MovingAverage` | u -> y | `S += u(k) - u(k-N)`, `y = S/N` (toward zero), any N 2 .. 1024 | N, IC (initial samples) |
| `Lookup1D` | u -> y | linear interpolation between breakpoints `BP` (units of T, increasing) and table `TB` (units of Ty), interpolated part rounded half up in magnitude, clamped to `TB(1)` / `TB(end)` outside; linear search | T, Ty, BP, TB |
| `Lookup2D` | u1, u2 -> y | bilinear map `Table(i, j)` at `(BP1(i), BP2(j))` (rows along u1, columns along u2), clamped on both axes; interpolated along u1 in the two neighbouring columns (each rounded half up in magnitude), then along u2: within 1 step of Ty of the exact bilinear value, exact on the grid lines | T1, T2, Ty, BP1, BP2, Table |
| `LinearScale` | u -> y | `y = (u - Offset) * Gain`, rounded half away from zero, saturated to Ty (e.g. ADC counts -> physical value) | T, Ty, Gain (Ty per T), Offset (units of T) |
| `RangeCheck` | u -> y, fault | `fault = u < Lo OR u > Hi`, `y = fault ? Subst : u` | Lo, Hi, Subst |
| `GradientCheck` | u -> fault | `fault = \|u - u(k-1)\| > MaxRate*TaskRate`, never in the first step | MaxRate [unit/s], TaskRate |
| `PI` | e, R -> y | `y = sat(Kp*e + I)`, `I = sat(I + Ki*TaskRate*e)` in [YMin, YMax], held while `Kp*e + I` is beyond a limit and e pushes into it (anti-windup by conditional integration), R: I = 0 | T, Ty, Kp, Ki [1/s], TaskRate, YMin, YMax |
| `LimitedIntegrator` | u, R -> y | `y = sat(y + K*TaskRate*u, Lo, Hi)`, R: y = IC | T, Ty, K [1/s], TaskRate, Lo, Hi, IC |
| `SignalQualifier` | u, fresh, ok -> y, q, age | good = fresh AND ok: y = u, `VALID`, age 0; else age + 1: `NOT_AVAILABLE` (y = Subst) before the first good sample, `VALID` (last good value) while age <= Timeout, `SUBSTITUTED` (last good value held) while age <= Timeout + Hold, then `INVALID` (y = Subst); recovers on the next good sample | T, Timeout [s], Hold [s], Subst, TaskRate |

- **PI / LimitedIntegrator:** the integrator is exact: `A = sum of e * n` on stored integers (n/d =
  Ki*TaskRate in stored-integer units, n <= 4096, d <= 16384), `I = A / d` rounded, so small
  increments are never lost. Limits: |input| <= 2^16, Kp as n/d with n <= 8192.
- **SignalQualifier:** `fresh` is an explicit new-sample flag, so repeated identical samples stay
  `VALID` (Watchdog, by contrast, flags an unchanged value). `ok` is the plausibility, e.g. NOT
  `RangeCheck` fault. q is `SigQual`; age is in task steps (uint16, 65535 before the first good
  sample). Timeout and Hold are rounded up to whole task steps; Timeout + Hold <= 65534 steps.
  Example: `examples/temp_control.slx`.
- **Fault confirmation:** feed `RangeCheck` / `GradientCheck` faults into `FaultCounter` (lib_logic).
- **Not done:** 32-bit signals (would need 64-bit products), PID derivative term, binary-search
  lookup (linear search: n - 2 comparisons per step per axis).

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
is built. Deliberate exceptions: `toolkit_test` keeps `IntegerOverflowMsg` and
`IntegerSaturationMsg` at `warning`, because its divide-by-zero and saturating-arithmetic
cases overflow and saturate on purpose; `toolkit_types_test` keeps overflow at `warning` and
sets saturation to `none` (its inputs saturate on purpose at the edge values). The library test models
(`lib_test`, `timers_test`, `bits_test`, `math_test`, `signal_test`) set both back to `error`, so every library block is
simulated with overflow and saturation as errors. Production models
should use `error`: `toolkit.sldd` holds `ToolkitERT`, the `toolkit_test` settings with both
diagnostics at `error`. A consumer model that uses `toolkit.sldd` references it:

```matlab
r = Simulink.ConfigSetRef; r.Name = 'ToolkitERT_ref'; r.SourceName = 'ToolkitERT';
attachConfigSet(mdl, r); setActiveConfigSet(mdl, 'ToolkitERT_ref');
```

`tests/toolkit_checks_test.m` (`testDiagnostics`) checks these settings in every test model and
in each harness copy of its configuration.

## Running the tests

```matlab
openProject('toolkit.prj')
buildtool                                                  % = buildtool check: 14 MIL/SIL cases + toolkit_checks_test
buildtool ci                                               % the unlicensed subset of check (what GitHub CI runs)
buildtool pil                                              % the 6 PIL cases (TOOLKIT_PIL_TARGET = RP2040 / ESP8266)
buildtool firmware                                         % project manager firmware build (SDK, compiler, FreeRTOS)
buildtool regenerate                                       % rebuild all libraries and test models, in order
results = runtests('tests/toolkit_test.mldatx')            % all 20 cases: MIL, SIL, PIL (board of pil_target on USB)
results = run(testsuite('tests/toolkit_test.mldatx').selectIf( ...
    ~matlab.unittest.selectors.HasTag('PIL')))            % without the board: the 14 MIL/SIL cases
results = runtests('tests/toolkit_test.mldatx', 'Tag', 'PIL')   % only the 6 PIL cases
results = runtests('tests/toolkit_checks_test.m')          % masks, enums, configurations, project, generated code
```

`buildtool` writes JUnit results to `work/results` and fails on any failed or incomplete test;
`.github/workflows/ci.yml` runs `buildtool ci` on every push (`TOOLKIT_PIL_TARGET=None`): the
MIL cases, the model checks and the manager's in-process tests. The public-repository licence of
the MathWorks actions has no code generation, no Simulink Coverage and no licence for the child
MATLAB processes of the manager scenarios, so SIL, code checks, coverage and scenarios run only in
`buildtool check` on a licensed machine: run it before every push.
`regenerate` restores the last committed models with git if a builder fails (builders delete
their model before saving the new one).

`toolkit_checks_test` covers what a signal baseline cannot:

| Test | Checks |
|------|--------|
| `testLnInputStep`, `testLookupRepeatedBreakpoint`, `testSignalWordLength`, `testSignalGainUnrepresentable`, `testCanFieldPastFrame`, `testTimerPresetRoundsPastMax` | invalid mask configurations fail with the specific error identifier |
| `testEnumOutputsMatchDictionary` | `toolkit_types_test` has one output per `enums.sldd` enum (stale model) |
| `testEnumManifest` | `enums.sldd` literals, values and storage type = `sldd/enums_manifest.csv` (versioned C interface: change both together) |
| `testDiagnostics`, `testStrictConsumerConfig` | overflow / saturation settings of every test model and harness; strict `ToolkitERT` |
| `testProjectMembership` | project files = git-tracked files, project integrity checks pass |
| `testQualifierTimes` | SignalQualifier rejects Timeout 0 and Timeout + Hold beyond the uint16 age |
| `testConsumerExample` | `examples/temp_control` (links only `toolkit.sldd`, strict `ToolkitERT` by reference) equals its saved expected outputs in MIL and SIL |
| `testTimerCoverage` | decision / condition / MC/DC of the 38 timer charts on the test input stays at or above the floor in `docs/requirements.md` |
| `testIntegerCode` | generated code of the library test models (and the shared utilities it includes) has no floating type, libm call, `math.h`, 64-bit type or `asr_` helper; comments and strings are stripped first |
| `toolkit_manager_test` (in `buildtool check`) | project manager: JSON, validation, pin rules, wiring, the C conversions of `io_map.c` (compiled on the host), manifest hash; scenarios in separate MATLAB processes on a fixture repo: `toolkit new`, modules / interfaces / connections with injected failures, wrapper sequences and Model Advisor, pins and target code, PIO programs and the CNT / ENC / PWMI logic (host-compiled), `toolkit update` (A -> B, a broken revision rolled back), the `esp8266` placeholder. `toolkit_firmware_test` (`buildtool firmware`): firmware link and manifest; tag `RP2040`: flash and build id on a board |

| Suite | Test case | Checks |
|-------|-----------|--------|
| Arithmetic | `MIL_baseline` | `toolkit_test` vs `toolkit_test_baseline.mat`, zero tolerance |
| Arithmetic | `SIL_vs_MIL_baseline` | generated code vs the same baseline |
| DataTypes | `MIL_vs_oracle` | `toolkit_types_test` vs exact oracle (`types_test_check`) |
| DataTypes | `SIL_vs_oracle` | generated code vs exact oracle |
| DataTypes | `DataTypes_PIL` (tag `PIL`) | generated code on the PIL target board vs the same exact oracle: every scaling, 32-bit decimal multiply (wide intermediate), division incl. negative and zero divisors, cross-family cases, exported constants |
| Library | `Lib_MIL` | `lib_test` (edge blocks with IC 0/1, SR latch in all dominance/IC variants, Q_not shown and hidden, every logic block, RisingEdge / SRLatch / Counter on vector inputs) vs `lib_test_baseline.mat` (definitions above), zero tolerance |
| Library | `Lib_SIL` | generated code vs the same baseline |
| Timers | `Timers_MIL` | `timers_test` (38 instances: every mode, PT literal / `Simulink.Parameter` / input port, TaskRate 0.01/0.02/0.1 and parameter, 16/32-bit time in every mode, IC, start lock, R, presets that are not a multiple of TaskRate (4 / 14 ms, PT_off), the largest u16 preset; the input ends with a 656 s hold that runs every u16 ET into saturation) vs `timer_oracle` with expiry from the physical preset, zero tolerance |
| Timers | `Timers_SIL` | generated code vs the same baseline |
| Bits | `Bits_MIL` | `bits_test` (69 instances: pack/unpack/join/split in every word length and format with N = 20 and 1, BitWrite, ByteSwap 16/32, StickyFlags 8/16/32, Rotate left/right 8/16/32 by 0 / 3 / 5 / 31, PopCount / Parity / FindFirstSet in every word length, field extract/insert unsigned / signed / 32-bit signed / scaled output, CAN unpack/pack Intel and Motorola, unsigned / signed / 32-bit, CAN FD 12 and 64-byte frames up to the last legal bit (hand vector: 0xABC at Intel 500|12 into a frame ending 05 00 gives C5 AB), Crc8 J1850 / 8H2F / custom start value, Crc16 default / custom, AliveCounter CounterMax 14 / 255 and own sample time 0.02 s, AliveCheck MaxDelta 3 / 1 on a counter stream with gaps, repeats, jumps and out-of-range values; pack -> unpack round trip; inputs 0, max, walking 1/0, alternating, random) vs a bit-by-bit integer oracle, zero tolerance |
| Bits | `Bits_SIL` | generated code vs the same baseline |
| Math | `Math_MIL` | `math_test` (`SinCosLut`, `SinCosCordic`, `PhaseToAngle` on all 65536 phases, `AngleToPhase` on all 65536 angles, `Atan2Lut` / `Atan2Cordic` on 65536 pairs of `NumScal0p01_s16`: edge cases, every pair in -64..64, random; `SqrtBit` 16-bit on all 65536 values, `SqrtBit` 32-bit / `SqrtLut` / `RsqrtLut` / `RsqrtLutU32` / `Log2` / `Ln` (both methods) on 65536 u32 values: edges, squares and rounding boundaries, random; `Exp2` / `Exp2U32` (both methods each) on edges, every 4th fraction in [-1, 1), clamp boundaries, random; `Exp` / `ExpU32` (both methods each) on edges, the clamps, +-30 dense, full range; `Tan` on all phases; `Asin` / `Acos` on all 65536 `NumScal0p0001_s16` values) vs an int64 oracle (CORDICs with signed values and floor division, table interpolation, exact 1e-4 rounding, integer square root by search, shift-add log/exp with floor division), zero tolerance; the builder also checks the accuracy table above |
| Math | `Math_SIL` | generated code vs the same baseline |
| Signal | `Signal_MIL` | `signal_test` (43 outputs: every lib_signal block on `NumScal0p01_s16` and `IntScal_u16` signals, int8 / uint8, width-2 vectors, TaskRate 0.02 on a 0.01 s input, Lookup2D on mixed types; gains 2, 7/2000, 3/10000, -3/100, 5; decreasing table segments, clamping at both ends, saturated and unsaturated PI, resets, PI / LimitedIntegrator gain at the fraction limit 1/16384; SignalQualifier: startup, identical fresh samples, loss with hold and substitution, implausible samples, recovery, Timeout not a multiple of TaskRate, Hold 0, vector) vs an exact integer / rational oracle, zero tolerance |
| Signal | `Signal_SIL` | generated code vs the same baseline |
| Library, Timers, Bits, Math, Signal | `Lib_PIL`, `Timers_PIL`, `Bits_PIL`, `Math_PIL`, `Signal_PIL` (tag `PIL`; DataTypes: `DataTypes_PIL` above) | generated code running on the selected PIL target board (RP2040 or ESP8266) vs the same baseline, zero tolerance (see below) |

Inputs run at 0.01 s for 2.55 s (DataTypes: 256 samples per distinct scaling, edge values
min/max/0/+-1 step/+-1.0 crossed, plus random values).

After adding or changing a type or constant, regenerate the types test:

```matlab
run('script/build_lib_can.m')     % first if enums changed: it creates AliveStatus in enums.sldd
run('tests/build_types_test.m')   % rebuilds model, harnesses, input and oracle
run('script/build_lib_logic.m')   % after changing a lib_logic block
run('tests/build_lib_test.m')     % ... then its test
run('script/build_lib_timers.m')  % after changing a timer block or the chart
run('tests/build_timers_test.m')  % ... then its test
run('script/build_lib_bits.m')    % after changing a bits block
run('script/build_lib_can.m')     % after changing a CAN block
run('tests/build_bits_test.m')    % ... then the bits + CAN test
run('script/build_lib_math.m')    % after changing a math block
run('tests/build_math_test.m')    % ... then its test
run('script/build_lib_signal.m')  % after changing a signal block
run('tests/build_signal_test.m')  % ... then its test
run('examples/build_temp_control.m')  % ... and the consumer example
```

### PIL target selection (tag `PIL`)

The project startup (`script/project_startup.m`) asks for the PIL target in a dialog
(0 None, 1 RP2040, 2 ESP8266; default = last choice). `TOOLKIT_PIL_TARGET=ESP8266` (environment,
also a number) skips the dialog; without a desktop the last choice is kept. With None the PIL
cases fail at pre-load ("PIL tests are disabled").

```matlab
pil_target()                              % current target: 'None' | 'RP2040' | 'ESP8266'
pil_target('ESP8266')                     % set it (or pil_target(2)); kept across sessions
results = runtests('tests/toolkit_test.mldatx', 'Tag', 'PIL')   % the 6 PIL cases on that board
```

The PIL cases are the same for both boards: their pre-load callback `pil_target('check', mdl)`
points the model's configuration set `ToolkitERT_PIL` (a copy of `ToolkitERT` with
`PortableWordSizes` off) at the selected target (toolchain, hardware device, little endian,
division rounds to zero, denormal behavior; runs the target's setup if its toolchain is missing)
and sends the code to `work/codegen_pil_<target>/<model>` / `work/cache_pil_<target>/<model>`
(restored to `work/codegen` by the cleanup callback): `_sharedutils` refuses a second
configuration, and one folder per model keeps a model left changed by an aborted run from
clashing with the others. The model is left with unsaved changes to that configuration set;
saving it is harmless, the next pre-load sets it again.

### PIL on an RP2040

The library tests also run as processor-in-the-loop on an RP2040 (Cortex-M0+, no FPU, no
hardware multiply-high or divide instruction: the code uses the SDK's ROM / divider routines),
connected by USB. No MathWorks support package is needed: `pil/rp2040` is a custom Embedded Coder
PIL target (`rtw.connectivity`).

Prerequisites (once per machine): Pico SDK 2.1.1 (`git clone -b 2.1.1 https://github.com/raspberrypi/pico-sdk ~/pico/pico-sdk`,
then `git submodule update --init lib/tinyusb`; other location: `PICO_SDK_PATH`),
`arm-none-eabi-gcc` (default: the PlatformIO toolchain in `~/.platformio/packages/toolchain-gccarmnoneeabi`;
other: `RP2040_GCC_BIN`), `cmake`, `make`, `libusb-1.0` headers (picotool is built by the SDK),
`udisksctl`, and the user in `dialout`. Port: `/dev/ttyACM0` (other: `RP2040_PIL_PORT`).

```matlab
pil_target('RP2040')
setup_rp2040_pil()                        % once per machine (pre-load calls it when needed)
rp2040pil.findBoard()                     % where is it: "RP2040 on /dev/ttyACM0 (2e8a:000a Pico): app"
results = runtests('tests/toolkit_test.mldatx', 'Tag', 'PIL')
```

About 5 minutes for the six PIL cases (2026-12-06, warm build folders; each: build, flash, run):
`Timers_PIL` 92 s, `DataTypes_PIL` 67 s, `Math_PIL` 56 s, `Signal_PIL` 23 s, `Bits_PIL` 23 s,
`Lib_PIL` 18 s. A first run after a platform rebuild or a cleared build folder takes longer. The board is
found by its USB vendor id (2e8a) in any state: PIL firmware, MicroPython (entered into the
bootloader with `machine.bootloader()`) or already in the bootloader (RPI-RP2 drive); the
launcher passes the port it comes back on to the host connection. `RP2040_PIL_PORT` forces a port.

- **How it works:** each PIL case (`tests/add_pil_case.m`, called by the library builders)
  runs the test model itself in PIL mode with `ToolkitERT_PIL` set to the toolchain
  `RP2040 GCC (Pico SDK) | gmake (64-bit Linux)`, device ARM Cortex-M, `DenormalBehavior`
  `FlushToZero` as on the target. The PIL application (generated code + PIL main) is linked
  with `libpico_pil.a` (SDK runtime, USB stdio, TinyUSB, boot stage 2, `rtiostream_pico_usb.c`)
  and the SDK's own link flags, converted to `.uf2` by picotool and flashed by `flash_uf2.sh`; the
  host talks to it through MATLAB's serial rtiostream.
- **Boot stage 2:** `boot2_generic_03h` (works with any QSPI flash chip, not only the Pico's W25Q).
- **Other firmware** without a 1200-baud reset or a MicroPython REPL: hold BOOTSEL while
  plugging the board in once.

### PIL on an ESP8266

The same six PIL cases run on an ESP8266 (Xtensa lx106 at 160 MHz, no FPU, no hardware divide;
NodeMCU / ESP-12 board with a CH340, CP210x or FTDI USB-serial bridge), with ESP8266_RTOS_SDK
v3.4 (the ESP-IDF style SDK of the ESP8266). `pil/esp8266` is the custom PIL target.

Prerequisites (once per machine): ESP8266_RTOS_SDK v3.4
(`git clone -b v3.4 https://github.com/espressif/ESP8266_RTOS_SDK ~/esp/ESP8266_RTOS_SDK`, then
`git submodule update --init`; other location: `ESP8266_RTOS_SDK_PATH`), its toolchain
`xtensa-lx106-elf` GCC 8.4.0 esp-2020r3 in `~/esp/xtensa-lx106-elf` (other: `ESP8266_GCC_BIN`),
`cmake`, `make`, `uv` (the setup creates `work/esp8266_py`, Python 3.12 with the SDK
requirements), and the user in `dialout`. Port: the first `/dev/ttyUSB*` of such a bridge
(other: `ESP8266_PIL_PORT`).

```matlab
pil_target('ESP8266')
setup_esp8266_pil()                       % once per machine (pre-load calls it when needed)
esp8266pil.findBoard()                    % "ESP8266 on /dev/ttyUSB0 (1a86:7523 USB Serial)"
results = runtests('tests/toolkit_test.mldatx', 'Tag', 'PIL')
```

About 13 minutes for the five library PIL cases as measured before `DataTypes_PIL` was added and
the timer input grew to 66410 steps (expect `Timers_PIL` close to `Math_PIL` now) (each: build, flash, run): `Lib_PIL` 34 s, `Timers_PIL`
52 s, `Bits_PIL` 42 s, `Signal_PIL` 58 s, `Math_PIL` 595 s (65536 steps, one host round trip each over a 230400-baud
UART; 46 s on the RP2040's USB).

- **How it works:** `ToolkitERT_PIL` gets the toolchain `ESP8266 GCC (RTOS SDK) | gmake (64-bit
  Linux)`, device `Generic->32-bit Embedded Processor` (lx106: 32-bit int/long/pointer), and
  `DenormalBehavior` `GradualUnderflow` (libgcc soft float keeps denormals). The PIL application
  (generated code + PIL main) is linked with the SDK's own link line taken from the echo firmware
  build: every component library except `main`, the `pil_rtio` component (rtiostream on UART0,
  `app_main` that runs the PIL main), linker scripts and `-u` options. esptool turns it into an
  image (version 3, as the SDK) and writes bootloader, partition table and application; the
  bridge's DTR/RTS enter the ROM bootloader and reset the board. Opening the port afterwards does
  not reset it.
- **Baud rate:** 230400, the highest that MATLAB's serial rtiostream accepts (460800 and 921600
  are "Invalid baud rate"). The UART is also the console (logs off, `sdkconfig.defaults`); the ROM
  prints its boot message at 74880 baud before the host opens the port.
- **SDK v3.4 workarounds** (in `pil/esp8266`, the SDK is not patched): `-DCMAKE_POLICY_VERSION_MINIMUM=3.5`
  (CMake 4 vs mbedtls), console kept on UART0 (`CONSOLE_UART_NONE` does not build), and
  `-u pthread_include_pthread_cond_var_impl` (the pthread component forces a misspelt symbol).

## Known gaps

- Exact .5 ties may round either way with decimal steps (affects rounded results only).
- Types whose maximum is below 1.0 (8-bit `0p001` and finer, 16-bit `0p00001`)
  cannot represent 1.0; multiplying within these types only shrinks values.
- 32-bit decimal multiplication needs a 64-bit division (library call on Cortex-M).
- Cross-family arithmetic is tested for the cases above only; add a row to `mixc`
  for any new combination a model relies on.
- `Watchdog` compares IN with `==`: with a floating-point IN, tiny changes count as changes.
- `build_lib_timers` arranges the charts with `applySFAutolayout` (MATLAB Agentic Toolkit);
  without it the charts keep the generated geometry (correct, but crowded to read).
- Units are not checked: `UScal0p01_s16` and `CurScal0p01_s16` are the same type to
  Simulink, so V + A compiles.
