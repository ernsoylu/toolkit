<!-- {{header}} -->
# Target RP2040 (board {{board}})

`toolkit build` generates the firmware of `{{name}}` here: `CMakeLists.txt` (Pico SDK + FreeRTOS),
`FreeRTOSConfig.h`, `main.c` (tasks, fault handling) and `io_map.c` / `io_map.h` (interfaces <->
pins of the board). Generated files: never edit them by hand.

Outputs and their states (`init` from `io_init` until the first run, `safe` on a fault). During
reset and boot, until `io_init`, the pins are not driven by the firmware: an output that must stay
safe through reset needs an external pull resistor that gives its safe level.

| Interface | Kind | Pin | Init | Safe |
|-----------|------|-----|------|------|
{{outputs}}
