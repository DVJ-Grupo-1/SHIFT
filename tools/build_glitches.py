#!/usr/bin/env python3
"""Genera, a partir de los efectos originales, dos sonidos del juego:

  menu_hackeo_bucle.wav   zumbido que se mantiene mientras hackeas el rótulo
                          del menú: un tramo parejo del original, recortado y
                          con los extremos fundidos para que el bucle no salte.
  glitch_general.wav      fallos cortos de uso general (Id.GLITCH), una
                          variante detrás de otra en huecos de SLOT segundos.

Uso:  python3 tools/build_glitches.py   (desde cualquier sitio; necesita numpy)

El volumen final y el baile de tono los pone el catálogo de Scripts/Audio/sfx.gd.
"""
import os
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SFX = os.path.join(HERE, "..", "Art", "SFX SHIFT", "SFX SHIFT")
RATE = 22050
SLOT = 0.5          # segundos por variante de glitch (sonido + silencio)
LEVEL = 0.12        # RMS de cada variante: todas suenan igual de fuerte


def load(name):
    with wave.open(os.path.join(SFX, name)) as source:
        raw = source.readframes(source.getnframes())
        if source.getsampwidth() == 3:   # 24 bits: tres bytes por muestra
            b = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 3).astype(np.int32)
            data = (b[:, 0] | (b[:, 1] << 8) | (b[:, 2] << 16)).astype(np.float64)
            data = np.where(data >= 2 ** 23, data - 2 ** 24, data) / 2 ** 23
        else:
            data = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
        data = data.reshape(-1, source.getnchannels()).mean(axis=1)
        step = source.getframerate() // RATE
    return data[::step]


def save(name, x):
    path = os.path.join(SFX, name)
    with wave.open(path, "wb") as target:
        target.setnchannels(1)
        target.setsampwidth(2)
        target.setframerate(RATE)
        target.writeframes((np.clip(x, -0.95, 0.95) * 32767).astype(np.int16).tobytes())
    print("guardado", os.path.normpath(path), "%.2f s" % (len(x) / RATE))


def cut(x, start, length):
    return x[int(start * RATE):int((start + length) * RATE)].copy()


def crush(x, bits, hold):
    x = np.repeat(x[::hold], hold)[:len(x)]
    levels = 2 ** (bits - 1)
    return np.round(x * levels) / levels


def drive(x, amount):
    return np.tanh(x / max(np.abs(x).max(), 1e-6) * amount)


def ring(x, hz):
    return x * np.sin(2.0 * np.pi * hz * np.arange(len(x)) / RATE)


def stutter(x, piece, repeats):
    head = x[:int(piece * RATE)]
    return np.concatenate([head] * repeats + [x])


def soften(x):
    return np.convolve(x, [0.25, 0.5, 0.25], mode="same")


def level(x, rms=LEVEL):
    return x * rms / max(np.sqrt((x ** 2).mean()), 1e-6)


# --- Bucle del hackeo del menú ------------------------------------------------
buzz = load("MENU_mixkit-robotic-insect-buzz-332.wav")
body = cut(buzz, 0.5, 2.4)                      # sin el arranque ni la cola muda
# El original sube y baja mucho: se iguala con su propia envolvente para que
# al repetirse no se note dónde empieza la vuelta
window = int(0.12 * RATE)
envelope = np.sqrt(np.convolve(body ** 2, np.ones(window) / window, mode="same"))
body = body / np.maximum(envelope, 0.25 * envelope.mean())
body = soften(drive(body, 1.6))
# Los últimos FADE segundos se funden sobre el principio: el final enlaza con
# lo que venía justo antes del inicio y el bucle queda sin costura
fade = int(0.3 * RATE)
ramp = np.linspace(0.0, 1.0, fade)
loop = body[:-fade].copy()
loop[:fade] = loop[:fade] * np.sqrt(ramp) + body[-fade:] * np.sqrt(1.0 - ramp)
save("menu_hackeo_bucle.wav", level(loop, 0.1))

# --- Glitches de uso general --------------------------------------------------
trailer = load("mixkit-cinematic-glitch-trailer-1021.wav")
robot = load("mixkit-robotic-glitch-1035.wav")
variants = [
    crush(drive(cut(trailer, 0.1, 0.4), 2.5), 7, 2),             # golpe de fallo entero
    drive(cut(trailer, 0.3, 0.2)[::-1], 3.0),                    # cola al revés
    crush(stutter(drive(cut(trailer, 0.1, 0.12), 3.0), 0.03, 3), 6, 2),   # arranque tartamudo
    drive(cut(robot, 0.1, 0.36), 2.5),                           # parloteo robótico
    crush(drive(cut(robot, 0.55, 0.36), 3.0), 6, 3),             # parloteo roto
    drive(ring(cut(robot, 0.15, 0.2), 260.0), 3.5),              # parloteo metálico
    crush(cut(robot, 0.6, 0.18)[::-1], 5, 3) * 1.0,              # chasquido al revés
]
slot = int(SLOT * RATE)
out = np.zeros(slot * len(variants))
for index, x in enumerate(variants):
    x = soften(x[:slot - int(0.05 * RATE)])
    attack = int(0.006 * RATE)
    tail = min(int(0.07 * RATE), len(x))
    x[:attack] *= np.linspace(0.0, 1.0, attack)
    x[-tail:] *= np.linspace(1.0, 0.0, tail)
    x = level(x)
    out[index * slot:index * slot + len(x)] = x
    print("glitch %d: %.2f s en %.2f" % (index, len(x) / RATE, index * SLOT))
save("glitch_general.wav", out)
