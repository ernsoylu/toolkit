/* {{header}}
 * Integer conversions of io_map.c (plain C, no SDK: tests/toolkit_manager_test.m compiles this
 * file on the host and checks it).
 */
#ifndef IO_MATH_H
#define IO_MATH_H
#include <stdint.h>

/* PWMO: duty (PctScal0p01_u16, 10000 = 100 %) -> compare level of a slice with `top` = wrap + 1
 * counts; above 100 % clamps (never wraps to 0). 10000 * 65535 < 2^32. */
static inline uint16_t io_pwm_level(uint16_t duty, uint32_t top)
{
    uint32_t d = duty > 10000u ? 10000u : duty;
    return (uint16_t)(d * top / 10000u);
}

/* AIN: ADC counts -> pin voltage in 0.1 mV steps (mUScal0p1_u16), rounded;
 * 4095 * 6553 * 10 < 2^32 */
static inline uint16_t io_ain_mv10(uint32_t counts, uint32_t vref_mv, uint32_t full)
{
    return (uint16_t)((counts * vref_mv * 10u + full / 2u) / full);
}
#endif
