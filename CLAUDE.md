# CLAUDE.md

Simulink project: shared fixed-point types (`sldd/datatypes.sldd`), math constants
(`sldd/externs.sldd`) and MIL/SIL tests (`tests/`). See README.md for the full
type/constant tables and arithmetic rules.

Work through the MATLAB MCP tools (`evaluate_matlab_code`). The project must be open
(`currentProject` errors otherwise).

## Conventions

- New type in `datatypes.sldd`: `fixdt(signed, wl, 1e-n, 0)` with `IsAlias = true`,
  `DataScope = 'Exported'`, `HeaderFile = 'datatype.h'`, Description with range.
  Name `NumScal0p<digits>_<u|s><wl>` / `IntScal_<u|s><wl>`; add all six variants.
  Physical families put the unit in the Description (see README types table); quantities
  that cannot be negative are unsigned only. Create families with
  `add_type_family(family, qty, unit, digits, signs)` (`script/`), not by hand, and add
  a row to the README table.
- The types test runs one subsystem per distinct scaling (`types_test_key`), not per
  type; `types_test_check` fails any dictionary type whose scaling is not tested. A new
  scaling (e.g. step 1e-6) therefore needs nothing extra: the rebuild picks it up.
- Write slopes as decimal literals (`1e-5`, `str2double('1e-5')`), never `10^-5` or
  `0.1*0.1`: they differ by 1 ulp and Simulink then rejects the data type match.
- New constant in `externs.sldd`: `Simulink.Parameter`, `StorageClass = 'Custom'`,
  `CustomStorageClass = 'ExportToFile'`, `HeaderFile = 'externs.h'`,
  `DefinitionFile = 'externs.c'`. Type: most precise 16-bit type if rel.err < 1e-4,
  else 32-bit (32-bit constants force 64-bit math). Record value/stored/rel.err in
  Description, then add a row to the README constants table.
- Unit conversion constants (`WH2J`, `KMH2MS`, `DEGC2K` ...) follow the same constant
  rule. Temperature is an offset (`DEGC2K`), not a factor.
- New enum in `enums.sldd`: `Simulink.data.dictionary.EnumTypeDefinition`, storage
  `uint8`, `DataScope = 'Exported'`, `HeaderFile = 'enums.h'`,
  `AddClassNameToEnumNames = true`, first value = safe default. `appendEnumeral`
  then `removeEnumeral(ed,1)` (drops the placeholder `enum1`). Any enum change is an exported
  C interface change: update `sldd/enums_manifest.csv` in the same commit (`testEnumManifest`).
- New cross-family combination a model relies on: add a row to `mixc` in
  `build_types_test.m` (oracle: `mixed_test_oracle`).
- Dictionary chain: `toolkit_test.sldd -> toolkit.sldd -> {datatypes, externs, enums}`.
  Reference dictionaries by file name only.
- Fixed-point multiply of decimal types: Product block with `RndMeth = 'Simplest'`
  (exact `trunc(x*y/10^n)`). Never a single Product with `Nearest` (up to 1.5 LSB off).
  Correctly rounded variant: exact wide product + Data Type Conversion (`mulx`).
- Library blocks go in a sub-library, not in `lib/lib.slx` (that only holds the
  Logic/Timers entries + forwarding table): logic in `lib_logic.slx` (contents built by
  `script/build_lib_logic.m`), timers in `lib_timers.slx` (whole library recreated by
  `script/build_lib_timers.m`, never edit by hand), bit packing and bit counting (rotate, popcount, parity, find first set) in `lib_bits.slx`
  (recreated by `script/build_lib_bits.m`; ports built by `lib/bits_mask_init.m`), CAN
  signals, CRC and alive counter blocks in `lib_can.slx` (`script/build_lib_can.m`, also
  creates the `AliveStatus` enum), integer math (sin/cos/tan, atan2, asin/acos, angle <-> phase, sqrt, 1/sqrt, log2/ln, exp2/exp) in `lib_math.slx`
  (`script/build_lib_math.m`, test `build_math_test.m`), signal conditioning and control (PT1,
  rate limiter, moving average, 1-D / 2-D lookup, scaling, range / gradient checks, PI, integrator) in
  `lib_signal.slx` (`script/build_lib_signal.m`, test `build_signal_test.m`, consumer example
  `examples/build_temp_control.m` (checked by `testConsumerExample`); types and real-world
  parameters -> stored-integer constants in `lib/signal_mask_init.m`, all math int32 on stored integers;
  blocks with a TaskRate set it as the SampleTime of their inports/delays; MATLAB Function cores loop over
  `numel(x)` so vectors work; lib_logic/Hysteresis reuses the mask init, kind `'Hysteresis'`). Bit fields (BitField*, CanSignal*)
  share the engine `lib/field_mask_init.m`; masked blocks via `script/add_masked_block.m`. Masked subsystems, mask
  `Description` with the equation. Add each new block to its test (`build_lib_test.m` /
  `build_timers_test.m` + `timer_oracle.m`) with an independent MATLAB oracle, rerun it.
- Sum blocks (addition and subtraction) always `IconShape = 'rectangular'` (square), never round.
- Logical Operator: `AllPortsSameDT = 'on'`; Relational Operator: `InputSameDT = 'on'` (inputs of the
  same type; `script/mab_attributes.m` sets both in the lib_logic / lib_signal builders; other
  builders set them per block). `testLibraryAttributes` (toolkit_checks_test) checks these rules,
  square Sum, Switch criteria and, in lib_logic / lib_signal, saturation and `Simplest`.
- Data Type Conversion and every block with a type conversion (Sum, Product, MinMax, Abs, Switch ...):
  `SaturateOnIntegerOverflow = 'on'` (lib_logic / lib_signal, via `mab_attributes`). Not in lib_math /
  lib_bits / lib_can, which rely on wrap-around (phase, CRC, bit packing); MATLAB Function blocks stay
  `SaturateOnIntegerOverflow = false`.
- Rounding method `Simplest` on every block that has one (lib_logic / lib_signal via `mab_attributes`;
  a signed int32 `/` stays C division toward zero). Lines that run backwards (feedback) become local
  Goto / From pairs instead of loops drawn across the diagram (`mab_attributes` spread step). A
  crossing that layout cannot avoid: add a row `{block, 'src/port', 'dst/port'}` to the builder's
  forced Goto/From list (`gt` in build_lib_logic, the 4th argument in build_lib_signal); prefer
  first swapping commutative inputs (AND, OR, min, `++` Sum) or aligning ports so lines run straight.
  Check the layout with Model Advisor jc_0903 / db_0032 / db_0042 on a copy with links broken.
- MAB layout for block contents: inports left / outports right, lines with
  `'autorouting','on'`; lines from an Inport or subsystem/chart output get
  `ShowPropagatedSignals` (no own name), other lines a name; descriptive block names
  shown; Unit Delay `AttributesFormatString` `IC = ..\nTs = ..`; Description on every
  subsystem and chart; an annotation `Input: / Description: / Output:` (jc_0603 needs
  exactly this tag order) in every block. Align connected ports so lines are straight.
- Stateflow charts (MAB jc_0712/db_0137): `ExecuteAtInitialization = false`; enter each
  mode through a junction path that evaluates its initial state's transitions; reset as
  a sibling `Reset` state (not a self-loop); state names unique per chart; C action
  language has no `if` in state actions (use an `inc`-style variable).
- Timer charts: `ChartUpdate = 'DISCRETE'` + `SampleTime = 'TaskTs'` (from the mask),
  `RTWSystemCode = 'Inline'`. A per-instance mode cannot be folded with variant
  transitions (they only see base workspace / dictionary variables, not the mask), so
  each block links to a chart that contains only its modes.
- Optional ports (e.g. `SRLatch` Q_not): self-modifiable mask (`m.SelfModifiable =
  'on'`), initialization code swaps a Terminator <-> Outport; skip the swap when
  `bdroot` is the library. Choices that change logic (dominance) go through a
  Constant driven by the mask, so generated code keeps only the selected variant.
- Mask icon `text()` has no FontSize/FontWeight arguments: use `'texmode','on'` with
  `\fontsize{14}\bf`. Check icons by rendering: `print('-s<model>','-dpng',file)`.
- Never use `lib` as a variable name in scripts run in the base workspace: it shadows
  `lib.slx` ("Block diagram 'lib' is shadowed by a variable").
- Models: fixed-step discrete 0.01 s, single-tasking, ERT config copied from
  `toolkit_test` (see README "Code generation settings").
  The config follows the MAB / MISRA Model Advisor recommendations (diagnostics as error,
  no signed shifts). Exception: `toolkit_test` keeps `IntegerOverflowMsg` /
  `IntegerSaturationMsg` at warning (divide-by-zero and saturation tests); library test
  build scripts set both back to error after copying the config - keep that line in new
  test builders.

## PIL on the RP2040 / ESP8266 (`pil/rp2040`, `pil/esp8266`, tag `PIL` in `toolkit_test.mldatx`)

- Custom Embedded Coder PIL target, no support package (the installed MATLAB is R2025b base;
  offline support packages in ~/Downloads are Update 7 and `mpm` refuses them). Setup:
  `setup_rp2040_pil()` (Pico SDK in `~/pico/pico-sdk`, PlatformIO arm-none-eabi-gcc 12.3).
- The library builders add their `<Prefix>_PIL` case via `tests/add_pil_case.m` (attaches
  `ToolkitERT_PIL`, tag `PIL`); keep that line in new library test builders. Without the board,
  run the suite minus tag `PIL` (README "Running the tests"). Board: `rp2040pil.findBoard()`.
- `PIL:pil:PILNoMatchingConfigs` (only TI/C2000 configs listed): the target registry was cached
  before `pil/rp2040` was on the path. `script/project_startup.m` (project startup file) runs
  `RTW.TargetRegistry.getInstance('reset')`; run it by hand if the project was opened otherwise.
- PIL target selection `pil_target` (0 None / 1 RP2040 / 2 ESP8266, a MATLAB pref): the
  project startup opens a dialog on the desktop, which blocks MCP calls: set
  `setenv('TOOLKIT_PIL_TARGET','ESP8266')` before `openProject`. The PIL cases are shared: their
  pre-load `pil_target('check', mdl)` fails on None, else sets toolchain / device / endianness /
  division rounding / denormals in `ToolkitERT_PIL` (device first: it resets the others) and the
  code folder `work/codegen_pil_<target>/<mdl>` (per model: no shared `_sharedutils` to clash). New per-target settings go in that function.
- PIL needs `PortableWordSizes = 'off'` (on, the target code gets host 64-bit `long`/pointers and
  the coder-assumption check fails); denormals: RP2040 `FlushToZero`, ESP8266 `GradualUnderflow`
  (libgcc soft float). SIL needs portable word sizes on, hence the separate configuration set and
  code folders. A failed PIL build leaves a stale `_sharedutils`: clear the contents of
  `work/codegen_pil_<target>/<mdl>` / `work/cache_pil_<target>/<mdl>`.
- ESP8266: ESP8266_RTOS_SDK v3.4 (`~/esp/ESP8266_RTOS_SDK`, IDF build system) with its GCC 8.4
  (`~/esp/xtensa-lx106-elf`); Python 3.12 venv `work/esp8266_py` (made with `uv`; system Python is
  3.14, setuptools < 81 for `pkg_resources`). The SDK build needs `-DCMAKE_POLICY_VERSION_MINIMUM=3.5`
  (CMake 4 vs mbedtls), an existing `sdkconfig` file for `-DSDKCONFIG`, the console on UART0
  (`CONSOLE_UART_NONE` does not build) and `-u pthread_include_pthread_cond_var_impl` (SDK bug:
  it forces `..._cond_impl`). Restricting `COMPONENTS` breaks the link: build all.
- ESP8266 link: the SDK libraries must come after the PIL objects: put them in the Linker build
  tool's `Libraries` (-> `$(TOOLCHAIN_LIBS)`); a `TOOLCHAIN_LIBS` macro is overwritten by the
  template's empty one and the link "succeeds" with an empty ELF (the launcher now rejects a
  bin < 64 KB). Opening the CH340 port from MATLAB does not reset the board; pyserial does.
  `libmwrtiostreamserial` accepts at most 230400 baud ("Invalid baud rate" above): keep
  `PIL_BAUD` (rtiostream_esp8266.c) = `esp8266pil.paths().Baud` = 230400. After changing the
  target side, the setup rebuilds the platform by itself (`pil_stamp`: SDK commit, compiler, MATLAB,
  non-.m files of `pil/<target>`; `'rebuild'` forces it); still clear `work/codegen_pil_esp8266/*` (PIL apps are
  not relinked when only the SDK libraries change). A `TOOLKIT_PIL_TARGET` left set in the MATLAB
  session re-selects that target whenever the project startup runs.
- Toolchain from a copy of the host GNU toolchain: change options with
  `bc.getOption(tool).setValue(...)`; `setOption(tool, coder.make.BuildItem(..))` drops the macro
  (`CFLAGS`) and the makefile gets ` += $(_BASIC)` ("empty variable name").
- External tools from MATLAB `system()`: prefix `env -u LD_LIBRARY_PATH` (MATLAB's libstdc++ is
  older than picotool needs: `GLIBCXX_3.4.32 not found`).
- `libpico_pil.a` is linked with `--whole-archive` (boot stage 2 is not referenced by symbol)
  and `-Wl,-L work/pil_rp2040` (the SDK linker script includes `pico_flash_region.ld` from there).

## Project manager (`manager/`, design in `docs/manager_design.md`, open work in `next_steps.md`)

- `toolkit` (dispatcher) + `manager/+tk/` (logic) + `manager/templates/`; `manager` is on the
  project path. External commands only through `tk.run({prog, args...})` (quotes every argument;
  no pager, no git prompt, stdin `/dev/null`: under `system()` `git diff` otherwise hangs in a pager).
- Command syntax: values with spaces or commas in single quotes (`Tasks 'fast:0.01, slow:0.1'`);
  double quotes arrive literally.
- `tests/toolkit_manager_test.m`: pure logic and rejections in-process; scenarios in separate
  `matlab -batch` processes on a fixture repo (working tree copied, committed, tag `v0.0.0`),
  never on this project. `toolkit new` closes the current project: never run it in the MCP session (it refuses with a project
  open: toolkit:projectOpen; scenarios close the project and `addpath` the submodule's `manager`).
- Mutating commands go through `tk.save` (validate, refuse unsaved project dictionaries, one
  `tk.txn`, then project registration). Failure injection: `TOOLKIT_FAIL_AT=<step>` (`tk.fail_point`).
  A `work/txn` left by a crash is the only copy of the old state: `tk.txn` refuses
  (`toolkit:txnPending`) until it is restored or deleted by hand, never removes it itself.
- Fast iteration on scenarios: keep one project made by `toolkit new`, `cp -a` it per run, rsync
  `manager/` and `tests/manager_scenario.m` into the copy's `toolkit/`, run
  `manager_scenario('phase2')` / `('phase3')` there in `matlab -batch` (the copy is self-contained:
  relative submodule and project paths).
- Project registration (`addFile` / `addPath`) only after a transaction succeeds: the project
  definition is not snapshotted (`tk.register_generated`).
- MATLAB `regexp` drops a group nested in an optional non-capturing group (`(?:\[(\d+)\])?`):
  make the optional group itself capturing.
- Module convention (generated README, module annotation): every rate-dependent block in a module
  uses `TaskRate = Ts_<mod>`; `tk.rates` names blocks at another rate, never fixes them.
- `ProjectERT_SIL` / `ProjectERT` use `manager/toolkit_ert.tlc` (Model Settings > Code Generation >
  Toolkit). Switching a config set's system target file resets ~13 code options (signed shifts,
  parentheses, `UtilityFuncGeneration` ...): always go through `tk.stf` (`testToolkitStf`). The
  STF body must stay inside `%if EXISTS(::CompiledModel)` (unguarded, `tlc_c` fails with "Dot indexing
  is not supported"). A Toolkit tab value is shown only: `generate` writes it from `project.json`,
  Apply (`tk.stf_apply`) runs the toolkit command; the dialog's own edit is discarded.
- Pins live only in `target/<t>/` (`tk.assignments` = pin rules, `tk.target_rp2040` fills
  `manager/templates/rp2040/` with `{{key}}`); wrapper port Descriptions carry no pin.
- Boards are data: `manager/chips/<chip>.json` + `manager/boards/<board>.json` (+ the open project's
  `target/boards/*.json`), merged and checked by `tk.boards` (no board facts in code). A new board
  needs a unique `title` (Model Settings > Hardware board). On-board parts are `resources` (pins
  reserved, `io assign x onboard:<name>`); `tests/board_rules_golden.json` is the v0.2.0 snapshot:
  an intended rule change is patched in `testBoardRulesGolden`, never by regenerating the file.
- `toolkit build` puts `ProjectERT` into `<name>_gen.sldd` under the name `ProjectERT_SIL` in memory
  (models closed first, `discardChanges` after): every model's ConfigSetRef resolves the target
  config, no model is changed. Code in `work/codegen_fw/<board>` / `cache_fw/<board>` (the Hardware board is part of the config: one `_sharedutils` per board), packNGo -> `work/codegen_src`,
  CMake out of source in `work/fw/build`; picotool from `PICOTOOL_FETCH_FROM_GIT_PATH` (default
  `~/pico/picotool-cache`, one copy per host). The WS2812 status program is pre-assembled in
  `main.c` (no pioasm).
- `toolkit update` (`tk.update`): after the submodule moves, MATLAB runs every *other* toolkit file
  from disk (the new version, reloaded on its next call) while the executing file keeps its code,
  subfunctions included. So `update.m` calls only builtins and its own subfunctions after the move
  (own `sh` = `tk.run`); the new toolkit runs in a fresh `matlab -batch` (public `toolkit`
  commands only). Rollback is git (`reset --hard`, `clean -fd`, submodule checkout): it needs a
  committed project, and it also restores the project registration that `tk.txn` does not snapshot.
- PIO counters (`CNT` / `ENC`, `templates/rp2040/counters.pio`, pre-assembled into `io_map.c`;
  `testPioPrograms` compares with `work/pioasm`): the programs push every loop pass, faster than
  the CPU pops, so never read "until the RX FIFO is empty" (hangs `io_init` before the watchdog is
  armed: board off USB, needs BOOTSEL); pop the FIFO level + 1. CNT logic (edge modes from the
  parity of X), ENC deltas, the PWMI state machine and the monitor's deadline check (`io_deadline_missed`,
  wrap-safe: `runs` is mod 2^32) are plain C in `io_math.h` (host tests).
- Firmware scenarios: `tests/toolkit_firmware_test.m` (class-based for the `Firmware` / `RP2040`
  tags; `buildtool firmware`), not in `buildtool check`. Shared base project: `manager_fixture`.
- Helpers inside a MATLAB function: subfunctions, not nested functions (a nested helper's `c` / `k`
  is the caller's variable).

## After changing types or constants

1. `run('tests/build_types_test.m')` - rebuilds `toolkit_types_test`, its harnesses,
   input MAT and oracle MAT from the dictionaries.
2. `buildtool check` (or `runtests('tests/toolkit_test.mldatx')` + `runtests('tests/toolkit_checks_test.m')`):
   all must pass (20 cases: seven suites x MIL/SIL, plus 6 PIL cases tagged `PIL` that need the
   `pil_target` board, `buildtool pil`; without it select `~HasTag('PIL')`). Rebuild order when
   regenerating: `build_lib_can` before `build_types_test` (AliveStatus), see `buildtool regenerate`.
3. If `toolkit_test` config changes, recreate its harnesses (`sltest.harness.delete`
   / `create`): harnesses keep a copy of the config from creation time and fail with
   `MdlRefInconsistentOptimSettingsStr`.

## Pitfalls seen in this repo

- Mask initialization runs only on model update: after `add_block` of a self-modifiable
  block, `set_param(mdl,'SimulationCommand','update')` (try/catch) before wiring its
  ports. Find masked/linked contents with `'LookUnderMasks','all','FollowLinks','on'`.
- Stateflow: an entry/default-path transition whose arc touches its parent's border is
  re-parented ("... is on a default or entry path that exits the state"). Set
  `Midpoint` so the arc stays inside; `build_lib_timers` asserts the parent.
- A failed `build_lib_timers` run leaves `lib_timers.slx` deleted: fix and rerun it.
- Model Advisor skips masked subsystem contents: check library blocks in a harness with
  links broken and masks deleted (mask variables in the model workspace).
- Relational Operator does not accept `Inherit: Logical` as output type.
- Integer bit code under the MISRA config (signed shifts off, overflow = error):
  shift in `IntScal_u32` and narrow at the end (a u8/u16 shift is promoted to signed int
  and generated as multiply / `asr_s32`); mask bits *before* a left shift (shifting a set
  bit out is a wrap-on-overflow error); never reinterpret u32 -> s32 with a stored-integer
  conversion (overflow error) - sign-extend with `-1 - (s32)(~v AND m)`. Shift Arithmetic
  `Bidirectional`: positive = right, negative = left.
- MAB naming/indexing in block contents: no MATLAB keywords/functions as port, block or
  signal names (`data`, `set`, `inv`, `assign`, `align`, `hold`, `sign`, `flip`, `reset`, `delta`, `mean`, a `Max` label ... are flagged, jc_0231 / jc_0222);
  Selector/Assignment `IndexMode = 'Zero-based'`. Switch: `Criteria = 'u2 ~= 0'` with a
  boolean control (jc_0141); make the boolean with a Data Type Conversion to `boolean`
  (x != 0), not Compare To Zero / Relational Operator (jc_0651 flags their output type);
  Switch `AttributesFormatString` must show Threshold, InputSameDT, LockScale, RndMeth,
  ZeroCross and SampleTime (db_0140; see `sw_fmt` in `field_mask_init`).
- MATLAB Function blocks with mask parameters: cast the parameters to integers in the mask
  initialization (`CounterMax = uint8(CounterMax)`), else the code gets `#define ... (14.0)`
  (a double constant). Set them non-tunable, `SaturateOnIntegerOverflow = false`. MAB wants
  in the code: a header (Overview / Processing content / Arguments / Return value / Change
  history, mp_0032), every function result in a variable (mp_0040), plain variable indices
  (mp_0046), an integer loop counter (hisl_0102); no names that are MATLAB functions in any
  case (`Max`, `Init` ... na_0019 / jc_0232; also enum values: `INITIAL`, jc_0900). Output
  lines of a MATLAB Function show the propagated name (jc_0009). db_0112 (zero-based
  indexing) cannot be met by a MATLAB Function block.
- A feedback loop of inherited types (Unit Delay + Bitwise ops) is an under-specified data
  type error: put a typed Data Type Conversion in the loop (`StickyFlags/F_type`).
- Mask init that rebuilds block contents (`bits_mask_init`): adding ports redraws the icon,
  which re-enters the init (guard it), and a library link gets the library's contents back
  when the model loads, so decide "rebuild?" from the actual contents, never a stored flag.
  Use `'FollowLinks','on'` to find/delete contents of a linked block.
- A dropped `add_line` in a build script is not an error (the port just reads 0): only the
  tests catch it. Keep one call per statement, never after a `%` comment.

- lib_math (no libm, no float): angles as a phase `IntScal_u16`, 2^16 = one turn (quadrant
  = top bits, wraps for free); cores work on unsigned Q-format magnitudes (`fixdt(0,16,15)`)
  and apply the sign last (exact odd symmetry); convert to decimal types only at the output
  (Data Type Conversion `Nearest` on the unsigned magnitude = exact rounding). A decimal
  factor needs enough fraction bits: split it (`1 + 45128/2^20`, `AngleToPhase`) rather
  than one 16-bit constant. Signed values that must be shifted (CORDIC) go in offset binary
  (`X = x + 2^30`, `asr(x,i) = (X >> i) - (2^30 >> i)`), every sum ordered add-then-subtract.
  Sign of a signed value without a relational block or a sign-bit test: `|x| - x ~= 0`
  (Abs + Sum + Data Type Conversion to boolean). Integer division: Product `*/` on u32 with
  `RndMeth = 'Floor'` gives a plain `/` (no helper); force the divisor >= 1 with a MinMax.
  Avoid the Sine / Trigonometric Function / n-D Lookup Table blocks: under this config
  their code uses `asr_s32/asr_s64` and 64-bit types. Check every new block with a grep of
  the generated code for `math.h|real_T|double|float|asr_|int64`.
- lib_math MATLAB Function blocks with a per-instance method (`Method` popup: 12 steps + 1 multiply
  / 20 steps): the mask init sets `NSTEPS`/`KQ` (`uint32`) and the function takes them as
  non-tunable `Parameter` data (`dd.Scope = 'Parameter'; dd.Tunable = false`), so the loop bound
  is a constant and `KQ = 0` folds the multiply away. Never branch on something that is constant
  for a block (`isa`, a mask flag) inside the function: hisl_0101 flags the dead branch. Library
  blocks that link to other blocks of the same library (`Asin` -> `SqrtLut`, `Atan2Lut`):
  `save_system` the library before `add_block` ("must be saved before creating new library links").
- Results with a wide range come in two forms: mantissa/exponent (`m` Q15 + `e`) and a clamped
  `U32` word (`RsqrtLutU32`, `Exp2U32`, `ExpU32`); keep both when adding such a function.
- One block for u16 and u32 inputs: a Data Type Conversion (Stored Integer) to `fixdt(0,WL,0)`
  with `WL` from the mask init resolves to plain `uint16`/`uint32`, and a MATLAB Function with
  an inherited input can branch on `isa(x,'uint16')` at compile time (constant loop bound per
  type, no self-modifiable mask). `add_masked_block` popups are not evaluated: `str2double`.
- sqrt-style normalisation: shift by an even amount (`xn = x << 2h`) so the root is exact
  after `>> h`; variable shifts via Shift Arithmetic with `BitShiftNumberSource = 'Input port'`
  generate a plain unsigned `<<` / `>>`. An exact-rounding correction of a table result
  compares `x` with `y^2 +- y` through MinMax + Sum + boolean DTC (no relational block).
- Sum of unsigned fixed-point inputs: set `AccumDataTypeStr` to an unsigned 32-bit type,
  else u16 operands are promoted to `int` and the subtraction is signed. Product with
  `RndMeth = 'Nearest'` on binary-point types is fine (`(x >> s) + carry bit`); the
  `Simplest` rule above is for decimal slopes.
- MATLAB Function code: `bitsra(x, n)` on uint32 gives a plain `>>` (`bitshift` with a
  negative variable gives a branch with a signed negation); give the shift count an
  unsigned type (`uint32(14)`), a double literal is a signed operand for hisl_0019. hisl_0019
  still flags the CORDIC loops (`bitsra(x, it)`, all uint32; code is a plain unsigned `>>`):
  a checker false positive, reported, not fixable by renaming or retyping. The same false positive hits
  the exp2/exp cores (`exp2_q30`, `to_u32`): bisecting shows the hits move when one shift is
  removed and include `bitsra(uint32(4294967295), s)`; explicit input types do not help. The
  log2 normalisation (`xn = xn * uint32(2^k)` instead of `bitsll`) clears it for Log2/Ln. Model Advisor
  Design Verifier checks (hisl_0003/0028/0067/0101) need an atomic subsystem in the harness;
  hisl_0073 ends "Incomplete" (it cannot resolve dictionary types). Never
  name a function file like a model that may be loaded (`ma_x.m` vs model `ma_x`): the
  loaded model shadows it.
- Root inport of a scaled type (`AngScal0p0001_s16`): the external input must be `fi`
  data of that type (`fi(0, numerictype(1,16,1e-4,0))`, set `.int`), not int16.
- Never call `Simulink.fileGenControl('reset')`: it drops the project's
  `work/cache` + `work/codegen` folders for the session and builds land in the
  current folder. Restore with
  `Simulink.fileGenControl('set','CacheFolder',<root>/work/cache,'CodeGenFolder',<root>/work/codegen,'createDir',true)`.
- "Content ... does not match content in slprj folder" (e.g. after editing a
  parameter Description), "configuration differs from ... _sharedutils" or "alias types for
  the following shared data do not match" (after changing a constant's type): clear the
  *contents* of `work/codegen` and `work/cache`, not the folders (deleting the folders
  removes them from the MATLAB path).
- `/tmp` is RAM (tmpfs): Data Inspector stores (`/tmp/*.dmr`) grow with every logged run (the
  66410-step timer input adds GBs) and survive a crash. When `/tmp` fills, the slxc write fails
  ("Could not write zip entry"), PIL runs log empty outputs and Test Manager reports "Simulation
  stopped before end time". `Simulink.sdi.clear` between long runs; delete `.dmr` files no process holds.
- To inspect generated code, read `work/codegen/<model>_ert_rtw/` only after a build
  that actually ran; check the file timestamp against the model.
- The oracle uses int64 integer math on purpose: doubles mis-round decimal ties
  (0.1 is not exact in binary). Validate any new oracle logic with exact integers.
- Test Manager `getComparisonSignalResults` can throw for result sets without a
  comparison; per-signal analysis is easier with `types_test_check(out.yout)` on a
  direct `sim` of the harness.
- Avoid workspace variable names that shadow functions (`log`, `pi`, `e` ...) in
  `evaluate_matlab_code` snippets; the base workspace persists between calls.
- MATLAB project `addFile` stages files in git automatically.
- `SimulationInput.setExternalInput(Dataset)` maps elements to inports by **position**,
  not name: add Dataset elements in inport order (`_x` before `_y`). Two operands of
  the same type swap silently.
- "Unable to use definition of enumerated type ... defined externally": enum values
  are still held in workspace variables (sim outputs). Clear them and
  `Simulink.data.dictionary.closeAll`; fresh sessions / Test Manager are unaffected.
- DataTypes test cases failing with no error message after an inport count change:
  the `.mldatx` input mapping is stale. `build_types_test` re-maps it (`map(input,0)`).
