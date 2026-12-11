/* {{header}} */
#ifndef IO_MAP_H
#define IO_MAP_H
#include <stdbool.h>
#include <stdint.h>

#define IO_CLK_SYS_HZ {{clk}}u     /* clk_sys the pin rules assumed (PWM dividers) */

bool io_init(void);                 /* outputs at init; false: clk_sys is not IO_CLK_SYS_HZ */
void io_safe(void);                 /* every output to its safe state (core1 / fault handlers) */
uint16_t io_adc_read(unsigned ch);  /* channel select + conversion in one critical section */
{{decls}}
#endif
