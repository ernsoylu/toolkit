/* Bring-up firmware: echoes every byte through rtiostream (checks USB, flashing, host link). */
#include <stddef.h>
#include "rtiostream.h"

int main(void)
{
    static unsigned char buf[64];
    size_t n, sent;
    int id = rtIOStreamOpen(0, NULL);
    for (;;) {
        (void)rtIOStreamRecv(id, buf, sizeof buf, &n);
        if (n > 0U) {
            (void)rtIOStreamSend(id, buf, n, &sent);
        }
    }
}
