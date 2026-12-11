# Third-party notices

Files in this repository that come from other parties, and external software the PIL
targets build against. The toolkit's own licence is in `LICENSE.md` (PolyForm Noncommercial 1.0.0); the items below keep their own terms.

| Item | Where | Origin | Licence / terms |
|------|-------|--------|-----------------|
| `pico_sdk_import.cmake` | `pil/rp2040/` | Copy of `external/pico_sdk_import.cmake` from the Raspberry Pi Pico SDK 2.1.1 (Raspberry Pi (Trading) Ltd) | BSD 3-Clause, notice kept in the file header |
| `tk_enc` PIO program | `manager/templates/rp2040/counters.pio`, `io_map.c` (copied into generated projects) | Adapted from `pio/quadrature_encoder/quadrature_encoder.pio` of pico-examples (Raspberry Pi (Trading) Ltd) | BSD 3-Clause, notice kept in the source comment |
| `RP2040.pdf` | `docs/` | RP2040 datasheet, Raspberry Pi Ltd, unmodified copy | Raspberry Pi Ltd's terms stated in the document. Check them before redistribution. |
| `esp8266-technical_reference_en.pdf` | `docs/` | ESP8266 Technical Reference, Espressif Systems, unmodified copy | Espressif's terms stated in the document. Check them before redistribution. |

Not in the repository (installed separately, see README "PIL"):

| Software | Version used | Licence |
|----------|--------------|---------|
| Raspberry Pi Pico SDK | 2.1.1 | BSD 3-Clause |
| FreeRTOS kernel (Raspberry Pi fork, RP2040 SMP port; project manager firmware) | `raspberrypi/FreeRTOS-Kernel` 4f7299d | MIT |
| picotool (built by the Pico SDK for the UF2 step) | 2.x | BSD 3-Clause |
| xPack GNU Arm Embedded GCC (PlatformIO `toolchain-gccarmnoneeabi`) | 12.3.1 20230626 | GPL-3.0 with GCC Runtime Library Exception |
| ESP8266_RTOS_SDK | v3.4 | Apache-2.0 (components carry their own notices) |
| xtensa-lx106-elf GCC (crosstool-NG esp-2020r3) | 8.4.0 | GPL-3.0 with GCC Runtime Library Exception |

The PIL applications and the project manager's firmware link the SDK runtimes (the firmware
also FreeRTOS) into the image flashed to the board. Generated
code and test models link no third-party code.
