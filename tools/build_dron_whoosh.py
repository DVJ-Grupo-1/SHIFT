#!/usr/bin/env python3
"""Genera el whoosh distorsionado de la embestida del dron.

Uso:  python3 tools/build_dron_whoosh.py   (desde cualquier sitio; necesita
gst-launch-1.0 y numpy)

Toma el paso del whoosh original, lo satura, le baja la resolución (bits y
frecuencia de muestreo) para que suene a altavoz roto y lo guarda como WAV junto
al resto de efectos. El volumen final lo pone el catálogo de Scripts/Audio/sfx.gd.
"""
import os
import subprocess
import tempfile
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SFX = os.path.join(HERE, "..", "Art", "SFX SHIFT", "SFX SHIFT")
SOURCE = os.path.join(SFX, "biww-whoosh-fly-by-sound-effect-561945.mp3")
OUT = os.path.join(SFX, "dron_whoosh_distorsionado.wav")
RATE = 22050
START, LENGTH = 0.06, 0.7      # el paso en sí, sin el silencio de antes ni la cola
DRIVE = 14.0                   # saturación
BITS = 5                       # resolución tras el aplastado
HOLD = 3                       # cada muestra se repite HOLD veces (~7 kHz)

with tempfile.TemporaryDirectory() as tmp:
    raw = os.path.join(tmp, "whoosh.wav")
    subprocess.run(["gst-launch-1.0", "-q", "filesrc", "location=" + SOURCE, "!", "decodebin", "!",
        "audioconvert", "!", "audioresample", "!", "audio/x-raw,format=S16LE,channels=1,rate=%d" % RATE,
        "!", "wavenc", "!", "filesink", "location=" + raw], check=True)
    with wave.open(raw) as source:
        x = np.frombuffer(source.readframes(source.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0

x = x[int(START * RATE):int((START + LENGTH) * RATE)]
x /= max(np.abs(x).max(), 1e-6)
x = np.tanh(x * DRIVE)                                   # saturación dura
x = np.repeat(x[::HOLD], HOLD)[:len(x)]                  # menos frecuencia de muestreo
levels = 2 ** (BITS - 1)
x = np.round(x * levels) / levels                        # menos bits
x = np.convolve(x, [0.25, 0.5, 0.25], mode="same")       # lima el siseo más agudo
fade = int(0.02 * RATE)
x[:fade] *= np.linspace(0.0, 1.0, fade)
x[-fade * 4:] *= np.linspace(1.0, 0.0, fade * 4)
x *= 0.7 / max(np.abs(x).max(), 1e-6)

with wave.open(OUT, "wb") as out:
    out.setnchannels(1)
    out.setsampwidth(2)
    out.setframerate(RATE)
    out.writeframes((x * 32767).astype(np.int16).tobytes())
print("guardado", os.path.normpath(OUT), "%.2f s, rms %.3f" % (len(x) / RATE, np.sqrt((x ** 2).mean())))
