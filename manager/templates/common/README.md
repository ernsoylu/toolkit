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

Tests: put them in `tests/` and run `buildtool check`.
