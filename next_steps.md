# Next steps: project manager (`toolkit`)

Goal: a user who wants to use the toolkit runs one MATLAB command. It creates a new MATLAB
project in a folder they choose, adds the toolkit from GitHub as a git submodule, references it
as a MATLAB project, and builds a target-ready skeleton: board-independent I/O interfaces that are
later assigned to board pins, a wrapper model with one trigger port per task rate, FreeRTOS tasks
that call it, and module models (SWCs) in `modules/` that hold the user's logic.

Status: draft plan (2026-12-06; decisions Q1, Q2, Q3, Q5 recorded the same day), revised
2026-12-09 after two reviews (`critic2026-12-09_20-56-20.md`, `critic2026-12-09_21-06-55_agy.md`),
for FreeRTOS scheduling and interfaces assigned to pins, and after a third review
(`critics_codex.md`: time base, I/O ownership, transactions, versions, build identity).
Nothing below is built yet.

Scope:
- **v1, milestone M1:** one Pico project end to end: FreeRTOS SMP, periodic tasks, modules,
  interfaces `DI` / `DO` / `AIN` / `PWMO`, explicit connections; commands `new`, `module`, `io`,
  `connect`, `generate`, `build`, `flash`; host simulation, firmware link, flash verification,
  measured fault behaviour. Release `v0.1.0`.
- **v1, milestone M2:** interfaces `PWMI` / `CNT` / `ENC` / `AOUT`, `toolkit update`, ESP8266
  placeholder (interfaces, models and wrapper; `io assign` / `build` / `flash` stop with
  `toolkit:notImplemented`). Release `v0.2.0`.
- **v2:** I2C / SPI / UART buses, device drivers, byte streams (section 7): a sketch of how
  devices provide interfaces the same way pins do; not part of v1 acceptance, details decided
  when a real project needs them.
- **Host:** Linux only in v1 (the flash script and the firmware build use `udevadm`, `lsblk`,
  `udisksctl`, `env -u LD_LIBRARY_PATH`). Prerequisites are checked per command, by capability
  level:

| Level | Needs | Commands |
|-------|-------|----------|
| Model | MATLAB R2025b with Simulink, Stateflow, Fixed-Point Designer, MATLAB Coder, Simulink Coder, Embedded Coder, Simulink Test (the CI product set); git | `new`, `module`, `io`, `connect`, `generate`, `build NoFirmware true`, `update` |
| Firmware | + CMake, make, Pico SDK and arm-none-eabi-gcc as for the RP2040 PIL (`PICO_SDK_PATH`, `RP2040_GCC_BIN`), FreeRTOS kernel (Raspberry Pi fork with the RP2040 SMP port, `FREERTOS_KERNEL_PATH`, default `~/pico/FreeRTOS-Kernel`) | `build` |
| Flash | + `udevadm`, `lsblk`, `udisksctl`, one connected board | `flash` |

A command names the missing tools of its own level only, so model work and CI run without the
SDK, compiler, kernel or USB tools.

---

## 1. What the user does

```matlab
% once: a clone of this repo on the MATLAB path (its manager/ folder), or the toolkit project open
toolkit new ~/work/heater Board pico Tasks "fast:0.01, slow:0.1"

% in the new project (opens automatically; the toolkit submodule is a referenced project)
toolkit io add temp_in AIN                      % interfaces: what the application needs
toolkit io add heater_pwm PWMO Freq 1000 Safe 0
toolkit module add temp_scale Task slow In "temp_in:mUScal0p1_u16" Out "temp:TempScal0p01_s16"
toolkit module add heater_ctrl Task fast In "temp:TempScal0p01_s16" Out "heater_pwm:PctScal0p01_u16"
toolkit connect auto      % propose connections by matching names, print them, save on confirm
toolkit connect temp_scale.temp heater_ctrl.temp     % or one by one: producer consumer
toolkit generate          % wrapper + wiring table; simulate / test before any pin is chosen
toolkit io list           % interfaces, their assignment, free pins that fit each one
toolkit io assign temp_in GP26                       % assignment: how the board provides it
toolkit io assign heater_pwm GP15
toolkit build             % checks + code generation + FreeRTOS / Pico SDK firmware + manifest
toolkit flash             % flash the last build if it still matches the project, verify it runs
toolkit update Ref v0.3.0 % (M2) move the submodule, refresh, regenerate, check; rolls back on failure
```

Connections of this example (explicit in `project.json`, section 3): `io.temp_in` (AIN, GP26)
-> `temp_scale.temp_in` (slow); `temp_scale.temp` -> `heater_ctrl.temp` (slow -> fast);
`heater_ctrl.heater_pwm` -> `io.heater_pwm` (PWMO, GP15).

Syntax: one parser for key/value pairs, so command syntax (above) and function syntax
(`toolkit("io", "add", "heater_pwm", "PWMO", Freq=1000)`) mean the same. In command syntax every
value arrives as text: the parser converts numbers (`1000`, `0x48`), expands `~`, and accepts paths
with spaces when quoted. `Key=Value` tokens are not used.

What each command changes (every mutating command is one transaction, section 4):

| Command | Edits `project.json` | Writes generated files | Touches user files |
|---------|---------------------|------------------------|--------------------|
| `new` | creates it | yes (via `generate`) | creates the project and `sldd/<name>.sldd` once |
| `module add` / `module remove` | yes | yes | `add` creates the module model once; `remove` deletes no file, refuses while connections use the module (`Cascade true` removes them too) |
| `io add` / `io remove` | `interfaces` (+ its assignments on remove) | yes | no; `remove` refuses while connections use it (`Cascade true`) |
| `io assign` / `io unassign` | `assign.<board>` | yes | no |
| `io list` | no | no | no |
| `connect` / `disconnect` / `connect auto` | `connections` (`auto` only after confirmation, or with `Yes true`) | yes | no |
| `generate` | no (reads it) | yes | no |
| `build` | no | runs `generate`, then `work/` only | no |
| `flash` | no | no | no |
| `update` (M2) | `toolkit.ref` / `commit` | yes | no |

---

## 2. Layout of a generated project

```
heater/                            git repo (git init by `toolkit new`)
  heater.prj                       MATLAB project; references toolkit/ (relative)
  project.json                     board, tasks, modules, interfaces, assignments, connections, toolkit ref
  .gitignore                       work/, *.slxc, slprj/, *_rtw/
  .gitmodules
  README.md                        how to add modules / interfaces, connect, assign, build, flash, test;
                                   output safe states through reset; licences
  buildfile.m                      `buildtool check`: runtests on tests/
  toolkit/                         git submodule (github.com/ernsoylu/toolkit), pinned commit
  sldd/heater.sldd                 USER-owned: -> toolkit.sldd, -> heater_gen.sldd; user types / enums /
                                   calibration parameters
  sldd/heater_gen.sldd             GENERATED, owned entirely by `generate`: Ts_<module>, ProjectERT,
                                   ProjectERT_SIL
  wrapper/heater_wrapper.slx       GENERATED, never edit by hand
  modules/<mod>/<mod>.slx          SWC: created once by `module add`, then owned by the user
  tests/                           user tests (empty + README: how to make a module harness)
  target/rp2040/
    CMakeLists.txt                 GENERATED: Pico SDK + FreeRTOS project of the firmware
    FreeRTOSConfig.h               GENERATED: SMP, 1 kHz tick, static allocation, stack checks
    main.c                         GENERATED: FreeRTOS tasks (model tasks, service tasks), fault handling
    io_map.c / io_map.h            GENERATED: interface <-> pin code of the active board
  target/esp8266/README.md         placeholder (target not implemented, M2)
  work/                            cache, codegen, codegen_fw, codegen_src, gen_tmp, txn, fw (ignored)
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
    { "name": "heater_pwm", "kind": "PWMO", "freq": 1000, "safe": 0 },
    { "name": "start_btn",  "kind": "DI" },
    { "name": "status_led", "kind": "DO", "init": false, "safe": false }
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

| Kind | Milestone | Meaning | Root port(s) | Type | Settings on the interface | Settings on the assignment |
|------|-----------|---------|--------------|------|---------------------------|----------------------------|
| `DI` | M1 | digital input | inport | `boolean` | - | `pin`, `pull` (up / down / none), `invert` |
| `DO` | M1 | digital output | outport | `boolean` | `init` (before the first run), `safe` (on a fault) | `pin`, `invert` |
| `AIN` | M1 | analog input | inport | `mUScal0p1_u16`: pin voltage in mV (0.0..6553.5) | - | `pin`, `vref_mv` (board default) |
| `PWMO` | M1 | PWM output | outport | `PctScal0p01_u16`: duty, clamped to 100 % | `freq` (Hz), `safe` (duty on a fault, default 0); starts at 0 % | `pin`, `invert` |
| `AOUT` | M2 | analog output | outport | `mUScal0p1_u16`: voltage in mV | `init`, `safe` (mV) | `pin` (no DAC on `pico` / `esp8266`: needs a board with a DAC or a v2 DAC device) |
| `PWMI` | M2 | PWM / frequency input | inports `<name>`, `<name>_freq`, `<name>_ok` | `PctScal0p01_u16` duty, `FreqScal0p1_u32` Hz, `boolean` (false while timed out or over `max_freq`) | `max_freq` (Hz), `timeout` (s: no edge -> freq 0, duty = 0 or 100 % by pin level) | `pin`, `pull`, `invert` |
| `CNT` | M2 | pulse counter | inport | `IntScal_u32`: pulses since the previous run of its task | `edge` (rising / falling / both), `max_freq` (pulses/s) | `pin`, `pull`, `invert` |
| `ENC` | M2 | quadrature encoder (A/B, x4 decoding) | inport | `IntScal_s32`: counts since the previous run of its task (positive = A leads B) | `max_freq` (counts/s) | `pin` (A; B is `pin + 1`), `pull`, `swap` (reverse direction) |

`safe` is the state an output takes on a fault (section 4 "Faults"); it is separate from `init`
because the start state is not necessarily safe (a `DO` may start `true`). Every output has one;
the default is `false` / 0.

`CNT` and `ENC` deliver a delta per run of their task, not a running total: the model integrates
position or divides by `Ts` for a rate (exact integer math, no wrap-around inside the model). The
hardware counter is 32-bit and free-running; `io_map.c` keeps the last raw value (taken at start:
the first delta is 0) and returns the difference in unsigned / two's-complement arithmetic. That
is exact while fewer than 2^31 counts happen between two reads, which validation guarantees
(`max_freq x period < 2^31`; a late run is a fault, so the interval is bounded). An index pulse (Z)
is not part of `ENC` in v1 (Q12). Electrical noise is the wiring's job: mechanical contacts on a
`CNT` need an RC filter (the PIO counts every clean edge it sees).

Analog values are always voltages in mV at the pin (`AIN` delivers them, `AOUT` takes them);
the conversion to the physical quantity (sensor gain / offset, divider ratio) is model code
(lib_signal Scaling / Lookup1D from mV), so it stays valid when the board changes. `io_map.c`
converts `stored = (counts * vref_mv * 10 + full / 2) / full` in uint32 (0.1 mV steps; RP2040
`full` = 4095, 12 bit, `vref_mv` 3300 on `pico`; ESP8266 1023, 10 bit, 1000 on the bare chip,
about 3200 behind a NodeMCU divider). `vref_mv` (1..6553) is the calibration knob of a real board
(measure the reference once and set it in the assignment). Worst intermediate
4095 x 6553 x 10 < 2^32.

Connections (Q5 decided): every signal path is a saved `{producer, consumer}` pair. Endpoints are
`io.<interface>` (an input interface is a producer, an output interface a consumer) or
`<module>.<port>` (outport = producer, inport = consumer). A producer may feed several consumers;
a consumer has at most one producer. A direct `io.<in> -> io.<out>` connection is rejected in v1
(no task would run it: put a module in between). `connect auto` only proposes pairs whose names
match (unambiguous ones), prints them and saves them after confirmation; nothing is ever wired
by name without being saved.

I/O ownership: an input interface is sampled by exactly one task, its *owner*: the task of the
modules it is connected to. All its consumers must be in that task; a module in another task
gets the value through a module of the owner task, so the normal cross-task transfer applies
(section 4). An output interface is written by the task of its producing module. An input
interface with no consumer is never read. This makes every root port single-writer and every
sample stable for the run that uses it.

Ownership of data: `project.json` owns the deployment (board, tasks, which modules exist and in
which task, interfaces, assignments, connections). A module model owns its interface: `In` /
`Out` of `module add` are creation arguments only and are not stored. `generate` reads ports
from the models; a connection whose port no longer exists or no longer matches (renamed port,
type change) is an error at `generate` that names the connection.

JSON I/O: `jsondecode` returns a struct array for same-key objects, a cell array for mixed
keys, and `[]` for empty lists; `jsonencode` writes a 1-element struct array as an object. So all
reads and writes go through `tk.json_read` / `tk.json_write`, which always hold list fields as
cell arrays of structs and always write JSON arrays. Unit test: 0, 1, 2 same-key and 2 mixed-key
elements, round trip.

### Names

Separate namespaces instead of one blanket rule:
- **Global names** (project, tasks, modules, interfaces): valid MATLAB identifiers, no MATLAB
  keyword, no C keyword (`const`, `static`, `default`, `register` ...), no MAB-flagged name
  (`data`, `reset`, `sign`, `mean` ... CLAUDE.md list), unique among themselves; `io` is reserved
  (endpoint prefix). New names only (at `module add` / `io add` / `new`): `exist(name) == 0`, so a
  module cannot shadow a toolkit model or function (the toolkit's `tests/` and `examples/` are on
  the path); an existing module must resolve to its own `modules/<mod>/<mod>.slx`.
- **Module ports:** local to their module (unique within it, same identifier and MAB rules); they
  may repeat global names (`temp_in` is both an interface and a port of `temp_scale`).
- **Generated C symbols:** `generate` computes the complete set it will emit (interface globals
  incl. `<name>_freq` / `<name>_ok`, `<name>_wrapper_<task>Task`, `io_read_<task>` /
  `io_write_<task>`, task and buffer names) and rejects a duplicate or a clash with C keywords,
  Pico SDK / FreeRTOS names (`main`, `i2c0`, `uart1`, `vTask*`, `x*` ...), naming both sources
  (e.g. PWMI `speed` and interface `speed_freq`).

### Validation levels

- **Edit** (every command, before anything is written; errors name the field): `schema` known
  (newer -> "update the toolkit"), required fields present, unknown fields rejected, `board` /
  `kind` from the known lists; names (above); references (module tasks, module models exist - a
  missing established module is an error, `generate` never recreates it; assignments name
  existing interfaces; connection endpoints exist, point the right way, no duplicate pair, at most
  one producer per consumer, no `io -> io`); types resolvable in `sldd/<name>.sldd` (incl.
  `toolkit.sldd`: datatypes, externs, enums, and the user's entries), `boolean` or a built-in
  integer type; types and dimensions of connected ports match (error names both endpoints);
  tasks: 0.001 s <= period <= 60 s, a whole number of ms (1 kHz tick), unique, harmonic (every
  period divides every longer one: 10 / 50 / 100 ms yes, 10 / 25 ms no; Q11), sorted fastest
  first; numeric settings in range (`freq`, `max_freq`, `timeout` <= 60 s, `vref_mv`, `safe` /
  `init` within the type); assignments against the active board's pin rules (section 6);
  `watchdog_ms` in (longest period, 8388] (RP2040 watchdog limit with the SDK's watchdog clock).
- **Build** (`generate` reports these as warnings, `build` fails on them; `AllowUnwired true`
  overrides the first two): every module input connected; every output interface has a producer;
  every interface assigned on the active board; every input interface owned by exactly one task;
  module rates match their task (section 4 "Module rate"); `CNT` + `ENC` fit the board's PIO
  state machines; `PWMI` total edge rate within the board's budget (section 6).

An incomplete project (a new `CNT` with no consumer yet, a module not yet connected) is a normal
editing state: only malformed references are edit errors.

---

## 4. Architecture decisions

| Topic | Decision | Why |
|-------|----------|-----|
| Script | `manager/toolkit.m`: a thin dispatcher; logic in `manager/+tk/` (`json_*`, `validate`, `txn`, `project`, `module`, `io`, `connect`, `wrapper`, `manifest`, `target_rp2040`, `target_esp8266`, `git`); templates in `manager/templates/`. `manager` is added to the toolkit project path | The toolkit root is not on the project path, and adding it would put `buildfile.m` on every consumer's path. Small files keep JSON / pin / PWM / wiring logic unit-testable without Simulink. A later UI calls the same `+tk` functions (Q1). |
| Version handoff | `toolkit new` (running from any toolkit clone) does only git + MATLAB project + `project.json`, then runs the submodule's `toolkit generate` in a fresh `matlab -batch` process opened on the new project, so only the pinned toolkit's manager is on the path; the calling session then opens the project. `update` closes the project's models and dictionaries, moves the submodule, and runs every later step in a fresh `matlab -batch` process too | Path resolution alone (`which toolkit`) does not prove that every generator and template came from the pinned version; a fresh process does. |
| Toolkit delivery | `git submodule add <url> toolkit`, checkout `Ref` (default: the newest release tag, Q3 decided; no fallback to `main`), record the full commit SHA resolved from it. `Source` option (local path) for offline use and tests: `git -c protocol.file.allow=always submodule add <Source>`, then `git submodule set-url` back to `Url` | Reproducible. Git >= 2.38.1 blocks the `file` transport by default; `.gitmodules` must record the GitHub URL, not the local path. A submodule clone receives commits only (section 5 test fixtures). |
| Project link | `addReference(proj, 'toolkit', 'relative')` | Toolkit path, startup and dictionaries come from the referenced project; models reference `toolkit.sldd` by file name as today. |
| Dictionaries | `sldd/<name>.sldd` is user-owned (created once by `new`, references `toolkit.sldd` and `<name>_gen.sldd`); `sldd/<name>_gen.sldd` is owned entirely by `generate` (`Ts_<mod>`, `ProjectERT`, `ProjectERT_SIL`) and rewritten as a whole. Models link `<name>.sldd` | Exact ownership: `generate` never touches a user entry (a user's `Ts_sensor` is safe), and pruning stale generated entries needs no name rule. |
| Interfaces vs pins | Two layers in `project.json`: `interfaces` (board-independent, become wrapper root ports) and `assign.<board>` (pin + electrical settings, only in `io_map.c`). `generate` accepts unassigned interfaces; `build` needs all of them assigned. `io list` shows each interface with its assignment and the free pins of the active board that fit its kind | Design and simulate before the pins are chosen; another board = another assignment set, the models and the wrapper do not change; one place for pin rules. v2 devices provide interfaces the same way (section 7). |
| Wrapper | Export-function model `<name>_wrapper`: one root function-call inport per task (`SampleTime` = period), named `<task>Task`; root ports = interfaces (port Description: kind + assignment, e.g. `PWMO 1000 Hz, GP15`), `ExportedGlobal` via code mappings. Recreated from `project.json` by every `generate` | One entry point per task (`<name>_wrapper_fastTask()`), which its FreeRTOS task calls. |
| Modules | Rate-based single-rate models (`modules/<mod>/<mod>.slx`) placed as Model blocks with `ScheduleRates = on`, `ScheduleRatesWith = Ports`; the task's function-call inport drives the Model block's rate port. Boilerplate inports have `SampleTime = Ts_<mod>`, so a module also simulates on its own | Toolkit blocks set explicit sample times (lib_signal `TaskRate` on inports, timer charts `ChartUpdate = DISCRETE`, `SampleTime = TaskTs`), which a function-call subsystem does not allow. Rate-based models scheduled through ports keep them (MathWorks "export-function model from rate-based model" pattern). Verify in S1. |
| Module rate | `Ts_<mod>` in `<name>_gen.sldd`, written from the module's task. Convention (module README + boilerplate annotation): every rate-dependent block uses `TaskRate = Ts_<mod>` (lib_signal / lib_timers default to the literal `0.01`). `generate` compiles each module and rejects any block whose compiled sample time is not `Ts_<mod>`, naming the block path; it never edits user logic | Moving a module to another task changes `Ts_<mod>` only; a block left at a literal rate would keep the old interval (wrong PI gain, wrong timer) and must be caught, not silently "fixed". |
| Wiring | Explicit `connections` in `project.json` (Q5 decided): `generate` draws exactly the saved pairs. Unconnected module input -> Constant with the port's own initial value (below) + warning; unused module output -> Terminator. `generate` prints the full wiring table (connected, open inputs, unused outputs, undriven output interfaces, unowned inputs). `connect auto` proposes name matches for the user to save | The wiring is reviewable in one file and in git diffs; a rename never rewires silently; name matching stays a convenience, not a rule. |
| Initial values | Open-input Constants and Rate Transition initial conditions use the port's type and dimensions: 0 / `false` for numeric and boolean (vectors: `zeros(dims)`), the enum's default value for enums (`Simulink.data.getEnumTypeInfo(type, 'DefaultValue')`), never a bare `0` | A typed scalar 0 is not valid for every enum (no zero member) or for vector ports. |
| Cycles | Inside one task, a cycle of connections is allowed only if Simulink accepts it (a module on the loop has no direct feedthrough on that path, e.g. a Unit Delay); otherwise `generate` fails naming the modules on the loop. Execution order inside a task is Simulink's sorted order (data flow). Cycles across tasks are always broken by the Rate Transitions | An algebraic loop has no execution order; the layout routes back edges with Goto / From. |
| Component option | Plain Simulink referenced models first; AUTOSAR components as an option in a later phase (Q2 decided) | AUTOSAR needs its own code interface and tooling; the referenced-model path is proven first. |
| Cross-task data | `generate` puts a Rate Transition block on every edge between two tasks (data integrity on, deterministic on, initial value as above). Deterministic transfer, harmonic periods, all tasks released from one epoch, faster task preempts slower on one core: **fast -> slow**: the slow run released at `t` reads the value the fast task computed at its own run released at `t` (that run goes first); **slow -> fast**: fast runs in `[t, t + T_slow)` read the value the slow task computed in its run released at `t - T_slow` (one slow period of latency; the first slow period reads the initial value). Same in MIL, SIL and on the board | `ToolkitERT` has `AutoInsertRateTranBlk = off`, `MultiTaskRateTransMsg = error`: Simulink rejects an implicit cross-rate edge. Deterministic transfer trades latency for repeatability (R2025b Rate Transition reference). S1 confirms both directions with expected sample sequences. |
| Wrapper layout | Rows per task (fastest at the top), columns by dataflow depth (topological), root inports left, root outports right; CLAUDE.md layout rules | Connections inside a task run left to right; only cross-task edges and feedback need Goto/From. |
| OS | FreeRTOS SMP (Raspberry Pi FreeRTOS-Kernel fork, RP2040 port, `configNUMBER_OF_CORES = 2`, `configUSE_CORE_AFFINITY = 1`), built with the Pico SDK via `FreeRTOS_Kernel_import.cmake`; static allocation only (`xTaskCreateStatic`, no heap use after start); `configTICK_RATE_HZ = 1000`; `configCHECK_FOR_STACK_OVERFLOW = 2` | Preemption: a slow task no longer delays the fast one. Two cores: services run beside the model. ESP8266_RTOS_SDK (already used for the ESP8266 PIL) is FreeRTOS too, so both targets share one task design. |
| Core split | **Core0: model tasks only** (affinity mask core0). **Core1: service tasks** (fault monitor, USB stdio + diagnostics, PWMI edge interrupts; v2 drivers and streams) | Simulink's deterministic Rate Transitions assume one core with preemption. A service delays a model task only through a critical section they share (a double-buffer copy); that wait is part of the timing budget below, not zero. |
| Time base | One epoch `t0` for all tasks, taken once after `io_init` and `<name>_wrapper_initialize`; release `k` of task `i` is `t0 + k * T_i`, never re-synchronised. All tasks run their first release at `t0`, fastest first | Harmonic periods from one epoch keep the phase relation the Rate Transitions assume; re-syncing one task to "now" would break it. |
| Model tasks | One FreeRTOS task per project task, priority by rate (fastest highest). Loop: `xTaskDelayUntil(&release, T)` (advances `release` by exactly `T`) -> record start -> `io_read_<task>()` (its owned inputs) -> `<name>_wrapper_<task>Task()` -> `io_write_<task>()` (its outputs) -> record end. Deadline = next release: `end > release + T` is a fault. The return value of `xTaskDelayUntil` is not used as the check (a ready task can still wait behind a higher-priority one). Per task: `runs`, `max_us` (execution), `late_max_us` (start after release), stack high-water mark | Toolkit timers and PI integrate a fixed `TaskRate` per call: a run after a gap advances one step, so a missed release cannot be absorbed (skipping and catching up both make the model's time differ from real time). |
| Faults | A missed deadline (task end after its next release, or the core1 monitor seeing a task not finished by its deadline), a stack overflow, a clock mismatch at boot (below) or a PWMI over its limit beyond `timeout` latch a fault: the monitor (core1, checks every 1 ms) puts every output to its `safe` state (GPIO set / clear and PWM compare registers are writable from core1), stops the model tasks writing outputs, and keeps the fault until reset; `d` reports reason, task and time. The hardware watchdog (`watchdog_ms`) is the backstop for a hung core1 / HardFault. Startup: outputs are at `init` from `io_init` until `t0`; the monitor checks deadlines from `t0`. Fault-to-safe-output delay <= deadline + 1 ms (monitor); after a core1 hang <= `watchdog_ms` + boot time. During reset and boot (until `io_init`) pins are in their default pad state, not under firmware control: an output that must stay safe through reset needs an external pull resistor on its driver input (generated README lists each output with its `safe` state) | A heater / motor output must reach a defined state within a stated time; `init` is not necessarily safe and the watchdog alone gives neither the state nor the delay. |
| Shared ADC | One ADC on the RP2040: `io_adc_read(ch)` does channel select + conversion inside one FreeRTOS critical section (~2 us per conversion), counted in each task's `max_us` | Without it a fast task can preempt a slow one between selecting and reading and swap their channels. |
| Semaphores / queues | Only in the generated C glue and the drivers (v2), never in models. Data between core1 services and core0 model tasks goes through a double buffer with a short critical section (SMP spinlock), copied by the model task before / after its step | The generated model code stays OS-free: MIL / SIL / PIL do not change, and models do not know whether data came from a pin or a device. |
| Timing budget | A task's worst release latency = higher-priority tasks' execution + the longest core0 / core1 shared critical section + the ADC sections of tasks it can preempt. Provisional limits until S5 measures them: critical section <= 5 us, release latency of the fastest task <= 50 us, PWMI total <= 40 000 edges/s per board. S5 records the measured limits here and the tests assert them | "Core1 cannot delay core0" is false with shared locks; the bound must be stated and measured. |
| No background model task | Every model task is periodic (low priority + long period = "background"). Free-running work (logging, diagnostics) is C in a core1 service task | Timers and PI blocks assume a fixed step; a task that runs whenever the CPU is idle has no step. |
| Diagnostics | USB stdio (Pico SDK) serviced from core1, started before any model task, never waits for a host. On a received `d`: fault state, then one line per task (`runs max_us late_max_us stack_free`); on `v`: the build id from the manifest | Production firmware must boot without a PC; the 1200-baud reset (flash) needs USB serviced; request/response avoids blocking on a host that does not read. |
| Clock | The board table holds `clk_sys_hz` (the SDK default of the pinned SDK, read from its headers at build time). `generate` checks PWM frequency, resolution and PIO limits against it; `io_init` compares `clock_get_hz(clk_sys)` with it and latches a fault on a mismatch | Validation runs on the host; the firmware must run with the clock that validation assumed. |
| Config sets | In `<name>_gen.sldd`, generated from the toolkit's configs (refreshed by `update`): `ProjectERT_SIL` = copy of `ToolkitERT` (`PortableWordSizes on`, host SIL); `ProjectERT` = target: hardware settings of `ToolkitERT_PIL` for RP2040 (ARM Cortex-M, `PortableWordSizes off`, `FlushToZero`, little endian, division to zero), `GenerateSampleERTMain off`, `GenCodeOnly on`, toolchain left automatic, `FixedStep = auto`, code folder `work/codegen_fw`. Models reference `ProjectERT_SIL`; `toolkit build` switches the references to `ProjectERT` in memory (not saved), as `pil_target` does for the PIL cases | SIL needs portable word sizes on, target code needs them off, and the two cannot share `_sharedutils` (CLAUDE.md PIL notes). `ToolkitERT` has `GenerateSampleERTMain = on`: kept, `ert_main.c` would clash with our `main`. `GenCodeOnly` means no custom toolchain needs registering (works in CI). |
| Firmware build | `slbuild(wrapper)` -> `packNGo(buildInfo, packType=flat)` -> wipe `work/codegen_src`, unzip -> CMake (`CMakeLists.txt` globs `work/codegen_src` + `main.c` + `io_map.c`, links `pico_stdlib`, `FreeRTOS-Kernel` + `FreeRTOS-Kernel-Heap1` (static allocation, heap unused), `hardware_adc` / `hardware_pwm` / `hardware_pio` / `hardware_watchdog` as used, `.pio` programs via `pico_generate_pio_header`, `PICO_DEFAULT_BOOT_STAGE2=boot2_generic_03h`, includes `toolkit/pil/rp2040/pico_sdk_import.cmake` and the kernel's `FreeRTOS_Kernel_import.cmake` in place) -> `work/fw/<name>.uf2` | packNGo collects referenced-model code, `_sharedutils`, `datatype.h`, `externs.c`, `enums.h`. Wiping avoids stale sources of removed modules. Boot stage 2 setting as the PIL build (third-party boards). SDK / kernel paths from `rp2040pil.paths()` (`Sdk`, `FreeRTOS` added, section 8). |
| Build manifest | `build` deletes `work/fw/<name>.manifest.json` first and writes it only after a successful link: SHA-256 of the `.uf2`; an input hash over everything the firmware depends on (`project.json`, all `sldd/*.sldd`, all module models, the generated wrapper and target sources, toolkit commit + dirty flag, Pico SDK and kernel commits, `arm-none-eabi-gcc --version`, MATLAB version); the project commit or `none`, and a dirty flag. Build id = first 12 hex digits of the input hash (+ `-dirty`), compiled into the firmware. `build` refuses while a loaded model or dictionary of the project has unsaved changes | Timestamps miss dictionary, SDK and compiler changes; a failed build must not leave an older image that looks current; a project without a commit still gets an exact identity. |
| Flash | `flash` recomputes the input hash and refuses if there is no manifest or it differs ("project changed since the last build: run toolkit build"; `Force true` overrides); then `toolkit/pil/rp2040/flash_uf2.sh` (fixed, section 8). v1: exactly one RP2040 connected (more = error listing them) or `Port` given. After flashing, `toolkit flash` asks `v` and requires the manifest's build id | The flashed image must be the current project, and the board must be running it. |
| Transactions | Every mutating command (`new` aside) runs as one transaction: (1) apply the change to `project.json` in memory and run edit validation; (2) refuse if the wrapper, `<name>.sldd` or `<name>_gen.sldd` is loaded with unsaved changes (`Discard true` overrides); (3) snapshot `project.json`, `<name>_gen.sldd`, the wrapper and `target/<t>/` into `work/txn/` and start a list of created files; (4) write `project.json`, generate (wrapper built in `work/gen_tmp/`, then moved; `<name>_gen.sldd` rewritten); (5) on any error: close the wrapper without saving, close the project dictionaries discarding changes, restore the snapshot, delete created files, report which step failed. `update` adds the submodule move as a step (restored to the old commit on failure) | Staging only the wrapper is not a transaction: `project.json` and dictionary entries would be left changed after a failure, and `git checkout` neither removes new files nor unloads MATLAB objects. |

---

## 5. Phases and milestones

| Milestone | Phases | Release |
|-----------|--------|---------|
| M1 | 0 (S1-S5), 1, 2, 3, 4 (DI / DO / AIN / PWMO), 8 | `v0.1.0` |
| M2 | 5 (PWMI / CNT / ENC / AOUT), 6 (`update`), 7 (ESP8266) | `v0.2.0` |

Tests: each phase adds its cases to `tests/toolkit_manager_test.m` when it lands (not at the
end). Scenarios run in a separate `matlab -batch` process each, so the open `toolkit` project, its
cache folders and dictionaries are never touched by `buildtool check`. The toolkit source of a
scenario is a **fixture repo**: a temporary git repo made from the working tree (copy, commit,
tag `v0.0.0-test`), never `Source = pwd` (a submodule clone gets commits only, so uncommitted work
would not be tested). For `update` there are two fixture revisions whose generated README carries
a different version marker, so each test can prove which version ran. Pure logic (JSON,
validation, names, pin rules, PWM / ADC / counter math, wiring table, manifest hash) is tested
in-process without Simulink. Every failure-path test injects a failure after each write step of
a transaction and checks file contents *and* that the project still resolves and builds.

The spike models that settle a contract are kept as regression fixtures in
`tests/fixtures/manager/` (S1 models with their expected sample sequences, S3 model, S4 / S5
firmware sources for the `Firmware` tag), not thrown away.

### Phase 0 - spikes (results noted in this file)

- **S1 scheduling and data transfer (blocking):** export-function wrapper, function-call inports
  10 / 50 ms, two rate-based Model blocks (`ScheduleRatesWith = Ports`, config copied from
  `ToolkitERT`, `FixedStep = auto`) with `lib_signal/PI` and `lib_timers` TON
  (`TaskRate = Ts_mod`), `externs.sldd` constants and an `enums.sldd` enum (one without a zero
  member). Connected both ways fast <-> slow through deterministic Rate Transition blocks, a
  same-task cycle through a Unit Delay, a slow output driving a root outport, vector and enum
  root ports. Check: diagram update; simulation in a Simulink Test harness (scheduler generated)
  against **explicit expected sample sequences** for fast -> slow and slow -> fast (section 4),
  including the initial values; a TON against elapsed time; ERT code with one entry point per
  task; the Rate Transition code is correct when the fast entry point preempts the slow one (read
  in the generated code and the export-function documentation); grep of the code for
  `math.h|real_T|double|float|asr_|int64`; a module simulated on its own; a module whose PI has
  the default literal `TaskRate = 0.01` moved from 10 to 100 ms is detected by the compiled-rate
  check. Fallback if port scheduling refuses the toolkit config: modules with inherited sample
  time (-1) inside function-call subsystems, which needs an `InheritRate` option in lib_signal
  (inports *and* internal delays) and lib_timers (`ChartUpdate = INHERITED`, no `SampleTime`) and
  loses the check that a block runs at its configured `TaskRate`.
- **S2 referenced project:** `matlab.project.createProject` + `addReference` on a submodule
  checkout; open the parent with and without desktop. Check: toolkit path present, what
  `currentProject()` returns inside the toolkit's `project_startup.m` while the parent opens,
  no PIL dialog (Phase 1 step 6), `work/` cache folders are the parent's, `toolkit.sldd` and
  `<name>_gen.sldd` resolve by file name through `<name>.sldd`.
- **S3 root I/O storage:** `ExportedGlobal` on export-function root inports / outports (scalar,
  vector, enum) through `coder.mapping.api`; names in the generated header = interface names;
  the generated entry point of a task reads only the root inports connected to its modules
  (single-owner rule holds in the code).
- **S4 firmware link (bare metal):** packNGo output of the S1 model (`GenerateSampleERTMain off`)
  + hand-written `main.c` builds with the Pico SDK CMake (outside MATLAB,
  `env -u LD_LIBRARY_PATH`), links `externs.c` / `datatype.h` / `enums.h` / `_sharedutils`,
  boots without USB connected, flashes with `flash_uf2.sh`, blinks GP25 from a 0.5 s task.
- **S5 FreeRTOS SMP:** the S4 build on the FreeRTOS kernel (RP2040 SMP port, static allocation):
  the two S1 entry points as model tasks on core0 (one epoch, rate-monotonic priorities,
  `xTaskDelayUntil`), monitor + USB stdio + `d` on core1. Check: builds with the Pico SDK version
  the PIL uses; the 1200-baud reset still works under FreeRTOS (`flash_uf2.sh` flashes the running
  firmware twice in a row); boots without USB; the slow task burning 30 ms per run does not make
  the fast task miss (fast preempts it); **measure** release latency, critical-section length and
  the ADC section, under normal load and at maximum load (all PWMI inputs at their limit,
  diagnostics streaming, monitor running) and record the limits in section 4 "Timing budget"; an
  injected overrun of several periods latches the fault and drives the outputs to `safe` within
  the stated delay (measured on the pins with a logic analyser); a stack overflow is caught; a
  blocked core1 is reset by the watchdog; outputs with external pulls stay safe through reset.

### Phase 1 - `toolkit new` (project skeleton, no models yet)

1. `manager/toolkit.m` dispatcher + key/value parser; `tk.json_read` / `json_write` /
   `validate` (section 3); `tk.txn` (section 4).
2. Preconditions of the Model level (section "Host"); folder missing or empty; network or `Source`
   reachable; project name valid; `Board` known.
3. `git init`, `git submodule add` (section 4 "Toolkit delivery"), checkout `Ref` (default:
   the newest release tag; none -> error, Q3), record the full commit. All external commands get
   their arguments quoted by one helper; no JSON text is ever passed to a shell.
4. `matlab.project.createProject`, name, `addReference(..., 'relative')`, folders `sldd`,
   `wrapper`, `modules`, `tests`, `target/<t>` on the project path, `SimulinkCacheFolder` /
   `SimulinkCodeGenFolder` = `work/cache` / `work/codegen`.
5. Write `.gitignore`, `README.md`, `buildfile.m`, `project.json`, the user dictionary
   `sldd/<name>.sldd`; then the version handoff (section 4): `toolkit generate` of the submodule
   in a fresh `matlab -batch`. Files are staged (MATLAB `addFile` stages them anyway), no commit
   unless `Commit true` (Q6).
6. Toolkit side change: `script/project_startup.m` asks for the PIL target only when toolkit is
   the top-level project (when referenced: keep the last choice / `TOOLKIT_PIL_TARGET`, no
   dialog).

Check (fixture repo, no SDK installed): `toolkit new` into a `tempname` path with a space in it
-> project opens in a fresh `matlab -batch`, `currentProject().ProjectReferences` contains
toolkit, the generated files carry the fixture's version marker, `.gitmodules` holds the GitHub
URL; rejected: non-empty folder, folder name `my-heater` without `Name`, missing git, unknown
board, non-harmonic tasks, no release tag in the source.

### Phase 2 - dictionaries, config, modules, interfaces, connections

1. `sldd/<name>_gen.sldd` written by `generate` (`ProjectERT`, `ProjectERT_SIL`, `Ts_<mod>`),
   referenced from the user dictionary.
2. `toolkit module add <mod> Task <t> In ... Out ...`: create `modules/<mod>/<mod>.slx` once:
   dictionary `<name>.sldd`, ConfigSetRef `ProjectERT_SIL`, typed inports (`SampleTime =
   Ts_<mod>`) / outports, boilerplate (each output driven by a typed Data Type Conversion of the
   matching input or a Constant with the port's initial value, `SaturateOnIntegerOverflow = on`),
   model Description, the MAB annotation `Input: / Description: / Output:` with the
   `TaskRate = Ts_<mod>` note, ports left / right, `addFile` to the project.
3. `toolkit module remove <mod>`: drop from `project.json`; refuses while connections use it,
   listing them (`Cascade true` removes them in the same transaction); the model folder stays.
4. `toolkit io add <name> <Kind> [Freq ..] [Init ..] [Safe ..]` / `io remove <name>` (drops its
   assignments; same refusal / `Cascade` rule); `io list`.
5. `toolkit connect <producer> <consumer>` / `disconnect` / `connect auto` (section 3).

Check: a new module passes `SimulationCommand update`, simulates alone, and builds SIL with
`ProjectERT_SIL`; a user entry `Ts_sensor` in `<name>.sldd` survives `generate`; the sequence
`io add` -> `module add` -> `connect` -> `disconnect` -> `io remove` succeeds, with a failure
injected after each step leaving the previous state intact; `io add` of a `CNT` with no consumer
is accepted (edit level) and reported by `build`; rejected: duplicate global name, module named
`io`, unknown kind, `Freq` on a DI, `io remove` of a connected interface without `Cascade`,
`io.start_btn -> io.status_led`.

### Phase 3 - wrapper generation (`toolkit generate`)

1. Edit validation; read ports from the module models; compiled-rate check of every module;
   compute the wiring table, the ownership of every input interface and the generated symbol set;
   stop on errors before writing.
2. Build `<name>_wrapper.slx` in `work/gen_tmp/`: function-call inports per task, root ports per
   interface (assigned or not), Model blocks per module (layout section 4), Rate Transition on
   cross-task edges, Constant / Terminator on open ends (initial values section 4),
   `IsExportFunctionModel` on, Description "GENERATED".
3. Root port code mappings `ExportedGlobal` (S3).
4. Commit the transaction; print the wiring table.

Check: the section 1 example (saved connections) wires completely with no pin assigned yet;
`connect auto` proposes exactly those three pairs and saves nothing without confirmation;
renaming a module port makes `generate` fail naming the connection; wrapper simulation in a
generated Simulink Test harness matches the S1 expected sequences for both transfer directions;
Model Advisor jc_0903 / db_0032 / db_0042 on the wrapper; `generate` twice gives the same wrapper;
assigning a pin changes only the target files; module models and user dictionary entries
unchanged; enum without a zero member and a vector port on open inputs; rejected: two producers
for one consumer, wrong direction, type mismatch, scalar vs vector, missing module model, an
input interface consumed by two tasks (build level), a direct-feedthrough cycle inside a task,
PWMI `speed` next to an interface `speed_freq`, a PI left at `TaskRate = 0.01` in a 100 ms module.

### Phase 4 - RP2040 target, M1 kinds (`io assign`, `toolkit build`, `toolkit flash`)

1. Board table `tk.board_pico()` (section 6); `toolkit io assign <name> <pin> [Pull ..]
   [Invert ..] [Board ..]` / `io unassign` with the pin rules; `io list` shows the free pins
   that fit each interface.
2. Templates in `manager/templates/rp2040/`: `main.c.in`, `FreeRTOSConfig.h.in`, `io_map.c.in`,
   `CMakeLists.txt.in`; filled by `generate` (`strrep` of `@@TOKENS@@`, only validated identifiers
   and numbers go in).
   - `io_map.c` (per interface, from the active board's assignment): DI / DO: `gpio_init` /
     `gpio_set_dir` / pulls / `invert`; AIN: `adc_gpio_init`, reads through `io_adc_read(ch)`
     (critical section, section 4), conversion to mV with `vref_mv`; PWMO: per slice once
     (`wrap`, divider, enable) and per channel `level`: `wrap` <= 65534 so `wrap + 1` (100 % duty)
     fits the 16-bit compare; divider and `wrap` computed from `clk_sys_hz` (checked at boot,
     section 4 "Clock"); `level = min(duty_stored, 10000) * (wrap + 1) / 10000` in uint32 (duty
     above 100 % clamps, never wraps to 0); `generate` checks the achieved frequency (within
     0.1 %) and resolution (>= 1 %, i.e. `wrap >= 99`) against `clk_sys_hz`, lowest frequency
     `clk_sys_hz / (255.9375 x 65535)` (about 8 Hz at 125 MHz). Per task: `io_read_<task>()` /
     `io_write_<task>()` with only the interfaces that task owns / produces; `io_safe()` (all
     outputs to `safe`, callable from core1).
   - `main.c`: `stdio_usb_init`, watchdog, `io_init` (outputs at `init`, clock check),
     `<name>_wrapper_initialize`, epoch `t0`, static creation of the model tasks (core0,
     rate-monotonic) and the service tasks (core1: fault monitor, diagnostics),
     `vTaskStartScheduler`; the model task loop, counters and fault handling of section 4;
     `vApplicationStackOverflowHook` -> fault.
   - `FreeRTOSConfig.h`: SMP, 2 cores, core affinity, 1 kHz tick, static allocation, stack
     overflow check, priorities from the task list.
3. `toolkit build`: Firmware-level preconditions -> delete the manifest -> `generate` (no changes
   expected) -> build validation (section 3) -> `slbuild` with `ProjectERT` -> packNGo -> CMake
   configure + make in `work/fw` -> manifest (section 4) -> prints size, RAM use, build id, path.
   `NoFirmware true` stops after packNGo (Model level only, no manifest: it is a code-generation
   check, not a firmware build).
4. `toolkit flash`: section 4 "Flash"; `Port` option (else `RP2040_PIL_PORT`, else search).

Checks:
- CI (Model level, no SDK): fresh project from the fixture repo through
  `toolkit build NoFirmware true`; PWM math for 0 / 50 / 100 / 120 % duty, achieved frequency and
  resolution limits; AIN conversion for 0 / 2048 / 4095 counts and two `vref_mv` values;
  assignment rejections (section 6); `io list` suggestions; manifest input hash changes for a
  dictionary-only change, an uncommitted module change and a changed SDK commit, and not for an
  unrelated file.
- Tag `Firmware` (SDK + compiler + kernel, no board): full `toolkit build` of the example from a
  fresh project: compiles and links `main.c`, `io_map.c`, FreeRTOS and the generated code; a
  build that fails at link leaves no manifest and `flash` refuses the old `.uf2`.
- Tag `RP2040` (board): flash, build id matches, blink, `d` shows no fault after 5 s, a TON in a
  100 ms task measured against the board clock; two AIN channels at distinct known voltages read
  correctly while the fast task preempts the slow one between reads; the fault tests of S5 on
  the real outputs (safe states and delays measured on the pins).

### Phase 5 - M2 kinds: PWMI, CNT, ENC, AOUT

- PWMI: GPIO edge interrupt enabled from a core1 task (so it runs on core1, never on the model
  core); `time_us_32()` timestamps of the last rising / falling edges -> period and high time,
  published through a double buffer; duty and frequency computed when the owner task reads them;
  no edge for `timeout` -> freq 0, duty from the pin level, `_ok` false; the interrupt counts
  edges per 1 ms window and disables itself above `2 x max_freq` edges/s (`_ok` false, retried
  after 100 ms; still over the limit at `timeout` -> fault); per input `max_freq` <= 20 kHz, all
  PWMI together within the board budget.
- CNT / ENC: one PIO state machine per interface. The programs never block on an edge: they poll
  the pin(s) every loop pass, count in the X register (CNT: chosen `edge`; ENC: x4 quadrature
  decoding on two consecutive pins, own program, same idea as the pico-examples quadrature
  encoder) and push X whenever the RX FIFO is empty. A read drains every queued value, then waits
  for the next push (bounded by one program loop, < 1 us), so the value is current, not up to a
  period old; delta against the last read; `swap` negates the ENC delta. Programs in
  `manager/templates/rp2040/*.pio`, compiled by `pico_generate_pio_header`.
- AOUT: rejected on `pico` and `esp8266` (no DAC); the kind exists for later boards and v2 DAC
  devices.

Checks: CI: PWMI duty / frequency from given edge timestamps (incl. timeout, over-rate,
`time_us_32` wrap); CNT / ENC delta across the counter wrap (both directions for ENC), `swap`,
the `max_freq x period < 2^31` bound; rejections (AOUT on `pico`, PWMI `max_freq` too high, PWMI
total over budget, ENC on GP22 (B would be GP23), more CNT + ENC than state machines, a CNT
consumed by two tasks). Tag `RP2040`: jumper loopbacks: a PWMO at 1 kHz into a CNT (delta =
1000 x period, +-1) and into a PWMI (duty and frequency within the measured S5 error); bursts of
pulses right before and right after a read land in the right run; a test-only PIO program on two
other pins emits N quadrature steps forward, then back, then reversals at the read instant into
an ENC (sum of deltas = +4N, then 0); first delta after boot is 0; a noisy PWMI input above its
limit disables itself and reports `_ok` false without disturbing the model tasks.

### Phase 6 - `toolkit update`

1. Model-level preconditions; refuse when the project or the submodule has uncommitted changes.
2. Transaction (section 4) including the submodule: remember the current commit; checkout `Ref`;
   check `schema` compatibility.
3. In a fresh `matlab -batch` (version handoff): refresh `ProjectERT` / `ProjectERT_SIL` in
   `<name>_gen.sldd` from the new toolkit configs; clear the *contents* of `work/codegen*` and
   `work/cache` (stale `_sharedutils` after type / constant changes); `generate` +
   `build NoFirmware true` (a code-generation check); when the Firmware level is available, a
   full `build` as well (otherwise the report says the firmware link was not checked).
4. On failure: roll back the transaction (submodule back to the old commit, files restored,
   created files deleted), report the error. On success: record the new `ref` / `commit`.

Check (two fixture revisions with distinguishable output): update A -> B builds and the
generated files carry B's marker; an update to a revision that breaks the build leaves the
project on A, A's marker in every generated file, and still building; a dirty submodule is
refused and left as it is.

### Phase 7 - ESP8266 placeholder

Board `esp8266` (target ESP8266): `new`, `module add`, `io add`, `connect`, `generate` work at the
Model level (interfaces and wrapper are board-independent), `ProjectERT` gets the ESP8266 device
settings (Generic 32-bit Embedded Processor, `GradualUnderflow`, from `pil_target`). `io assign`
for this board and `build` / `flash` raise `toolkit:notImplemented` ("ESP8266 target: not
implemented yet, models and wrapper are ready"). No ESP8266 pin table until it is implemented
(GPIO6..11 = flash, GPIO1/3 = UART0 console, GPIO16 RTC-only, AIN = TOUT, 10 bit). Later it reuses
`toolkit/pil/esp8266` (ESP8266_RTOS_SDK = FreeRTOS, toolchain) with its own `io_map.c` / `main.c`
templates and the same task design (single core: services at low priority instead of on core1).

Check: `toolkit new ... Board esp8266` + `module add` + `io add` + `generate` succeed without any
RP2040 tool installed; `io assign` and `toolkit build` raise `toolkit:notImplemented`; a project
with assignments for `pico` and interfaces only for `esp8266` switches boards by editing `board`.

### Phase 8 - docs, release (end of M1, again at M2)

1. README section "Starting a project" (capability levels, host prerequisites), CLAUDE.md
   conventions for `manager/` (incl. `TaskRate = Ts_<mod>` in modules), CHANGELOG entry;
   generated project README states the output safe states / external pulls and the licences
   (toolkit PolyForm Noncommercial, FreeRTOS MIT, Pico SDK BSD-3-Clause).
2. Tag `v0.1.0` at the end of M1 (`toolkit new` needs a release tag, gap report: none yet),
   `v0.2.0` at the end of M2.

---

## 6. Boards and pin rules

| Board | Target | `clk_sys_hz` | Status |
|-------|--------|--------------|--------|
| `pico` | RP2040 | SDK default of the pinned SDK | M1 (M2 kinds in M2) |
| `esp8266` | ESP8266 | - | interfaces / models / wrapper only (M2, Phase 7) |

Board `pico`: a pin carries exactly one interface. Usable pins: GP0..GP22, GP25..GP28 (GP23 SMPS
mode, GP24 VBUS sense, GP29 VSYS/3 are used by the Pico board). PIO: 8 state machines (2 blocks
x 4), all available to `CNT` + `ENC`; a block loads only the programs its state machines run (32
instruction slots per block; both programs together must fit, checked when the templates are
written). PWMI budget: 40 000 edges/s for all PWMI together (provisional, S5).

| Interface kind | Allowed pins | Notes |
|----------------|--------------|-------|
| DI | GP0..GP22, GP26..GP28 | `pull` up / down / none, `invert` |
| DO | GP0..GP22, GP25..GP28 | GP25 = on-board LED (not on the header); `invert` |
| AIN | GP26..GP28 (ADC0..2) | 12-bit, converted to mV, `vref_mv` default 3300 |
| PWMO | GP0..GP22, GP25..GP28 | slice = (pin >> 1) & 7, channel = pin & 1; interfaces on one slice must have the same `freq`; GPn and GPn+16 are the same channel -> conflict |
| AOUT | none | no DAC on the RP2040 |
| PWMI | GP0..GP22, GP26..GP28 | edge interrupts on core1, `max_freq` <= 20 kHz each; `pull`, `invert` |
| CNT | GP0..GP22, GP26..GP28 | one PIO state machine; `max_freq` <= 1 MHz (provisional, measured in Phase 5) |
| ENC | A on GP0..GP21, GP26..GP27, B = A + 1 (both usable pins) | one PIO state machine, two pins; `max_freq` <= 1 MHz counts/s (provisional) |

Other boards (e.g. Pico W, where GP25 belongs to the radio): a new table, same rules.

---

## 7. v2: buses, devices, streams (sketch, not part of v1 acceptance)

Direction only; the details below are decided when a real project needs a bus. Buses are not
pins: a bus carries transactions, which mean something only once the device is known. `buses` =
peripheral + pins + speed (part of a board's assignment set, since it uses pins); `devices` =
what sits on a bus. A device provides interfaces exactly like a pin does, so models and the
wrapper do not change when a value moves from a pin to a device.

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

Points already known:
- **Bus pins** (function select, matches RP2040 datasheet Table 2; GP23 / 24 / 25 / 29 excluded):
  I2C instance `(pin >> 1) & 1`, even pin SDA, odd pin SCL; SPI instance `(pin >> 3) & 1`,
  `pin & 3`: 0 RX, 2 SCK, 3 TX; UART instance `((pin + 4) >> 3) & 1`, `pin & 3`: 0 TX, 1 RX.
  All pins of a bus belong to its `instance`; one bus per instance.
- **SPI chip select** per device as a plain GPIO toggled by the driver (the PL022 hardware CSn
  pulses high between frames in mode 0). **I2C:** addresses 0x08..0x77, external pull-ups, bus
  recovery at init.
- **Driver tasks** run on core1, so a blocking transfer never blocks a model task; data reaches
  the owner task through the same double buffer as other services, published only after a
  complete successful read.
- **Status per device interface:** `<interface>_ok` (last transfer succeeded) and
  `<interface>_seq` (`IntScal_u16`, incremented for every new successful sample, wraps). `_seq`
  is what lib_signal SignalQualifier's `fresh` needs across rates: an age in ms cannot tell a new
  sample with the same value from a repeated one. Test: identical values sampled twice give two
  `_seq` steps.
- **Streams:** interrupt-fed buffers, never a blocking call in a model task; overflow counted;
  deframing is model code.
- **USB** stays reserved for the 1200-baud reset and diagnostics.

Open until then: driver ABI (typed field structs, per-instance context, error codes), one task per
bus or per device (Q7), stream buffer sizing, which drivers ship.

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
- `tests/toolkit_manager_test.m` (subprocess scenarios on fixture repos, tags `Firmware` /
  `RP2040`), `tests/fixtures/manager/` (spike models, expected sequences, firmware sources);
  included in `buildtool check` without the tags.
- Possibly (only if S1 fails): the inherited-rate option in lib_signal / lib_timers.
- README, CLAUDE.md, CHANGELOG; release tags `v0.1.0` (M1), `v0.2.0` (M2).

---

## 9. Risks

| Risk | Effect | Mitigation |
|------|--------|-----------|
| S1: port scheduling or deterministic Rate Transition between partitions rejected under the toolkit config | Wrapper design changes | Spike first; fallback in S1 |
| S5: Pico SDK USB stdio / 1200-baud reset misbehaves under FreeRTOS SMP | Flashing a running board needs BOOTSEL | Spike S5; fallback: FreeRTOS single-core (`configNUMBER_OF_CORES = 1`) with services at low priority |
| S5 measures timing worse than the provisional budget | Fewer / slower tasks or inputs than planned | Limits in section 4 / 6 are updated from S5 before templates are written; validation enforces them |
| A task's stack too small for its model code | HardFault / corrupted data | Static stacks sized from the generated code's estimate + margin, overflow check 2, `stack_free` in `d`, hook latches a fault (outputs `safe`) |
| A fault cannot run its orderly path (corrupted memory, core1 hung) | Outputs not driven to `safe` by firmware | Watchdog reset within `watchdog_ms`; external pulls hold outputs safe through reset (documented per output) |
| Referenced project startup opens the PIL dialog | MCP / batch sessions block | Phase 1 step 6, checked in S2 |
| packNGo misses a file (`datatype.h`, `externs.c`, `enums.h`) | Link errors | S4 builds the real thing before templating |
| Submodule clone needs network / GitHub credentials | `toolkit new` fails offline | `Source` option, clear error |
| Toolkit `tests/` and `examples/` are on every consumer's path | Name clashes with consumer modules | Creation-time `exist` check; later: a consumer-facing path set without them |
| A user edits the generated wrapper or `<name>_gen.sldd` | Lost on next `generate` | Header note + Description "GENERATED"; unsaved changes stop `generate` |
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

Decided after the third review (2026-12-09): a missed deadline is a latched fault with outputs
to `safe` (no skip, no catch-up); each input interface has one owner task; generated dictionary
entries live in `<name>_gen.sldd`; v1 is delivered as milestones M1 and M2.
