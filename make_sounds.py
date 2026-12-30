# Makes the sounds of Sticky Situation from noise and tones, so nothing here is anybody else's recording.  python make_sounds.py
import wave
import numpy as np
from scipy.signal import butter, sosfilt

RATE, rng = 48000, np.random.default_rng(6)

def save(name, x, peak=0.97, drive=1.6):
    x = np.tanh(drive * x / np.abs(x).max())
    x *= peak / np.abs(x).max()
    n = RATE // 200
    x[-n:] *= np.linspace(1, 0, n)
    with wave.open(f"StickySituationAudio/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes((x * 32767).astype("<i2").tobytes())

def noise(n, low, high):
    x = sosfilt(butter(3, [low, high], "band", fs=RATE, output="sos"), rng.standard_normal(n))
    return x / np.abs(x).max()

def blast(seconds, crack, body, rumble, low):
    t = np.arange(int(seconds * RATE)) / RATE
    x = crack * noise(len(t), 400, 7000) * np.exp(-t / 0.05)                          # the crack
    x += body * noise(len(t), 45, 420) * np.exp(-t / (seconds * 0.09))                # the body
    pitch = low + 55 * np.exp(-t / 0.22)
    x += 1.1 * np.sin(2 * np.pi * np.cumsum(pitch) / RATE) * np.exp(-t / (seconds * 0.13))    # the punch
    swell = 0.55 + 0.45 * noise(len(t), 0.4, 2.2)                                     # rolls on, never even
    x += rumble * noise(len(t), 24, 130) * swell * (1 - np.exp(-t / 0.3)) * np.exp(-t / (seconds * 0.3))
    return x * np.clip((seconds - t) / (seconds * 0.25), 0, 1)

t = np.arange(int(0.16 * RATE)) / RATE
tone = np.sign(np.sin(2 * np.pi * 1850 * t)) * 0.5 + np.sin(2 * np.pi * 1850 * t)
save("beep", sosfilt(butter(2, 6000, fs=RATE, output="sos"), tone) * np.minimum(1, np.minimum(t, t[-1] - t) / 0.004), 0.8)
save("boom", blast(4.5, 0.9, 1.0, 0.7, 34))

# The nuke, after the films with their own sound (Nevada, 1953): a crack like a rifle at the ear, a second one from the ground about a
# second later, then a roar that rolls away for half a minute. Far away the air has eaten everything above a few hundred hertz.
def nuke(seconds, far):
    t = np.arange(int(seconds * RATE)) / RATE
    x = np.zeros(len(t))
    for at, loud, top in (0, 1, 9000), (1.15, 0.6, 3000), (2.7, 0.42, 1300), (4.9, 0.34, 800), (8.3, 0.24, 600), (12.8, 0.16, 500):
        u = t[: len(t) - int(at * RATE)]
        hit = 2.4 * noise(len(u), 55, 420) * np.exp(-u / 0.9)
        hit += 1.0 * np.sin(2 * np.pi * np.cumsum(30 + 60 * np.exp(-u / 0.25)) / RATE) * np.exp(-u / 1.5)
        if far:
            hit *= 1 - np.exp(-u / 0.05)
        else:
            hit += 2.5 * noise(len(u), 300, top) * np.exp(-u / 0.09)
        x[len(t) - len(u):] += loud * hit
    gusts = 0.6 + 0.4 * noise(len(t), 0.5, 3)
    x += (1.4 if far else 2.4) * noise(len(t), 60, 260 if far else 1200) * gusts * (1 - np.exp(-t / 0.25)) * np.exp(-t / 6)
    x += 1.2 * noise(len(t), 28, 120) * (0.55 + 0.45 * noise(len(t), 0.3, 1.6)) * (1 - np.exp(-t / 0.4)) * np.exp(-t / (seconds * 0.35))
    for at in [] if far else 0.35 + 9 * rng.random(150) ** 2:    # what breaks round the player
        n = int(at * RATE)
        u = t[: int(0.25 * RATE)]
        x[n: n + len(u)] += 1.6 * rng.random() ** 2 * noise(len(u), 900, 9000) * np.exp(-u / rng.uniform(0.004, 0.05))
    return x * np.clip((seconds - t) / (seconds * 0.35), 0, 1)

save("nuke", nuke(28, False), drive=3)
save("nuke_far", nuke(36, True), drive=2.5)
