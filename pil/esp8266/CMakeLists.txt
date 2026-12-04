# ESP8266 platform for the Embedded Coder PIL target (ESP8266_RTOS_SDK v3.4, IDF build system).
# Builds rtio_echo (bring-up firmware). setup_esp8266_pil.m reuses its link line for the PIL
# application with every component library except main (rtio_echo.c): the PIL main replaces it.
cmake_minimum_required(VERSION 3.5)
include($ENV{IDF_PATH}/tools/cmake/project.cmake)
project(rtio_echo)
