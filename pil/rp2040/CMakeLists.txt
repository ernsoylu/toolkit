# RP2040 platform for the Embedded Coder PIL target (see pil/rp2040/README.md).
# Builds rtio_echo (bring-up firmware). setup_rp2040_pil.m archives every object of it
# except rtio_echo.c into libpico_pil.a and reuses its link flags for the PIL application.
cmake_minimum_required(VERSION 3.13)
include(pico_sdk_import.cmake)
project(rp2040_pil C CXX ASM)
set(CMAKE_C_STANDARD 11)
pico_sdk_init()

add_executable(rtio_echo rtio_echo.c rtiostream_pico_usb.c)
target_include_directories(rtio_echo PRIVATE ${MATLAB_RTIOSTREAM_INCLUDE})
target_link_libraries(rtio_echo pico_stdlib)
pico_enable_stdio_usb(rtio_echo 1)
pico_enable_stdio_uart(rtio_echo 0)
target_compile_definitions(rtio_echo PRIVATE PICO_STDIO_USB_TASK_INTERVAL_US=100)
pico_add_extra_outputs(rtio_echo)
