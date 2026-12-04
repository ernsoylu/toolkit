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
  then `removeEnumeral(ed,1)` (drops the placeholder `enum1`).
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
  creates the `AliveStatus` enum). Bit fields (BitField*, CanSignal*)
  share the engine `lib/field_mask_init.m`; masked blocks via `script/add_masked_block.m`. Masked subsystems, mask
  `Description` with the equation. Add each new block to its test (`build_lib_test.m` /
  `build_timers_test.m` + `timer_oracle.m`) with an independent MATLAB oracle, rerun it.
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

## After changing types or constants

1. `run('tests/build_types_test.m')` - rebuilds `toolkit_types_test`, its harnesses,
   input MAT and oracle MAT from the dictionaries.
2. `runtests('tests/toolkit_test.mldatx')` - all 6 test cases must pass.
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
  signal names (`data`, `set`, `inv`, `assign`, `align`, `hold`, `sign` ... are flagged);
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

- Never call `Simulink.fileGenControl('reset')`: it drops the project's
  `work/cache` + `work/codegen` folders for the session and builds land in the
  current folder. Restore with
  `Simulink.fileGenControl('set','CacheFolder',<root>/work/cache,'CodeGenFolder',<root>/work/codegen,'createDir',true)`.
- "Content ... does not match content in slprj folder" (e.g. after editing a
  parameter Description) or "configuration differs from ... _sharedutils": clear the
  *contents* of `work/codegen` and `work/cache`, not the folders (deleting the folders
  removes them from the MATLAB path).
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
