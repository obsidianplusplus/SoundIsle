"""Generate original 32-second instrumental previews. No network or external audio assets.

Only needed to regenerate the bundled WAV files; the app itself has no Python dependency.
"""
from pathlib import Path
import math
import random
import struct
import wave

ROOT = Path(__file__).resolve().parents[1] / "App" / "Resources"
RATE = 22050
SECONDS = 32
TAU = math.tau


def render(name, notes, seed):
    rng = random.Random(seed)
    phases = [rng.random() * TAU for _ in notes]
    buffer = bytearray()
    noise = 0.0
    for index in range(RATE * SECONDS):
        t = index / RATE
        envelope = min(1, t / 2.5) * min(1, (SECONDS - t) / 4)
        left = 0.0
        right = 0.0
        for voice, (frequency, phase) in enumerate(zip(notes, phases)):
            swell = 0.55 + 0.35 * math.sin(t * 0.36 + voice)
            tone = math.sin(TAU * frequency * t + phase)
            tone += 0.14 * math.sin(TAU * frequency * 2 * t + phase)
            tone += 0.05 * math.sin(TAU * frequency * 3 * t + phase)
            pan = voice / max(1, len(notes) - 1)
            left += tone * swell * (0.75 - pan * 0.35)
            right += tone * swell * (0.4 + pan * 0.35)
        noise = noise * 0.985 + rng.uniform(-1, 1) * 0.015
        sea = noise * (0.35 + 0.2 * math.sin(t * 0.5))
        # Soft, sparse bell whose envelope restarts every four seconds.
        step = int(t // 4) % len(notes)
        bell = math.sin(TAU * notes[step] * 2 * t) * math.exp(-(t % 4) * 1.7) * 0.14
        gain = 0.18 * envelope / len(notes)
        for sample in (left + sea + bell, right + sea + bell):
            buffer.extend(struct.pack("<h", int(max(-0.95, min(0.95, sample * gain)) * 32767)))
    with wave.open(str(ROOT / f"{name}.wav"), "wb") as output:
        output.setnchannels(2)
        output.setsampwidth(2)
        output.setframerate(RATE)
        output.writeframes(buffer)


if __name__ == "__main__":
    ROOT.mkdir(parents=True, exist_ok=True)
    render("Tide", [130.8128, 195.9977, 261.6256, 329.6276], 17)
    render("Orbit", [110, 164.8138, 220, 261.6256], 31)
    render("Dawn", [146.8324, 220, 293.6648, 369.9944], 43)
    print("Generated Tide.wav, Orbit.wav, Dawn.wav (original instrumental previews).")
