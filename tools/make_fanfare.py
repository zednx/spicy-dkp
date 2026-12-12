#!/usr/bin/env python3
"""Draws the roll fanfares: SpicyLootRolls/Media/Fanfare/fanfare.ogg (a rolled 100: a short brass
fanfare) and sad.ogg (a rolled 1: a sad trombone, wah wah wah wahhh). Our own, synthesised here, so
free to ship. Needs numpy and ffmpeg.  python3 tools/make_fanfare.py"""
import os
import subprocess
import tempfile
import wave

import numpy as np

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "SpicyLootRolls", "Media", "Fanfare")


def brass(freq, secs, vibrato=0.0, bend=0.0, bright=1.0):
    """A brassy note: harmonics that open up as it swells, an optional vibrato and pitch bend."""
    t = np.arange(int(RATE * secs)) / RATE
    f = freq * (1 + bend * t / max(secs, 1e-6)) * (1 + vibrato * np.sin(2 * np.pi * 5.5 * t) * np.minimum(t / 0.25, 1))
    phase = 2 * np.pi * np.cumsum(f) / RATE
    swell = np.minimum(t / 0.06, 1)
    out = np.zeros_like(t)
    for h in range(1, 12):
        amp = (1 / h) * (swell ** (0.5 + h * 0.25 / bright))
        out += amp * np.sin(h * phase)
    release = np.minimum((secs - t) / 0.08, 1)
    return out * np.clip(release, 0, 1)


def place(track, sound, at):
    i = int(at * RATE)
    track[i:i + len(sound)] += sound[: max(0, len(track) - i)]


def note(name):
    names = {"C": -9, "D": -7, "E": -5, "F": -4, "G": -2, "A": 0, "B": 2}
    base, octave = name[0], int(name[-1])
    semis = names[base] + (1 if "#" in name else -1 if "b" in name[1:-1] else 0) + (octave - 4) * 12
    return 440 * 2 ** (semis / 12)


def fanfare():
    track = np.zeros(int(RATE * 1.9))
    # da-da-da DAAA: G4 G4 G4 C5, then a held chord
    for at, n, d in ((0.0, "G4", 0.14), (0.16, "G4", 0.14), (0.32, "G4", 0.14), (0.48, "C5", 1.3)):
        place(track, brass(note(n), d, vibrato=0.004 if d > 1 else 0, bright=1.4), at)
    for n in ("E4", "G4"):
        place(track, 0.6 * brass(note(n), 1.3, vibrato=0.004, bright=1.2), 0.48)
    return track


def sad():
    track = np.zeros(int(RATE * 2.6))
    # wah wah wah wahhhh: Bb3 A3 Ab3 G3, the last one long, wobbling and sagging
    steps = (("Bb3", 0.0, 0.42), ("A3", 0.48, 0.42), ("Ab3", 0.96, 0.42))
    for n, at, d in steps:
        place(track, brass(note(n), d, bend=-0.01, bright=0.7), at)
    place(track, brass(note("G3"), 1.5, vibrato=0.03, bend=-0.03, bright=0.7), 1.44)
    return track


def write(name, track):
    track = track / np.max(np.abs(track)) * 0.85
    pcm = (track * 32767).astype(np.int16)
    os.makedirs(OUT, exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        path = tmp.name
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())
    out = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", path, "-c:a", "libvorbis", "-q:a", "5", out], check=True)
    os.remove(path)
    print("wrote", os.path.normpath(out))


if __name__ == "__main__":
    write("fanfare", fanfare())
    write("sad", sad())
