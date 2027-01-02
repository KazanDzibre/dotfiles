#!/usr/bin/env python3
"""Processor, memory, disk and network counters for the system dials.

One line every few seconds, until the shell stops it (SysInfo.qml works out the
rates): cpu total, cpu idle, memory total, memory available (kB), disk size, disk
used (kB), bytes in and out. One process that stays, rather than a handful of new
ones each time.

Usage: sysinfo.py [seconds]
"""
import os
import re
import sys
import time

# Not the traffic that only passes through or never leaves the machine.
SKIP = re.compile(r"(lo|docker|veth|br-|virbr|tun|wg|tailscale)")


def sample():
    with open("/proc/stat") as f:
        cpu = [int(n) for n in f.readline().split()[1:]]
    mem = {}
    with open("/proc/meminfo") as f:
        for line in f:
            key, rest = line.split(":", 1)
            if key in ("MemTotal", "MemAvailable"):
                mem[key] = int(rest.split()[0])
            if len(mem) == 2:
                break
    disk = os.statvfs("/")
    size = disk.f_blocks * disk.f_frsize // 1024
    used = (disk.f_blocks - disk.f_bfree) * disk.f_frsize // 1024
    net = 0
    with open("/proc/net/dev") as f:
        for line in f.readlines()[2:]:
            name, rest = line.split(":", 1)
            if not SKIP.match(name.strip()):
                fields = rest.split()
                net += int(fields[0]) + int(fields[8])
    return sum(cpu), cpu[3] + cpu[4], mem["MemTotal"], mem.get("MemAvailable", 0), size, used, net


def main():
    wait = float(sys.argv[1]) if len(sys.argv) > 1 else 2
    while True:
        print(*sample(), flush=True)
        time.sleep(wait)


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
