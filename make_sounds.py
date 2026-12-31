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

# The film: what one hears of the plane and its bomb ------------------------------------------------
# Four old jet engines from the side: a deep roar that never stands still, and the thin whistle of their fans. Loud everywhere, so the distance can
# do the rest. It comes up in the first second and dies away in the last three.
def plane(seconds):
    t = np.arange(int(seconds * RATE)) / RATE
    x = 1.5 * noise(len(t), 40, 260) * (0.75 + 0.25 * noise(len(t), 0.7, 6))
    x += 0.8 * noise(len(t), 260, 1400) * (0.8 + 0.2 * noise(len(t), 2, 14))
    x += 0.25 * noise(len(t), 1400, 6500)
    for f, loud in (2110, 0.05), (2143, 0.05), (2590, 0.035), (3170, 0.02):    # the fans, not quite in tune
        x += loud * np.sin(2 * np.pi * np.cumsum(f * (1 + 0.004 * noise(len(t), 0.2, 2))) / RATE)
    x += 0.35 * np.sin(2 * np.pi * np.cumsum(58 + 1.5 * noise(len(t), 0.3, 2)) / RATE)
    pitch = 1.05 - 0.27 * np.tanh((t - 3.2) / 0.28)    # 3.2 seconds after the start it flies past the camera, and the tone drops
    x = np.interp(np.cumsum(pitch) / RATE % seconds, t, x)
    return x * np.clip(t / 1, 0, 1) * np.clip((seconds - t) / 3, 0, 1)

def knock(n, f, ring): u = np.arange(n) / RATE; return np.sin(2 * np.pi * f * u) * np.exp(-u / ring)

# The hooks open: two heavy clacks of steel and the thud of eight tons that leave the rack.
def release():
    n = int(1.4 * RATE)
    x, t = np.zeros(n), np.arange(n) / RATE
    for at, loud in (0.0, 0.8), (0.11, 1.0):
        k = int(at * RATE)
        for f, l, ring in (410, 1, 0.05), (1130, 0.5, 0.07), (1870, 0.35, 0.05), (2960, 0.2, 0.03): x[k:] += loud * l * knock(n - k, f, ring)
        x[k:] += loud * noise(n - k, 700, 6000) * np.exp(-t[: n - k] / 0.012)
    k = int(0.13 * RATE)
    x[k:] += 1.6 * np.sin(2 * np.pi * np.cumsum(38 + 50 * np.exp(-t[: n - k] / 0.05)) / RATE) * np.exp(-t[: n - k] / 0.22)
    x[k:] += 0.35 * noise(n - k, 60, 500) * np.exp(-t[: n - k] / 0.35)
    return x

# The parachute: cloth that runs out, a clap when it fills, and then it flutters in the wind of the fall.
def chute(seconds):
    t = np.arange(int(seconds * RATE)) / RATE
    x = 0.5 * noise(len(t), 500, 5000) * np.clip(t / 0.35, 0, 1) ** 2 * (t < 0.35)
    k = int(0.35 * RATE); u = t[: len(t) - k]
    x[k:] += 1.8 * noise(len(u), 70, 600) * np.exp(-u / 0.12) + 1.3 * np.sin(2 * np.pi * np.cumsum(45 + 60 * np.exp(-u / 0.06)) / RATE) * np.exp(-u / 0.2)
    flap = np.clip(noise(len(u), 5, 13), 0, 1) ** 2
    x[k:] += (0.5 * noise(len(u), 120, 900) * (0.35 + flap) + 0.25 * noise(len(u), 900, 4000) * flap) * np.clip(u / 0.3, 0, 1)
    return x * np.clip((seconds - t) / 0.4, 0, 1)

# Under the film: a deep tone that swells for its whole length, a pulse that beats ever faster, and in the last seconds a hiss that climbs. Then
# silence, half a second before the flash.
def dread(seconds):
    t = np.arange(int(seconds * RATE)) / RATE
    u = t / seconds
    x = np.zeros(len(t))
    for f, loud in (36.7, 1.0), (55.0, 0.7), (58.3, 0.45), (73.4, 0.35), (110.4, 0.18), (116.5, 0.12):
        saw = sum(np.sin(2 * np.pi * f * k * t + k) / k for k in range(1, 6))
        x += loud * saw * (0.8 + 0.2 * np.sin(2 * np.pi * (0.13 + f / 900) * t))
    x = sosfilt(butter(2, 420, fs=RATE, output="sos"), x) * (0.25 + 0.75 * u ** 1.5)
    beat, at = np.zeros(len(t)), 0.0
    while at < seconds - 0.2:    # from one beat a second to four
        k = int(at * RATE); v = t[: min(len(t) - k, RATE // 2)]
        beat[k: k + len(v)] += (0.5 + 0.8 * at / seconds) * np.sin(2 * np.pi * np.cumsum(42 + 70 * np.exp(-v / 0.03)) / RATE) * np.exp(-v / 0.11)
        at += 1 / (1 + 3 * (at / seconds) ** 2)
    x = 0.55 * x + 1.5 * beat
    climb = np.clip((u - 0.6) / 0.4, 0, 1)
    sweep = np.sin(2 * np.pi * np.cumsum(220 * 2 ** (2.2 * climb)) / RATE) + np.sin(2 * np.pi * np.cumsum(223.5 * 2 ** (2.2 * climb)) / RATE)
    x += climb ** 2 * (0.5 * noise(len(t), 1500, 9000) + 0.16 * sweep)
    return x * np.clip(t / 0.6, 0, 1) * np.clip((seconds - t) / 0.03, 0, 1)

if __name__ == "__main__":
    save("plane", plane(26), 0.9, 1.4)
    save("release", release(), 0.9)
    save("chute", chute(11), 0.9)
    save("dread", dread(15.5), 0.9, 1.8)
