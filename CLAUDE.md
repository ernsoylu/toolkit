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
  Physical families put the unit in the Description (see README types table); all six
  variants except `TimeScal`/`AbsTempScal` (unsigned only). Create families with
  `add_type_family(family, qty, unit, digits, signs)` (`script/`), not by hand.
- Write slopes as decimal literals (`1e-5`, `str2double('1e-5')`), never `10^-5` or
  `0.1*0.1`: they differ by 1 ulp and Simulink then rejects the data type match.
- New constant in `externs.sldd`: `Simulink.Parameter`, `StorageClass = 'Custom'`,
  `CustomStorageClass = 'ExportToFile'`, `HeaderFile = 'externs.h'`,
  `DefinitionFile = 'externs.c'`. Type: most precise 16-bit type if rel.err < 1e-4,
  else 32-bit (32-bit constants force 64-bit math). Record value/stored/rel.err in
  Description, then add a row to the README constants table.
- Dictionary chain: `toolkit_test.sldd -> toolkit.sldd -> {datatypes, externs, enums}`.
  Reference dictionaries by file name only.
- Fixed-point multiply of decimal types: Product block with `RndMeth = 'Simplest'`
  (exact `trunc(x*y/10^n)`). Never a single Product with `Nearest` (up to 1.5 LSB off).
  Correctly rounded variant: exact wide product + Data Type Conversion (`mulx`).
- Models: fixed-step discrete 0.01 s, single-tasking, ERT config copied from
  `toolkit_test` (see README "Code generation settings").

## After changing types or constants

1. `run('tests/build_types_test.m')` - rebuilds `toolkit_types_test`, its harnesses,
   input MAT and oracle MAT from the dictionaries.
2. `runtests('tests/toolkit_test.mldatx')` - all 4 test cases must pass.
3. If `toolkit_test` config changes, recreate its harnesses (`sltest.harness.delete`
   / `create`): harnesses keep a copy of the config from creation time and fail with
   `MdlRefInconsistentOptimSettingsStr`.

## Pitfalls seen in this repo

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
- DataTypes test cases failing with no error message after an inport count change:
  the `.mldatx` input mapping is stale. `build_types_test` re-maps it (`map(input,0)`).
