# Next steps: project manager (`toolkit`)

Goal: a user who wants to use the toolkit runs one MATLAB command. It creates a new MATLAB
project in a folder they choose, adds the toolkit from GitHub as a git submodule, references it
as a MATLAB project, and builds a target-ready skeleton: board-independent I/O interfaces that are
later assigned to board pins, a wrapper model with one trigger port per task rate, FreeRTOS tasks
that call it, and module models (SWCs) in `modules/` that hold the user's logic.

Status: draft plan (2026-12-06; decisions Q1, Q2, Q3, Q5 recorded the same day), revised 2026-12-09 after two reviews
(`critic2026-12-09_20-56-20.md`, `critic2026-12-09_21-06-55_agy.md`), then for FreeRTOS
scheduling and interfaces assigned to pins (2026-12-09). Nothing below is built yet.

Scope:
- **v1:** RP2040 (Raspberry Pi Pico) on FreeRTOS SMP, periodic tasks, modules, interfaces of kind
  DI / DO / AIN / AOUT / PWMI / PWMO / CNT / ENC assigned to pins; commands `new`, `module`, `io`,
  `generate`, `build`, `flash`, `update`. ESP8266: interfaces, models and wrapper, but
  `io assign` / `build` / `flash` stop with `toolkit:notImplemented`.
- **v2:** I2C / SPI / UART buses, device drivers, byte streams (section 7): devices provide
  interfaces the same way pins do. Designed now so v1 does not block them, built after v1 has run
  on a real project.
- **Host:** Linux only in v1 (the flash script and the firmware build use `udevadm`, `lsblk`,
  `udisksctl`, `env -u LD_LIBRARY_PATH`). Prerequisites: MATLAB R2025b + Simulink, Embedded Coder,
  Simulink Test; git; CMake + make; Pico SDK and arm-none-eabi-gcc as for the RP2040 PIL
  (`PICO_SDK_PATH`, `RP2040_GCC_BIN`); FreeRTOS kernel, Raspberry Pi fork with the RP2040 SMP port
  (`FREERTOS_KERNEL_PATH`, default `~/pico/FreeRTOS-Kernel`). `toolkit new` checks them and names
  what is missing.

---

## 1. What the user does

```matlab
% once: a clone of this repo on the MATLAB path (its manager/ folder), or the toolkit project open
toolkit new ~/work/heater Board pico Tasks "fast:0.01, slow:0.1"

% in the new project (opens automatically; the toolkit submodule is a referenced project)
toolkit io add temp_in AIN                      % interfaces: what the application needs
toolkit io add heater_pwm PWMO Freq 1000
toolkit module add temp_scale Task slow In "temp_in:mUScal0p1_u16" Out "temp:TempScal0p01_s16"
toolkit module add heater_ctrl Task fast In "temp:TempScal0p01_s16" Out "heater_pwm:PctScal0p01_u16"
toolkit connect auto      % propose connections by matching names, print them, save on confirm
toolkit connect temp_scale.temp heater_ctrl.temp     % or one by one: producer consumer
toolkit generate          % wrapper + wiring table; simulate / test before any pin is chosen
toolkit io list           % interfaces, their assignment, free pins that fit each one
toolkit io assign temp_in GP26                       % assignment: how the board provides it
toolkit io assign heater_pwm GP15
toolkit build             % generate check + code generation + FreeRTOS / Pico SDK firmware (.uf2)
toolkit flash             % flash work/fw/heater.uf2 (built by the last `build`)
toolkit update Ref v0.3.0 % move the submodule, refresh configs, regenerate, build check
```

Connections of this example (explicit in `project.json`, section 3): `io.temp_in` (AIN, GP26)
-> `temp_scale.temp_in` (slow); `temp_scale.temp` -> `heater_ctrl.temp` (fast, cross-task);
`heater_ctrl.heater_pwm` -> `io.heater_pwm` (PWMO, GP15).

Syntax: one parser for key/value pairs, so command syntax (above) and function syntax
(`toolkit("io", "add", "heater_pwm", "PWMO", Freq=1000)`) mean the same. In command syntax every
value arrives as text: the parser converts numbers (`1000`, `0x48`), expands `~`, and accepts paths
with spaces when quoted. `Key=Value` tokens are not used.

What each command changes:

| Command | Edits `project.json` | Writes generated files | Touches user files |
|---------|---------------------|------------------------|--------------------|
| `new` | creates it | yes (via `generate`) | creates the project |
| `module add` / `module remove` | yes | yes | `add` creates the module model once; `remove` deletes nothing |
| `io add` / `io remove` | `interfaces` (+ its assignments on remove) | yes | no |
| `io assign` / `io unassign` | `assign.<board>` | yes | no |
| `io list` | no | no | no |
| `connect` / `disconnect` / `connect auto` | `connections` (`auto` only after confirmation, or with `Yes true`) | yes | no |
| `generate` | no (reads it) | yes | no |
| `build` | no | runs `generate`, then `work/` only | no |
| `flash` | no | no | no (uses the last `.uf2`, warns if older than `project.json` or a model) |
| `update` | `toolkit.ref` / `commit` | yes | no |

---

## 2. Layout of a generated project

```
heater/                            git repo (git init by `toolkit new`)
  heater.prj                       MATLAB project; references toolkit/ (relative)
  project.json                     board, tasks, modules, interfaces, assignments, toolkit ref
  .gitignore                       work/, *.slxc, slprj/, *_rtw/
  .gitmodules
  README.md                        how to add modules / interfaces, assign, build, flash, test; licence
  buildfile.m                      `buildtool check`: runtests on tests/
  toolkit/                         git submodule (github.com/ernsoylu/toolkit), pinned commit
  sldd/heater.sldd                 -> toolkit.sldd; Ts_<module>, ProjectERT, ProjectERT_SIL (generated);
                                   user types / enums / calibration parameters (user-owned)
  wrapper/heater_wrapper.slx       GENERATED, never edit by hand
  modules/<mod>/<mod>.slx          SWC: created once by `module add`, then owned by the user
  tests/                           user tests (empty + README: how to make a module harness)
  target/rp2040/
    CMakeLists.txt                 GENERATED: Pico SDK + FreeRTOS project of the firmware
    FreeRTOSConfig.h               GENERATED: SMP, 1 kHz tick, static allocation, stack checks
    main.c                         GENERATED: FreeRTOS tasks (model tasks, service tasks), watchdog
    io_map.c / io_map.h            GENERATED: interface <-> pin code of the active board
  target/esp8266/README.md         placeholder (target not implemented)
  work/                            cache, codegen, codegen_fw, codegen_src, gen_tmp, fw (ignored)
```

Generated files carry a header line `GENERATED by toolkit generate - do not edit`. The project
name must be a valid identifier; it defaults to the folder name, `Name` overrides it (a folder
`my-heater` needs `Name my_heater`).

---

## 3. `project.json` schema (v1)

```json
{
  "schema": 1,
  "name": "heater",
  "board": "pico",
  "toolkit": { "url": "https://github.com/ernsoylu/toolkit.git", "ref": "v0.1.0",
               "commit": "<full 40-character SHA>" },
  "tasks": [
    { "name": "fast", "period": 0.01 },
    { "name": "slow", "period": 0.1 }
  ],
  "modules": [
    { "name": "temp_scale",  "task": "slow" },
    { "name": "heater_ctrl", "task": "fast" }
  ],
  "interfaces": [
    { "name": "temp_in",    "kind": "AIN" },
    { "name": "heater_pwm", "kind": "PWMO", "freq": 1000 },
    { "name": "start_btn",  "kind": "DI" },
    { "name": "status_led", "kind": "DO", "init": false }
  ],
  "assign": {
    "pico": {
      "temp_in":    { "pin": 26 },
      "heater_pwm": { "pin": 15 },
      "start_btn":  { "pin": 2, "pull": "up", "invert": true },
      "status_led": { "pin": 25 }
    }
  },
  "connections": [
    { "producer": "io.temp_in",             "consumer": "temp_scale.temp_in" },
    { "producer": "temp_scale.temp",        "consumer": "heater_ctrl.temp" },
    { "producer": "heater_ctrl.heater_pwm", "consumer": "io.heater_pwm" }
  ],
  "watchdog_ms": 500
}
```

Interfaces are what the application needs; they are board-independent and become the wrapper's
root ports. Assignments are how one board provides them (pin and electrical settings); they only
affect `io_map.c`. `assign` is keyed by board, so one project can hold assignments for several
boards; `board` selects the one that is validated and built. The target (RP2040 / ESP8266)
follows from the board (section 6).

Interface kinds (`kind` key in JSON). The type is fixed per kind, so a model never depends on
the board:

| Kind | Meaning | Root port(s) | Type | Settings on the interface | Settings on the assignment |
|------|---------|--------------|------|---------------------------|----------------------------|
| `DI` | digital input | inport | `boolean` | - | `pin`, `pull` (up / down / none), `invert` |
| `DO` | digital output | outport | `boolean` | `init` (state before the first task run) | `pin`, `invert` |
| `AIN` | analog input | inport | `mUScal0p1_u16`: pin voltage in mV (0.0..6553.5) | - | `pin`, `vref_mv` (board default) |
| `AOUT` | analog output | outport | `mUScal0p1_u16`: voltage in mV | `init` (mV) | `pin` (no DAC on `pico` / `esp8266`: needs a board with a DAC or a v2 DAC device) |
| `PWMI` | PWM / frequency input | inports `<name>` + `<name>_freq` | `PctScal0p01_u16` duty, `FreqScal0p1_u32` Hz | `max_freq` (Hz), `timeout` (s, no edge -> freq 0, duty = 0 or 100 % by pin level) | `pin`, `pull`, `invert` |
| `PWMO` | PWM output | outport | `PctScal0p01_u16`: duty, clamped to 100 % | `freq` (Hz), starts at 0 % | `pin`, `invert` |
| `CNT` | pulse counter | inport | `IntScal_u32`: pulses since the previous run of the consuming task | `edge` (rising / falling / both), `max_freq` (pulses/s) | `pin`, `pull`, `invert` |
| `ENC` | quadrature encoder (A/B, x4 decoding) | inport | `IntScal_s32`: counts since the previous run of the consuming task (positive = A leads B) | `max_freq` (counts/s) | `pin` (A; B is `pin + 1`), `pull`, `swap` (reverse direction) |

`CNT` and `ENC` deliver a delta per task run, not a running total: the model integrates position
or divides by `Ts` for a rate (exact integer math, no wrap-around inside the model). The hardware
counter is 32-bit and free-running; `io_map.c` keeps the last raw value and returns the
difference in unsigned / two's-complement arithmetic, so its wrap is harmless. An index pulse (Z)
is not part of `ENC` in v1 (Q12). Electrical noise is the wiring's job: mechanical contacts on a
`CNT` need an RC filter (the PIO counts every clean edge it sees).

Analog values are always voltages in mV at the pin (`AIN` delivers them, `AOUT` takes them);
the conversion to the physical quantity (sensor gain / offset, divider ratio) is model code
(lib_signal Scaling / Lookup1D from mV), so it stays valid when the board changes. `io_map.c`
converts `stored = (counts * vref_mv * 10 + full / 2) / full` in uint32 (0.1 mV steps; RP2040
`full` = 4095, 12 bit, `vref_mv` 3300 on `pico`; ESP8266 1023, 10 bit, 1000 on the bare chip,
about 3200 behind a NodeMCU divider). `vref_mv` is the calibration knob of a real board (measure
the reference once and set it in the assignment).

Connections (Q5 decided): every signal path is a saved `{producer, consumer}` pair. Endpoints are
`io.<interface>` (an input interface is a producer, an output interface a consumer) or
`<module>.<port>` (outport = producer, inport = consumer). A producer may feed several consumers;
a consumer has at most one producer. `connect auto` only proposes pairs whose names match
(unambiguous ones), prints them and saves them after confirmation; nothing is ever wired by name
without being saved.

Ownership (one rule): `project.json` owns the deployment (board, tasks, which modules exist and in
which task, interfaces, assignments, connections). A module model owns its interface: `In` /
`Out` of `module add` are creation arguments only and are not stored. `generate` reads ports
from the models; a connection whose port no longer exists or no longer matches (renamed port,
type change) is an error at `generate` that names the connection.

JSON I/O: `jsondecode` returns a struct array for same-key objects, a cell array for mixed
keys, and `[]` for empty lists; `jsonencode` writes a 1-element struct array as an object. So all
reads and writes go through `tk.json_read` / `tk.json_write`, which always hold list fields as
cell arrays of structs and always write JSON arrays. Unit test: 0, 1, 2 same-key and 2 mixed-key
elements, round trip.

Validation (before anything is written; errors name the field):
- schema: `schema` known (newer -> "update the toolkit"), required fields present, unknown fields
  rejected, `board` / `kind` from the known lists;
- names (project, tasks, modules, interfaces, module signals): valid MATLAB identifiers that are
  also safe C identifiers: no MATLAB keyword, no C keyword (`const`, `static`, `default`,
  `register` ...), no MAB-flagged name (`data`, `reset`, `sign`, `mean` ... CLAUDE.md list), no
  Pico SDK / FreeRTOS / generated name (`main`, `i2c0`, `uart1`, `io_init`, `vTask*`, `x*`,
  `<project>_wrapper*` ...), unique across all kinds, and not ending in a generated suffix
  (`Task`, `_ok`, `_rx`, `_rx_len`, `_tx`, `_tx_len`);
- new names only (at `module add` / `io add` / `new`): `exist(name) == 0`, so a module cannot
  shadow a toolkit model or function (the toolkit's `tests/` and `examples/` are on the path).
  An existing module must resolve to its own `modules/<mod>/<mod>.slx`;
- references: every module task exists; every module model exists (a missing established module
  is an error, `generate` never recreates it); every assignment names an existing interface;
- connections: both endpoints exist and point the right way (producer = input interface or
  module outport, consumer = output interface or module inport), at most one producer per
  consumer, no duplicate pairs, types and dimensions match (error names both endpoints);
- types: resolvable in `sldd/<name>.sldd` (which includes `toolkit.sldd`: datatypes, externs,
  enums, plus the user's own entries), or `boolean`, or a built-in integer type;
- tasks: period > 0, a whole number of ms (1 kHz tick; timers need a multiple of 1 ms), unique;
  harmonic: every period divides every longer one (10 / 50 / 100 ms yes, 10 / 25 ms no), which
  the deterministic Rate Transitions need (Q11); sorted fastest first;
- assignments: the board's pin rules (section 6), checked for the active board at every
  command; assignments of other boards are checked when that board becomes active;
- `CNT` / `ENC` / `PWMI` interfaces are consumed by modules of exactly one task (their delta /
  measurement window belongs to that task's period); `max_freq` within the board's limit;
  `CNT` + `ENC` together fit the board's PIO state machines (section 6);
- `watchdog_ms` > the longest task period.

---

## 4. Architecture decisions

| Topic | Decision | Why |
|-------|----------|-----|
| Script | `manager/toolkit.m`: a thin dispatcher; logic in `manager/+tk/` (`json_*`, `validate`, `project`, `module`, `io`, `wrapper`, `target_rp2040`, `target_esp8266`, `git`); templates in `manager/templates/`. `manager` is added to the toolkit project path | The toolkit root is not on the project path, and adding it would put `buildfile.m` on every consumer's path. Small files keep JSON / pin / PWM / wiring logic unit-testable without Simulink. A later UI calls the same `+tk` functions (Q1). |
| Bootstrap | `toolkit new` (running from any toolkit clone) does only git + MATLAB project + `project.json`; then it opens the project and calls the submodule's `toolkit generate` | Everything templated comes from the toolkit at the pinned `Ref`, not from the copy that ran `new`. |
| Toolkit delivery | `git submodule add <url> toolkit`, checkout `Ref` (default: the newest release tag, Q3 decided; no fallback to `main`), record the full commit SHA resolved from it. `Source` option (local path) for offline use and tests: `git -c protocol.file.allow=always submodule add <Source>`, then `git submodule set-url` back to `Url` | Reproducible. Git >= 2.38.1 blocks the `file` transport by default; `.gitmodules` must record the GitHub URL, not the local path. |
| Project link | `addReference(proj, 'toolkit', 'relative')` | Toolkit path, startup and dictionaries come from the referenced project; models reference `toolkit.sldd` by file name as today. |
| Interfaces vs pins | Two layers in `project.json`: `interfaces` (board-independent, become wrapper root ports) and `assign.<board>` (pin + electrical settings, only in `io_map.c`). `generate` accepts unassigned interfaces; `build` needs all of them assigned. `io list` shows each interface with its assignment and the free pins of the active board that fit its kind | Design and simulate before the pins are chosen; another board = another assignment set, the models and the wrapper do not change; one place for pin rules. v2 devices provide interfaces the same way (section 7). |
| Wrapper | Export-function model `<name>_wrapper`: one root function-call inport per task (`SampleTime` = period), named `<task>Task`; root ports = interfaces (port Description: kind + assignment, e.g. `PWMO 1000 Hz, GP15`), `ExportedGlobal` via code mappings. Recreated from `project.json` by every `generate` | One entry point per task (`<name>_wrapper_fastTask()`), which its FreeRTOS task calls. |
| Modules | Rate-based single-rate models (`modules/<mod>/<mod>.slx`) placed as Model blocks with `ScheduleRates = on`, `ScheduleRatesWith = Ports`; the task's function-call inport drives the Model block's rate port. Boilerplate inports have `SampleTime = Ts_<mod>`, so a module also simulates on its own | Toolkit blocks set explicit sample times (lib_signal `TaskRate` on inports, timer charts `ChartUpdate = DISCRETE`, `SampleTime = TaskTs`), which a function-call subsystem does not allow. Rate-based models scheduled through ports keep them (MathWorks "export-function model from rate-based model" pattern). Verify in S1. |
| Module rate | Dictionary variable `Ts_<mod>` written by `generate` from the module's task (stale entries pruned) | Moving a module to another task = edit `project.json` + `generate`; the module model does not change. |
| Wiring | Explicit `connections` in `project.json` (Q5 decided): `generate` draws exactly the saved pairs. Unconnected module input -> typed Constant 0 (not Ground: it fails on enum / vector / fixed-point ports) + warning; unused module output -> Terminator. `generate` prints the full wiring table (connected, open inputs, unused outputs, undriven output interfaces). `connect auto` proposes name matches for the user to save | The wiring is reviewable in one file and in git diffs; a rename never rewires silently; name matching stays a convenience, not a rule. |
| Component option | Plain Simulink referenced models first; AUTOSAR components as an option in a later phase (Q2 decided) | AUTOSAR needs its own code interface and tooling; the referenced-model path is proven first. |
| Unwired at build | `build` fails if a module input is unconnected, an output interface has no producer, or an interface has no assignment on the active board (`AllowUnwired true` to override the first two) | A missing connection must not silently leave an actuator at 0. |
| Cross-task data | `generate` puts a Rate Transition block on every edge between two tasks (data integrity on, deterministic on, initial value 0 of the signal type). With harmonic periods and rate-monotonic preemption on one core (below), the consumer always reads the value of the producer's last completed run, the same in MIL, SIL and on the board | `ToolkitERT` has `AutoInsertRateTranBlk = off`, `MultiTaskRateTransMsg = error`: Simulink rejects an implicit cross-rate edge. Deterministic transfer assumes faster tasks preempt slower ones on one core with harmonic periods: exactly the scheduler below. S1 confirms the pattern for export-function partitions in R2025b. |
| Wrapper layout | Rows per task (fastest at the top), columns by dataflow depth (topological), root inports left, root outports right; CLAUDE.md layout rules | Connections inside a task run left to right; only cross-task edges and feedback need Goto/From. |
| OS | FreeRTOS SMP (Raspberry Pi FreeRTOS-Kernel fork, RP2040 port, `configNUMBER_OF_CORES = 2`, `configUSE_CORE_AFFINITY = 1`), built with the Pico SDK via `FreeRTOS_Kernel_import.cmake`; static allocation only (`xTaskCreateStatic`, no heap use after start); `configTICK_RATE_HZ = 1000`; `configCHECK_FOR_STACK_OVERFLOW = 2` | Preemption: a slow task no longer delays the fast one. Two cores: services run beside the model without stealing its time. ESP8266_RTOS_SDK (already used for the ESP8266 PIL) is FreeRTOS too, so both targets share one task design. |
| Core split | **Core0: model tasks only** (affinity mask core0). **Core1: service tasks** (USB stdio + diagnostics, watchdog monitor; v2 drivers and streams) | Simulink's deterministic Rate Transitions assume one core with preemption; two model tasks running in parallel on two cores would break them. Services on core1 cannot delay a model task. |
| Model tasks | One FreeRTOS task per project task, priority by rate (fastest highest, all above the service tasks). Loop: `xTaskDelayUntil(&release, period)` -> read the input interfaces this task consumes -> `<name>_wrapper_<task>Task()` -> write the output interfaces it produces -> measure. Simultaneous releases: the faster task runs first and preempts slower ones. Missed release: when `xTaskDelayUntil` returns without waiting (the task is late), the missed releases are skipped (`release` re-synchronised to now) and counted in `task_missed[i]`; it never runs back-to-back to catch up. Per task: `task_max_us`, `task_late_max_us` (worst start after release), stack high-water mark | Rate-monotonic priorities = the assumption of the Rate Transitions. Skipping keeps `Ts` true for timers / PI (one call = one period). I/O inside the task: synchronous with the model, short (GPIO, one ADC conversion, PWM register). |
| Semaphores / queues | Only in the generated C glue and the drivers (v2), never in models. Data between core1 services and core0 model tasks goes through a double buffer with a short critical section (SMP spinlock), copied by the model task before / after its step | The generated model code stays OS-free: MIL / SIL / PIL do not change, and models do not know whether data came from a pin or a device. |
| No background model task | Every model task is periodic (low priority + long period = "background"). Free-running work (logging, stream parsing helpers, diagnostics) is C in a core1 service task | Timers and PI blocks assume a fixed step; a task that runs whenever the CPU is idle has no step. |
| Diagnostics | USB stdio (Pico SDK) serviced from core1, started before any model task, never waits for a host. On a received `d`: one line per task (`runs missed max_us late_max_us stack_free`); on `v`: the build id (project commit + toolkit commit + build time) | Production firmware must boot without a PC; the 1200-baud reset (flash) needs USB serviced; request/response avoids blocking on a host that does not read. |
| Watchdog | Hardware watchdog (`watchdog_ms`), fed by a core1 monitor task only while every model task has completed a run within twice its period; outputs get their `init` state (PWMO 0 %) in `io_init` before the scheduler starts; PWM level 0 is set before the slice and the pin are enabled | A hung or starved model task, a HardFault or a stack overflow must not leave a heater / motor output latched on. |
| Config sets | In `sldd/<name>.sldd`, both generated by `generate` from the toolkit's configs (not user-owned, refreshed by `update`): `ProjectERT_SIL` = copy of `ToolkitERT` (`PortableWordSizes on`, host SIL); `ProjectERT` = target: hardware settings of `ToolkitERT_PIL` for RP2040 (ARM Cortex-M, `PortableWordSizes off`, `FlushToZero`, little endian, division to zero), `GenerateSampleERTMain off`, `GenCodeOnly on`, toolchain left automatic, `FixedStep = auto`, code folder `work/codegen_fw`. Models reference `ProjectERT_SIL`; `toolkit build` switches the references to `ProjectERT` in memory (not saved), as `pil_target` does for the PIL cases | SIL needs portable word sizes on, target code needs them off, and the two cannot share `_sharedutils` (CLAUDE.md PIL notes). `ToolkitERT` has `GenerateSampleERTMain = on`: kept, `ert_main.c` would clash with our `main`. `GenCodeOnly` means no custom toolchain needs registering (works in CI). |
| Firmware build | `slbuild(wrapper)` -> `packNGo(buildInfo, packType=flat)` -> wipe `work/codegen_src`, unzip -> CMake (`CMakeLists.txt` globs `work/codegen_src` + `main.c` + `io_map.c`, links `pico_stdlib`, `FreeRTOS-Kernel` + `FreeRTOS-Kernel-Heap1` (static allocation, heap unused), `hardware_adc` / `hardware_pwm` / `hardware_pio` / `hardware_watchdog` as used, `.pio` programs via `pico_generate_pio_header`, `PICO_DEFAULT_BOOT_STAGE2=boot2_generic_03h`, includes `toolkit/pil/rp2040/pico_sdk_import.cmake` and the kernel's `FreeRTOS_Kernel_import.cmake` in place) -> `work/fw/<name>.uf2` | packNGo collects referenced-model code, `_sharedutils`, `datatype.h`, `externs.c`, `enums.h`. Wiping avoids stale sources of removed modules. Boot stage 2 setting as the PIL build (third-party boards). SDK / kernel paths from `rp2040pil.paths()` (`Sdk`, `FreeRTOS` added, section 8). |
| Flash | `toolkit/pil/rp2040/flash_uf2.sh` (fixed, section 8). v1: exactly one RP2040 connected (more = error listing them) or `Port` given. After flashing, `toolkit flash` asks `v` and checks the build id | Two boards must not be flashed by chance; a serial port coming back is not proof the new image runs. |
| Generated vs user files | `generate` validates everything first, builds the new wrapper and target files in `work/gen_tmp/`, and only then replaces the old ones; on any error the previous files stay. A loaded wrapper with unsaved changes stops `generate` (`Discard true` overrides). `generate` never creates or edits module models or user dictionary entries | A failed run must leave a working project (the `build_lib_timers` delete-then-rebuild pattern loses the library on failure). |

---

## 5. Phases

Each phase adds its cases to `tests/toolkit_manager_test.m` when it lands (not at the end). The
test creates projects in `tempname` from this checkout (`Source = pwd`, no network) and runs each
scenario in a separate `matlab -batch` process, so the open `toolkit` project, its cache folders
and dictionaries are never touched by `buildtool check`. Pure logic (JSON, validation, pin rules,
PWM / ADC math, wiring table) is tested in-process without Simulink.

### Phase 0 - spikes (throw-away models in `work/spike/`, results noted in this file)

- **S1 scheduling and data transfer (blocking):** export-function wrapper, function-call inports
  10 / 50 ms, two rate-based Model blocks (`ScheduleRatesWith = Ports`, config copied from
  `ToolkitERT`, `FixedStep = auto`) with `lib_signal/PI` and `lib_timers` TON
  (`TaskRate = Ts_mod`), `externs.sldd` constants and an `enums.sldd` enum. Connected both ways
  fast <-> slow through deterministic Rate Transition blocks, one root inport feeding both tasks,
  a slow output driving a root outport, vector and enum root ports. Check: diagram update,
  simulation in a Simulink Test harness (scheduler generated), a TON against elapsed time, ERT
  code with one entry point per task, the Rate Transition code is correct when the fast entry
  point preempts the slow one (what Simulink requires of the caller; read in the generated code
  and the export-function documentation), grep of the code for
  `math.h|real_T|double|float|asr_|int64`, a module simulated on its own. Fallback if port
  scheduling refuses the toolkit config: modules with inherited sample time (-1) inside
  function-call subsystems, which needs an `InheritRate` option in lib_signal (inports *and*
  internal delays) and lib_timers (`ChartUpdate = INHERITED`, no `SampleTime`) and loses the
  check that a block runs at its configured `TaskRate`.
- **S2 referenced project:** `matlab.project.createProject` + `addReference` on a submodule
  checkout; open the parent with and without desktop. Check: toolkit path present, what
  `currentProject()` returns inside the toolkit's `project_startup.m` while the parent opens,
  no PIL dialog (Phase 1 step 6), `work/` cache folders are the parent's, `toolkit.sldd`
  resolves by file name.
- **S3 root I/O storage:** `ExportedGlobal` on export-function root inports / outports (scalar,
  vector, enum) through `coder.mapping.api`; names in the generated header = interface names.
- **S4 firmware link (bare metal):** packNGo output of the S1 model (`GenerateSampleERTMain off`)
  + hand-written `main.c` builds with the Pico SDK CMake (outside MATLAB,
  `env -u LD_LIBRARY_PATH`), links `externs.c` / `datatype.h` / `enums.h` / `_sharedutils`,
  boots without USB connected, flashes with `flash_uf2.sh`, blinks GP25 from a 0.5 s task.
- **S5 FreeRTOS SMP:** the S4 build on the FreeRTOS kernel (RP2040 SMP port, static allocation):
  the two S1 entry points as model tasks on core0 (rate-monotonic priorities,
  `xTaskDelayUntil`), USB stdio + a `d` command on core1. Check: builds with the Pico SDK version
  the PIL uses; the 1200-baud reset still works under FreeRTOS (`flash_uf2.sh` flashes the running
  firmware twice in a row); boots without USB; fast task jitter and `task_missed = 0` over 60 s
  while the slow task burns 30 ms per run (fast preempts it); a stack overflow in a test task is
  caught; the watchdog resets the board when the fast task is blocked on purpose.

### Phase 1 - `toolkit new` (project skeleton, no models yet)

1. `manager/toolkit.m` dispatcher + key/value parser; `tk.json_read` / `json_write` /
   `validate` (section 3).
2. Preconditions (section "Host"): `git`, CMake, SDK, compiler, FreeRTOS kernel; folder missing
   or empty; network or `Source` reachable; project name valid; `Board` known.
3. `git init`, `git submodule add` (section 4 "Toolkit delivery"), checkout `Ref` (default:
   the newest release tag; none -> error, Q3), record the full commit. All external commands get their arguments
   quoted by one helper; no JSON text is ever passed to a shell.
4. `matlab.project.createProject`, name, `addReference(..., 'relative')`, folders `sldd`,
   `wrapper`, `modules`, `tests`, `target/<t>` on the project path, `SimulinkCacheFolder` /
   `SimulinkCodeGenFolder` = `work/cache` / `work/codegen`.
5. Write `.gitignore`, `README.md`, `buildfile.m`, `project.json`; then open the project and run
   the submodule's `toolkit generate`. Files are staged (MATLAB `addFile` stages them anyway), no
   commit unless `Commit true` (Q6).
6. Toolkit side change: `script/project_startup.m` asks for the PIL target only when toolkit is
   the top-level project (when referenced: keep the last choice / `TOOLKIT_PIL_TARGET`, no
   dialog).

Check: `toolkit new` into a `tempname` path with a space in it -> project opens in a fresh
`matlab -batch`, `currentProject().ProjectReferences` contains toolkit, `which toolkit` resolves
into the submodule, `.gitmodules` holds the GitHub URL; rejected: non-empty folder, folder name
`my-heater` without `Name`, missing git, unknown board, non-harmonic tasks.

### Phase 2 - dictionary, config, modules, interfaces

1. `sldd/<name>.sldd` referencing `toolkit.sldd`; `generate` writes `ProjectERT`,
   `ProjectERT_SIL` and `Ts_<mod>` (and removes `Ts_` of removed modules), never other entries.
2. `toolkit module add <mod> Task <t> In ... Out ...`: create `modules/<mod>/<mod>.slx` once:
   dictionary `<name>.sldd`, ConfigSetRef `ProjectERT_SIL`, typed inports (`SampleTime =
   Ts_<mod>`) / outports, boilerplate (each output driven by a typed Data Type Conversion of the
   matching input or a Constant 0, `SaturateOnIntegerOverflow = on`), model Description, the MAB
   annotation `Input: / Description: / Output:`, ports left / right, `addFile` to the project.
3. `toolkit module remove <mod>`: drop from `project.json` only; the model folder stays.
4. `toolkit io add <name> <Kind> [Freq ..] [Init ..]` / `io remove <name>` (also drops its
   assignments on every board); `io list`.
5. `toolkit connect <producer> <consumer>` / `disconnect` / `connect auto` (section 3).

Check: a new module passes `SimulationCommand update`, simulates alone, and builds SIL with
`ProjectERT_SIL`; a user entry in `<name>.sldd` survives `generate`; `io add` rejects a
duplicate name, an unknown kind, `Freq` on a DI.

### Phase 3 - wrapper generation (`toolkit generate`)

1. Validate; read ports from the module models; compute the wiring table (section 4); stop on
   errors before writing.
2. Build `<name>_wrapper.slx` in `work/gen_tmp/`: function-call inports per task, root ports per
   interface (assigned or not), Model blocks per module (layout section 4), Rate Transition on
   cross-task edges, typed Constant / Terminator on open ends, `IsExportFunctionModel` on,
   Description "GENERATED".
3. Root port code mappings `ExportedGlobal` (S3).
4. Replace the old wrapper and target files only after 1-3 succeeded; print the wiring table.

Check: the section 1 example (saved connections) wires completely with no pin assigned yet
(table has no open ends); `connect auto` proposes exactly those three pairs and saves nothing
without confirmation; renaming a module port makes `generate` fail naming the connection;
wrapper diagram update + simulation in a generated Simulink Test harness (fast <-> slow value
arrives one consumer run later, initial value 0); Model Advisor jc_0903 / db_0032 / db_0042 on the
wrapper; running `generate` twice gives the same wrapper; assigning a pin changes only the target
files, not the wrapper's interface; an injected failure leaves the previous wrapper and
`project.json` intact; module models and user dictionary entries unchanged; rejected: two
producers for one consumer, wrong direction (consumer = input interface), type mismatch, scalar
vs vector, missing module model.

### Phase 4 - RP2040 target (`io assign`, `toolkit build`, `toolkit flash`)

1. Board table `tk.board_pico()` (section 6); `toolkit io assign <name> <pin> [Pull ..]
   [Invert ..] [Board ..]` / `io unassign` with the pin rules; `io list` shows the free pins
   that fit each interface.
2. Templates in `manager/templates/rp2040/`: `main.c.in`, `FreeRTOSConfig.h.in`, `io_map.c.in`,
   `CMakeLists.txt.in`; filled by `generate` (`strrep` of `@@TOKENS@@`, only validated identifiers
   and numbers go in).
   - `io_map.c` (per interface, from the active board's assignment): DI / DO:
     `gpio_init` / `gpio_set_dir` / pulls / `invert`; AIN: `adc_gpio_init` +
     `adc_select_input` per read, conversion to mV with `vref_mv` (section 3); PWMI: GPIO edge
     interrupt enabled from a core1 task (so the interrupt runs on core1, never on the model
     core), `time_us_32()` timestamps of the last rising / falling edges -> period and high time,
     published through a double buffer; duty and frequency computed when the consuming task
     reads them; no edge for `timeout` -> freq 0, duty from the pin level; `max_freq` (default
     10 kHz, at most 20 kHz) bounds the interrupt load; CNT: one PIO state machine per
     interface running a small edge-counting program (32-bit counter in the X register, edge
     set by `edge`), read by the consuming task through the RX FIFO (the program pushes X when
     the FIFO is empty), delta against the last value; ENC: one PIO state machine per interface
     with an x4 quadrature decoder program on two consecutive pins (own program written for the
     toolkit, same idea as the pico-examples quadrature encoder), read the same way, `swap`
     negates the delta; programs in `manager/templates/rp2040/*.pio`, compiled by the SDK's
     `pico_generate_pio_header`; AOUT: rejected on `pico` (no DAC); PWMO: per slice
     once (`wrap`, divider, enable) and per channel `level`: `wrap` <= 65534 so `wrap + 1`
     (100 % duty) fits the 16-bit compare; divider and `wrap` computed at init from
     `clock_get_hz(clk_sys)` (no 125 MHz assumption);
     `level = min(duty_stored, 10000) * (wrap + 1) / 10000` in uint32 (duty above 100 % clamps,
     never wraps to 0); frequency range checked in `generate`: >= 8 Hz (divider 255.9375 x
     65535), <= clk_sys / 100 (at least 1 % resolution). Per task: `io_read_<task>()` /
     `io_write_<task>()` with only the interfaces that task consumes / produces.
   - `main.c`: `stdio_usb_init`, `io_init` (outputs at `init`), `<name>_wrapper_initialize`,
     static creation of the model tasks (core0, rate-monotonic) and the service tasks (core1:
     diagnostics, watchdog monitor), `vTaskStartScheduler`; the model task loop and counters of
     section 4; `vApplicationStackOverflowHook` -> outputs to `init`, then reset.
   - `FreeRTOSConfig.h`: SMP, 2 cores, core affinity, 1 kHz tick, static allocation, stack
     overflow check, priorities from the task list.
3. `toolkit build`: `generate` (no changes expected) -> wiring and assignment check (section 4
   "Unwired at build") -> `slbuild` with `ProjectERT` -> packNGo -> CMake configure + make in
   `work/fw` -> `work/fw/<name>.uf2`; prints size, RAM use and path. `NoFirmware true` stops after
   packNGo.
4. `toolkit flash`: section 4 "Flash"; `Port` option (else `RP2040_PIL_PORT`, else search).

Checks:
- CI (no SDK): `toolkit build NoFirmware true`; PWM math for 0 / 50 / 100 / 120 % duty and the
  minimum / maximum frequency; AIN conversion for 0 / 2048 / 4095 counts and two `vref_mv`
  values; PWMI duty / frequency from given edge timestamps (incl. timeout and counter wrap of
  `time_us_32`); CNT / ENC delta across the 32-bit counter wrap (both directions for ENC),
  `swap`; assignment rejections (section 6, incl. AOUT on `pico`, PWMI `max_freq` too high, ENC
  on GP22 (B would be GP23), more CNT + ENC than state machines, a CNT read by two tasks);
  `io list` suggestions.
- Tag `Firmware` (SDK + compiler + kernel, no board): full `toolkit build` of the example from a
  fresh project: compiles and links `main.c`, `io_map.c`, FreeRTOS and the generated code.
- Tag `RP2040` (board): flash, build id matches, blink, `d` shows `task_missed = 0` after 5 s, a
  TON in a 100 ms task measured against the board clock, the watchdog test of S5. Jumper
  loopbacks: a PWMO at 1 kHz into a CNT (delta = 1000 x period, +-1) and into a PWMI (duty and
  frequency within one timer tick); a test-only PIO program on two other pins emits N quadrature
  steps forward then back into an ENC (sum of deltas = +4N then 0).

### Phase 5 - `toolkit update`

1. Refuse when the project or the submodule has uncommitted changes.
2. Remember the current commit; checkout `Ref` in the submodule; check `schema` compatibility.
3. Refresh `ProjectERT` / `ProjectERT_SIL` from the new toolkit configs; clear the *contents* of
   `work/codegen*` and `work/cache` (stale `_sharedutils` after type / constant changes).
4. `generate` + `build NoFirmware true`. On failure: checkout the old commit again, restore the
   generated files (`git checkout -- wrapper target sldd`), report the error. On success: record
   the new `ref` / `commit` in `project.json`.

Check: update to a compatible commit builds; update to a commit that breaks the build leaves the
project on the old commit and still building; a dirty submodule is refused and left as it is.

### Phase 6 - ESP8266 placeholder

Board `esp8266` (target ESP8266): `new`, `module add`, `io add`, `generate` work (interfaces and
wrapper are board-independent), `ProjectERT` gets the ESP8266 device settings (Generic 32-bit
Embedded Processor, `GradualUnderflow`, from `pil_target`). `io assign` for this board and
`build` / `flash` raise `toolkit:notImplemented` ("ESP8266 target: not implemented yet, models and
wrapper are ready"). No ESP8266 pin table until it is implemented (GPIO6..11 = flash, GPIO1/3 =
UART0 console, GPIO16 RTC-only, AIN = TOUT, 10 bit). Later it reuses `toolkit/pil/esp8266`
(ESP8266_RTOS_SDK = FreeRTOS, toolchain) with its own `io_map.c` / `main.c` templates and the same
task design (single core: services at low priority instead of on core1).

Check: `toolkit new ... Board esp8266` + `module add` + `io add` + `generate` succeed;
`io assign` and `toolkit build` raise `toolkit:notImplemented`; a project with assignments for
`pico` and interfaces only for `esp8266` switches boards by editing `board`.

### Phase 7 - docs, release

1. README section "Starting a project" (incl. host prerequisites), CLAUDE.md conventions for
   `manager/`, CHANGELOG entry; generated project README states the licences (toolkit PolyForm
   Noncommercial, FreeRTOS MIT, Pico SDK BSD-3-Clause).
2. Tag a toolkit release (`v0.1.0`): `toolkit new` defaults to the newest tag, so a tag must exist
   before users start (gap report: no tags yet).

---

## 6. Boards and pin rules

| Board | Target | Status |
|-------|--------|--------|
| `pico` | RP2040 | v1 |
| `esp8266` | ESP8266 | interfaces / models / wrapper only (Phase 6) |

Board `pico`: a pin carries exactly one interface. Usable pins: GP0..GP22, GP25..GP28 (GP23 SMPS
mode, GP24 VBUS sense, GP29 VSYS/3 are used by the Pico board). PIO: 8 state machines (2 blocks
x 4), all available to `CNT` + `ENC` in v1; a block loads only the programs its state machines
run (32 instruction slots per block; both programs together must fit, checked when the
templates are written).

| Interface kind | Allowed pins | Notes |
|----------------|--------------|-------|
| DI | GP0..GP22, GP26..GP28 | `pull` up / down / none, `invert` |
| DO | GP0..GP22, GP25..GP28 | GP25 = on-board LED (not on the header); `invert` |
| AIN | GP26..GP28 (ADC0..2) | 12-bit, converted to mV, `vref_mv` default 3300 |
| AOUT | none | no DAC on the RP2040; needs another board or a v2 DAC device |
| PWMI | GP0..GP22, GP26..GP28 | edge interrupts on core1, `max_freq` <= 20 kHz; `pull`, `invert` |
| CNT | GP0..GP22, GP26..GP28 | one PIO state machine; `max_freq` <= 10 MHz |
| ENC | A on GP0..GP21, GP26..GP27, B = A + 1 (both usable pins) | one PIO state machine, two pins; `max_freq` <= 1 MHz counts/s |
| PWMO | GP0..GP22, GP25..GP28 | slice = (pin >> 1) & 7, channel = pin & 1; interfaces on one slice must have the same `freq`; GPn and GPn+16 are the same channel -> conflict |

Other boards (e.g. Pico W, where GP25 belongs to the radio): a new table, same rules.

---

## 7. v2: buses, devices, streams (design, not in v1)

Buses are not pins: a bus carries transactions, which mean something only once the device is
known. `buses` = peripheral + pins + speed (part of a board's assignment set, since it uses
pins); `devices` = what sits on a bus. A device provides interfaces exactly like a pin does, so
models and the wrapper do not change when a value moves from a pin to a device.

New interface kinds: `VALI` / `VALO` (value in / out, any dictionary type, set on the
interface) and `STRI` / `STRO` (byte stream in / out). Their assignment names a device field
instead of a pin. The pin kinds can also be assigned to a device (an external ADC gives `AIN` in
mV, an external DAC takes `AOUT` in mV):

```json
"interfaces": [
  { "name": "board_temp", "kind": "VALI", "type": "TempScal0p01_s16" },
  { "name": "gps",        "kind": "STRI", "len": 32 }
],
"assign": {
  "pico": {
    "buses": [
      { "name": "sensors", "kind": "I2C",  "instance": 0, "sda": 4, "scl": 5, "freq": 100000 },
      { "name": "gps_uart","kind": "UART", "instance": 1, "tx": 8, "rx": 9, "baud": 9600 }
    ],
    "devices": [
      { "name": "board", "bus": "sensors", "driver": "tmp102", "addr": "0x48", "period": 0.1 },
      { "name": "gps_rx", "bus": "gps_uart", "driver": "stream" }
    ],
    "board_temp": { "device": "board", "field": "temp_c" },
    "gps":        { "device": "gps_rx" }
  }
}
```

- **Bus pins** (function select, matches RP2040 datasheet Table 2; GP23 / 24 / 25 / 29 excluded):
  I2C instance `(pin >> 1) & 1`, even pin SDA, odd pin SCL; SPI instance `(pin >> 3) & 1`,
  `pin & 3`: 0 RX, 2 SCK, 3 TX; UART instance `((pin + 4) >> 3) & 1`, `pin & 3`: 0 TX, 1 RX.
  All pins of a bus must belong to its `instance`; one bus per instance; a bus pin is not
  available to other interfaces.
- **SPI chip select** is per device and is a plain GPIO (SIO output, high at init) toggled by
  the driver, never `GPIO_FUNC_SPI`: the PL022 hardware CSn pulses high between frames in mode 0,
  which breaks multi-byte transfers. `mode` (0..3) per device.
- **I2C:** addresses 0x08..0x77, unique per bus; external pull-ups required (internal ones only
  allowed at 100 kHz); bus recovery (9 SCL clocks) at init.
- **Driver tasks (FreeRTOS):** each device runs in a core1 service task at its own `period` (or
  one task per bus, devices in sequence, so a bus is never shared between tasks; Q7). A blocking
  I2C / SPI transfer blocks only that task, never a model task. A bus mutex is needed only if two
  tasks ever share a bus.
- **Driver ABI:** a driver `<drv>` ships `<drv>.h` declaring its fields as a fixed struct with
  stored-integer `stdint` fields and their scaling in a comment (`int16_t temp_c; /* TempScal0p01_s16 */`),
  its per-instance state `<drv>_ctx_t`, and `int <drv>_init(const dev_cfg_t *, <drv>_ctx_t *)`,
  `int <drv>_read(const dev_cfg_t *, <drv>_ctx_t *, <drv>_in_t *)` / `_write(..., const <drv>_out_t *)`,
  returning 0 or an error within a time limit (`i2c_*_timeout_us`). `generate` checks the field
  type against the interface type. Drivers do not include `datatype.h` (not generated yet when
  drivers compile alone). Several devices can share one driver (one `ctx` each).
- **Data to the model:** the driver task reads into a temporary struct; only after a complete
  successful read it publishes into the device's double buffer (short critical section). The
  model task that consumes the interface copies the latest published value before its step and
  writes outputs after it, so a model step always sees one consistent sample.
- **Status:** each device interface also gives the model `<interface>_ok` (last transfer
  succeeded) and `<interface>_age` (`IntScal_u16`, ms since the last successful sample, saturating;
  answers the freshness question SignalQualifier `fresh` needs across rates). `init` failure:
  `_ok = false`, init retried once per second. A driver copied from the template returns "not
  implemented" until filled in, so a stub never reports a working sensor.
- **Streams** (`driver: stream`, UART now, USB CDC later): UART RX / TX interrupts feed FreeRTOS
  stream buffers; the model task drains up to `len` bytes into `<interface>`
  (`uint8[len]`) + `<interface>_len` before its step (STRI), or queues `<interface>` /
  `<interface>_len` after it (STRO, `_len` clamped to `len`; a full buffer drops the frame
  and counts it). `<interface>_ovf` counts RX overflows. `len` 1..255;
  `len >= baud / 10 * period` of the consuming task (drain rate >= worst arrival rate, else
  error); buffer size = next power of two >= 2 x that. Deframing (NMEA, COBS, SLIP) across task
  runs is user model code (Stateflow / MATLAB Function); lib_bits / lib_can only help with
  fixed-layout frames.
- **USB** stays reserved for the 1200-baud reset and diagnostics; a `USB_CDC` stream later moves
  diagnostics to a UART.
- **CMake:** `hardware_i2c` / `hardware_spi` / `hardware_uart` linked when used; `drivers/*.c`
  added with their include folder.
- **Tests:** rejections (SDA on an odd pin, bus pins from two instances, bus pin also assigned
  to a DI, two devices on one I2C address, `len` too small for the baud rate, unknown
  bus / field, field type != interface type); two instances of one driver; injected partial read
  (values kept, `_ok` false, `_age` grows); stub driver reports not working; a stuck I2C device
  does not raise any model task's `task_late_max_us`; TX full and RX overflow counted; hardware
  UART loopback.

---

## 8. Changes in the toolkit repo itself

- `manager/toolkit.m`, `manager/+tk/`, `manager/templates/{rp2040,common}/`; `manager` on the
  project path; files registered in the project.
- `pil/rp2040/+rp2040pil/paths.m`: add `p.Sdk` (`PICO_SDK_PATH`, default `~/pico/pico-sdk`, used
  by `setup_rp2040_pil.m` and the manager) and `p.FreeRTOS` (`FREERTOS_KERNEL_PATH`, default
  `~/pico/FreeRTOS-Kernel`, manager only; the PIL stays bare metal).
- `pil/rp2040/flash_uf2.sh`: a failed copy is an error unless the drive disappeared (expected
  after a complete copy); an explicit port wins over the first BOOTSEL drive; `--find` lists all
  boards so the manager can reject more than one.
- `script/project_startup.m`: no PIL dialog when toolkit is a referenced project.
- `tests/toolkit_manager_test.m` (subprocess scenarios, tags `Firmware` / `RP2040`), included in
  `buildtool check` without the tags.
- Possibly (only if S1 fails): the inherited-rate option in lib_signal / lib_timers.
- README, CLAUDE.md, CHANGELOG; release tag `v0.1.0`.

---

## 9. Risks

| Risk | Effect | Mitigation |
|------|--------|-----------|
| S1: port scheduling or deterministic Rate Transition between partitions rejected under the toolkit config | Wrapper design changes | Spike first; fallback in S1 |
| S5: Pico SDK USB stdio / 1200-baud reset misbehaves under FreeRTOS SMP | Flashing a running board needs BOOTSEL | Spike S5; fallback: USB serviced from core1 bare `multicore` code is not possible with SMP, so then run FreeRTOS single-core (`configNUMBER_OF_CORES = 1`) with services at low priority |
| A task's stack too small for its model code | HardFault / corrupted data | Static stacks sized from the generated code's estimate + margin, overflow check 2, `stack_free` in `d`, hook drives outputs to `init` and resets |
| Referenced project startup opens the PIL dialog | MCP / batch sessions block | Phase 1 step 6, checked in S2 |
| packNGo misses a file (`datatype.h`, `externs.c`, `enums.h`) | Link errors | S4 builds the real thing before templating |
| Submodule clone needs network / GitHub credentials | `toolkit new` fails offline | `Source` option, clear error |
| Toolkit `tests/` and `examples/` are on every consumer's path | Name clashes with consumer modules | Creation-time `exist` check; later: a consumer-facing path set without them |
| A user edits the generated wrapper | Lost on next `generate` | Header note + Description "GENERATED"; unsaved changes stop `generate` |
| Licences travel with the project (toolkit PolyForm Noncommercial, FreeRTOS MIT, Pico SDK BSD-3-Clause) | Commercial users need a toolkit licence | Generated README states them |

---

## 10. Open questions (defaults in bold, used unless you say otherwise)

- **Q1** UI (decided): command-line `toolkit` first; an App Designer front-end later, on the
  same `+tk` functions.
- **Q2** SWC flavour (decided): plain Simulink referenced models first; AUTOSAR components as an
  option in a later phase.
- **Q3** Toolkit version for new projects (decided): the newest release tag, full commit
  recorded; a release tag must exist before the workflow is released.
- **Q4** Model tasks on two cores: **no, core0 only (deterministic Rate Transitions), core1 for
  services**; or allow model tasks on core1 with non-deterministic (integrity-only) transfers?
- **Q5** Inter-module signals (decided): explicit `connections` in `project.json`; name
  matching only proposes connections (`connect auto`).
- **Q6** After `toolkit new`: **files staged, no commit**; or an initial commit?
- **Q7** v2 driver tasks: **one service task per bus (devices in sequence)**; or one task per
  device with a bus mutex? Drivers shipped first: **template + `stream` only**; or drivers for
  the sensors / actuators the first projects use (name them)?
- **Q8** USB: **reserved for flashing + diagnostics**; or a `USB_CDC` stream device in v2?
- **Q9** Consumer tests: **empty `tests/` + `buildfile.m` + README recipe**; or `module add` also
  creates a Simulink Test harness per module?
- **Q10** Host OS: **Linux only in v1**; or `new` / `generate` / `build NoFirmware` on
  Windows / macOS too?
- **Q11** Task periods: **harmonic only** (deterministic transfers, same results as MIL); or
  allow non-harmonic periods with integrity-only Rate Transitions (results can differ from MIL)?
- **Q12** Encoder index pulse (Z) and homing: **not in v1** (home with a DI and the model's
  integrated position); or `ENC` with an optional Z pin that latches the count in the PIO?
