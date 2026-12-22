#!/usr/bin/env python3
"""A virtual Xbox 360 pad through /dev/uinput, driven by one command per line on stdin.
press a | release a | axis lx -1.0 | axis rt 1.0 | axis hy 1 | unplug | plug | quit      (replies "ok")
Needs write access to /dev/uinput and nothing else. Every program on the machine sees it, so run it only while holding the GPU lock."""
import fcntl, os, struct, sys

BTN = {"a": 0x130, "b": 0x131, "x": 0x133, "y": 0x134, "lb": 0x136, "rb": 0x137, "back": 0x13A, "start": 0x13B, "guide": 0x13C, "l3": 0x13D, "r3": 0x13E}
AXIS = {"lx": 0, "ly": 1, "lt": 2, "rx": 3, "ry": 4, "rt": 5, "hx": 16, "hy": 17}
SET_EV, SET_KEY, SET_ABS, SETUP, ABS_SETUP, CREATE, DESTROY = 0x40045564, 0x40045565, 0x40045567, 0x405C5503, 0x401C5504, 0x5501, 0x5502


def plug():
    fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
    for ev in (1, 3):
        fcntl.ioctl(fd, SET_EV, ev)
    for code in BTN.values():
        fcntl.ioctl(fd, SET_KEY, code)
    for name, code in AXIS.items():
        fcntl.ioctl(fd, SET_ABS, code)
        low, high = (-1, 1) if name in ("hx", "hy") else ((0, 255) if name in ("lt", "rt") else (-32768, 32767))
        fcntl.ioctl(fd, ABS_SETUP, struct.pack("<H2x6i", code, 0, low, high, 0, 0, 0))
    fcntl.ioctl(fd, SETUP, struct.pack("<HHHH80sI", 3, 0x045E, 0x028E, 0x0114, b"Microsoft X-Box 360 pad", 0))
    fcntl.ioctl(fd, CREATE)
    return fd


def send(fd, kind, code, value):
    for k, c, v in ((kind, code, value), (0, 0, 0)):
        os.write(fd, struct.pack("<qqHHi", 0, 0, k, c, v))


def main():
    fd = plug()
    print("ok", flush=True)
    for line in sys.stdin:
        word = line.split()
        if not word:
            continue
        if word[0] == "quit":
            break
        if word[0] == "unplug" and fd is not None:
            fcntl.ioctl(fd, DESTROY)
            os.close(fd)
            fd = None
        elif word[0] == "plug" and fd is None:
            fd = plug()
        elif word[0] in ("press", "release"):
            send(fd, 1, BTN[word[1]], int(word[0] == "press"))
        elif word[0] == "axis":
            v = float(word[2])
            send(fd, 3, AXIS[word[1]], round(v) if word[1] in ("hx", "hy") else round(v * (255 if word[1] in ("lt", "rt") else 32767)))
        print("ok", flush=True)
    if fd is not None:
        fcntl.ioctl(fd, DESTROY)


main()
