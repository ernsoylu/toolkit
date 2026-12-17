/* {{header}}
 *
 * Interfaces <-> pins of board {{board}} (project.json "assign"). A task reads only the input
 * interfaces it owns and writes only the outputs its modules produce.
{{summary}} */
#include <stdio.h>
#include "pico/stdlib.h"
#include "hardware/adc.h"
#include "hardware/pwm.h"
#include "hardware/clocks.h"
#include "hardware/pio.h"
#include "hardware/sync.h"
#include "FreeRTOS.h"
#include "task.h"
#include "io_map.h"
#include "io_math.h"
#include "{{wrapper}}.h"

#if SYS_CLK_HZ != IO_CLK_SYS_HZ
#error "the SDK's clk_sys differs from the clock the pin rules assumed (toolkit board table)"
#endif

{{defs}}

#if IO_N_CTR > 0
/* CNT / ENC: one PIO state machine each (counters.pio, pre-assembled with pioasm) */
static const uint16_t io_cnt_insn[] = {         /* tk_cnt: wrap 5..7, start at `high` (1) */
    0x0041, 0xa0c1, 0x8000, 0x00c1, 0x0045, 0xa0c1, 0x8000, 0x00c0 };
static const struct pio_program io_cnt_program = { .instructions = io_cnt_insn, .length = 8, .origin = -1 };
/* tk_enc: at offset 0, wrap 15..23. Adapted from pico-examples quadrature_encoder.pio,
 * Copyright (c) 2023 Raspberry Pi (Trading) Ltd., SPDX-License-Identifier: BSD-3-Clause */
static const uint16_t io_enc_insn[] = {
    0x000f, 0x000e, 0x0015, 0x000f, 0x0015, 0x000f, 0x000f, 0x000e,
    0x000e, 0x000f, 0x000f, 0x0015, 0x000f, 0x0015, 0x008f, 0xa0c2,
    0x8000, 0x60c2, 0x4002, 0xa0e6, 0xa0a6, 0xa04a, 0x0097, 0xa04a };
static const struct pio_program io_enc_program = { .instructions = io_enc_insn, .length = 24, .origin = 0 };

typedef struct { PIO pio; uint sm; uint pin; bool enc; uint32_t last; volatile uint32_t total, reads; } io_ctr_t;  /* total, reads: diagnostics ('i') */

static io_ctr_t io_ctr[IO_N_CTR] = {
{{ctr_table}}
};

/* the current raw count: pop what the FIFO held when we looked, plus one more, which was pushed
 * after that (at most one loop pass later). Never "drain until empty": the state machine pushes
 * every 3 cycles, faster than the CPU pops, so the FIFO would never be seen empty. */
static uint32_t io_ctr_raw(io_ctr_t *c)
{
    uint n = pio_sm_get_rx_fifo_level(c->pio, c->sm);
    for (uint i = 0; i < n; i++) (void)pio_sm_get_blocking(c->pio, c->sm);
    return pio_sm_get_blocking(c->pio, c->sm);
}

static void io_ctr_start(io_ctr_t *c, uint off)
{
    pio_sm_config k = pio_get_default_sm_config();
    if (c->enc) {
        sm_config_set_in_pins(&k, c->pin);
        sm_config_set_in_shift(&k, false, false, 32);
        sm_config_set_wrap(&k, off + 15u, off + 23u);
    } else {
        sm_config_set_jmp_pin(&k, c->pin);
        sm_config_set_wrap(&k, off + 5u, off + 7u);
    }
    pio_sm_init(c->pio, c->sm, off + (c->enc ? 0u : 1u), &k);
    pio_sm_exec(c->pio, c->sm, pio_encode_set(pio_x, 0));   /* CNT: X even = high (parity) */
    pio_sm_exec(c->pio, c->sm, pio_encode_mov(pio_osr, pio_null));
    pio_sm_set_enabled(c->pio, c->sm, true);
    c->last = io_ctr_raw(c);           /* the first delta counts from here */
}

static uint32_t io_cnt_read(io_ctr_t *c, unsigned mode)
{
    uint32_t now = io_ctr_raw(c);
    uint32_t n = io_cnt_pulses(c->last, now, mode);
    c->last = now;
    c->total += n; c->reads++;
    return n;
}

static int32_t io_enc_read(io_ctr_t *c, bool swap)
{
    uint32_t now = io_ctr_raw(c);
    int32_t n = io_enc_counts(c->last, now, swap);
    c->last = now;
    c->total += (uint32_t)n; c->reads++;
    return n;
}
#endif

#if IO_N_PWMI > 0
/* PWMI: edge interrupts on core1; core0 copies `pub` under a sequence counter (no lock) */
typedef struct { const char *name; uint pin; bool inv; volatile uint32_t seq; volatile uint8_t fault; io_pwmi_t m; } io_pwmi_in_t;

static io_pwmi_in_t io_pwmi[IO_N_PWMI] = {
{{pwmi_table}}
};

static void io_pwmi_put(io_pwmi_in_t *s, int r)
{
    if (r) gpio_set_irq_enabled(s->pin, GPIO_IRQ_EDGE_RISE | GPIO_IRQ_EDGE_FALL, false);
    if (r == 2) s->fault = 1u;
}

/* core1, interrupts already off; both edges pending (ISR later than the pulse): order by the level */
static void io_pwmi_irq(uint gpio, uint32_t ev)
{
    uint64_t t = time_us_64();
    for (unsigned i = 0; i < IO_N_PWMI; i++) {
        io_pwmi_in_t *s = &io_pwmi[i];
        if (s->pin != gpio || s->m.pub.blocked) continue;
        bool r = (ev & GPIO_IRQ_EDGE_RISE) != 0u, f = (ev & GPIO_IRQ_EDGE_FALL) != 0u;
        if (s->inv) { bool x = r; r = f; f = x; }
        bool hi = gpio_get(s->pin) != s->inv;
        int res = 0;
        s->seq++; __dmb();
        if (r && f) {
            res = io_pwmi_edge(&s->m, t, !hi);
            if (!res) res = io_pwmi_edge(&s->m, t, hi);
        } else {
            res = io_pwmi_edge(&s->m, t, r);
        }
        __dmb(); s->seq++;
        io_pwmi_put(s, res);
    }
}

void io_core1_init(void)
{
    gpio_set_irq_callback(io_pwmi_irq);
    /* above USB / alarm (default 0x80) on this core: edges no longer wait for a USB transfer
     * (study: 99th percentile 1 us quiet, 22..54 us under USB traffic). The handler uses no
     * FreeRTOS API, so it may run above the kernel's interrupt level. */
    irq_set_priority(IO_IRQ_BANK0, PICO_HIGHEST_IRQ_PRIORITY);
    for (unsigned i = 0; i < IO_N_PWMI; i++)
        gpio_set_irq_enabled(io_pwmi[i].pin, GPIO_IRQ_EDGE_RISE | GPIO_IRQ_EDGE_FALL, true);
    irq_set_enabled(IO_IRQ_BANK0, true);
}

const char *io_core1_tick(void)
{
    uint64_t now = time_us_64();
    const char *bad = NULL;
    for (unsigned i = 0; i < IO_N_PWMI; i++) {
        io_pwmi_in_t *s = &io_pwmi[i];
        uint32_t st = save_and_disable_interrupts();
        s->seq++; __dmb();
        bool retry = io_pwmi_tick(&s->m, now);
        __dmb(); s->seq++;
        if (retry) {
            gpio_acknowledge_irq(s->pin, GPIO_IRQ_EDGE_RISE | GPIO_IRQ_EDGE_FALL);
            gpio_set_irq_enabled(s->pin, GPIO_IRQ_EDGE_RISE | GPIO_IRQ_EDGE_FALL, true);
        }
        restore_interrupts(st);
        if (s->fault) bad = s->name;
    }
    return bad;
}

static bool io_pwmi_read(io_pwmi_in_t *s, uint16_t *duty, uint32_t *freq10)
{
    io_pwmi_pub_t c;
    uint32_t q;
    do {
        q = s->seq; __dmb();
        c = s->m.pub;
        __dmb();
    } while ((q & 1u) || q != s->seq);
    return io_pwmi_value(&c, time_us_64(), s->m.timeout_us, gpio_get(s->pin) != s->inv, duty, freq10);
}
#else
void io_core1_init(void) {}
const char *io_core1_tick(void) { return NULL; }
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

/* diagnostics ('i', core1): every interface value as the model last saw / wrote it; CNT / ENC also
 * the sum of the deltas since boot and the number of reads */
void io_print(void)
{
    printf("io");
{{print}}
    printf("\n");
}
{{tasks}}
