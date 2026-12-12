"""Generate the original ARCOspace engine bed as a seamless mono PCM loop."""

from array import array
from math import sin, tau
from pathlib import Path
from sys import byteorder
import wave


RATE = 24000
DURATION = 2
OUTPUT = Path(__file__).resolve().parents[1] / "assets/sound/sfx/engine_loop.wav"


def engine(t: float) -> float:
    # Each partial and modulation completes an integer number of cycles.
    rumble = 0.21 * sin(tau * 72 * t + 0.13 * sin(tau * 2.5 * t))
    turbine = 0.095 * sin(tau * 143.5 * t + 0.17 * sin(tau * 3 * t))
    harmonics = 0.033 * sin(tau * 216.5 * t) + 0.019 * sin(tau * 287.5 * t)
    air = sum(0.055 / (i + 2) * sin(tau * (91 + i * (17.5 + i * 0.5)) * t + i * i)
              for i in range(1, 25))
    return (rumble + turbine + harmonics + air) * (0.87 + 0.09 * sin(tau * 2 * t))


if __name__ == "__main__":
    pcm = array("h", (round(32767 * engine(i / RATE)) for i in range(RATE * DURATION)))
    if byteorder != "little":
        pcm.byteswap()
    with wave.open(str(OUTPUT), "wb") as stream:
        stream.setparams((1, 2, RATE, len(pcm), "NONE", "not compressed"))
        stream.writeframes(pcm.tobytes())
