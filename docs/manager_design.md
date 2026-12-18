# Project manager (`toolkit`): v1 design and phase record

Goal: a user who wants to use the toolkit runs one MATLAB command. It creates a new MATLAB
project in a folder they choose, adds the toolkit from GitHub as a git submodule, references it
as a MATLAB project, and builds a target-ready skeleton: board-independent I/O interfaces that are
later assigned to board pins, a wrapper model with one trigger port per task rate, FreeRTOS tasks
that call it, and module models (SWCs) in `modules/` that hold the user's logic.

Status: v1 complete. M1 released as `v0.1.0`, M2 as `v0.2.0` (2026-12-11). This file is the
design record (sections 1-4, 6, 7) and the per-phase results (section 5). Code comments cite its
sections. Work still open and the plan after v0.2.0 are in `next_steps.md`. History: drafted
2026-12-06, revised 2026-12-09 after three reviews, spikes S1-S5 2026-12-09, phases 1-8
2026-12-09..11.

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
toolkit new ~/work/heater Board pico Tasks 'fast:0.01, slow:0.1'

% in the new project (opens automatically; the toolkit submodule is a referenced project)
toolkit io add temp_in AIN                      % interfaces: what the application needs
toolkit io add heater_pwm PWMO Freq 1000 Safe 0
toolkit module add temp_scale Task slow In 'temp_in:mUScal0p1_u16' Out 'temp:TempScal0p01_s16'
toolkit module add heater_ctrl Task fast In 'temp:TempScal0p01_s16' Out 'heater_pwm:PctScal0p01_u16'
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
with spaces when quoted. Values with spaces or commas need single quotes: MATLAB command syntax
passes double quotes literally and ends the statement at a comma inside them (the parser strips one
surrounding pair, so `Board "pico"` still works). `Key=Value` tokens are not used.

What each command changes (every mutating command is one transaction, section 4):

| Command | Edits `project.json` | Writes generated files | Touches user files |
|---------|---------------------|------------------------|--------------------|
| `new` | creates it | yes (via `generate`) | creates the project and `sldd/<name>.sldd` once |
| `module add` / `module remove` | yes | yes | `add` creates the module model once; `remove` deletes no file, refuses while connections use the module (`Cascade true` removes them too) |
| `io add` / `io remove` | `interfaces` (+ its assignments on remove) | yes | no; `remove` refuses while connections use it (`Cascade true`) |
| `io assign` / `io unassign` | `assign.<board>` | yes | no |
| `io list` / `io window` | no (`window`: each change runs `io assign` / `io unassign`) | no | no |
| `board set` | `board`, `assign.<new board>` (pins of the old board that fit) | yes | no |
| `board new` | no | no | creates `target/boards/<name>.json` (a project board) |
| `set watchdog_ms` | `watchdog_ms` | yes | no |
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
      "status_led": { "onboard": "led" }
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
  incl. `<name>_freq` / `<name>_ok`, `<name>_wrapper_step<i>`, `io_read_<task>` /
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
| Wrapper | Rate-based multitasking model `<name>_wrapper` (`EnableMultiTasking = on`): root ports = interfaces, each root inport with `SampleTime = Ts` of its owner task, each root outport driven at the rate of its producer (port Description: kind + settings, e.g. `PWMO freq=1000 safe=0`; no pin, so assigning a pin changes only the target files), `ExportedGlobal` via code mappings. ERT generates one `<name>_wrapper_step<i>()` per rate, `i` = task index fastest first; `step0` also advances the rate counters the Rate Transitions use. Every task must hold at least one module (build level), else its rate disappears and the indices shift; `generate` checks the task -> step mapping against the compiled sample times. Recreated from `project.json` by every `generate` | S1: an export-function wrapper rejects Rate Transition blocks at its root, and direct lines between its functions generate shared globals that a preempting task reads mid-update (not deterministic, can tear). A rate-based multitasking wrapper keeps the Rate Transitions and generates the standard ERT multitasking code. |
| Modules | Rate-based single-rate models (`modules/<mod>/<mod>.slx`) placed as plain Model blocks; the module's rate comes from its inports (`SampleTime = Ts_<mod>`), so a module also simulates on its own | Toolkit blocks set explicit sample times (lib_signal `TaskRate` on inports, timer charts `ChartUpdate = DISCRETE`, `SampleTime = TaskTs`): they work unchanged in rate-based models (S1: PI and TON correct at 10 and 50 ms). |
| Module rate | `Ts_<mod>` in `<name>_gen.sldd`, written from the module's task. Convention (module README + boilerplate annotation): every rate-dependent block uses `TaskRate = Ts_<mod>` (lib_signal / lib_timers default to the literal `0.01`). `generate` compiles each module: `Simulink.BlockDiagram.getSampleTimes` must list exactly one discrete rate, `Ts_<mod>` (plus constant); otherwise it fails naming the top-level blocks whose compiled sample time differs. It never edits user logic | S1: a PI left at `0.01` in a 50 ms module compiles without complaint on its own and makes the module multi-rate; the wrapper rejects it only by accident (a root-inport GCD error) when the PI sits right behind an inport. Moving a module to another task changes `Ts_<mod>` only, so a block left at a literal rate must be caught, not silently "fixed". |
| Wiring | Explicit `connections` in `project.json` (Q5 decided): `generate` draws exactly the saved pairs. Unconnected module input -> Constant with the port's own initial value (below) + warning; unused module output -> Terminator. `generate` prints the full wiring table (connected, open inputs, unused outputs, undriven output interfaces, unowned inputs). `connect auto` proposes name matches for the user to save | The wiring is reviewable in one file and in git diffs; a rename never rewires silently; name matching stays a convenience, not a rule. |
| Initial values | Open-input Constants and Rate Transition initial conditions use the port's type and dimensions: 0 / `false` for numeric and boolean (vectors: `zeros(dims)`), the enum's default value for enums (`Simulink.data.getEnumTypeInfo(type, 'DefaultValue')`), never a bare `0` | A typed scalar 0 is not valid for every enum (no zero member) or for vector ports. |
| Cycles | v1: a cycle of connections inside one task is an error at `generate`, naming the modules on the loop (feedback goes inside one module, or across tasks). Execution order inside a task is Simulink's sorted order (data flow). Cycles across tasks are always broken by the Rate Transitions | S1: a loop through a module with a Unit Delay simulates, but code generation rejects it as an algebraic loop unless that module has `ModelReferenceMinAlgLoopOccurrences = on`, a per-module config change that warns for every feedthrough port when set on all modules. Revisit when a project needs it. |
| Component option | Plain Simulink referenced models first; AUTOSAR components as an option in a later phase (Q2 decided) | AUTOSAR needs its own code interface and tooling; the referenced-model path is proven first. |
| Cross-task data | `generate` puts a Rate Transition block on every edge between two tasks (data integrity on, deterministic on, initial value as above). Deterministic transfer, harmonic periods, all tasks released from one epoch, faster task preempts slower on one core: **fast -> slow**: the slow run released at `t` reads the value the fast task computed at its own run released at `t` (that run goes first); **slow -> fast**: fast runs in `[t, t + T_slow)` read the value the slow task computed in its run released at `t - T_slow` (one slow period of latency; the first slow period reads the initial value). Same in MIL, SIL and on the board. Generated code (S1): `step0` copies the slow -> fast buffer and fills the fast -> slow buffer only at a shared release; the slow step reads its input buffer and writes its output buffer. Correct on the board under two conditions the firmware guarantees: at a shared release the faster task runs first (priorities), and every task finishes before its next release (deadline fault) | `ToolkitERT` has `AutoInsertRateTranBlk = off`, `MultiTaskRateTransMsg = error`: Simulink rejects an implicit cross-rate edge. Deterministic transfer trades latency for repeatability. S1 confirmed both directions against expected sample sequences (`check_s1.m`). |
| Wrapper layout | Rows per task (fastest at the top), columns by dataflow depth (topological), root inports left, root outports right; CLAUDE.md layout rules | Connections inside a task run left to right; only cross-task edges and feedback need Goto/From. |
| OS | FreeRTOS SMP (Raspberry Pi FreeRTOS-Kernel fork, RP2040 port, `configNUMBER_OF_CORES = 2`, `configUSE_CORE_AFFINITY = 1`), built with the Pico SDK via `FreeRTOS_Kernel_import.cmake`; static allocation only (`xTaskCreateStatic`, no heap use after start); `configTICK_RATE_HZ = 1000`; `configCHECK_FOR_STACK_OVERFLOW = 2` | Preemption: a slow task no longer delays the fast one. Two cores: services run beside the model. ESP8266_RTOS_SDK (already used for the ESP8266 PIL) is FreeRTOS too, so both targets share one task design. |
| Core split | **Core0: model tasks only** (affinity mask core0). **Core1: service tasks** (fault monitor, USB stdio + diagnostics, PWMI edge interrupts; v2 drivers and streams) | Simulink's deterministic Rate Transitions assume one core with preemption. A service delays a model task only through a critical section they share (a double-buffer copy); that wait is part of the timing budget below, not zero. |
| Time base | One epoch `t0` for all tasks, taken once after `io_init` and `<name>_wrapper_initialize`; release `k` of task `i` is `t0 + k * T_i`, never re-synchronised. All tasks run their first release at `t0`, fastest first | Harmonic periods from one epoch keep the phase relation the Rate Transitions assume; re-syncing one task to "now" would break it. |
| Model tasks | One FreeRTOS task per project task, priority by rate (fastest highest). Loop: `xTaskDelayUntil(&release, T)` (advances `release` by exactly `T`) -> record start -> `io_read_<task>()` (its owned inputs) -> `<name>_wrapper_step<i>()` -> `io_write_<task>()` (its outputs) -> record end. Deadline = next release: `end > release + T` is a fault. The return value of `xTaskDelayUntil` is not used as the check (a ready task can still wait behind a higher-priority one). Per task: `runs`, `max_us` (execution), `late_max_us` (start after release), stack high-water mark | Toolkit timers and PI integrate a fixed `TaskRate` per call: a run after a gap advances one step, so a missed release cannot be absorbed (skipping and catching up both make the model's time differ from real time). |
| Faults | A missed deadline (task end after its next release, or the core1 monitor seeing a task not finished by its deadline), a stack overflow, a clock mismatch at boot (below) or a PWMI over its limit beyond `timeout` latch a fault: the monitor (core1, checks every 1 ms) puts every output to its `safe` state (GPIO set / clear and PWM compare registers are writable from core1), stops the model tasks writing outputs, and keeps the fault until reset; `d` reports reason, task and time. The hardware watchdog (`watchdog_ms`, armed by the monitor after a boot grace of 3 s so a slow USB start cannot cause a reset loop) is the backstop for a hung core1. A HardFault handler (either core) puts the outputs to `safe` at once, records the cause in a watchdog scratch register and stops the watchdog feed; the monitor latches `stack low` when a task's free stack falls below 64 words (S5: a deep overflow skips the overflow hook and ends in a HardFault). Startup: outputs are at `init` from `io_init` until `t0`; the monitor checks deadlines from `t0`. Fault-to-safe-output delay <= deadline + 1.5 ms (monitor; S5 measured 1.35 ms from the nominal deadline, on the pins still to be measured); after a core1 hang <= `watchdog_ms` + boot time. During reset and boot (until `io_init`) pins are in their default pad state, not under firmware control: an output that must stay safe through reset needs an external pull resistor on its driver input (generated README lists each output with its `safe` state) | A heater / motor output must reach a defined state within a stated time; `init` is not necessarily safe and the watchdog alone gives neither the state nor the delay. |
| Shared ADC | One ADC on the RP2040: `io_adc_read(ch)` does channel select + conversion inside one FreeRTOS critical section (~2 us per conversion), counted in each task's `max_us` | Without it a fast task can preempt a slow one between selecting and reading and swap their channels. |
| Semaphores / queues | Only in the generated C glue and the drivers (v2), never in models. Data between core1 services and core0 model tasks goes through a double buffer with a short critical section (SMP spinlock), copied by the model task before / after its step | The generated model code stays OS-free: MIL / SIL / PIL do not change, and models do not know whether data came from a pin or a device. |
| Timing budget | A task's worst release latency = higher-priority tasks' execution + the longest core0 / core1 shared critical section (incl. FreeRTOS kernel locks taken by core1 API calls) + the ADC sections of tasks it can preempt. Measured in S5 (RP2040-Zero, 125 MHz, W25Q080 boot stage 2): fast-task release jitter 5 us idle, 71 us with USB streaming on core1; ADC section <= 66 us; snapshot section <= 21 us; first seconds after boot up to 1.25 ms late (cold cache). Limits for validation and the `Firmware` / `RP2040` tests: release jitter of the fastest task <= 100 us in steady state, no deadline check tighter than the period; PWMI total <= 40 000 edges/s per board (still provisional: measured with PWMI in Phase 5) | "Core1 cannot delay core0" is false: S5 shows core1 USB work delaying core0 by ~70 us through shared locks. The bound is measured, not assumed. |
| No background model task | Every model task is periodic (low priority + long period = "background"). Free-running work (logging, diagnostics) is C in a core1 service task | Timers and PI blocks assume a fixed step; a task that runs whenever the CPU is idle has no step. |
| Diagnostics | USB stdio (Pico SDK) serviced from core1: built with `PICO_RUNTIME_SKIP_INIT_DEFAULT_ALARM_POOL=1`, the core1 diagnostics task calls `alarm_pool_init_default()` then `stdio_init_all()`, and `reset_usb_boot()` if that fails (S5). Never waits for a host. On a received `d`: fault state, reset cause (power / watchdog / after HardFault), then one line per task (`runs exec_max_us late_min_us late_max_us stack_free`); on `v`: the build id from the manifest | Production firmware must boot without a PC; the 1200-baud reset (flash) needs USB serviced; on core0 the USB interrupt delays model tasks by up to 2 ms (S5); request/response avoids blocking on a host that does not read. |
| Clock | The board table holds `clk_sys_hz` (the SDK default of the pinned SDK, read from its headers at build time). `generate` checks PWM frequency, resolution and PIO limits against it; `io_init` compares `clock_get_hz(clk_sys)` with it and latches a fault on a mismatch | Validation runs on the host; the firmware must run with the clock that validation assumed. |
| Config sets | In `<name>_gen.sldd`, generated from the toolkit's configs (refreshed by `update`): `ProjectERT_SIL` = copy of `ToolkitERT` (`PortableWordSizes on`, host SIL) on the system target file `toolkit_ert.tlc` (ert.tlc plus the "Toolkit" tab of Model Settings: board and `watchdog_ms` from `project.json`, Apply runs `board set` / `set watchdog_ms` through `tk.stf_apply`; `tk.stf` puts back the options the switch resets, so the code is ert.tlc's); `ProjectERT` = target: hardware settings of `ToolkitERT_PIL` for RP2040 (ARM Cortex-M, `PortableWordSizes off`, `FlushToZero`, little endian, division to zero), `GenerateSampleERTMain off`, `GenCodeOnly on`, toolchain left automatic, `FixedStep = auto`, code folder `work/codegen_fw/<board>` (one per board: the Hardware board is part of the configuration). Both: `EnableMultiTasking = on`, one config for wrapper and modules (S1); `CombineOutputUpdateFcns` stays on (off splits each `step<i>` into `output<i>` / `update<i>`). Models reference `ProjectERT_SIL`; `toolkit build` switches the references to `ProjectERT` in memory (not saved), as `pil_target` does for the PIL cases | SIL needs portable word sizes on, target code needs them off, and the two cannot share `_sharedutils` (CLAUDE.md PIL notes). `ToolkitERT` has `GenerateSampleERTMain = on`: kept, `ert_main.c` would clash with our `main`. `GenCodeOnly` means no custom toolchain needs registering (works in CI). |
| Firmware build | `slbuild(wrapper)` -> `packNGo(buildInfo, packType=flat)` -> wipe `work/codegen_src`, unzip, delete `rt_main.c` (S4) -> CMake (`CMakeLists.txt` globs `work/codegen_src` + `main.c` + `io_map.c`, links `pico_stdlib`, `FreeRTOS-Kernel` + `FreeRTOS-Kernel-Heap1` (static allocation, heap unused), `hardware_adc` / `hardware_pwm` / `hardware_pio` / `hardware_watchdog` as used, `.pio` programs via `pico_generate_pio_header`, the board's boot stage 2 (section 6), `PICO_RUNTIME_SKIP_INIT_DEFAULT_ALARM_POOL=1`, `-Dpioasm_DIR`, includes `toolkit/pil/rp2040/pico_sdk_import.cmake` and the kernel's `FreeRTOS_Kernel_import.cmake` in place) -> `work/fw/<name>.uf2` | packNGo collects referenced-model code, `_sharedutils`, `datatype.h`, `externs.c`, `enums.h`. Wiping avoids stale sources of removed modules. Boot stage 2 from the board table (S5). SDK / kernel paths from `rp2040pil.paths()` (`Sdk`, `FreeRTOS` added, section 8). |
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
tag `v0.0.0`; a release tag is `vX.Y.Z`, so the fixture exercises the default `Ref`), never `Source = pwd` (a submodule clone gets commits only, so uncommitted work
would not be tested). For `update` there are two fixture revisions whose generated README carries
a different version marker, so each test can prove which version ran. Pure logic (JSON,
validation, names, pin rules, PWM / ADC / counter math, wiring table, manifest hash) is tested
in-process without Simulink. Every failure-path test injects a failure after each write step of
a transaction and checks file contents *and* that the project still resolves and builds.

The spike models that settle a contract are kept as regression fixtures in
`tests/fixtures/manager/` (S1 models with their expected sample sequences, S3 model, S4 / S5
firmware sources for the `Firmware` tag), not thrown away.

### Phase 0 - spikes (results noted in this file)

- **S1 scheduling and data transfer: done 2026-12-09** (`work/spike/s1`: `build_s1.m`,
  `check_s1.m`; moves to `tests/fixtures/manager/` with the first manager tests). Modules with
  `lib_signal/PI` and `lib_timers` TON (`TaskRate = Ts_mod`) at 10 / 50 ms, an enum without a zero
  member, vectors, a same-task cycle through a Unit Delay. Results:
  - Export-function wrapper (modules with `ScheduleRatesWith = Ports`): rate-based modules keep
    their rates, but Rate Transition blocks are rejected at the root, and direct lines generate
    shared globals between the task functions (not deterministic). Dropped.
  - Rate-based multitasking wrapper with deterministic Rate Transitions at the root: simulation
    matches the expected sequences (fast -> slow same release; slow -> fast one slow period late,
    initial value first), PI / TON correct at both rates, enum default and `zeros(2,1)` initial
    values accepted, a module simulates alone; ERT gives `step0` / `step1`, Rate Transition
    code as section 4 "Cross-task data"; no `math.h|real_T|double|float|asr_|int64` in the code.
    Chosen (section 4 "Wrapper").
  - Same-task cycle: simulates, code generation needs `ModelReferenceMinAlgLoopOccurrences` on the
    module with the delay (and `CombineOutputUpdateFcns = off` there, which on the wrapper would
    split `step<i>` into `output<i>` / `update<i>`): rejected in v1 (section 4 "Cycles").
  - Literal `TaskRate = 0.01` in a 50 ms module: accepted by the module, found by
    `getSampleTimes` (second discrete rate) and per-block `CompiledSampleTime`.
  - Not covered: an `externs.sldd` constant in a module (the library tests already generate code
    with them).
- **S2 referenced project: done 2026-12-09** (separate `matlab -batch`, parent folder with a
  space, toolkit as a submodule cloned from a local path, `set-url` to GitHub). Results:
  `.gitmodules` holds the GitHub URL; after reopening, `ProjectReferences` = toolkit and the
  toolkit folders are on the path (incl. `tests/`, as expected); `SimulinkCacheFolder` /
  `SimulinkCodeGenFolder` are the parent's `work/`; a module linked to `heater.sldd` resolves a
  toolkit type, `Ts_ctrl` from `heater_gen.sldd` and `lib_signal/PI` (update OK; the only discrete rate is 0.1 s, plus an entry `[0 1]` that is
  not a discrete period: the compiled-rate check must ignore non-discrete entries). The
  toolkit's `project_startup.m` runs at `addReference` and at every open; inside it
  `currentProject()` returns `toolkit` (the referenced project), `matlab.project.rootProject()`
  returns the parent: that is the test for Phase 1 step 6. Not run: the desktop case (the
  dialog branch is taken whenever `usejava('desktop')`, so it would open today).
- **S3 root I/O storage: done 2026-12-09** (`work/spike/s1/check_s3.m`, on a copy of the S1
  wrapper): `coder.mapping.utils.create` + `setInport` / `setOutport` `StorageClass =
  ExportedGlobal` on all root ports gives `extern <type> <name>;` under the port names, incl.
  `IntScal_u16 a_vin[2]` and `S1Mode a_ein`; `step0` reads only the fast inports, `step1` only
  the slow one (single-owner rule holds in the code); no forbidden constructs.
- **S4 firmware link (bare metal): done 2026-12-09** (`work/spike/s4`: `build_s4.m`,
  `build_fw.sh`, `main.c`). The S3 wrapper with the RP2040 device settings of `pil_target`,
  `PortableWordSizes off`, `GenerateSampleERTMain off`, `GenCodeOnly on`, built into
  `work/codegen_fw/<board>` / `work/cache_fw/<board>` (`fileGenControl('set', ...)`, restored after) ->
  packNGo flat -> Pico SDK 2.1.1 CMake + GCC 12.3 outside MATLAB: no compiler warnings, 34 KB
  flash. The pack links `externs.c` (`INV_SQRT2`), `enums.h` (`OpMode`), `datatype.h` and a
  `_sharedutils` helper (`asr_s32.c`, from a deliberate `Nearest` product). A bare loop calls
  `step0` every 10 ms and `step1` every 50 ms after it: the board prints the same sequences as
  the simulation (fast -> slow, slow -> fast, PI, TON, cycle, extern = 7071, product 2.25) at
  one line per 100 steps per second; it runs before a host opens the port; `flash_uf2.sh`
  reflashes the running firmware through the 1200-baud reset twice in a row. Findings:
  - With `GenerateSampleERTMain off`, buildInfo carries ERT's static main `rt_main.c` (group
    `Legacy`): packNGo copies it and it clashes with our `main`; the firmware build removes it.
  - packNGo copies ~200 MATLAB headers even with `minimalHeaders`: unused, harmless.
  - The bench board is a Waveshare RP2040-Zero: built with `PICO_BOARD=waveshare_rp2040_zero`;
    its status light is the WS2812 on GP16, driven by a 4-instruction PIO program
    (`ws2812.pio`, `pico_generate_pio_header`): blue / green blink from the model outputs.
  - The SDK 2.1.1 `pioasm` does not compile with the host GCC 15 (missing `<cstdint>`): built
    once with `-DCMAKE_CXX_FLAGS="-include cstdint"` into `work/pioasm` and passed as
    `-Dpioasm_DIR` (the SDK then skips its own build); section 8.
  - LED blink confirmed by eye; open: boot on a charger with no USB host.
- **S5 FreeRTOS SMP: done 2026-12-09 except the bench items below** (`work/spike/s5`: `main.c`,
  `FreeRTOSConfig.h`, `build_fw.sh`, `s5_cmd.py`; kernel `raspberrypi/FreeRTOS-Kernel` main
  4f7299d in `~/pico/FreeRTOS-Kernel`, `FreeRTOS-Kernel-Static`, no heap). The S4 code on
  FreeRTOS SMP, RP2040-Zero: `fast` (10 ms, step0) and `slow` (50 ms, step1, RGB LED) on core0
  from one epoch with `xTaskDelayUntil`, each checking its own deadline; on core1 a 1 ms monitor
  (watchdog, missed releases, stack margin) and the USB diagnostics task (`d`, `v`, `r`, injected
  faults). Results:
  - Transfers and values on the board as in MIL; the 1200-baud reset works under FreeRTOS
    (the running firmware reflashed many times in a row).
  - USB stdio on core1: `stdio_usb_init` only runs on the core of the SDK's default alarm pool,
    which runtime init creates on core0; called on core1 it returns `false` (the `assert` is
    compiled out) and the board never enumerates (needed BOOTSEL). Fix:
    `PICO_RUNTIME_SKIP_INIT_DEFAULT_ALARM_POOL=1` and `alarm_pool_init_default()` +
    `stdio_init_all()` in the core1 task; if that still fails, `reset_usb_boot()` so the host can
    reflash. With USB on core0 instead, its interrupt delayed the model tasks by up to 2 ms.
  - Boot stage 2: `boot2_generic_03h` (slow serial flash reads) doubled execution times; the
    board's own (`W25Q080` on the Zero) halved them (section 6).
  - Timing (125 MHz, after a statistics reset; releases land ~0.35 ms after the epoch timestamp,
    the SysTick phase): fast release jitter 5 us idle, 9 us with the slow task burning 30 ms per
    run (fast never missed), 71 us with USB diagnostics streaming on core1 (kernel lock
    contention across cores); ADC section 20 us idle / 66 us streaming; core1 snapshot section
    <= 21 us; spike fast step <= 113 us. The first seconds after boot are slower (cold flash
    cache): fast lateness up to 0.64 ms, slow 1.25 ms.
  - Overrun of 130 ms in `slow`: monitor fault 1.35 ms after the nominal deadline (1 ms margin +
    tick phase), latched, fast task unaffected; outputs to `safe` (probes low, LED red).
  - Core1 hung: watchdog reset after 500 ms, `reset=watchdog` reported after reboot (the
    bootloader also reboots through the watchdog after a flash: clear `scratch[4]` at boot).
  - Deep stack overflow (~300 bytes past a 1 KB stack in one call chain): the overflow hook never
    runs; memory is corrupted -> HardFault. A HardFault handler (outputs `safe` at once, cause in
    `watchdog_hw->scratch[0]`, monitor stops feeding) -> watchdog reset ->
    `reset=watchdog (after HardFault)`. Added: the monitor latches `stack low` when a task's free
    stack falls below 64 words (catches gradual growth before an overflow).
  - Open (bench): output delays measured on GP14 / GP15 / the LED with a logic analyser, boot on
    a charger, outputs with external pulls through reset, the red fault LED seen by eye.

### Phase 1 - `toolkit new` (project skeleton, no models yet): done 2026-12-09

Built: `manager/toolkit.m`, `manager/+tk/` (`args`, `run`, `host`, `check_name`, `boards`,
`json_read` / `json_write` / `json_list`, `validate`, `txn`, `template`, `version`, `new`,
`generate`), `manager/templates/{common,rp2040,esp8266}`; `manager` on the toolkit project path;
`tests/toolkit_manager_test.m` (8 cases, in `buildtool check`; the scenario takes ~2.5 min).
`generate` writes only `target/<t>/README.md` so far (header names the toolkit that ran:
`git describe` of the manager's own clone). Defaults: `Board pico`, `Tasks 'fast:0.01'`,
`watchdog_ms` = max(500, 2 x slowest period). Element checks of modules / interfaces /
connections come with Phase 2. Findings:
- MATLAB command syntax passes double quotes literally and ends the statement at a comma inside
  them: values with spaces or commas need single quotes (section 1 examples changed); `tk.args`
  strips one surrounding pair of double quotes.
- MATLAB `system()` runs commands on a terminal: `git diff` waited forever in a pager. `tk.run`
  sets `PAGER=cat GIT_PAGER=cat GIT_TERMINAL_PROMPT=0` and stdin `/dev/null`; its output also
  cannot carry NUL bytes (no `-z`).
- `createProject` in a git repo adds a `.gitattributes` (MATLAB binary file rules) and stages
  everything it registers.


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
   the top-level project, i.e. `matlab.project.rootProject().RootFolder` equals
   `currentProject().RootFolder` (S2); when referenced: keep the last choice /
   `TOOLKIT_PIL_TARGET`, no dialog.

Check (fixture repo, no SDK installed): `toolkit new` into a `tempname` path with a space in it
-> project opens in a fresh `matlab -batch`, `currentProject().ProjectReferences` contains
toolkit, the generated files carry the fixture's version marker, `.gitmodules` holds the GitHub
URL; rejected: non-empty folder, folder name `my-heater` without `Name`, missing git, unknown
board, non-harmonic tasks, no release tag in the source.

### Phase 2 - dictionaries, config, modules, interfaces, connections: done 2026-12-10

Built: `tk.kinds` (interface kinds, root ports, settings with defaults / ranges), `tk.validate`
for modules / interfaces / assignments / connections (ports from the models: `tk.ports`,
`tk.endpoints`), `tk.write_generated` (`<name>_gen.sldd` entries replaced only when changed, so an
unchanged project does not rewrite the binary file), `tk.save` (one transaction per command),
`tk.make_module`, `tk.module` / `tk.io` / `tk.connect`, failure points (`TOOLKIT_FAIL_AT` =
`project.json` / `model` / `gen.sldd` / `target`); tests: `testValidateConnections`,
`testEndpointsPwmi`, `testPhase2Scenario` (`tests/manager_scenario.m` in a subprocess on a copy of
the shared base project). Findings:
- A ConfigSetRef resolves `ProjectERT_SIL` from `<name>_gen.sldd` reached through `<name>.sldd`.
- Rollback must close every open dictionary of the project, not only the restored ones: a
  dictionary that references a restored file keeps the old copy cached ("changed on the disk").
  So `tk.refuse_unsaved` checks all of them before a transaction.
- Project registration (`addFile` / `addPath` of a new module) runs after the transaction
  succeeds: the project definition files are not part of the snapshot.
- Root-level Inports do not support propagated signal labels (the MAB line rule is for block
  contents); boilerplate outputs without a matching input get a Constant at the initial value.
- `exist(name)` rejects names of MATLAB functions (`count`, ...) as new global names, as intended.
- Not yet: `Discard true` (refusal only); free pins in `io list` came with Phase 4.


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

### Phase 3 - wrapper generation (`toolkit generate`): done 2026-12-10

Built: `tk.wiring` (pure: edges with a Rate Transition flag, input owners = fastest consuming
task, open inputs / unused outputs / undriven outputs / unread inputs, build-level warnings, cycle
check inside a task, dataflow depth for the layout, generated C symbol clashes), `tk.wrapper` (the
wrapper as a plan of blocks and lines; its hash goes in the model Description and an unchanged plan
leaves the file alone; built in `work/gen_tmp`; cross-task edges as local Goto / From + Rate
Transition; root ports `ExportedGlobal`), `tk.rates` (each module compiled: top-level blocks at a
rate other than its task are named; wrapper rates -> `step<i>` per task), `tk.register_generated`.
Every mutating command regenerates the wrapper; `generate` adds the rate checks and prints the
wiring table. Tests: `testWiring`, `testPhase3Scenario`. Findings:
- MATLAB `regexp` never returns a group nested in an optional non-capturing group
  (`(?:\[(\d+)\])?`): Phase 2 created vector ports as scalars. Fixed; the scenario now checks a
  `[3]` port end to end.
- `addFile` inside a transaction changes the project definition, which the snapshot does not
  cover (a failure left it changed): registration only after success, for generated files too.
- `new_system` of the wrapper while its old file is on the path warns `MdlFileShadowing`:
  silenced around the rebuild only.
- The generated wrapper reproduces the S1 sequences (fast -> slow: value of the same release;
  slow -> fast: one slow period late, 0 first); a second `generate` changes no byte in the
  project; jc_0903 / db_0032 / db_0042 pass on the wrapper.
- `connect auto` without an answer (stdin closed in `-batch`) saves nothing.
- Not yet: "assigning a pin changes only the target files" needs `io assign` (Phase 4); the wrapper
  side holds by construction (no pin in the wrapper).


1. Edit validation; read ports from the module models; compiled-rate check of every module;
   compute the wiring table, the ownership of every input interface and the generated symbol set;
   stop on errors before writing.
2. Build `<name>_wrapper.slx` in `work/gen_tmp/`: root ports per interface (assigned or not,
   inports at their owner task's rate), Model blocks per module (layout section 4), Rate
   Transition on cross-task edges, Constant / Terminator on open ends (initial values section 4),
   Description "GENERATED"; check the task -> `step<i>` mapping.
3. Root port code mappings `ExportedGlobal` (S3).
4. Commit the transaction; print the wiring table.

Check: the section 1 example (saved connections) wires completely with no pin assigned yet;
`connect auto` proposes exactly those three pairs and saves nothing without confirmation;
renaming a module port makes `generate` fail naming the connection; wrapper simulation matches
the S1 expected sequences for both transfer directions;
Model Advisor jc_0903 / db_0032 / db_0042 on the wrapper; `generate` twice gives the same wrapper;
assigning a pin changes only the target files; module models and user dictionary entries
unchanged; enum without a zero member and a vector port on open inputs; rejected: two producers
for one consumer, wrong direction, type mismatch, scalar vs vector, missing module model, an
input interface consumed by two tasks (build level), a task without modules (build level), a cycle inside a task,
PWMI `speed` next to an interface `speed_freq`, a PI left at `TaskRate = 0.01` in a 100 ms module.

### Phase 4 - RP2040 target, M1 kinds (`io assign`, `toolkit build`, `toolkit flash`): done 2026-12-11

Built: board table with pins (`tk.boards`: usable / output-only / ADC / pad pins, WS2812 pin,
`clk_sys_hz`, ADC reference), assignment settings per kind (`tk.kinds` `aset`, `pins`, `m`),
`tk.assignments` (pin rules of section 6, completed assignments, PWM slice settings via `tk.pwm`;
part of edit validation), `toolkit io assign` / `io unassign`, free pins in `io list`;
`tk.target_rp2040` fills `manager/templates/rp2040/` (`main.c`, `io_map.c` / `.h`, `io_math.h`,
`FreeRTOSConfig.h`, `CMakeLists.txt`, README with each output's init / safe state) on every
`generate`; `tk.build` (Firmware preconditions `tk.fw_tools`, manifest deleted first, generate,
build-level validation, target code, packNGo, CMake + make, manifest written last with
`tk.input_hash`), `tk.flash` (manifest + input hash, one board or `Port`, build id read back with
`v`); `rp2040pil.paths` gains `Sdk`, `FreeRTOS`, `PicotoolCache`; `flash_uf2.sh --find` lists every
board, an explicit port wins, a failed copy is an error. Tests: `testPinRules`, `testIoMath` (the C
conversions compiled and run on the host), `testInputHash`, `testPhase4Scenario` (Model level, in
`buildtool check`); `tests/toolkit_firmware_test.m` (tag `Firmware`: `buildtool firmware`; tag
`RP2040`: the board case). Findings:
- Target code without touching a model: `build` puts `ProjectERT` into `<name>_gen.sldd` under the
  name `ProjectERT_SIL` in memory (models closed first, `discardChanges` after), so the wrapper and
  every referenced module resolve the same target configuration (replaces "switches the references").
- packNGo pre-parses ERT's `rt_main.c` (`#error`: terminate function required) before copying it:
  it is dropped from the buildInfo source list before packNGo instead of deleted afterwards.
- The SDK 2.x uf2 step needs picotool: `PICOTOOL_FETCH_FROM_GIT_PATH` points at one copy per host
  (`~/pico/picotool-cache`; filled once, offline from the PIL build's package). The WS2812 status
  program is pre-assembled in `main.c`, so M1 needs no pioasm (section 8 item stays for M2's PIO
  programs).
- `io_map.c` refuses to compile when the SDK's `SYS_CLK_HZ` differs from the board table (on top
  of the boot check); `io_math.h` keeps the integer conversions plain C so the host test runs them.
- On the bench (RP2040-Zero running the `pico` build): flash, build id read back, `fault=none` after
  23 s, fast / slow 2336 / 468 runs, exec <= 30 us, lateness 0.22..0.63 ms (SysTick phase and cold
  boot, as in S5). First attempt froze the board: the `d` command copied the task table, which held
  the 4 KB task stacks, onto the 8 KB diag stack; and a crash inside the 3 s boot grace never
  reset (watchdog not armed yet). Fixed: stacks outside the statistics, and the HardFault handler
  arms the watchdog itself.
- The monitor repeats `io_safe()` every 1 ms while a fault is latched: a model task that passed its
  `!fault` check just before the fault cannot leave an output at its model value.
- Open (bench, as for S5): TON in a 100 ms task against the board clock, two AIN channels at known
  voltages under preemption, fault tests on the real outputs with a logic analyser, a status-light
  build on `rp2040_zero`; a static stack size of 1024 words per model task (not yet sized from the
  generated code).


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

Done 2026-12-11 (except the wired bench run, below).

Built: pins for `PWMI` / `CNT` / `ENC` on both RP2040 boards (`tk.assignments`: PWMI edge budget
from the board table `pwmi_budget`, PIO allocation: first split of the ENC / CNT counts over the
two blocks that fits 4 state machines and 32 program slots each, PIO0 SM0 + 4 slots for the status
light); `AOUT` stays rejected (no DAC). Firmware: `counters.pio` (CNT 8 instructions, ENC 24 at
offset 0) pre-assembled into `io_map.c` like the WS2812 program, so the firmware build still needs
no pioasm (`testPioPrograms` checks the copies against `work/pioasm`); PWMI interrupts enabled by
the core1 monitor (`io_core1_init`), 1 ms rate windows and retries in `io_core1_tick`, core0 reads
under a sequence counter; diagnostics `i` (interface values, CNT / ENC totals) and `g` (raw pins).
Tests: `testPinRules` (budget, ENC pins, PIO fits / does not fit on both boards, the 2^31 bound
from the kind ranges), `testInputMath` (CNT edge modes on a random waveform and across 3e9 edges,
ENC wrap both ways and swap, the PWMI scenario: rounding, timeout, gap, block, retry, fault, clean
retry), phase4 scenario (generated reads / tables / program loading, a ports-only module refused
by name), `buildtool firmware` (links), board: the image runs without a fault.

Findings:
- CNT counts every edge; the level is the parity of X (start in `high` with X = 0), so rising /
  falling / both and `invert` are C on the delta (`io_cnt_pulses`), one program for all modes, no
  pad input override.
- PWMI timestamps are 64-bit (`time_us_64`): no wrap case. Both edges pending in one interrupt
  (pulse shorter than the latency) are ordered by the current level.
- The edge-rate guard counts per 1 ms window: limit `ceil(2 x max_freq / 1000) + 2` edges, so it
  is coarse for a low `max_freq` (never below 3 edges / ms); it protects core1, it does not measure
  the frequency. Fault rule: over the limit again at a retry `timeout` or later after it first went
  over; one clean window after a retry ends the episode.
- First board run hung in `io_init` (board gone from USB, no watchdog yet): the read drained the RX
  FIFO "until empty", but the CNT program pushes every 3 cycles. Read = FIFO level + 1 pops (as
  pico-examples). A hang before the scheduler is not covered by the watchdog (armed after the boot
  grace).
- A module with only ports (Inport -> Terminator) cannot be compiled: `generate` says so by name.

Open: the wired bench (`manager_scenario('bench')`, tag `RP2040Bench`: GP15 -> GP3 / GP6 / GP7,
GP13 -> GP4, GP14 -> GP5): the first run had no contact on the jumpers (`g`: GP15 toggles, the
inputs never do), so CNT / PWMI / ENC values and the over-limit fault are not yet measured on the
board; also the 1 MHz CNT / ENC limits and the 40 000 edges/s PWMI budget (still provisional).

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

Done 2026-12-11.

Built: `toolkit update [Ref] [Source] [NoFirmware true]` (`tk.update`; `tk.resolve_ref` shared with
`new`). Preconditions with the old toolkit (clean submodule and project, nothing unsaved), ref
resolved and fetched into the submodule (tags, branches as `refs/remotes/tk_update/*`, or a SHA),
`project.json` written, models / dictionaries / project closed; then checkout, the contents of
`work/codegen*` / `work/cache*` cleared, and the check in a fresh `matlab -batch`:
`toolkit build AllowUnwired true` (falls back to `NoFirmware true` without the Firmware level, and
to "generated, target code not checked" for an incomplete project; the report says which). Success:
`git add -A`, project reopened. Test: `testPhase6Scenario` (fixture clone with B = v0.0.1 and a
revision whose generate errors).

Findings:
- Version handoff inside one MATLAB: once the submodule moved, other toolkit files are reloaded
  from disk on their next call (the new version); the executing file keeps its code, subfunctions
  included (checked). `update.m` therefore uses only builtins and its own subfunctions after the
  move, and the new toolkit runs only in the fresh process.
- Rollback with git instead of `tk.txn`: the clean-project precondition makes `reset --hard` +
  `clean -fd` + the submodule checkout exact, and it also covers the project registration files
  (`resources/project`) that the transaction does not snapshot.
- The error of the failed check is printed on one marked line by the check script; the stack tail
  of `matlab -batch` does not contain the message.

Open: an update with the full firmware build was not run in a test (the scenario uses
`NoFirmware true` so `buildtool check` stays SDK-free); the fallback path is covered.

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

Done 2026-12-11.

Built: `ProjectERT` for target esp8266 gets `Generic->32-bit Embedded Processor`,
`GradualUnderflow`, little endian, division toward zero (the `pil_target('check')` values, no
PIL toolchain); `io assign` refuses the board up front (toolkit:notImplemented, before parsing a
`GP` pin). The board check, `build` / `flash` refusals and `target/esp8266/README.md` existed
already. Test: `testPhase7Scenario` (RP2040 tool paths pointed at a missing folder).

Findings:
- `toolkit new` with a project open could never work: `createProject` closes the open project and
  with it the toolkit's path, so `new` died after creating the folder (`tk.run` unknown). It now
  refuses before writing anything (toolkit:projectOpen) and prints the `close` / `addpath` line.
  README walkthrough corrected (it said "or the toolkit project open").

### Phase 8 - docs, release (end of M1, again at M2)

M1 docs done 2026-12-11: README "Starting a project" (capability levels, prerequisites, the
section 1 walkthrough, task / rate rules, firmware faults, diagnostics, licences), Layout and test
tables, CHANGELOG, THIRD_PARTY_NOTICES (FreeRTOS kernel, picotool), generated project README
(`TaskRate = Ts_<mod>`, output safe states and external pulls, licences), CLAUDE.md module
convention. Tagged `v0.1.0` 2026-12-11 (open bench items listed in the CHANGELOG).

M2 docs done 2026-12-11: CHANGELOG v0.2.0 (open: wired bench of PWMI / CNT / ENC, provisional
limits, update with the firmware build), README test table, generated project README
(`toolkit update`). Tagged `v0.2.0` 2026-12-11.

1. README section "Starting a project" (capability levels, host prerequisites), CLAUDE.md
   conventions for `manager/` (incl. `TaskRate = Ts_<mod>` in modules), CHANGELOG entry;
   generated project README states the output safe states / external pulls and the licences
   (toolkit PolyForm Noncommercial, FreeRTOS MIT, Pico SDK BSD-3-Clause).
2. Tag `v0.1.0` at the end of M1 (`toolkit new` needs a release tag, gap report: none yet),
   `v0.2.0` at the end of M2.

---

## 6. Boards and pin rules

| Board | Chip | SDK `PICO_BOARD` | `clk_sys_hz` | Status |
|-------|--------|------------------|--------------|--------|
| `pico` | RP2040 | `pico` | SDK default of the pinned SDK | M1 (M2 kinds in M2) |
| `rp2040_zero` | RP2040 | `waveshare_rp2040_zero` | SDK default of the pinned SDK | M1 (the board on the bench, S4) |
| `rp2040` | RP2040 | `none`, `boot2_generic_03h` | SDK default | bare chip: every GPIO (C0) |
| `esp8266` | ESP8266 | - | - | interfaces / models / wrapper only (M2, Phase 7) |
| `esp32_wroom_32d` | ESP32 | - | - | every module pad; interfaces / models / wrapper only (C3) |
| `hw394` | ESP32 | - | - | HW-394 devkit header; LED and BOOT button as resources; as above |

Data (C0): `manager/chips/<chip>.json` holds the chip facts (target, code generation device and
denormals, usable GPIOs with the excluded pins and why, ADC pins, clock, limits);
`manager/boards/<board>.json` the board facts: `chip`, `title` (its name in Model Settings >
Hardware board, `tk.register_boards`), `gpio` (pins free for plain interfaces), `resources`, SDK
board, boot stage 2, `flash_bytes` (a board without an SDK board header: the linker's flash region
and `PICO_FLASH_SIZE_BYTES`), pads, status light. `tk.boards` merges the two and checks them (board pins
are chip GPIOs; resource pins are chip GPIOs, not in `gpio` and not in another resource; resource
kinds exist; titles are unique). A project board `target/boards/<name>.json` (a custom PCB, made by
`toolkit board new <name> From <board>` and then edited) is read and checked the same way while
its project is open; an error names its file.

**Resources** are a board's on-board parts, `"resources": { "led": { "pins": [25], "kinds":
["DO", "PWMO"], "note": "green LED to GND" } }`. Their pins are reserved: an interface binds to
one by name, `toolkit io assign status_led onboard:led` (`assign.<board>.<name>.onboard`; its kind
must be in `kinds`, the pin comes from the board), and a plain pin assignment on a resource pin is
refused with a message naming the resource. `io list` prints each resource with its pin, note and
kinds. A resource with kinds has one pin (multi-pin parts such as an OLED become bus devices, D0).

`toolkit board set <name>` switches `board` and keeps the interfaces: each pin of the old board's
assignment set is copied to the new board's set if the new board's rules accept it (pins already
set for the new board win), every other one is reported with the reason. A board whose target has
no pin rules yet (ESP) gets no assignment set.

The board table also gives `PICO_BOARD` to the generated `CMakeLists.txt` (flash size, board
defines); boot stage 2 is the board's own (`pico`: W25Q080; `rp2040_zero`: W25Q080): S5 measured
`boot2_generic_03h` (slow serial reads) doubling execution times; it stays the fallback for a
board whose flash is unknown.

Board `pico`: a pin carries exactly one interface. Free pins: GP0..GP22, GP26..GP28 (GP23 SMPS
mode, GP24 VBUS sense, GP29 VSYS/3 are used by the Pico board); resource `led` on GP25 (DO / PWMO). PIO: 8 state machines (2 blocks
x 4), all available to `CNT` + `ENC`; a block loads only the programs its state machines run (32
instruction slots per block; both programs together must fit, checked when the templates are
written). PWMI budget: 40 000 edges/s for all PWMI together (provisional, S5).

| Interface kind | Allowed pins | Notes |
|----------------|--------------|-------|
| DI | GP0..GP22, GP26..GP28 | `pull` up / down / none, `invert` |
| DO | GP0..GP22, GP26..GP28, `onboard:led` (GP25) | `invert` |
| AIN | GP26..GP28 (ADC0..2) | 12-bit, converted to mV, `vref_mv` default 3300 |
| PWMO | GP0..GP22, GP26..GP28, `onboard:led` (GP25) | slice = (pin >> 1) & 7, channel = pin & 1; interfaces on one slice must have the same `freq`; GPn and GPn+16 are the same channel -> conflict |
| AOUT | none | no DAC on the RP2040 |
| PWMI | GP0..GP22, GP26..GP28 | edge interrupts on core1, `max_freq` <= 20 kHz each; `pull`, `invert` |
| CNT | GP0..GP22, GP26..GP28 | one PIO state machine; `max_freq` <= 1 MHz (provisional, measured in Phase 5) |
| ENC | A on GP0..GP21, GP26..GP27, B = A + 1 (both usable pins) | one PIO state machine, two pins; `max_freq` <= 1 MHz counts/s (provisional) |

Board `rp2040_zero` (Waveshare RP2040-Zero, `docs/RP2040-zero-devkit.pdf`): same rules as
`pico`, other pins. Header pins GP0..GP15 and GP26..GP29 (GP29 is ADC3 here, free); GP17..GP25
are solder pads on the back (allowed, marked "pad" in `io list`); GP16 drives the on-board WS2812
RGB LED and is not available to interfaces. No plain LED. AIN on GP26..GP29 (ADC0..3); ENC A on
GP0..GP14, GP17..GP24, GP26..GP28.

The firmware owns the WS2812 as its status light (S4: PIO program, one state machine of PIO0,
so 7 remain for `CNT` + `ENC` on this board): green blink = running, red = latched fault, blue =
before `t0`. It is not an interface in v1 (an RGB / addressable LED kind can come later).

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
- `pil/rp2040`: a `pioasm` built from the SDK sources with `-include cstdint` (GCC 15 breaks
  the SDK 2.1.1 build) into `work/pioasm`, `p.Pioasm` in `paths.m`, passed as `-Dpioasm_DIR` to
  every firmware CMake; checked by the Firmware level.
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
- README, CLAUDE.md, CHANGELOG; release tags `v0.1.0` (M1), `v0.2.0` (M2).

---

## 9. Risks

| Risk | Effect | Mitigation |
|------|--------|-----------|
| Rate Transition buffers are only safe while the faster task runs first at a shared release and every task meets its deadline (S1) | Torn or out-of-order cross-task data on the board | Rate-monotonic priorities on one core; a missed deadline is a latched fault (outputs `safe`); S5 injects overruns |
| A firmware that never brings USB up (S5: USB stdio started on the wrong core) | Flashing needs BOOTSEL by hand | USB start checked at boot, `reset_usb_boot()` on failure; watchdog armed only after the boot grace |
| Core1 activity delays core0 through shared kernel locks (S5: ~70 us) | Jitter on the fastest task | Measured budget in section 4; core1 services keep kernel calls short; the `RP2040` tests assert the jitter limit under streaming load |
| A task's stack too small for its model code | HardFault / corrupted data | Static stacks sized from the generated code's estimate + margin; monitor latches `stack low` (< 64 words free); overflow check 2; a deep overflow ends in the HardFault handler (outputs `safe`, watchdog reset, cause reported) (S5) |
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
