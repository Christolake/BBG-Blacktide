#!/usr/bin/env python3
"""The Game Pit's own sounds (GamePitUI.lua / GamePitDice.lua), synthesised.

A die breaking, a short horn call, and twelve increasingly
dissonant tolls. Keep the original harp filenames for existing installs.
The dice throw (dice_roll.ogg) is a recording, trimmed - not made here.

Needs numpy and soundfile (libsndfile with Ogg Vorbis).
Run from the checkout: python development/gamepit_sounds.py
"""
from pathlib import Path

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Media" / "sounds"
RATE = 44100
rng = np.random.default_rng(1234)     # the same files on every run


def seconds(t):
    return np.zeros(int(RATE * t))


def env(n, attack, decay):
    t = np.arange(n) / RATE
    a = np.minimum(1, t / max(attack, 1e-4))
    return a * np.exp(-t / decay)


def resonator(n, freq, decay, phase=0.0):
    t = np.arange(n) / RATE
    return np.sin(2 * np.pi * freq * t + phase) * np.exp(-t / decay)


def lowpass(x, cutoff):
    # one-pole low-pass, enough for softening noise
    a = np.exp(-2 * np.pi * cutoff / RATE)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def mix_at(buf, sound, at):
    i = int(at * RATE)
    j = min(len(buf), i + len(sound))
    buf[i:j] += sound[: j - i]


def dice_roll():
    buf = seconds(.79)
    # Two independent bounce trains. The edge contacts come in pairs.
    for pitch, times in [(2260, [.042, .198, .318, .404, .468, .51, .54]),
                         (2860, [.111, .292, .433, .536, .615, .673, .711])]:
        for i, at in enumerate(times):
            n = int(.11 * RATE)
            f = pitch * rng.uniform(.89, 1.11)
            bone = sum(resonator(n, f*k, .009/k) / k for k in (1, 1.49, 2.18))
            oak = sum(resonator(n, k, d) * a for k,d,a in
                      [(182,.031,.72), (406,.019,.55), (810,.012,.46), (1260,.008,.29)])
            impulse = rng.normal(0,.32,n) * env(n,.0001,.001)
            gain = .79**i
            mix_at(buf, gain * (.75*bone + oak*gain + impulse), at)
            mix_at(buf, gain*.34*bone, at + rng.uniform(.006,.015))
    return buf


def dice_break():
    buf = seconds(0.7)
    n = int(RATE * 0.06)
    snap = highpass(rng.normal(0, 1, n), 2500) * env(n, 0.0002, 0.008) * 1.2
    mix_at(buf, snap, 0.0)
    mix_at(buf, resonator(int(RATE * 0.12), 210, 0.03) * 0.7, 0.0)        # the body breaking
    for _ in range(14):                                                    # chips flying and landing
        f = rng.uniform(3000, 7000)
        m = int(RATE * 0.05)
        chip = (resonator(m, f, 0.008) + highpass(rng.normal(0, 0.4, m), 3000) * env(m, 0.0002, 0.003))
        mix_at(buf, chip * rng.uniform(0.15, 0.45), rng.uniform(0.02, 0.45))
    m = int(RATE * 0.6)                                                    # dust settling
    dust = lowpass(rng.normal(0, 1, m), 1400) * env(m, 0.01, 0.14) * 0.5
    mix_at(buf, dust, 0.01)
    return buf


def toll(step):
    danger = step / 11
    t = np.arange(int(RATE * 1.24)) / RATE
    root = 147 * 2**(-.75 * danger)
    bell = sum(a * np.sin(2*np.pi*root*k*t) * env(len(t),.003,d)
               for k,a,d in [(1,.7,.41),(2,1,.32),(2.73,.34,.21),(4.11,.24,.16),(6.8,.14,.09)])
    # A beating minor second and a tritone rise beneath the bell.
    shadow = sum(np.sin(2*np.pi*root*k*t) for k in (2.119, 1.414, 1.012))
    return bell + danger**1.6 * .56 * shadow * env(len(t),.065,.47)


def win():
    buf = seconds(.94)
    for start, notes, length in [(0,[146.83,220],.21),(.205,[146.83,220,293.66,369.99],.65)]:
        t = np.arange(int(RATE*length))/RATE
        for freq in notes:
            for detune in (.998,1.002):
                phase = 2*np.pi*freq*detune*(t + .0006*np.exp(-t/.024))
                horn = sum(a*np.sin(k*phase) for k,a in enumerate([0,.62,1,.68,.46,.27,.16,.08]))
                amp = env(len(t),.045,.36) * np.minimum(1,(length-t)/.14)
                mix_at(buf, horn * amp, start)
        mix_at(buf, resonator(int(RATE*.45),82,.098)*3, start)
    return buf


def save(name, x, peak=0.85):
    x = x / (np.max(np.abs(x)) or 1) * peak
    fade = min(len(x), int(RATE * 0.02))
    x[-fade:] *= np.linspace(1, 0, fade)
    sf.write(OUT / name, x.astype(np.float32), RATE, format="OGG", subtype="VORBIS")


def gather(length=1.4):
    """leaves rustling while a plant is pulled (Tic-tac-toe's line being drawn)"""
    n = int(RATE * length)
    t = np.arange(n) / RATE
    noise = highpass(lowpass(rng.normal(0, 1, n), 4200), 900)
    # rustles: bursts of leaves, quicker toward the end, then a last pull
    grain = np.zeros(n)
    at = 0.0
    while at < length - 0.15:
        i = int(at * RATE)
        m = int(RATE * rng.uniform(0.05, 0.11))
        grain[i:i + m] += env(m, 0.01, rng.uniform(0.03, 0.06))[: max(0, min(m, n - i))] * rng.uniform(0.5, 1.0)
        at += rng.uniform(0.07, 0.14)
    pull = env(int(RATE * 0.25), 0.03, 0.08)
    i = int((length - 0.3) * RATE)
    grain[i:i + len(pull)] += pull[: n - i] * 1.3
    fade = np.minimum(1, t / 0.05) * np.minimum(1, (length - t) / 0.12)
    return noise * grain * fade


def crystal():
    """a gem cut and set: a bright shimmer of glassy partials (Bluff, a hand won)"""
    buf = seconds(1.1)
    for i, f in enumerate((1318.5, 1975.5, 2637.0, 3951.1)):
        m = int(RATE * 0.9)
        tt = np.arange(m) / RATE
        tone = np.sin(2 * np.pi * f * tt) * np.exp(-tt / (0.35 - i * 0.05)) * (0.5 - i * 0.08)
        tone += 0.3 * np.sin(2 * np.pi * f * 2.76 * tt) * np.exp(-tt / 0.08)
        mix_at(buf, tone * env(m, 0.002, 10), i * 0.045)
    m = int(RATE * 0.5)
    sparkle = highpass(rng.normal(0, 1, m), 6000) * env(m, 0.005, 0.12) * 0.25
    mix_at(buf, sparkle, 0.0)
    return buf


def extras():
    save("gather.ogg", gather(), 0.7)



def main():
    OUT.mkdir(parents=True, exist_ok=True)
    # dice_roll.ogg is no longer made here: it is the throw (from 1.1 s to 2.7 s)
    # of a recorded dice sound the developer chose, trimmed and levelled.
    save("dice_break.ogg", dice_break(), 0.75)
    for i in range(12):
        save("harp_%02d.ogg" % (i + 1), toll(i), 0.58)
    save("win.ogg", win(), 0.62)
    extras()


if __name__ == "__main__":
    main()
