# Next steps (after v0.2.0)

Redefined 2026-12-16. The v1 plan (project manager, milestones M1 / M2) is complete and tagged
`v0.1.0` / `v0.2.0`. Its design and phase results are in `docs/manager_design.md`; the
section numbers below refer to that file. This file lists only work that is still open, in the
order recommended. Each item has an exit test, and an item is done when that test passes.

| Milestone | Content | Release |
|-----------|---------|---------|
| R | Release what is on `main` | `v0.3.0` |
| M3 | v1 measured on the bench, firmware hardening | `v0.4.0` |
| M4 | ESP8266 target: build and flash | `v0.5.0` |
| L | Library additions, one at a time when a project asks for them | minor bump each |
| v2 | Buses, devices, streams (`docs/manager_design.md` section 7) | `v1.0.0` candidate |

Order M3 -> M4 -> L is a recommendation. M4 and L do not depend on each other. Swap them if a
consumer needs a library block before a second board.

---

## R. Release `main` as v0.3.0

`CHANGELOG.md` "Unreleased" holds an **interface** change (`lib_signal/PI` conditional
integration), so the next tag is a minor bump. The other changes are firmware fixes (wrap-safe
deadline monitor, HardFault output gate, `configASSERT` on), mask checks and the CI split.

1. `buildtool check` on the licensed machine (all non-PIL cases), `buildtool firmware`, and
   `buildtool pil` on one board.
2. CHANGELOG `## v0.3.0 (date)`, tag `v0.3.0`, push the tag.

Exit: `toolkit new` from a clean clone picks `v0.3.0` (newest tag, Q3) and
`toolkit build NoFirmware true` passes.

## M3. v1 measured on the bench (v0.4.0)

The v0.1.0 / v0.2.0 releases ship with open bench items (CHANGELOG) and provisional limits
(section 6). M3 closes them, so that every number the validation enforces has been measured.

### M3.1 Wired input bench (PWMI / CNT / ENC)

- Re-wire the jumpers (GP15 -> GP3 / GP6 / GP7, GP13 -> GP4, GP14 -> GP5). Check contact with
  `g` before the run: the first run failed because the inputs never toggled.
- `manager_scenario('bench')`, tag `RP2040Bench`: CNT delta = 1000 x period +-1, PWMI duty and
  frequency, ENC +4N / 0 / reversals, first delta 0, the over-limit PWMI disables itself
  (`_ok` false) and the model tasks are not disturbed.
- Measure the limits and replace the provisional values in `tk.boards` / `tk.kinds` and in
  section 6: CNT / ENC `max_freq` (now 1 MHz), and the PWMI budget (now 40 000 edges/s) at the
  point where fast-task jitter exceeds 100 us.

Exit: the `RP2040Bench` tag passes. Section 6 and the CHANGELOG say "measured" with the
date, board and clock.

### M3.2 Output and timing bench (open since v0.1.0 / S5)

- Fault-to-safe delay on GP14 / GP15 / the LED with a logic analyser, for an overrun, a core1 hang
  and a HardFault. Limits: deadline + 1.5 ms, and `watchdog_ms` + boot time for the hang.
- Two AIN channels at known, distinct voltages read correctly while the fast task preempts the
  slow one between reads.
- A TON in a 100 ms task against the board clock (analyser).
- An `rp2040_zero` build with the status light (green / red / blue by eye).
- Boot on a charger with no USB host. Outputs with external pulls held safe through reset.

Exit: the measured values are recorded in section 5 Phase 4. The `RP2040` tag asserts the jitter and
fault-delay limits. The CHANGELOG has no "open: bench" line left.

### M3.3 Firmware hardening

- **Stack size from the code**: the model task stacks are a fixed 1024 words (Phase 4). Build
  with `-fstack-usage`, sum the deepest call chain of each `step<i>` + `io_read/write_<task>`
  + FreeRTOS frame + margin, generate the stack sizes from that, and fail `build` when a chain
  cannot be bounded (recursion or function pointers). Keep the `stack low` latch. This is the
  mitigation in section 9, which was never implemented.
- **Hang before the scheduler**: `io_init` once hung with the board off USB and the watchdog not yet
  armed (Phase 5). Arm the watchdog before `io_init` with a long timeout (e.g. 8 s), and give it
  `watchdog_ms` after the boot grace. Test (`Firmware` + board): a build with an injected hang in
  `io_init` resets and reports `reset=watchdog`. The board can then be reflashed without
  BOOTSEL.
- **`toolkit update` with the firmware build**: one `Firmware`-tagged scenario A -> B with a
  full `build` (today only `NoFirmware true` is tested).

Exit: `buildtool firmware` covers all three. A project whose fast step needs a larger stack builds
with a larger stack, with no edit by hand.

## M4. ESP8266 target: build and flash (v0.5.0)

The board is a placeholder today: interfaces, models and the wrapper work, while `io assign` /
`build` / `flash` raise `toolkit:notImplemented` (Phase 7). The toolchain and SDK already work for
PIL (`pil/esp8266`, CLAUDE.md).

1. Pin table `esp8266` in `tk.boards` for DI / DO / AIN / PWMO only (the M1 kinds). Exclude
   GPIO6..11 (flash) and GPIO1 / 3 (UART0 console). GPIO16 is DI / DO only (RTC, no interrupt,
   no PWM). AIN is TOUT, 10 bit, 0..1 V. PWMO is the SDK software PWM (one frequency for all
   channels: a validation rule).
2. Templates `manager/templates/esp8266/`: `main.c`, `io_map.c`, `FreeRTOSConfig` deltas and the
   IDF `CMakeLists.txt`. Use the same task design as RP2040, on a single core: the services (monitor,
   diagnostics) run at the lowest priority instead of on core1. Re-measure the timing budget
   (section 4), because there is no second core to absorb the USB/UART work.
3. `tk.build` / `tk.flash` per target. Flash uses `esptool` from the `work/esp8266_py` venv, and the
   pyserial reset path (opening the CH340 port from MATLAB does not reset the board). The
   build id is read back over UART0.
4. PWMI / CNT / ENC on ESP8266: GPIO interrupts only, with no PIO. Leave them out of M4 unless a
   project needs them. They are rejected by name.

Exit: the section 1 walkthrough with `Board esp8266` builds, flashes, blinks and shows `fault=none`.
The fault-to-safe delay is measured. The `Firmware` tag links the ESP8266 image without a board.

## L. Library additions (gap report, still open)

Taken from `docs/Toolkit-Library-and-Artefact-Gap-Report.md`. Gap report items that are
already done: SignalQualifier, the consumer example, the interface catalogue, the requirements
index, CI, the licence / release and the `DEG2RAD` precision. Each addition gets a requirement ID
in `docs/requirements.md`, an independent oracle and MIL / SIL / PIL cases, following the CLAUDE.md
library rules. Do them in this order unless a project asks for a different one:

| # | Addition | Exit test |
|---|----------|-----------|
| L1 | Physical CAN encode / decode (`raw x factor + offset`, stated encode rounding and out-of-range rule) on top of `CanSignalPack/Unpack` | raw 100, factor 0.5, offset -40 decodes to 10 and encodes back to 100; signed Motorola and CAN FD cases |
| L2 | `PI` tracking / bumpless transfer (opt-in track input = applied command) | after a nonzero manual hold, re-entering auto changes the output by <= 1 LSB in the first step |
| L3 | Block performance report from PIL: code size, RAM, exec time per call per kernel, with board / clock / flags | table in README, regenerated by one script; the timing excludes host communication |
| L4 | One named E2E profile (protect / check pair) | byte-exact frames against reference vectors; bad CRC, wrong Data ID, repeat, gap, wrap |
| L5 | Shared prelookup + tunable maps (+ A2L tied to the ELF) | two maps on one axis agree at every breakpoint and its neighbours; A2L symbol address matches the linked ELF |
| L6 | `DivideChecked` (value + valid) | zero denominator gives valid = false and a defined value |
| L7 | Timer MC/DC: instances that drive the PT input across 0 / below ET / above ET in every mode | `testTimerCoverage` floors raised (now 48 / 38 / 14 %) |

Decisions to make before starting: L4 needs the AUTOSAR release, the profile and the Data ID mode.
L5 needs to know whether online calibration is a real requirement (if not, drop the A2L part).

## v2. Buses, devices, streams

The design sketch is in section 7. Start it when the first project needs an I2C / SPI / UART device,
not before. Decide Q7 (one task per bus, or one task per device) and Q8 (USB as a stream) at that
point. The first driver is the one that project needs, plus `stream`.

---

## Deferred until a user hits them

- `Discard true` on mutating commands (`tk.refuse_unsaved` refuses today).
- A consumer path set without the toolkit's `tests/` / `examples/` (section 9 risk: name clashes).
  The creation-time `exist` check covers it until a clash is reported.
- `clk_sys_hz` read from the pinned SDK headers (`tk.boards` hardcodes 125 MHz). `io_map.c`
  already refuses to compile on a mismatch.
- Full Pico SDK symbol list for the generated-name clash check (`tk.wiring`).
- App Designer front-end (Q1) and AUTOSAR components (Q2).
- Open questions Q4, Q6, Q9-Q12 (section 10) stay on their defaults until a project needs
  otherwise.
