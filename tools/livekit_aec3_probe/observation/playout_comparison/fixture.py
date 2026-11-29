from array import array
from math import sin, tau
from pathlib import Path
import sys

assert sys.byteorder == "little"
count = 600 * 480
far = array("h", [0]) * count
lcg = 0xE9934E21
smoothed = 0
for sample in range(count):
    lcg = (1664525 * lcg + 1013904223) & 0xFFFFFFFF
    smoothed = (7 * smoothed + (lcg >> 17) - 16384) // 8
    if 52800 <= sample < 235200:
        far[sample] = smoothed
signal = array("h", [0]) * count
for sample in range(count):
    frame = sample // 480
    near = 0
    if 25 <= frame < 165 or 285 <= frame < 370 or 545 <= frame < 590:
        near = int(1300 * sin(sample * tau * 167 / 48000) +
                   840 * sin(sample * tau * 331 / 48000) +
                   470 * sin(sample * tau * 701 / 48000))
    echo = ((far[sample - 3380] // 2) if sample >= 3380 else 0)
    echo += ((far[sample - 4475] // 5) if sample >= 4475 else 0)
    signal[sample] = near + echo
for name, pcm in (("far", far), ("in", signal)):
    with Path(f"fixture.{name}.s16").open("xb") as stream:
        pcm.tofile(stream)
