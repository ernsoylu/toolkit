#!/usr/bin/env bash
# Find and flash an RP2040 over USB, without the BOOTSEL button.
#   flash_uf2.sh --find              one line per board: "<port> <usb id> <name>" or "bootsel <block device>";
#                                    exit 1 if none
#   flash_uf2.sh <file.uf2> [port]   flash (an explicit port wins over a drive already in BOOTSEL),
#                                    print the serial port of the new firmware
# The board is found by its USB vendor id 2e8a (Raspberry Pi) in any state: Pico SDK firmware
# (USB stdio, reboots to the bootloader on a 1200-baud open), MicroPython (2e8a:0005, entered
# with machine.bootloader() from its REPL) or already in the bootloader (drive RPI-RP2).
set -euo pipefail

usb_prop() { udevadm info -q property -n "$1" | sed -n "s/^$2=//p"; }
all_ports() {                                                  # every 2e8a CDC port: "<port> <product id> <name>"
    for p in /dev/ttyACM*; do
        [ -e "$p" ] || continue
        [ "$(usb_prop "$p" ID_VENDOR_ID)" = 2e8a ] || continue
        echo "$p $(usb_prop "$p" ID_MODEL_ID) $(usb_prop "$p" ID_MODEL)"
    done
}
find_port() { local l; l=$(all_ports); [ -n "$l" ] && echo "${l%%$'\n'*}"; }     # the first one
find_drive() { lsblk -rpno NAME,LABEL | awk '$2=="RPI-RP2"{print $1; f=1; exit} END{exit !f}'; }
wait_for() { for _ in $(seq 1 "$2"); do r=$($1) && { echo "$r"; return 0; }; sleep 0.2; done; return 1; }

to_bootloader() {                                              # $1 port, $2 USB product id
    if [ "$2" = 0005 ]; then                                   # MicroPython: Ctrl-C, then machine.bootloader()
        python3 - "$1" <<'EOF'
import os, sys, termios, time
fd = os.open(sys.argv[1], os.O_RDWR | os.O_NOCTTY)
a = termios.tcgetattr(fd); a[0] = a[1] = a[3] = 0
a[2] = termios.CS8 | termios.CREAD | termios.CLOCAL; a[4] = a[5] = termios.B115200
termios.tcsetattr(fd, termios.TCSANOW, a)
os.write(fd, b'\x03\x03'); time.sleep(0.3)
os.write(fd, b'\r\nimport machine; machine.bootloader()\r\n'); time.sleep(0.5)
try: os.close(fd)
except OSError: pass
EOF
    else
        stty -F "$1" 1200 2>/dev/null || true                  # open at 1200 baud, close -> bootloader
    fi
}

if [ "${1:-}" = --find ]; then
    found=$( { all_ports; lsblk -rpno NAME,LABEL | awk '$2=="RPI-RP2"{print "bootsel " $1}'; } )
    [ -n "$found" ] && { echo "$found"; exit 0; }
    echo "no RP2040 found (USB vendor 2e8a): check the cable" >&2; exit 1
fi

uf2=$1; port=${2:-}
dev=
[ -n "$port" ] || dev=$(find_drive || true)
if [ -z "$dev" ]; then
    if [ -n "$port" ]; then pid=$(usb_prop "$port" ID_MODEL_ID)
    else read -r port pid _ < <(find_port) || { echo "flash_uf2: no RP2040 found (USB vendor 2e8a): check the cable" >&2; exit 1; }; fi
    to_bootloader "$port" "$pid"
    dev=$(wait_for find_drive 50) || { echo "flash_uf2: $port did not enter the bootloader: hold BOOTSEL while plugging the board in" >&2; exit 1; }
fi
mount_of() { m=$(lsblk -no MOUNTPOINT "$dev" | head -1); [ -n "$m" ] && echo "$m"; }
mnt=$(mount_of || true)
if [ -z "$mnt" ]; then
    udisksctl mount -b "$dev" >/dev/null 2>&1 || true          # fails with AlreadyMounted if the desktop auto-mounts it first
    mnt=$(wait_for mount_of 50) || { echo "flash_uf2: could not mount $dev" >&2; exit 1; }
fi
if ! { cp "$uf2" "$mnt/" && sync; } 2>/dev/null; then          # the drive vanishes when the copy completes
    [ -e "$dev" ] && { echo "flash_uf2: copying to $mnt failed" >&2; exit 1; }
fi
line=$(wait_for find_port 50) || { echo "flash_uf2: no serial port after flashing" >&2; exit 1; }
sleep 0.5
echo "${line%% *}"
