/*
 * rtiostream for the ESP8266 over UART0 (USB-serial adapter), used by the Embedded Coder PIL
 * target in pil/esp8266 (ESP8266_RTOS_SDK). app_main runs the PIL main() (or rtio_echo's) in
 * the main task. Raw bytes; the console and all logs are off (sdkconfig.defaults).
 */
#include <stddef.h>
#include <stdint.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "driver/uart.h"
#include "rtiostream.h"

#ifndef PIL_BAUD
#define PIL_BAUD 230400                       /* = esp8266pil.paths().Baud: the highest libmwrtiostreamserial accepts */
#endif
#define PIL_UART UART_NUM_0
#define PIL_RX_BUF 4096

extern int pil_main(void) __asm__("main");    /* PIL main (C), named main in its object */

void app_main(void)
{
    (void)pil_main();
    for (;;) {
        vTaskDelay(portMAX_DELAY);
    }
}

int rtIOStreamOpen(int argc, void *argv[])
{
    uart_config_t cfg = {
        .baud_rate = PIL_BAUD,
        .data_bits = UART_DATA_8_BITS,
        .parity = UART_PARITY_DISABLE,
        .stop_bits = UART_STOP_BITS_1,
        .flow_ctrl = UART_HW_FLOWCTRL_DISABLE,
    };
    (void)argc;
    (void)argv;
    if ((uart_param_config(PIL_UART, &cfg) != ESP_OK) ||
        (uart_driver_install(PIL_UART, PIL_RX_BUF, 0, 0, NULL, 0) != ESP_OK)) {
        return RTIOSTREAM_ERROR;
    }
    (void)uart_flush_input(PIL_UART);         /* drop anything received before the host connected */
    return 0;                                 /* stream id */
}

int rtIOStreamSend(int streamID, const void *src, size_t size, size_t *sizeSent)
{
    int n;
    (void)streamID;
    n = uart_write_bytes(PIL_UART, (const char *)src, size);   /* no TX buffer: blocks until in the FIFO */
    *sizeSent = (n > 0) ? (size_t)n : 0U;
    return (n < 0) ? RTIOSTREAM_ERROR : RTIOSTREAM_NO_ERROR;
}

int rtIOStreamRecv(int streamID, void *dst, size_t size, size_t *sizeRecvd)
{
    size_t avail = 0U;
    int n = 0;
    (void)streamID;
    *sizeRecvd = 0U;
    if (size == 0U) {
        return RTIOSTREAM_NO_ERROR;
    }
    (void)uart_get_buffered_data_len(PIL_UART, &avail);
    if (avail == 0U) {                        /* block (idle task runs) until a byte comes, or 10 ms */
        n = uart_read_bytes(PIL_UART, (uint8_t *)dst, 1U, 1);
        if (n <= 0) {
            return (n < 0) ? RTIOSTREAM_ERROR : RTIOSTREAM_NO_ERROR;
        }
        *sizeRecvd = 1U;
        (void)uart_get_buffered_data_len(PIL_UART, &avail);
    }
    if ((avail > 0U) && (*sizeRecvd < size)) {
        size_t want = size - *sizeRecvd;
        n = uart_read_bytes(PIL_UART, (uint8_t *)dst + *sizeRecvd, (avail < want) ? avail : want, 0);
        if (n > 0) {
            *sizeRecvd += (size_t)n;
        }
    }
    return RTIOSTREAM_NO_ERROR;
}

int rtIOStreamClose(int streamID)
{
    (void)streamID;
    return RTIOSTREAM_NO_ERROR;
}
