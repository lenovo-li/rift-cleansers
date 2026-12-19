"""Render original auxiliary cues. Run after compose_music.py (requires soundfile)."""
from array import array
from math import exp, pi, sin
from pathlib import Path
from random import Random

import soundfile as sf

ROOT = Path(__file__).resolve().parents[2] / 'assets/audio/music'
RATE = 22050


def render(name, duration, notes, directory=ROOT):
    rng = Random(name)
    mix = array('f', [0]) * round(duration * RATE)
    for start, length, pitch, gain in notes:
        offset = round(start * RATE)
        size = min(round(length * RATE), len(mix) - offset)
        for i in range(size):
            t = i / RATE
            if pitch == 0:
                signal = sin(2*pi*(52*t + 1.8*(1-exp(-38*t)))) * exp(-11*t)
                signal += rng.uniform(-1, 1) * exp(-55*t) * 0.35
            else:
                phase = 2*pi * 440 * 2**((pitch-69)/12) * t
                signal = (sin(phase) + 0.22*sin(2.003*phase) + 0.08*sin(3*phase)) * exp(-3*i/size)
            mix[offset+i] += signal * gain * min(1, i/50, (size-i)/320)
    peak = max(map(abs, mix))
    pcm = array('f', (v * 0.72 / peak for v in mix))
    with sf.SoundFile(directory / (name+'.ogg'), 'w', RATE, 1, subtype='VORBIS') as out:
        out.buffer_write(pcm, dtype='float32')


def boss_cues():
    # Short, related motifs: falling tritone, rising tension, resolved fifth.
    directory = ROOT.parents[1] / 'sfx' / 'generated'
    directory.mkdir(exist_ok=True, parents=True)
    for name, melody, step in [('arrival', [50, 44, 38], 0.20),
                               ('phase', [50, 51, 57, 63], 0.105),
                               ('clear', [50, 57, 62, 65, 69], 0.16)]:
        notes = [(i * step, 0.85, note, 0.52) for i, note in enumerate(melody)]
        notes += [(0, 0.44, 0, 0.7), (0, 1.2, 38, 0.32)]
        render('boss_' + name + '_000', 1.55, notes, directory)


def compose():
    boss_cues()
    for mood in ('battle', 'boss'):
        for path in ROOT.glob('*_'+mood+'.ogg'):
            # Original tracks are 32 bars of 4/4; a 4-bar layer loops eight times.
            length = sf.info(path).duration / 8
            beat = length / 16
            accents = [0, 2.5, 4, 6, 7.5, 8, 10.5, 12, 14, 15]
            if mood == 'boss':
                accents += [1.5, 5.5, 9.5, 13, 14.5, 15.5]
            render(path.stem+'_pulse', length, [(i*beat, beat, 0, 1 if i % 4 == 0 else 0.53) for i in accents])
    for name, melody in [('victory', [62, 65, 69, 74, 77, 81]), ('defeat', [65, 64, 60, 57, 53, 50])]:
        render(name, 5, [(i*0.32, 3, note, 0.7) for i, note in enumerate(melody)] + [(0, 4.5, 38, 1)])
    notes = []
    for bar, chord in enumerate([(38, 53, 57, 62), (34, 53, 58, 65), (41, 53, 60, 69), (36, 52, 55, 67),
                                 (38, 53, 57, 65), (34, 50, 53, 62), (31, 50, 58, 67), (33, 52, 57, 61)]):
        notes.append((bar*4, 5.5, chord[0], 0.45))
        for step, index in enumerate([1, 2, 3, 2, 1, 3, 2]):
            notes.append((bar*4 + step/2, 2.6, chord[index], 0.35 if index == 3 else 0.16))
    render('menu', 32, notes)


if __name__ == '__main__':
    compose()
