/* {{header}}
 * Integer conversions and input logic of io_map.c, deadline check of main.c (plain C, no SDK: tests/toolkit_manager_test.m
 * compiles this file on the host and checks it).
 */
#ifndef IO_MATH_H
#define IO_MATH_H
#include <stdbool.h>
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

/* CNT: raw counter of the tk_cnt PIO program (counts every edge down from 0; X even = pin high)
 * -> pulses since the previous read. mode 0: every edge, 1: low -> high, 2: high -> low (after
 * `invert`). A step v -> v - 1 is low -> high when v is odd. Exact below 2^32 edges per read. */
static inline uint32_t io_cnt_pulses(uint32_t prev, uint32_t now, unsigned mode)
{
    uint32_t n = prev - now;
    uint32_t up = (n >> 1) + (n & prev & 1u);
    return mode == 0u ? n : mode == 1u ? up : n - up;
}

/* ENC: raw counter of the tk_enc PIO program (A leading B counts down) -> counts since the
 * previous read, positive = A leads B; `swap` reverses. Exact below 2^31 counts per read. */
static inline int32_t io_enc_counts(uint32_t prev, uint32_t now, bool swap)
{
    return (int32_t)(swap ? now - prev : prev - now);
}

/* PWMI: edge timestamps (us, 64-bit: no wrap) -> period / high time, with an edge-rate guard.
 * The interrupt (core1) calls io_pwmi_edge per edge, the core1 monitor io_pwmi_tick every 1 ms
 * (both with interrupts off on core1); the owner task copies `pub` and calls io_pwmi_value. */
#define IO_PWMI_RETRY_US 100000u        /* a blocked input is retried after 100 ms */
typedef struct {
    uint64_t t_edge;                    /* last edge */
    uint32_t period_us, high_us;        /* last complete period; 0: none since start / gap / block */
    uint8_t blocked;                    /* over the rate limit: interrupt off */
} io_pwmi_pub_t;

typedef struct {
    uint32_t timeout_us;
    uint16_t limit;                     /* edges per 1 ms window (above: blocked) */
    uint16_t win;                       /* edges in the current window */
    uint64_t rise, fall, blocked_at, over_since;
    uint8_t have_rise, have_fall, over, retried;
    io_pwmi_pub_t pub;
} io_pwmi_t;

/* one edge at t, rising after `invert`. 0: counted, 1: over the limit (caller disables the
 * interrupt), 2: over the limit again `timeout` or later after it first went over (a fault) */
static inline int io_pwmi_edge(io_pwmi_t *s, uint64_t t, bool rising)
{
    if (++s->win > s->limit) {
        s->pub.blocked = 1u; s->pub.period_us = 0u;
        s->have_rise = s->have_fall = 0u;
        s->blocked_at = t;
        if (!s->over) { s->over = 1u; s->over_since = t; }
        return t - s->over_since >= s->timeout_us ? 2 : 1;
    }
    if (rising) {
        if (s->have_rise && s->have_fall && s->fall >= s->rise && t - s->rise <= s->timeout_us) {
            s->pub.period_us = (uint32_t)(t - s->rise);
            s->pub.high_us = (uint32_t)(s->fall - s->rise);
        } else {
            s->pub.period_us = 0u;      /* first rise, a gap above timeout or a lost falling edge */
        }
        s->rise = t; s->have_rise = 1u;
    } else {
        s->fall = t; s->have_fall = 1u;
    }
    s->pub.t_edge = t;
    return 0;
}

/* every 1 ms: new rate window; true when a blocked input is retried (caller re-enables its
 * interrupt). An input that stays below its limit for one window after a retry is no longer over. */
static inline bool io_pwmi_tick(io_pwmi_t *s, uint64_t now)
{
    s->win = 0u;
    if (s->pub.blocked) {
        if (now - s->blocked_at < IO_PWMI_RETRY_US) return false;
        s->pub.blocked = 0u; s->retried = 1u;
        return true;
    }
    if (s->retried) { s->retried = 0u; s->over = 0u; }
    return false;
}

/* duty (PctScal0p01_u16) and frequency (FreqScal0p1_u32) at `now`, rounded; returns _ok. Not ok
 * (blocked, no complete period, no edge for longer than timeout): freq 0, duty 0 / 100 % by the
 * pin level (after `invert`). */
static inline bool io_pwmi_value(const io_pwmi_pub_t *p, uint64_t now, uint32_t timeout_us, bool level,
                                 uint16_t *duty, uint32_t *freq10)
{
    bool ok = !p->blocked && p->period_us != 0u && now - p->t_edge <= timeout_us;
    if (!ok) {
        *freq10 = 0u;
        *duty = level ? 10000u : 0u;
        return false;
    }
    uint32_t T = p->period_us;
    uint64_t d = ((uint64_t)p->high_us * 10000u + T / 2u) / T;
    *freq10 = (10000000u + T / 2u) / T;
    *duty = (uint16_t)(d > 10000u ? 10000u : d);
    return true;
}

/* monitor (main.c): has a task missed a deadline? `runs` = releases completed (mod 2^32: wraps
 * after 49.7 days at 1 ms), `now_us` since t0; release r is due by (r + 1) * period + slack.
 * Compared mod 2^32 like runs, so the wrap never looks like a miss. */
static inline bool io_deadline_missed(uint64_t now_us, uint32_t runs, uint32_t period_us, uint32_t slack_us)
{
    if (now_us <= slack_us) return false;
    uint32_t due = (uint32_t)((now_us - slack_us - 1u) / period_us);   /* releases that must be complete */
    return (int32_t)(due - runs) > 0;
}
#endif
