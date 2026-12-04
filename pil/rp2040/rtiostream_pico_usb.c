/*
 * rtiostream for the RP2040 over its USB CDC port (pico_stdio_usb), used by the
 * Embedded Coder PIL target in pil/rp2040. Raw bytes, no CR/LF translation.
 * A host opening the port at 1200 baud reboots the board into the USB bootloader
 * (PICO_STDIO_USB_ENABLE_RESET_VIA_BAUD_RATE), which the PIL launcher uses to flash.
 */
#include <stddef.h>
#include "rtiostream.h"
#include "pico/stdlib.h"
#include "pico/stdio_usb.h"

int rtIOStreamOpen(int argc, void *argv[])
{
    (void)argc;
    (void)argv;
    if (!stdio_usb_init()) {
        return RTIOSTREAM_ERROR;
    }
    while (!stdio_usb_connected()) {        /* host opened the port (DTR) */
        sleep_ms(1);
    }
    return 0;                               /* stream id */
}

int rtIOStreamSend(int streamID, const void *src, size_t size, size_t *sizeSent)
{
    (void)streamID;
    (void)stdio_put_string((const char *)src, (int)size, false, false);
    stdio_flush();
    *sizeSent = size;
    return RTIOSTREAM_NO_ERROR;
}

int rtIOStreamRecv(int streamID, void *dst, size_t size, size_t *sizeRecvd)
{
    int n;
    (void)streamID;
    n = stdio_get_until((char *)dst, (int)size, get_absolute_time());   /* what is there now */
    *sizeRecvd = (n > 0) ? (size_t)n : 0U;
    return RTIOSTREAM_NO_ERROR;
}

int rtIOStreamClose(int streamID)
{
    (void)streamID;
    return RTIOSTREAM_NO_ERROR;
}
