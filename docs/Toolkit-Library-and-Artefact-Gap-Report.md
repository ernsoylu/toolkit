# Toolkit library and artefact gap report

**Repository** `ernsoylu/toolkit` · **Reviewed** 5 December 2026 · **Revision** [`487075244b03` on main][commit]

The toolkit already has 69 public Simulink blocks, and every one appears in a committed test model. The first maintenance priority is to resolve a timer preset discrepancy that can affect the tick at which a consumer expects an output to switch. The first addition I would build is a **signal freshness and quality subsystem**. It would let a controller distinguish a sensor that keeps reporting the same valid value from a sensor that has stopped reporting. Existing blocks cover much of the calculation, but leave that decision to each application. [Timer contract][timer-contract] · [Watchdog implementation][watchdog] · [Signal and quality types][enums]

## What is already there

I inspected the pinned Git tree, MATLAB builders and oracles, the XML inside the saved models, the dictionaries, the Test Manager file and the MATLAB Project membership records. All 21 model, dictionary and Test Manager archives passed an archive integrity check. MATLAB R2025b and the two PIL boards were unavailable for this review. The test counts below describe committed cases. Execution times in the repository are the maintainer’s measurements. [Source tree][root] · [Test definitions][test-defs] · [Board results][board-results]

| Public library | Blocks | Direct block instances in the corresponding test model | Existing capability |
|---|---:|---:|---|
| Logic | 12 | 27 | Edges, latch, fault and event counters, hysteresis, sample-and-hold, voting and median |
| Timers | 9 | 34 | On/off delays, pulses, retentive timing, debounce, minimum on/off time and watchdog |
| Bits | 13 | 44 | Packing, fields, byte swap, rotation, bit counting and sticky flags |
| CAN | 6 | 18 | Intel/Motorola signal packing, two CRC blocks and transmit/receive alive-counter primitives |
| Math | 19 | 22 | Integer trig and angle conversion, square root and reciprocal square root, logs and exponentials |
| Signal | 10 | 30 | PT1, rate limiting, moving average, 1-D/2-D maps, scaling, plausibility checks, PI and limited integration |
| **Total** | **69** | **175** | The internal timer-core library is excluded. Bits and CAN share one test model. |

The counts come from the top-level subsystems in the six public libraries and the direct library references in the five saved test models. The dictionaries contain **873 numeric aliases, 20 exported constants and five enums**. The DataTypes model exercises 36 distinct numeric scalings and 13 mixed-type arithmetic cases. Test Manager contains seven suites with **14 model-in-the-loop/software-in-the-loop (MIL/SIL) cases and five processor-in-the-loop (PIL) cases**. The five PIL cases can each be run on RP2040 or ESP8266. [Library models][lib-tree] · [Saved tests][tests-tree] · [Dictionaries][dict-tree] · [Type test builder][type-cases]

## Findings in the reviewed revision

### 1. Timer presets can round to a tick earlier than documented

For a 10 ms task, the README specifies expiry after `ceil(PT / TaskRate)` ticks. The mask first rounds the requested preset to whole **storage** ticks, then rounds up to a **task** tick. The test builder makes the same initial rounding before calling its oracle. Replaying those formulas gives the following results. [Timing contract][timer-contract] · [Mask calculation][timer-mask] · [Oracle input preparation][timer-test]

| Requested preset | First task tick at or after the request | Expiry printed by the mask warning | Threshold passed to the oracle |
|---:|---:|---:|---:|
| 4 ms | 10 ms | 0 ms | 0 ticks |
| 14 ms | 20 ms | 10 ms | 1 tick |

The stored constant uses the selected time type. Verify the actual `TON.Q` transition in MIL and SIL, including the first sample. If the documented ceiling rule is the intended behaviour, calculate the effective preset from the original parameter and use it for the block and its warning. Derive the expected expiry independently from physical time. Cover literal and `Simulink.Parameter` presets, `PT_off`, exact multiples and the largest representable preset. A runtime preset port already supplies a quantised value and has its own input contract. [Preset wiring][timer-wiring]

There is a second boundary worth testing in the same change. `MinOnOff` increments elapsed time continuously during a long dwell. At 10 ms with a 16-bit time word, the 65,536th increment exceeds the stored range. The chart enables saturation, the library test configuration treats saturation as an error, and the current timer fixture lasts 800 samples. Add a dwell through that boundary, assert that elapsed time holds at 655.35 s, and check that the next permitted switch still occurs with diagnostics set to error. An explicit guard before the addition can implement the limit. [Stateflow arithmetic][timer-chart] · [Dwell logic][timer-dwell] · [Current fixture][timer-fixture]

### 2. A valid fixed-point gain is rejected

The Signal mask promises a bounded fractional approximation within a relative error of `1e-4`. Its continued-fraction search stops when the next full convergent exceeds either integer limit. For a PI with equal input/output slopes, `Ki = 0.006103` and `TaskRate = 0.01`, the desired gain per step is `0.00006103`. The search visits `0/1` and then rejects `1/16385`. The allowed fraction **`1/16384` has relative error 0.0000844871**, inside the stated tolerance. I verified the arithmetic independently using exact fractions. [PI gain limits][gain-limits] · [Fraction search][gain-search]

Consider the best admissible intermediate fraction at the boundary before rejecting the calibration. Add this example to the mask tests, alongside an exact fraction and a genuinely unrepresentable gain. Exercise both the PI and the limited integrator through their public masks. [Signal oracle and test cases][signal-test]

### 3. The project file list and the Git checkout differ

MATLAB Project still lists **`tests/toolkit_pil.mldatx`**, which is absent from Git. The five PIL cases are in `tests/toolkit_test.mldatx`. Conversely, three executable helpers in Git have no project file entry. A full clone can resolve them through the MATLAB path, while an export based on project membership can omit them. [Stale project entry][stale-project] · [Project metadata][project-meta] · [Actual test file][test-defs]

| Helper missing from project membership | What depends on it |
|---|---|
| `script/mab_attributes.m` | Logic and Signal model rebuilds. [Logic builder][logic-layout] · [Signal builder][signal-layout] |
| `tests/add_pil_case.m` | Library test builders that attach the PIL configuration and create the tagged case. [PIL case helper][pil-case] |
| `pil/rp2040/+rp2040pil/findBoard.m` | The documented RP2040 board-discovery command. [Board setup][pico-setup] |

Register the helpers, remove the obsolete project entry and open an exported copy in a clean MATLAB session. Rebuild Signal and enumerate the 19 tests from that copy. The two vendor PDFs also sit outside project membership. Decide whether the distributed package should contain them or link to their publishers. [MATLAB project integrity checks][mw-project] · [Documentation directory][docs-tree]

### 4. The saved DataTypes harness has drifted from its inputs and its documentation

The type-test builder enumerates the current dictionary and generates one output for the last literal of each enum. The saved model contains outputs for `OpMode`, `SigQual`, `FaultLevel` and `TimerMode`. The fifth enum, `AliveStatus`, is missing from that model. The Bits suite does exercise its status codes through `AliveCheck`. Regenerate DataTypes after the CAN builder updates the enum dictionary, and assert set equality between dictionary enum names and the model’s enum outputs. For exported C consumers, also compare every literal’s numeric value and storage type against a versioned interface manifest. [Enum generation][enum-builder] · [Saved type model][type-model] · [Enum dictionary][enum-dict] · [AliveCheck oracle][alive-oracle]

The README says that Arithmetic and DataTypes both use `warning` for overflow and saturation. The active DataTypes configuration and both saved MIL/SIL harness configurations instead have **overflow = `warning`, saturation = `none`**, exactly as its builder requests. The five library test models’ `ToolkitERT` configurations have both set to `error`. Publish the intended exceptions per model and check the active configuration and harness copies in the build. Supply a strict configuration for consumer models so they can adopt it without copying a test exception. [Documented settings][settings] · [DataTypes override][type-diagnostics]

### 5. Several supported configurations lack a committed test instance

| Capability | Evidence at the reviewed revision | Regression to add |
|---|---|---|
| CAN FD signal packing | All eight direct `CanSignalPack`/`CanSignalUnpack` instances use eight-byte frames. The field engine accepts up to 64 bytes. [CAN fixtures][can-fixture] · [Field limits][field-limits] | Exercise a 12-byte and a 64-byte payload in both byte orders, including the last legal bit and an out-of-range mask. For an unsigned Intel field starting at bit 500, length 12, writing `0xABC` into a 64-byte frame ending in `05 00` must produce `C5 AB` and preserve every other byte. Byte indices are zero-based. |
| Math method selection | `Exp2` and `ExpU32` are instantiated with the 12-step method. `Exp2U32` and `Exp` use the 20-step method. Each wrapper exposes both. [Method definitions][math-methods] · [Test instances][math-tests] | Instantiate the other four wrapper/method pairs and compare each to its oracle at zero, clamp boundaries and representative interior points. |
| Bit parity | The README describes coverage at every word length. The fixture and committed model contain `PA8` and `PA32`. [Coverage description][bits-doc] · [Parity instances][parity] | Add 16-bit parity with a walking one, all ones and alternating patterns. |
| Mask rejection | The suite exercises operating values extensively. There is no dedicated negative-configuration suite. For example, `Ln` evaluates `log(InputStep)` directly. [Test cases][test-defs] · [Ln mask][ln-mask] | Assert specific diagnostics for a zero/nonfinite log input step, repeated lookup breakpoints, an unsupported Signal word length and a CAN field extending past its frame. |
| Target arithmetic | The five PIL cases cover the block suites. Arithmetic and DataTypes have MIL/SIL cases only. [Test definitions][test-defs] | Add a compact PIL case with a 32-bit decimal multiply requiring a wide intermediate, negative division and representative exported types. Compare both boards against the same stored-integer expectations. |

## Library additions ranked by value

The ordering assumes a fixed-rate embedded controller using physical signals, calibration maps and CAN communication. The names are proposals. The freshness timer fits in Timers, the value selector and control blocks fit in Signal, and physical encoding fits in CAN. The repository already proposes a separate library for named E2E profiles. [CAN roadmap][can-e2e]

| Rank | Addition | Design and first acceptance case |
|---:|---|---|
| **1** | **Signal freshness and qualified-value selection** | Give freshness an explicit `newSample` input and a timeout in task ticks. A companion selector should emit value, `SigQual` and optionally age, with defined startup, last-valid hold, substitution and recovery. Feed repeated identical *fresh* temperatures, then stop updates, let the hold expire and recover on a good sample. This builds on `RangeCheck`, `GradientCheck`, `FaultCounter` and `SampleHold`. The existing `Watchdog` detects an unchanged value. [Signal checks][signal-blocks] · [Watchdog][watchdog] · [Quality enum][enums] |
| **2** | **Physical CAN signal encode/decode** | Preserve the raw pack/unpack interface and add a message descriptor or wrapper for `physical = raw × factor + offset`. Specify encode rounding and out-of-range behaviour. A raw value of 100 with factor 0.5 and offset −40 must decode to 10 and encode back to 100. Include signed Motorola and CAN FD examples. The current mask supports raw stored integers and explicitly omits DBC offsets. [CAN scaling contract][can-scaling] |
| **3** | **PI output tracking and bumpless transfer** | Add an opt-in tracking variant with the applied actuator command as an input. Define integrator behaviour during manual control, output limiting and re-enable. Hold a nonzero manual command, re-enter automatic control and bound the first-step output change to one output LSB under the stated test conditions. The current PI provides reset and integrator clamping. [PI contract][signal-blocks] · [Controller implementation][pi-core] |
| **4** | **One named end-to-end communication profile** | Implement a matched protect/check pair for one agreed AUTOSAR release, profile and Data ID mode. Define counter advancement on a transmit event, CRC coverage, receiver state and recovery. Verify byte-exact frames plus bad CRC, wrong Data ID, repeat, gap and wrap using independent reference vectors. The existing CRC and alive blocks are suitable building blocks. [CAN primitives][can-e2e] · [AUTOSAR Profile 1 specification, R24-11][autosar] |
| **5** | **Shared prelookup and calibration maps** | Expose a reusable segment index and fractional position for maps that share an axis. Keep linear search for small tables and benchmark a bounded binary search for larger ones. If online calibration is a consumer requirement, add a map variant with exported, typed calibration data. Existing map parameters are marked non-tunable in the MATLAB Function core. Compare two maps using the same axis over every breakpoint and its neighbours. [Lookup implementation][prelookup] · [Parameter configuration][tunable] |
| **6** | **Checked arithmetic and physical-unit interfaces** | A `DivideChecked` wrapper can return a value and validity for a zero denominator. Unit-bearing interface templates can distinguish volts, amps and temperatures even where their numeric aliases share a scaling. Test an illegal V + A connection and valid V × A → W and °C → K conversions. The existing arithmetic saturates on divide-by-zero and the README records that V + A compiles. [Arithmetic behaviour][arithmetic] · [Known unit limitations][known] · [Simulink unit checking][mw-units] |

For 32-bit Signal support, start with comparison-only operations such as range checking and hysteresis. Filters and PI need separate intermediate-width proofs and target measurements. The existing Math library already covers trig, roots, logs and exponentials. The next maths investment with a measurable return is a generated-code and performance check for the implementations already offered. [Signal limits][signal-limits] · [Math variants and costs][math-cost]

A small dictionary change also deserves an explicit decision. The exported `DEG2RAD` stores 0.01745, giving a relative error of about `1.89e-4` against π/180. That exceeds the documented `1e-4` target. A 16-bit value with a decimal-literal slope of `1e-6` can store 0.017453, reducing the error to `1.68e-5`. Record the present value as an exception or version the finer type and test affected conversions and generated headers. [Constant policy][constant-policy] · [Current constant][deg2rad] · [Dictionary entry][externs]

## Other artefacts to deliver

| Priority | Missing artefact | What completion looks like |
|---|---|---|
| **Before the next release** | **A repeatable build and CI entry point** | Add a `buildfile.m` with separate tasks to validate the checked-in snapshot and to regenerate derived files in a disposable checkout. Establish builder order, including CAN before DataTypes, and include Signal in the README rebuild recipe. Run the 14 host cases with `TOOLKIT_PIL_TARGET=None`, fail the job on failed or incomplete tests, and retain machine-readable results. Schedule the five tagged cases on each available board and record target, toolchain and SHA. The tree has no GitHub Actions workflow, and the Actions API returned zero runs at review time. Several builders delete the destination model before saving its replacement. [Build recipe][recipe] · [Example builder][rebuild] · [Actions][actions] · [MATLAB build tool][mw-build] |
| **Before the next release** | **Generated-C and Model Advisor evidence** | Build a fresh minimal consumer model for each strict integer family and audit its generated sources, reachable shared utilities and linked symbols. For `lib_math`, check for floating types/operations, `math.h`, libm calls, signed-shift helpers and 64-bit arithmetic under its stated contract. Use symbol-aware checks so filenames, comments and block names do not trigger spurious matches. Publish results with the build settings, Advisor check IDs and disposition of known incomplete/flagged checks. The repo currently describes a manual grep and specific Advisor findings. [Code rules][code-rules] · [Advisor notes][advisor] |
| **Before sharing a release** | **A versioned distribution and compatibility record** | Select a project licence, record third-party notices and document the provenance of the vendor PDFs and SDK import. Add release notes, a tag, a checksummed archive and a compatibility table covering MATLAB/toolboxes, model authoring including Stateflow, host C compiler, and per-board SDK/GCC. Test a fresh install by opening a consumer model that links to `toolkit.sldd`. The repository has no root licence or changelog, and GitHub returned no tags or published releases at review time. [Repository root][root] · [Releases][releases] · [SDK import notice][sdk-notice] · [Prerequisites][prereqs] |
| **With the first new subsystem** | **A consumer example and public interface catalogue** | Add a compact model that receives a temperature, qualifies it, selects a substitute and feeds a PI with output limiting. Include a saved input trace and expected outputs for startup, a steady valid signal, loss and recovery. Publish block paths, units/types, rates, reset semantics, saturation/domain policy and test IDs. Show how a C caller holds state for two independent controller instances if reusable generated functions are offered. The current reference configuration uses a non-reusable interface. [Code-generation configuration][settings] · [Library catalogue][lib-tree] |
| **As target use grows** | **A reproducible PIL setup and block-level performance report** | Fingerprint the SDK, compiler, configuration and interface sources before reusing a board build. Both setup scripts use the presence of `rtio_echo.elf` as a reuse condition. Record code size, constant data, state RAM and measured execution time per call for selected kernels. Keep the board/clock/compiler flags and input dimensions with each result. Current PIL timings include build, flash and host communications. [RP2040 cache condition][rp-cache] · [ESP8266 cache condition][esp-cache] · [Measured suite times][board-results] |
| **For projects needing traceability** | **A requirements and coverage index** | Start with stable IDs for timer expiry, signal validity and exceptional arithmetic. Map each to a block, oracle, test case and result. All 19 saved cases have `HasRequirementLinks=false` and case-level `RecordCoverage=false`. Introduce structural coverage for a chosen critical subsystem when the tooling is available, and publish what was measured. [Test Manager file][test-defs] |

For an ECU that needs online calibration, a further deliverable would be a small calibration dictionary and an **ASAP2/A2L file tied to the reference ELF**. Start with one tunable map and verify its symbol address, storage type, unit, conversion and dimensions after linking. The timer fixture already demonstrates an exported parameter, while the current Signal map cores use non-tunable parameters. [Tunable timer parameter][timer-cal] · [Signal core parameters][tunable] · [ASAM measurement and calibration format][asam]

## Suggested delivery order

1. **Correct the current baseline.** Resolve preset rounding, add the long-dwell and fractional-gain regressions, reconcile project membership, and refresh the enum and configuration checks. The exit test is a clean project export that can rebuild Signal and run the host suite with the new boundary cases.
2. **Make the first release reproducible.** Add the CAN FD and mask-variant cases, build the strict integer consumer, and publish the test results and generated-code findings against a tag.
3. **Deliver one complete application example.** Implement freshness and qualified substitution, put them in the temperature-control example, then use that model to decide whether physical CAN scaling or PI tracking is the next consumer need.

[timer-cal]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/tests/build_timers_test.m#L58-L66
[asam]: https://www.asam.net/standards/detail/mcd-2-mc/
[constant-policy]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L130-L135
[deg2rad]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L139-L148
[externs]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/sldd/externs.sldd
[commit]: https://github.com/ernsoylu/toolkit/commit/487075244b0324f5350a97cc50609fa135e6d366
[root]: https://github.com/ernsoylu/toolkit/tree/487075244b0324f5350a97cc50609fa135e6d366
[timer-contract]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L354-L362
[watchdog]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/script/build_lib_timers.m#L59-L70
[enums]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L163-L175
[test-defs]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/tests/toolkit_test.mldatx
[board-results]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L775-L815
[lib-tree]: https://github.com/ernsoylu/toolkit/tree/487075244b0324f5350a97cc50609fa135e6d366/lib
[tests-tree]: https://github.com/ernsoylu/toolkit/tree/487075244b0324f5350a97cc50609fa135e6d366/tests
[dict-tree]: https://github.com/ernsoylu/toolkit/tree/487075244b0324f5350a97cc50609fa135e6d366/sldd
[type-cases]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/tests/build_types_test.m#L15-L42
[timer-mask]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/lib/timer_mask_init.m#L78-L86
[timer-test]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/tests/build_timers_test.m#L109-L117
[timer-wiring]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/lib/timer_mask_init.m#L13-L45
[timer-chart]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/script/build_lib_timers.m#L123-L135
[timer-dwell]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/script/build_lib_timers.m#L299-L304
[timer-fixture]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/tests/build_timers_test.m#L7-L18
[gain-limits]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/lib/signal_mask_init.m#L71-L85
[gain-search]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/lib/signal_mask_init.m#L147-L158
[signal-test]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/tests/build_signal_test.m#L32-L68
[stale-project]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/resources/project/hLMKfvmMZYFbdoE4Xco7ryXas6s/n5tjqckN2cWB_wsHRM-XIXVnY7Up.xml#L2
[project-meta]: https://github.com/ernsoylu/toolkit/tree/487075244b0324f5350a97cc50609fa135e6d366/resources/project
[logic-layout]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/script/build_lib_logic.m#L307-L312
[signal-layout]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/script/build_lib_signal.m#L218-L225
[pil-case]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/tests/add_pil_case.m#L1-L25
[pico-setup]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L762-L773
[mw-project]: https://www.mathworks.com/help/matlab/ref/matlab.project.project.runchecks.html
[docs-tree]: https://github.com/ernsoylu/toolkit/tree/487075244b0324f5350a97cc50609fa135e6d366/docs
[enum-builder]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/tests/build_types_test.m#L129-L137
[type-model]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/tests/toolkit_types_test.slx
[enum-dict]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/sldd/enums.sldd
[alive-oracle]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/tests/build_bits_test.m#L241-L253
[settings]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L658-L684
[type-diagnostics]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/tests/build_types_test.m#L53-L58
[can-fixture]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/tests/build_bits_test.m#L59-L66
[field-limits]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/lib/field_mask_init.m#L14-L26
[math-methods]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/script/build_lib_math.m#L134-L185
[math-tests]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/tests/build_math_test.m#L61-L68
[bits-doc]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L702-L709
[parity]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/tests/build_bits_test.m#L81-L88
[ln-mask]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/script/build_lib_math.m#L149-L159
[signal-blocks]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L638-L654
[can-scaling]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L415-L426
[pi-core]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/script/build_lib_signal.m#L525-L569
[can-e2e]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L437-L454
[autosar]: https://www.autosar.org/fileadmin/standards/R24-11/CP/AUTOSAR_CP_SWS_E2ELibrary.pdf#page=87
[prelookup]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/script/build_lib_signal.m#L373-L401
[tunable]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/script/build_lib_signal.m#L298-L308
[arithmetic]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L184-L198
[known]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L833-L846
[mw-units]: https://www.mathworks.com/help/simulink/ug/unit-consistency-checking-and-propagation.html
[signal-limits]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L618-L635
[math-cost]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L568-L595
[recipe]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L717-L730
[rebuild]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/script/build_lib_signal.m#L17-L22
[actions]: https://github.com/ernsoylu/toolkit/actions
[mw-build]: https://www.mathworks.com/help/matlab/ref/buildtool.html
[code-rules]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/CLAUDE.md#L200-L212
[advisor]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/CLAUDE.md#L234-L244
[releases]: https://github.com/ernsoylu/toolkit/releases
[sdk-notice]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/pil/rp2040/pico_sdk_import.cmake#L6-L24
[prereqs]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/README.md#L3-L8
[rp-cache]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/pil/rp2040/setup_rp2040_pil.m#L10-L23
[esp-cache]: https://github.com/ernsoylu/toolkit/blob/487075244b0324f5350a97cc50609fa135e6d366/pil/esp8266/setup_esp8266_pil.m#L11-L31
