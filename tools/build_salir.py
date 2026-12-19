#!/usr/bin/env python3
"""Genera el sonido de salir de un cuerpo: variantes distorsionadas de los cuatro
efectos «salir_*» originales, una detrás de otra en un solo WAV.

Uso:  python3 tools/build_salir.py   (desde cualquier sitio; necesita numpy)

Cada variante ocupa un hueco de SLOT segundos; el catálogo de
Scripts/Audio/sfx.gd (Id.EJECT) elige un hueco al azar cada vez y le baila el
tono, así que no suena dos veces igual. El volumen final lo pone el catálogo.
"""
import os
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SFX = os.path.join(HERE, "..", "Art", "SFX SHIFT", "SFX SHIFT")
STATIC = os.path.join(SFX, "salir_mixkit-glitch-static-1457.wav")
ELECTRIC = os.path.join(SFX, "salir_mixkit-small-electric-glitch-2595.wav")
BUZZ = os.path.join(SFX, "salir_mixkit-electric-buzz-glitch-2594.wav")
ROAR = os.path.join(SFX, "salir_mixkit-glitch-roar-1033.wav")
OUT = os.path.join(SFX, "salir_distorsionado.wav")
RATE = 22050
SLOT = 0.6          # segundos por variante (sonido + silencio)
LEVEL = 0.12        # RMS de cada variante: todas suenan igual de fuerte


def load(path):
    with wave.open(path) as source:
        data = np.frombuffer(source.readframes(source.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0
        data = data.reshape(-1, source.getnchannels()).mean(axis=1)
        step = source.getframerate() // RATE
    return data[::step]


def cut(x, start, length):
    return x[int(start * RATE):int((start + length) * RATE)].copy()


def crush(x, bits, hold):
    """Menos bits y menos frecuencia de muestreo: suena a dato roto."""
    x = np.repeat(x[::hold], hold)[:len(x)]
    levels = 2 ** (bits - 1)
    return np.round(x * levels) / levels


def drive(x, amount):
    return np.tanh(x / max(np.abs(x).max(), 1e-6) * amount)


def ring(x, hz):
    return x * np.sin(2.0 * np.pi * hz * np.arange(len(x)) / RATE)


def stutter(x, piece, repeats):
    """Repite el arranque varias veces antes de dejarlo seguir."""
    head = x[:int(piece * RATE)]
    return np.concatenate([head] * repeats + [x])


static = load(STATIC)
electric = load(ELECTRIC)
buzz = load(BUZZ)
roar = load(ROAR)
variants = [
    crush(drive(cut(static, 0.0, 0.5), 5.0), 6, 2),              # estática aplastada
    drive(cut(static, 0.12, 0.38)[::-1], 9.0),                   # estática al revés, saturada
    crush(drive(cut(electric, 0.0, 0.45), 6.0), 5, 3),           # chispazo de altavoz roto
    crush(ring(cut(electric, 0.15, 0.35), 190.0), 6, 2),         # chispazo metálico
    crush(stutter(drive(cut(electric, 0.3, 0.2), 7.0), 0.04, 3), 6, 2),   # chispazo tartamudo
    drive(ring(cut(static, 0.3, 0.25), 420.0), 4.0) + 0.6 * crush(cut(electric, 0.0, 0.25), 4, 4),  # mezcla
    crush(drive(cut(buzz, 0.0, 0.25), 3.0), 7, 2),               # zumbido doble
    drive(ring(cut(buzz, 0.1, 0.15), 310.0), 4.0),               # zumbido corto metálico
    crush(drive(cut(roar, 0.0, 0.5), 3.0), 7, 2),                # rugido roto
    drive(cut(roar, 0.2, 0.3)[::-1], 5.0),                       # rugido al revés
    crush(stutter(drive(cut(roar, 0.0, 0.12), 4.0), 0.03, 3), 6, 3),   # rugido tartamudo
]

slot = int(SLOT * RATE)
out = np.zeros(slot * len(variants))
for index, x in enumerate(variants):
    x = x[:slot - int(0.05 * RATE)]
    x = np.convolve(x, [0.25, 0.5, 0.25], mode="same")   # lima el siseo más agudo
    fade = int(0.006 * RATE)
    tail = min(int(0.08 * RATE), len(x))
    x[:fade] *= np.linspace(0.0, 1.0, fade)
    x[-tail:] *= np.linspace(1.0, 0.0, tail)
    x *= LEVEL / max(np.sqrt((x ** 2).mean()), 1e-6)
    x = np.clip(x, -0.95, 0.95)
    out[index * slot:index * slot + len(x)] = x
    print("variante %d: %.2f s en %.2f" % (index, len(x) / RATE, index * SLOT))

with wave.open(OUT, "wb") as target:
    target.setnchannels(1)
    target.setsampwidth(2)
    target.setframerate(RATE)
    target.writeframes((out * 32767).astype(np.int16).tobytes())
print("guardado", os.path.normpath(OUT))
