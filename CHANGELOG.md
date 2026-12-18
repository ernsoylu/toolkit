# Changelog

Format: one section per release, newest first. Interface changes (types, constants, enums,
block behaviour visible to a consumer) are marked **interface**.

## Unreleased

### Added
- Project manager: `toolkit set watchdog_ms <ms>` (the hardware watchdog timeout; before, only a
  hand edit of `project.json` changed it).
- Model Settings > Code Generation > Toolkit: `ProjectERT_SIL` and `ProjectERT` use the system
  target file `toolkit_ert.tlc` (ert.tlc plus a "Toolkit" tab with the board and the watchdog,
  written by `generate` from `project.json`). Apply runs `toolkit board set` / `toolkit set
  watchdog_ms`; a refused value changes nothing. Generated code is the same as with ert.tlc;
  referenced models' code moves from `slprj/ert` to `slprj/toolkit_ert`.
- Pin mapping window (`toolkit io window`, or "Pin mapping..." in the Toolkit tab): one row per
  interface with a list of the free pins that fit its kind and the on-board parts that take it;
  a change runs `toolkit io assign` / `io unassign`, a refused one shows the error and goes back.

### Fixed
- `toolkit board set` back to a board on which every interface already has its pin (e.g. rp2040 ->
  pico) failed with "Index exceeds array bounds".

## v0.4.0 (2026-12-17)

### Added
- Project manager: chips and boards are data files (`manager/chips/*.json`,
  `manager/boards/*.json`), merged by `tk.boards`; a golden test keeps the v0.2.0 pin rules.
- Boards `rp2040` (bare chip: every GPIO, SDK board `none`, `boot2_generic_03h`, `flash_bytes`
  2 MB: set it to the PCB's flash),
  `esp32_wroom_32d` and `hw394` (chip `esp32`; interfaces, models and wrapper only, like `esp8266`).
- Every board appears in Model Settings > Hardware board (session registration, `tk.register_boards`);
  `ProjectERT` selects the project's board.
- On-board resources (Pico LED, HW-394 LED and BOOT button): `toolkit io assign <name> onboard:led`;
  `io list` shows them.
- `toolkit board set <name>` (switch boards, carry over the pins that fit, report the others) and
  `toolkit board new <name> From <board>` (a project board `target/boards/<name>.json` for a custom
  PCB, checked like the shipped ones).

### Changed
- **interface** (`project.json`): the Pico's GP25 is the on-board LED and is no longer a free pin:
  an assignment `{ "pin": 25 }` is refused with a message; write `{ "onboard": "led" }`
  (`toolkit io assign <name> onboard:led`). Board field `out_only` is gone.

## v0.3.0 (2026-12-17)

### Changed
- **interface** `lib_signal/PI`: anti-windup by conditional integration. The integrator holds
  while `Kp*e + I` is beyond YMin / YMax and e pushes further into that limit (before: only
  clamped to the output range, so it still wound up while P saturated the output and recovered
  slowly). Output differs after saturation; with Kp = 0 it is unchanged. Signal baselines and
  `temp_control` expected outputs regenerated.
- GitHub CI runs `buildtool ci`, the part of `buildtool check` that needs no Coder / Coverage
  licence (MIL, model checks, manager in-process tests). It failed on every run before. SIL,
  code checks, coverage and the manager scenarios run with `buildtool check` on a licensed machine.

### Fixed
- Firmware: PWMI edge interrupts ran at the USB interrupt's priority on core1 and were late by
  up to ~135 us while USB transfers ran; the GPIO interrupt is now above USB (worst case 52 us
  under USB load, 99th percentile 1 us when quiet). PWMI duty under USB load is still off by up
  to ~1 % (open, C1.1).
- Firmware: the deadline monitor faulted when the 32-bit run counter wrapped (49.7 days at a
  1 ms task); now wrap-safe (`io_deadline_missed`, test `testDeadlineMath`).
- Firmware: a HardFault on core1 left core0 writing outputs until the watchdog reset; it now
  latches the fault and core0 puts outputs back to safe after a write in flight.
- Firmware: `configASSERT` was compiled out (Release build, `NDEBUG`); now always on, handled
  like a HardFault, cause shown by `d` after the reset.
- `lib_signal`: LowPassPT1 rejects a Tau that rounds more than 5 % off; GradientCheck rejects a
  MaxRate below one step per task step (test `testSignalTimeQuantisation`).
- `buildtool regenerate` restores only the files its builders deleted; `tk.txn` keeps a snapshot
  left by a crash and refuses (`toolkit:txnPending`) instead of deleting it.
- `lib_math/SqrtLut` Logical Operators and `lib_timers/Watchdog` Relational Operator now require
  inputs of the same type (no code change: the inputs already were); the block rules are
  checked by `testLibraryAttributes`.
- `.gitignore` covers all of `work/` (derived); README: six PIL cases on the ESP8266.
- `setup_rp2040_pil` failed on a clean checkout (no `work/pil_rp2040` yet): cmake ran with MATLAB's
  `libstdc++` (`GLIBCXX_3.4.32 not found`); now without `LD_LIBRARY_PATH`, as the ESP8266 setup.

## v0.2.0 (2026-12-11)

Milestone M2 of the project manager (`next_steps.md`): interface kinds PWMI / CNT / ENC,
`toolkit update`, the ESP8266 placeholder board. Open in this release: the wired bench run of
PWMI / CNT / ENC (`manager_scenario('bench')`; the board ran the image without fault, the inputs
were not driven), the 1 MHz CNT / ENC limits and the PWMI budget of 40000 edges/s (provisional),
an update with the full firmware build (tested with `NoFirmware true`). AOUT is rejected on every
board (no DAC). The v0.1.0 bench items stay open.

### Added
- Project manager: pins for `PWMI` (core1 edge interrupts, timeout, edge-rate guard with fault),
  `CNT` (PIO edge counter, rising / falling / both) and `ENC` (PIO x4 quadrature decoder) on the
  RP2040 boards; validation of the PWMI edge budget and of the PIO state machines and program
  slots. Tests `testInputMath` (host-compiled CNT / ENC / PWMI logic), `testPioPrograms`.
- Firmware diagnostics `i` (interface values, CNT / ENC totals) and `g` (raw pin levels).
- `toolkit generate` names a module that has only ports and virtual blocks (Simulink cannot compile
  it) instead of the raw Simulink error.
- `toolkit update [Ref] [Source] [NoFirmware]`: moves the toolkit submodule and builds the project
  with the new toolkit in a fresh MATLAB; git rollback on failure (needs a committed project).
  Test `testPhase6Scenario`.
- Board `esp8266` placeholder: `generate` gives `ProjectERT` the ESP8266 device settings (Generic
  32-bit, gradual underflow, as the PIL target); `io assign` / `build` / `flash` raise
  toolkit:notImplemented. Test `testPhase7Scenario`.

### Fixed
- `toolkit new` with a project open (e.g. the toolkit project) failed after creating the folder:
  creating the new project closed the open one and took the toolkit off the path. It now refuses
  first (toolkit:projectOpen) and says how to run it.

## v0.1.0 (2026-12-11)

First release (milestone M1 of the project manager, `next_steps.md`). Open in this release (bench
measurements, `next_steps.md` Phase 4): fault-to-safe-output delays measured on the pins, two AIN
channels at known voltages under preemption, a TON in a 100 ms task against the board clock, a
status-light build on the `rp2040_zero`.


Fixes from the library and artefact gap report (`docs/Toolkit-Library-and-Artefact-Gap-Report.md`).

### Fixed
- **interface** lib_timers: a preset that is not a multiple of TaskRate is rounded up to whole task
  steps from its physical value. It was first rounded to the time type's step, so 4 ms at 10 ms
  expired at step 0 instead of 1 and 14 ms at step 1 instead of 2. A preset that rounds above the
  type maximum is an error (`lib_timers:PTRange`).
- lib_timers: ET no longer trips the saturation diagnostic at the type maximum (MinOnOff counted
  past 655.35 s with a 16-bit time word); every chart limits the increment to the type maximum.
- lib_signal: gains just inside the 1e-4 tolerance at the fraction limit are accepted (best
  semiconvergent, e.g. Ki * TaskRate = 6.103e-5 -> 1/16384).
- lib_math: `Ln` rejects a zero, negative or non-finite InputStep (`lib_math:InputStep`);
  `RsqrtLut` icon draws its `e` port label.
- PIL setup rebuilds the board platform when the SDK commit, compiler, MATLAB release or
  platform sources change (`script/pil_stamp.m`), not only when no build exists.
- RP2040 flashing no longer fails when the desktop auto-mounts the BOOTSEL drive first
  (`flash_uf2.sh`: "AlreadyMounted").
- Project: obsolete `tests/toolkit_pil.mldatx` entry removed; `mab_attributes.m`,
  `add_pil_case.m`, `findBoard.m` and the two vendor PDFs registered.
- DataTypes test regenerated (enum `AliveStatus` was missing).
- README: DataTypes diagnostics (overflow warning, saturation none), rebuild order (CAN before
  DataTypes, Signal builders).

### Changed
- **interface** `DEG2RAD` is `NumScal0p000001_u16` (stored 0.017453, rel. error 1.7e-5; was
  `NumScal0p00001_u16`, 0.01745, 1.9e-4). New family `NumScal0p000001_*` (six types).
  Upgrade: clear the contents of the code generation and cache folders (slprj); a stale
  shared `externs.h` fails the build with "alias types ... do not match".
- **interface** `toolkit.sldd` holds `ToolkitERT`, the strict configuration for consumer models
  (overflow and saturation as errors), for use through a configuration reference.

### Added
- Project manager `toolkit` (`manager/`, README "Starting a project"): `new` (project with the
  toolkit as a pinned submodule and referenced project), `module`, `io` (interfaces, pin
  assignments with the board's pin rules, free pins), `connect` / `disconnect` / `connect auto`,
  `generate` (multitasking wrapper with deterministic Rate Transitions, module rate check, wiring
  table, FreeRTOS + Pico SDK target sources), `build` (target code, firmware, manifest with an input
  hash) and `flash` (refuses a stale build, checks the build id on the board). Boards `pico`,
  `rp2040_zero` (`esp8266`: models and wrapper only); interface kinds with pins: DI, DO, AIN, PWMO.
  Tests `toolkit_manager_test` (in `buildtool check`), `toolkit_firmware_test` (`buildtool firmware`).
- `rp2040pil.paths`: `Sdk`, `FreeRTOS`, `PicotoolCache`; `flash_uf2.sh --find` lists every board, an
  explicit port wins over a board already in the bootloader, a failed copy is an error.
- lib_signal `SignalQualifier`: signal freshness (explicit new-sample input), last-valid hold,
  substitution and `SigQual` / age outputs; tests `SQ_a`, `SQ_b`, `SQ_v`, `testQualifierTimes`.
- `examples/temp_control.slx`: consumer example (RangeCheck + SignalQualifier + PI heater) that links
  only `toolkit.sldd` and uses `ToolkitERT` by reference; saved trace and expected outputs,
  `testConsumerExample` (MIL, SIL).
- **interface** `LICENSE.md`: PolyForm Noncommercial License 1.0.0 (commercial use by separate licence).
- Tests: timer preset boundaries (4 ms, 14 ms, PT_off, largest u16 preset), a 656 s dwell
  through the u16 time limit, PI / integrator gain at the fraction limit, CAN FD (12 and 64-byte
  frames, Intel and Motorola, last legal bit, hand vector 0xABC at 500|12), 16-bit parity, the
  other method of Exp2 / Exp2U32 / Exp / ExpU32, `DataTypes_PIL` (tag PIL).
- `tests/toolkit_checks_test.m`: mask rejection diagnostics, enum outputs vs dictionary, enum
  manifest (`sldd/enums_manifest.csv`), diagnostics of every test model and harness, strict
  configuration, project membership vs git, integer-only generated code.
- `buildfile.m` (`buildtool check | pil | regenerate`), `.github/workflows/ci.yml`,
  `THIRD_PARTY_NOTICES.md`, `docs/requirements.md` (with measured timer coverage),
  `docs/interface_catalogue.md`, `docs/codegen_evidence.md`.
- `testTimerCoverage`: decision / condition / MC/DC of the timer charts with a regression floor.
