/* {{header}}
 *
 * Interfaces <-> pins of board {{board}} (project.json "assign"). A task reads only the input
 * interfaces it owns and writes only the outputs its modules produce.
{{summary}} */
#include "pico/stdlib.h"
#include "hardware/adc.h"
#include "hardware/pwm.h"
#include "hardware/clocks.h"
#include "FreeRTOS.h"
#include "task.h"
#include "io_map.h"
#include "io_math.h"
#include "{{wrapper}}.h"

#if SYS_CLK_HZ != IO_CLK_SYS_HZ
#error "the SDK's clk_sys differs from the clock the pin rules assumed (toolkit board table)"
#endif

uint16_t io_adc_read(unsigned ch)
{
    taskENTER_CRITICAL();
    adc_select_input(ch);
    uint16_t v = adc_read();
    taskEXIT_CRITICAL();
    return v;
}

bool io_init(void)
{
{{init}}
    return clock_get_hz(clk_sys) == IO_CLK_SYS_HZ;
}

void io_safe(void)
{
{{safe}}
}
{{tasks}}
