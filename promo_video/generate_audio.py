"""
Sintetizador 100% original (libre de derechos) de música épica navideña de carreras
y efectos de sonido sincronizados (SFX) para el tráiler de Carreras de Trineos.

Genera `work/trailer_audio.wav` (48 kHz, estéreo 16-bit PCM) a partir de la duración
y los marcadores exactos de `work/timeline.json`.
"""

import json
import math
import os
import random
import struct
import wave

SAMPLE_RATE = 48000
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
WORK_DIR = os.path.join(SCRIPT_DIR, "work")
TIMELINE_PATH = os.path.join(WORK_DIR, "timeline.json")
OUT_WAV = os.path.join(WORK_DIR, "trailer_audio.wav")


def midi_to_hz(note: float) -> float:
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))


def clamp(v: float) -> float:
    return max(-0.98, min(0.98, v))


def add_bell_note(buf_l, buf_r, start_s, dur_s, midi_note, amp=0.16, pan=0.0):
    """Campana navideña brillante (síntesis FM aditiva cálida)."""
    f = midi_to_hz(midi_note)
    n0 = int(start_s * SAMPLE_RATE)
    n_len = int(dur_s * SAMPLE_RATE)
    g_l = math.cos((pan + 1.0) * math.pi * 0.25)
    g_r = math.sin((pan + 1.0) * math.pi * 0.25)
    total = len(buf_l)
    for i in range(n_len):
        idx = n0 + i
        if idx < 0 or idx >= total:
            continue
        t = i / SAMPLE_RATE
        env = min(1.0, t / 0.008) * math.exp(-t * (4.2 / max(0.25, dur_s)))
        sig = (
            0.65 * math.sin(2.0 * math.pi * f * t)
            + 0.25 * math.sin(2.0 * math.pi * f * 2.0 * t) * math.exp(-t * 4.5)
            + 0.14 * math.sin(2.0 * math.pi * f * 3.01 * t) * math.exp(-t * 7.5)
        )
        v = sig * env * amp
        buf_l[idx] += v * g_l
        buf_r[idx] += v * g_r


def add_brass_chord(buf_l, buf_r, start_s, dur_s, notes, amp=0.075):
    """Acorde épico de metales / cuerdas navideñas cálidas."""
    n0 = int(start_s * SAMPLE_RATE)
    n_len = int(dur_s * SAMPLE_RATE)
    total = len(buf_l)
    freqs = [midi_to_hz(m) for m in notes]
    for i in range(n_len):
        idx = n0 + i
        if idx < 0 or idx >= total:
            continue
        t = i / SAMPLE_RATE
        att = min(1.0, t / 0.08)
        rel = min(1.0, max(0.0, (dur_s - t) / 0.12))
        env = att * rel
        sl = 0.0
        sr = 0.0
        for k, f in enumerate(freqs):
            det = 1.0 + (0.0025 if k % 2 == 0 else -0.0025)
            w = (
                0.65 * math.sin(2.0 * math.pi * f * t)
                + 0.22 * math.sin(2.0 * math.pi * f * 2.0 * t)
                + 0.10 * math.sin(2.0 * math.pi * f * 3.0 * t)
            )
            w2 = 0.65 * math.sin(2.0 * math.pi * f * det * t)
            sl += (w + 0.4 * w2)
            sr += (w2 + 0.4 * w)
        scale = (env * amp) / max(1, len(freqs))
        buf_l[idx] += sl * scale
        buf_r[idx] += sr * scale


def add_bass_note(buf_l, buf_r, start_s, dur_s, midi_note, amp=0.14):
    f = midi_to_hz(midi_note)
    n0 = int(start_s * SAMPLE_RATE)
    n_len = int(dur_s * SAMPLE_RATE)
    total = len(buf_l)
    for i in range(n_len):
        idx = n0 + i
        if idx < 0 or idx >= total:
            continue
        t = i / SAMPLE_RATE
        env = min(1.0, t / 0.01) * math.exp(-t * 3.2) * min(1.0, (dur_s - t) / 0.03)
        sig = 0.78 * math.sin(2.0 * math.pi * f * t) + 0.25 * math.sin(4.0 * math.pi * f * t)
        v = sig * env * amp
        buf_l[idx] += v
        buf_r[idx] += v


def add_kick(buf_l, buf_r, start_s, amp=0.28):
    n0 = int(start_s * SAMPLE_RATE)
    n_len = int(0.18 * SAMPLE_RATE)
    total = len(buf_l)
    phase = 0.0
    for i in range(n_len):
        idx = n0 + i
        if idx < 0 or idx >= total:
            continue
        t = i / SAMPLE_RATE
        freq = 145.0 * math.exp(-t * 28.0) + 46.0
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        env = math.exp(-t * 18.0)
        v = math.sin(phase) * env * amp
        buf_l[idx] += v
        buf_r[idx] += v


def add_sleigh_bell(buf_l, buf_r, start_s, amp=0.055, pan=0.0):
    """Cascabeles navideños (jingle bells rítmicos)."""
    rng = random.Random(int(start_s * 1000) + 17)
    n0 = int(start_s * SAMPLE_RATE)
    n_len = int(0.085 * SAMPLE_RATE)
    total = len(buf_l)
    g_l = 0.7 + 0.3 * (-pan)
    g_r = 0.7 + 0.3 * (pan)
    for i in range(n_len):
        idx = n0 + i
        if idx < 0 or idx >= total:
            continue
        t = i / SAMPLE_RATE
        env = min(1.0, t / 0.004) * math.exp(-t * 34.0)
        shimmer = (
            math.sin(2.0 * math.pi * 4320.0 * t)
            + 0.8 * math.sin(2.0 * math.pi * 5780.0 * t)
            + 0.6 * math.sin(2.0 * math.pi * 7410.0 * t)
            + 0.5 * (rng.random() * 2.0 - 1.0)
        )
        v = shimmer * env * amp * 0.35
        buf_l[idx] += v * g_l
        buf_r[idx] += v * g_r


def add_whoosh(buf_l, buf_r, start_s, dur_s=0.45, amp=0.16, rising=True):
    """Efecto de sonido: barrido/aceleración de transición o turbo."""
    rng = random.Random(int(start_s * 1000) + 99)
    n0 = int(start_s * SAMPLE_RATE)
    n_len = int(dur_s * SAMPLE_RATE)
    total = len(buf_l)
    lp = 0.0
    for i in range(n_len):
        idx = n0 + i
        if idx < 0 or idx >= total:
            continue
        p = i / n_len
        env = math.sin(p * math.pi)
        cutoff = (0.04 + 0.32 * p) if rising else (0.36 - 0.30 * p)
        noise = rng.random() * 2.0 - 1.0
        lp += cutoff * (noise - lp)
        tone = math.sin(2.0 * math.pi * (180 + (520 * p if rising else 520 * (1 - p))) * (i / SAMPLE_RATE))
        v = (lp * 0.75 + tone * 0.25) * env * amp
        buf_l[idx] += v
        buf_r[idx] += v


def add_countdown_beeps(buf_l, buf_r, start_s):
    """Sonido clásico 3 - 2 - 1 - ¡YA! de carreras arcade."""
    for step, (offset, note, dur, amp) in enumerate([
        (0.00, 69, 0.20, 0.22),  # 3
        (0.65, 69, 0.20, 0.22),  # 2
        (1.30, 69, 0.20, 0.22),  # 1
        (1.95, 81, 0.55, 0.28),  # ¡YA!
    ]):
        add_bell_note(buf_l, buf_r, start_s + offset, dur, note, amp=amp)


def add_power_sfx(buf_l, buf_r, start_s, kind="turbo"):
    if kind == "lightning":
        add_whoosh(buf_l, buf_r, start_s, dur_s=0.55, amp=0.26, rising=False)
        add_kick(buf_l, buf_r, start_s, amp=0.35)
    elif kind == "star":
        for k, n in enumerate([72, 76, 79, 84, 88, 91]):
            add_bell_note(buf_l, buf_r, start_s + k * 0.075, 0.35, n, amp=0.18, pan=(k % 2) * 0.6 - 0.3)
    elif kind == "snowball":
        add_whoosh(buf_l, buf_r, start_s, dur_s=0.30, amp=0.20, rising=True)
        add_kick(buf_l, buf_r, start_s + 0.65, amp=0.30)
    else:
        add_whoosh(buf_l, buf_r, start_s, dur_s=0.65, amp=0.22, rising=True)
        add_bell_note(buf_l, buf_r, start_s + 0.05, 0.35, 84, amp=0.16)


def add_fanfare(buf_l, buf_r, start_s):
    """Fanfarria victoriosa final navideña."""
    seq = [
        (0.00, 72, 0.22),
        (0.20, 76, 0.22),
        (0.40, 79, 0.22),
        (0.62, 84, 1.35),
    ]
    for off, n, d in seq:
        add_bell_note(buf_l, buf_r, start_s + off, d, n, amp=0.22)
    add_brass_chord(buf_l, buf_r, start_s + 0.62, 2.8, [48, 60, 64, 67, 72], amp=0.22)


def main():
    with open(TIMELINE_PATH, "r", encoding="utf-8") as f:
        tl = json.load(f)

    total_sec = float(tl["totalDuration"])
    total_samples = int((total_sec + 0.5) * SAMPLE_RATE)
    buf_l = [0.0] * total_samples
    buf_r = [0.0] * total_samples

    # Progresión musical navideña alegre y épica (Do Mayor -> Sol -> La menor -> Fa -> Do -> Fa -> Sol -> Do)
    bpm = 136.0
    beat = 60.0 / bpm
    chords = [
        ([48, 60, 64, 67], 36),  # C
        ([43, 59, 62, 67], 43),  # G
        ([45, 57, 60, 64], 45),  # Am
        ([41, 57, 60, 65], 41),  # F
        ([48, 60, 64, 67], 36),  # C
        ([41, 57, 60, 65], 41),  # F
        ([43, 59, 62, 67], 43),  # G
        ([48, 60, 64, 67], 36),  # C
    ]

    # Motivo melódico navideño original (alegre, enérgico, estilo arcade invernal)
    melody_bar_patterns = [
        [(0.0, 76, 0.45), (0.5, 79, 0.45), (1.0, 84, 0.75), (2.0, 83, 0.45), (2.5, 79, 0.45), (3.0, 76, 0.75)],
        [(0.0, 74, 0.45), (0.5, 79, 0.45), (1.0, 83, 0.75), (2.0, 81, 0.45), (2.5, 79, 0.45), (3.0, 74, 0.75)],
        [(0.0, 72, 0.45), (0.5, 76, 0.45), (1.0, 81, 0.75), (2.0, 79, 0.45), (2.5, 76, 0.45), (3.0, 72, 0.75)],
        [(0.0, 77, 0.45), (0.5, 81, 0.45), (1.0, 84, 0.75), (2.0, 81, 0.45), (2.5, 79, 0.45), (3.0, 77, 0.75)],
    ]

    bar_len = beat * 4.0
    num_bars = int(total_sec / bar_len) + 1

    for bar in range(num_bars):
        t_bar = bar * bar_len
        if t_bar >= total_sec - 1.5:
            break

        # Dinámica creciente a lo largo del tráiler (intro suave -> carrera a tope!)
        progress = t_bar / max(1.0, total_sec)
        energy = 0.60 if progress < 0.12 else (0.82 if progress < 0.52 else 1.0)

        chord_notes, bass_root = chords[bar % len(chords)]
        add_brass_chord(buf_l, buf_r, t_bar, bar_len * 0.96, chord_notes, amp=0.11 * energy)

        # Bajo rítmico pulsante
        for b in range(4):
            note = bass_root if b % 2 == 0 else bass_root + 12
            add_bass_note(buf_l, buf_r, t_bar + b * beat, beat * 0.85, note, amp=0.15 * energy)
            if progress >= 0.10:
                add_kick(buf_l, buf_r, t_bar + b * beat, amp=0.25 * energy)

        # Cascabeles navideños (corcheas alegres!)
        for e in range(8):
            pan = -0.35 if e % 2 == 0 else 0.35
            add_sleigh_bell(buf_l, buf_r, t_bar + e * (beat * 0.5), amp=(0.06 if e % 2 == 0 else 0.038) * energy, pan=pan)

        # Melodía navideña brillante en campanas
        pat = melody_bar_patterns[bar % len(melody_bar_patterns)]
        for off_b, note, dur_b in pat:
            add_bell_note(
                buf_l, buf_r,
                t_bar + off_b * beat,
                dur_b * beat,
                note,
                amp=0.14 * energy,
                pan=math.sin(bar + off_b) * 0.25,
            )

    # Efectos de sonido sincronizados con las escenas y poderes del tráiler!
    for cue in tl.get("sfxCues", []):
        t = float(cue["t"])
        kind = cue["kind"]
        if kind == "whoosh":
            add_whoosh(buf_l, buf_r, t, dur_s=0.45, amp=0.18, rising=True)
        elif kind == "countdown":
            add_countdown_beeps(buf_l, buf_r, t)
        elif kind == "fanfare":
            add_fanfare(buf_l, buf_r, t)
        else:
            add_power_sfx(buf_l, buf_r, t, kind=kind)

    # Fade-in inicial (0.6s) y fade-out suave final (2.2s)
    fade_in = int(0.6 * SAMPLE_RATE)
    fade_out = int(2.2 * SAMPLE_RATE)
    for i in range(min(fade_in, total_samples)):
        g = i / fade_in
        buf_l[i] *= g
        buf_r[i] *= g
    for i in range(min(fade_out, total_samples)):
        idx = total_samples - 1 - i
        g = i / fade_out
        buf_l[idx] *= g
        buf_r[idx] *= g

    # Escribir WAV estéreo 16-bit
    os.makedirs(WORK_DIR, exist_ok=True)
    with wave.open(OUT_WAV, "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        frames = bytearray()
        for i in range(total_samples):
            vl = int(clamp(buf_l[i]) * 32767.0)
            vr = int(clamp(buf_r[i]) * 32767.0)
            frames += struct.pack("<hh", vl, vr)
        wf.writeframes(frames)

    print(f"🎵 Audio generado ({total_sec:.1f}s estéreo 48kHz + SFX): {OUT_WAV}")


if __name__ == "__main__":
    main()
