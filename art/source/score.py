"""Render the two original 16-bar loops using NumPy and FFmpeg (libvorbis)."""
from pathlib import Path
import subprocess
import sys
import numpy as np

RATE = 32000
OUT = Path(__file__).resolve().parents[2] / "assets/audio/score"
TAU = 2 * np.pi


def render(ready):
    rng = np.random.default_rng(712)
    beat = 60 / (96 if ready else 64)
    mix = np.zeros((round(64 * beat * RATE), 2))

    def play(at, sound, level, pan=0):
        # Wrap tails around the loop point including the last bar's echoes.
        start = round(at * beat * RATE) % len(mix)
        stereo = level * sound[:, None] * np.sqrt([1 - pan, 1 + pan])
        n = min(len(sound), len(mix) - start)
        mix[start:start + n] += stereo[:n]
        mix[:len(sound) - n] += stereo[n:]

    def note(at, midi, voice, level, pan=0):
        freq = 440 * 2 ** ((midi - 69) / 12)
        t = np.arange(int(RATE * dict(bow=5, bass=2, wire=3, rim=0.13)[voice])) / RATE
        phase = TAU * freq * t
        if voice == "bow":
            env = np.sin(np.pi * t / 5) ** 2
            s = (np.sin(phase + 0.19 * np.sin(12 * t)) + 0.55 * np.sin(1.004 * phase)
                 + 0.22 * np.sin(2 * phase)) * env
        elif voice == "bass":
            s = (np.sin(phase) + 0.42 * np.sin(2 * phase)) * np.exp(-t * (6 if ready else 3))
        elif voice == "wire":
            s = (np.sin(phase) + np.exp(-4*t) * (0.64*np.sin(2.006*phase)
                 + 0.35*np.sin(3.023*phase)) + 0.13*np.sin(0.5*phase)) * np.exp(-2.6*t)
            play(at + 0.75, s, level * 0.21, -pan)
            play(at + 1.5, s, level * 0.08, pan)
        else:
            s = (rng.normal(size=len(t))*0.32 + np.sin(phase)) * np.exp(-54*t)
        s *= np.minimum(1, t*500) * np.minimum(1, (t[-1]-t)*80)
        play(at, s, level, pan)

    # Low D pedal with answering semitones. Leave space between phrases for calls.
    roots = [38, 38, 34, 33, 38, 41, 39, 33, 31, 34, 38, 36, 34, 39, 33, 33]
    phrases = [
        [(0, 62), (1.5, 65), (2, 64)], [(2.5, 57)], [(0, 62), (0.75, 65), (3, 69)],
        [(1, 67), (1.5, 64)], [], [(0.5, 69), (1, 72), (2.5, 69)], [(1, 70), (2, 67)],
        [(0, 64), (3.5, 61)], [(0, 62), (1.5, 58)], [(2, 65), (2.75, 67), (3, 69)],
        [(0.5, 76), (2, 74)], [(1.5, 72), (3, 67)], [(0, 65), (1, 62), (2.5, 57)],
        [(1, 58), (2.5, 63)], [(0, 64), (1.5, 61)], [(2.75, 57)]]
    for bar, root in enumerate(roots):
        at = bar * 4
        note(at - 1, root + 12, "bow", 0.092, -0.45)
        note(at - 0.5, root + 19, "bow", 0.063, 0.45)
        note(at, root, "bass", 0.37)
        for offset, pitch in phrases[bar]:
            note(at + offset, pitch, "wire", 0.19, 0.27 if bar % 2 else -0.27)
        if ready:
            for step, interval in [(0.75, 12), (1.5, 7), (2, 0), (2.75, 12), (3.5, 7)]:
                note(at + step, root + interval, "bass", 0.20)
            for step in [1, 1.75, 3, 3.5]:
                note(at + step, 82, "rim", 0.11 if step % 1 else 0.19, -0.3)
            note(at + 3.75, root + 24, "wire", 0.088, 0.55)
        else:
            note(at + 2.5, root + 12, "bass", 0.11)
            note(at + 3, 74, "rim", 0.065, 0.37)
    mix += np.roll(mix[:, ::-1], round(0.153 * RATE), axis=0) * 0.15
    mix = np.tanh(mix * 1.8) * 0.87
    OUT.mkdir(parents=True, exist_ok=True)
    subprocess.run([sys.argv[1] if len(sys.argv) > 1 else "ffmpeg", "-v", "error", "-y",
                    "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", str(OUT / ("stake.ogg" if ready else "felt.ogg"))],
                   input=mix.astype("<f4").tobytes(), check=True)


if __name__ == "__main__":
    render(False)
    render(True)
