# rtiostream over UART0 + app_main that runs the PIL main(). MATLAB_RTIOSTREAM_INCLUDE: folder
# of MATLAB's rtiostream.h (setup_esp8266_pil passes it).
idf_component_register(SRCS "rtiostream_esp8266.c"
                       INCLUDE_DIRS "$ENV{MATLAB_RTIOSTREAM_INCLUDE}"
                       REQUIRES esp8266 freertos)
# SDK v3.4 bug: components/pthread forces "-u pthread_include_pthread_cond_impl", but the symbol in
# pthread_cond_var.c is pthread_include_pthread_cond_var_impl (libstdc++ needs pthread_cond_*)
target_link_libraries(${COMPONENT_LIB} INTERFACE "-u pthread_include_pthread_cond_var_impl")
