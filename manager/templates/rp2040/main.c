/* {{header}}
 *
 * Firmware of project {{name}} (board {{board}}): FreeRTOS SMP (docs/manager_design.md section 4).
 * core0: model tasks, rate-monotonic (fastest = highest priority), released from one epoch t0
 *        (tick 0 = scheduler start) with xTaskDelayUntil, never re-synchronised. Each run:
 *        io_read_<task>() -> <wrapper>_step<i>() -> io_write_<task>() (skipped after a fault).
 * core1: monitor (1 ms, highest priority): watchdog (armed after a 3 s boot grace), missed
 *        deadlines, free stack, PWMI edge-rate windows (PWMI interrupts run on core1); a fault
 *        is latched until reset and puts every output to its safe state (io_safe, repeated
 *        every 1 ms while the fault lasts).
 *        diag (lowest priority): USB stdio; 'd' fault / reset cause / per-task statistics,
 *        'v' build id, 'i' interface values, 'g' raw pin levels.
 */
#include <stdio.h>
#include <string.h>
#include "FreeRTOS.h"
#include "task.h"
#include "timers.h"
#include "pico/stdlib.h"
#include "pico/bootrom.h"
#include "hardware/watchdog.h"
#include "io_map.h"
#include "io_math.h"
#include "{{wrapper}}.h"

{{status}}
#ifndef TK_BUILD_ID
#define TK_BUILD_ID "none"
#endif
#define WATCHDOG_MS     {{watchdog_ms}}u
#define BOOT_GRACE_US   3000000u
#define STACK_LOW_WORDS 64u
#define MODEL_STACK     1024u          /* words per model task */
#define CORE0           (1u << 0)
#define CORE1           (1u << 1)
#define HARDFAULT_MAGIC 0x48464c54u
#define ASSERT_MAGIC    0x41535254u

typedef struct {
    const char *name;
    uint32_t period_ms;
    UBaseType_t prio;
    void (*read)(void);
    void (*step)(void);
    void (*write)(void);
    volatile uint32_t runs;            /* completed releases */
    uint32_t exec_max_us;
    int32_t late_min_us, late_max_us;  /* start - (t0 + k * T) */
    TaskHandle_t h;
} model_task_t;                        /* statistics only: 'd' copies the table onto the diag stack */

/* fastest first */
static model_task_t mt[] = {
{{tasks}}
};
#define N_TASKS (sizeof mt / sizeof mt[0])
static StackType_t mt_stack[N_TASKS][MODEL_STACK];
static StaticTask_t mt_tcb[N_TASKS];

static volatile uint64_t t0_us;
static volatile int fault;             /* 0: none; latched until reset */
static const char *fault_reason = "";
static const char *fault_task = "";
static uint64_t fault_at_us;
static int boot_by_watchdog;
static char last_fatal[96];            /* " (after HardFault)", " (after assert <file>:<line>)" or "" */
static volatile int fatal_err;         /* HardFault / assert: the monitor stops feeding the watchdog */

/* ---- status light ---- */
#ifdef STATUS_WS2812
#include "hardware/pio.h"
#include "hardware/clocks.h"
/* WS2812 (GRB, 800 kHz), 10 PIO cycles per bit, side-set drives the pin; pre-assembled:
 *   out x, 1 side 0 [3] / jmp !x, 3 side 1 [2] / jmp 0 side 1 [2] / nop side 0 [2] */
static const uint16_t ws2812_insn[] = { 0x6321, 0x1223, 0x1200, 0xa242 };
static const struct pio_program ws2812_program = { .instructions = ws2812_insn, .length = 4, .origin = -1 };

static void led_init(void)
{
    uint off = pio_add_program(pio0, &ws2812_program);
    pio_gpio_init(pio0, STATUS_WS2812);
    pio_sm_set_consecutive_pindirs(pio0, 0, STATUS_WS2812, 1, true);
    pio_sm_config c = pio_get_default_sm_config();
    sm_config_set_wrap(&c, off, off + 3);
    sm_config_set_sideset(&c, 1, false, false);
    sm_config_set_sideset_pins(&c, STATUS_WS2812);
    sm_config_set_out_shift(&c, false, true, 24);
    sm_config_set_fifo_join(&c, PIO_FIFO_JOIN_TX);
    uint32_t div256 = (uint32_t)(((uint64_t)clock_get_hz(clk_sys) * 256u + 4000000u) / 8000000u);
    sm_config_set_clkdiv_int_frac(&c, (uint16_t)(div256 >> 8), (uint8_t)(div256 & 0xffu));
    pio_sm_init(pio0, 0, off, &c);
    pio_sm_set_enabled(pio0, 0, true);
}

static void led(uint8_t r, uint8_t g, uint8_t b)
{
    if (!pio_sm_is_tx_fifo_full(pio0, 0))
        pio_sm_put(pio0, 0, ((uint32_t)g << 24) | ((uint32_t)r << 16) | ((uint32_t)b << 8));
}
#else
static void led_init(void) {}
static void led(uint8_t r, uint8_t g, uint8_t b) { (void)r; (void)g; (void)b; }
#endif

static void fault_set(const char *reason, const char *task)
{
    UBaseType_t s = taskENTER_CRITICAL_FROM_ISR();
    int first = !fault;
    if (first) {
        fault = 1; fault_reason = reason; fault_task = task;
        fault_at_us = time_us_64() - t0_us;
    }
    taskEXIT_CRITICAL_FROM_ISR(s);
    if (first) io_safe();
}

/* HardFault or failed configASSERT on either core: outputs safe at once, the cause survives the
 * watchdog reset (scratch 0..2; the SDK uses 4..7); arms the watchdog itself (a fault inside the
 * boot grace would otherwise hang until power-off) and the monitor stops feeding it. Latches
 * `fault` without the lock (the failing code may hold it): a model task still running on the
 * other core then stops writing outputs and puts them back to safe after a write in flight. */
static void fatal(const char *reason, uint32_t magic, const char *file, int line)
{
    fatal_err = 1;
    if (!fault) { fault_reason = reason; fault_task = "-"; fault_at_us = time_us_64() - t0_us; }
    fault = 1;
    watchdog_hw->scratch[0] = magic;
    watchdog_hw->scratch[1] = (uint32_t)line;
    watchdog_hw->scratch[2] = (uint32_t)file;   /* a string in flash: valid in the next boot of this image */
    io_safe();
    watchdog_enable(WATCHDOG_MS, true);
    for (;;) {}
}

void isr_hardfault(void) { fatal("HardFault", HARDFAULT_MAGIC, "", 0); }

void tk_assert_failed(const char *file, int line) { fatal("assert", ASSERT_MAGIC, file, line); }

void vApplicationStackOverflowHook(TaskHandle_t t, char *name)
{
    (void)t;
    fault_set("stack overflow", name);
}

/* ---- model tasks (core0) ---- */
static void model_task(void *arg)
{
    model_task_t *t = arg;
    TickType_t release = 0;
    uint64_t due_us = t0_us;           /* t0 + k * T, 64-bit: no wrap */
    for (uint32_t k = 0;; k++) {
        uint64_t start = time_us_64();
        t->read();
        t->step();
        if (!fault) {
            t->write();
            if (fault) io_safe();      /* fault latched during the write (a core1 HardFault stops the monitor) */
        }
        uint64_t end = time_us_64();
        int32_t late = (int32_t)(start - due_us);
        due_us += (uint64_t)t->period_ms * 1000u;
        uint32_t ex = (uint32_t)(end - start);
        taskENTER_CRITICAL();
        if (ex > t->exec_max_us) t->exec_max_us = ex;
        if (k == 0 || late < t->late_min_us) t->late_min_us = late;
        if (k == 0 || late > t->late_max_us) t->late_max_us = late;
        t->runs = k + 1;
        taskEXIT_CRITICAL();
        /* deadline = next release */
        if ((TickType_t)(xTaskGetTickCount() - release) >= pdMS_TO_TICKS(t->period_ms))
            fault_set("deadline", t->name);
        xTaskDelayUntil(&release, pdMS_TO_TICKS(t->period_ms));
    }
}

/* ---- services (core1) ---- */
static void monitor_task(void *arg)
{
    (void)arg;
    TickType_t w = xTaskGetTickCount();
    int armed = 0;
    uint32_t n = 0;
    io_core1_init();                   /* PWMI edge interrupts: on core1, never on the model core */
    for (;;) {
        const char *pw = io_core1_tick();
        if (pw && !fault) fault_set("PWMI over limit", pw);
        if (!armed && time_us_64() - t0_us > BOOT_GRACE_US) { watchdog_enable(WATCHDOG_MS, true); armed = 1; }
        if (armed && !fatal_err) watchdog_update();
        uint64_t now = time_us_64() - t0_us;
        for (unsigned i = 0; i < N_TASKS; i++) {
            /* release `runs` must be complete by t0 + (runs + 1) * T (+ 1 ms tick phase); wrap-safe */
            if (!fault && io_deadline_missed(now, mt[i].runs, mt[i].period_ms * 1000u, 1000u))
                fault_set("deadline (monitor)", mt[i].name);
            if (!fault && uxTaskGetStackHighWaterMark(mt[i].h) < STACK_LOW_WORDS) fault_set("stack low", mt[i].name);
        }
        if (fault) { io_safe(); led(40, 0, 0); }    /* again every 1 ms: wins over a write in flight */
        else if (++n % 500 == 0) led(0, (n / 500) & 1 ? 40 : 0, 0);
        xTaskDelayUntil(&w, 1);
    }
}

static void print_stats(void)
{
    model_task_t c[N_TASKS];
    taskENTER_CRITICAL();
    memcpy(c, mt, sizeof c);
    taskEXIT_CRITICAL();
    printf("fault=%s task=%s at_us=%llu reset=%s%s t_us=%llu\n",
           fault ? fault_reason : "none", fault ? fault_task : "-", (unsigned long long)fault_at_us,
           boot_by_watchdog ? "watchdog" : "power/flash", last_fatal,
           (unsigned long long)(time_us_64() - t0_us));
    for (unsigned i = 0; i < N_TASKS; i++)
        printf("%s runs=%lu exec_max_us=%lu late_min_us=%ld late_max_us=%ld stack_free=%lu\n",
               c[i].name, (unsigned long)c[i].runs, (unsigned long)c[i].exec_max_us, (long)c[i].late_min_us,
               (long)c[i].late_max_us, (unsigned long)uxTaskGetStackHighWaterMark(c[i].h));
}

static void diag_task(void *arg)
{
    (void)arg;
    vTaskCoreAffinitySet(xTimerGetTimerDaemonTaskHandle(), CORE1);
    alarm_pool_init_default();         /* the SDK default alarm pool (and its IRQ) on core1 ... */
    if (!stdio_init_all()) reset_usb_boot(0, 0);   /* ... where USB stdio starts; else back to the bootloader */
    for (;;) {
        switch (getchar_timeout_us(0)) {
        case 'd': print_stats(); break;
        case 'v': printf("build {{name}} %s\n", TK_BUILD_ID); break;
        case 'i': io_print(); break;
        case 'g':                      /* raw pad levels, 16 samples 50 us apart (wiring checks) */
            for (int k = 0; k < 16; k++) { printf("%08lx ", (unsigned long)gpio_get_all()); busy_wait_us_32(50); }
            printf("\n");
            break;
        default: break;
        }
        vTaskDelay(5);
    }
}

static StackType_t stk_mon[1024], stk_diag[2048];
static StaticTask_t tcb_mon, tcb_diag;

int main(void)
{
    boot_by_watchdog = watchdog_enable_caused_reboot();
    watchdog_hw->scratch[4] = 0;
    if (boot_by_watchdog && watchdog_hw->scratch[0] == HARDFAULT_MAGIC)
        snprintf(last_fatal, sizeof last_fatal, " (after HardFault)");
    else if (boot_by_watchdog && watchdog_hw->scratch[0] == ASSERT_MAGIC &&
             watchdog_hw->scratch[2] - XIP_BASE < PICO_FLASH_SIZE_BYTES)   /* file: a string in this image */
        snprintf(last_fatal, sizeof last_fatal, " (after assert %s:%lu)",
                 (const char *)watchdog_hw->scratch[2], (unsigned long)watchdog_hw->scratch[1]);
    watchdog_hw->scratch[0] = 0;       /* else a bootloader (watchdog) reboot after flashing looks like ours */
    led_init();
    led(0, 0, 40);                     /* blue until t0 */
    if (!io_init()) {                  /* outputs at init; clk_sys is not the one the pin rules assumed */
        fault = 1; fault_reason = "clock"; fault_task = "-";
        io_safe();
    }
    {{wrapper}}_initialize();
    for (unsigned i = 0; i < N_TASKS; i++) {
        mt[i].h = xTaskCreateStatic(model_task, mt[i].name, MODEL_STACK, &mt[i], mt[i].prio, mt_stack[i], &mt_tcb[i]);
        vTaskCoreAffinitySet(mt[i].h, CORE0);
    }
    TaskHandle_t mon = xTaskCreateStatic(monitor_task, "monitor", 1024, NULL, {{monitor_prio}}, stk_mon, &tcb_mon);
    TaskHandle_t dia = xTaskCreateStatic(diag_task, "diag", 2048, NULL, 1, stk_diag, &tcb_diag);
    vTaskCoreAffinitySet(mon, CORE1);
    vTaskCoreAffinitySet(dia, CORE1);
    t0_us = time_us_64();              /* epoch: tick 0 */
    vTaskStartScheduler();
    for (;;) {}
}
