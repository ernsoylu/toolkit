# {{name}}

Embedded project built with the [toolkit](https://github.com/ernsoylu/toolkit) project manager.
Board `{{board}}`, tasks: {{tasks}}.

- `project.json`: board, tasks, modules, interfaces, pin assignments, connections, toolkit version.
  Change it with the `toolkit` commands, not by hand.
- `modules/<module>/<module>.slx`: your logic, one model per module (created by `toolkit module add`).
- `sldd/{{name}}.sldd`: your data dictionary (types, enums, calibration parameters); it references
  the toolkit dictionaries and `sldd/{{name}}_gen.sldd`.
- Generated, never edit by hand (`toolkit generate` rewrites them): `sldd/{{name}}_gen.sldd`,
  `wrapper/`, `target/`.
- `toolkit/`: the toolkit, a git submodule pinned to one commit and a referenced project.
  After cloning this project: `git submodule update --init`.


Work with the `toolkit` commands (`help toolkit`): `toolkit module add`, `toolkit io add`,
`toolkit connect`, `toolkit generate` (simulate the wrapper before choosing pins), `toolkit io assign`,
`toolkit build`, `toolkit flash`, `toolkit update` (moves the toolkit submodule to a new release and
checks the project with it; commit first). In every module, set `TaskRate = Ts_<module>` on the toolkit's
signal and timer blocks: `generate` rejects a module that runs at another rate than its task.

Outputs: on a fault (missed deadline, stack, HardFault, clock) the firmware puts every output to its
`safe` value until reset; `target/rp2040/README.md` lists each output's init and safe state. During
reset and boot the pins are not driven: an output that must stay safe then needs an external pull
resistor.

Tests: put them in `tests/` and run `buildtool check`.

Licences: the toolkit is PolyForm Noncommercial 1.0.0 (`toolkit/LICENSE.md`: commercial use needs a
separate licence); the firmware links FreeRTOS (MIT) and the Raspberry Pi Pico SDK (BSD 3-Clause).
