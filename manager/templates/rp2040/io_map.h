/* {{header}} */
#ifndef IO_MAP_H
#define IO_MAP_H
#include <stdbool.h>
#include <stdint.h>

#define IO_CLK_SYS_HZ {{clk}}u     /* clk_sys the pin rules assumed (PWM dividers) */

bool io_init(void);                 /* outputs at init; false: clk_sys is not IO_CLK_SYS_HZ */
void io_safe(void);                 /* every output to its safe state (core1 / fault handlers) */
uint16_t io_adc_read(unsigned ch);  /* channel select + conversion in one critical section */
void io_print(void);                /* diagnostics 'i': one line, every interface value */
void io_core1_init(void);           /* core1 (monitor task): PWMI edge interrupts on */
const char *io_core1_tick(void);    /* core1, every 1 ms: PWMI rate windows; name of a PWMI over its limit beyond timeout (fault) or NULL */
{{decls}}
#endif
