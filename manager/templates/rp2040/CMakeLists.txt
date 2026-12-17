# {{header}}
# Firmware of {{name}}: toolkit build configures this in work/fw/build with PICO_SDK_PATH,
# PICO_TOOLCHAIN_PATH, FREERTOS_KERNEL_PATH, PICOTOOL_FETCH_FROM_GIT_PATH and TK_BUILD_ID.
cmake_minimum_required(VERSION 3.13)
set(PICO_BOARD {{pico_board}})
{{boot2}}
include(${CMAKE_CURRENT_LIST_DIR}/../../toolkit/pil/rp2040/pico_sdk_import.cmake)
set(FREERTOS_CONFIG_FILE_DIRECTORY ${CMAKE_CURRENT_LIST_DIR})
include(${FREERTOS_KERNEL_PATH}/portable/ThirdParty/GCC/RP2040/FreeRTOS_Kernel_import.cmake)
project({{name}} C CXX ASM)
set(CMAKE_C_STANDARD 11)
pico_sdk_init()

# generated model code (packNGo of the wrapper, rt_main.c removed)
set(TK_SRC ${CMAKE_CURRENT_LIST_DIR}/../../work/codegen_src)
file(GLOB TK_GEN CONFIGURE_DEPENDS ${TK_SRC}/*.c)
add_executable({{name}} main.c io_map.c ${TK_GEN})
target_include_directories({{name}} PRIVATE ${CMAKE_CURRENT_LIST_DIR} ${TK_SRC})
target_link_libraries({{name}} pico_stdlib hardware_adc hardware_pwm hardware_pio hardware_clocks
    hardware_watchdog FreeRTOS-Kernel-Static)
if (NOT DEFINED TK_BUILD_ID)
    set(TK_BUILD_ID none)
endif ()
target_compile_definitions({{name}} PRIVATE PICO_RUNTIME_SKIP_INIT_DEFAULT_ALARM_POOL=1 TK_BUILD_ID="${TK_BUILD_ID}")
pico_enable_stdio_usb({{name}} 1)
pico_enable_stdio_uart({{name}} 0)
pico_add_extra_outputs({{name}})
