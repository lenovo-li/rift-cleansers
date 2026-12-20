"""Render the release sound bank. Requires numpy, scipy and soundfile.

Run python tools/audio/forge_audio.py after compose_music.py. Existing map
orchestrations supply the exact bar lengths. No external samples required.
"""
from pathlib import Path
from zlib import crc32
import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt, fftconvolve

ASSETS = Path(__file__).resolve().parents[2] / 'assets'
BANK = ASSETS / 'sfx' / 'generated'
MUSIC = ASSETS / 'audio' / 'music'
RATE = 44100
TAU = np.pi * 2


def hz(note):
    return 440 * 2 ** ((note - 69) / 12)


def band(signal, lo, hi):
    return sosfilt(butter(2, (lo, hi), fs=RATE, btype='band', output='sos'), signal, axis=0)


class Mix:
    def __init__(self, name, seconds):
        self.rng = np.random.default_rng(crc32(name.encode()))
        self.data = np.zeros((round(seconds * RATE), 2))

    def add(self, when, samples, pan=0):
        start = round(when * RATE)
        n = min(len(samples), len(self.data) - start)
        if n > 0:
            self.data[start:start+n] += samples[:n, None] * np.sqrt([1-pan, 1+pan])

    def note(self, at, f, length, amp, pan=0, bend=0, attack=.001, decay=5, partials=(1., .24, .12)):
        t = np.arange(round(length * RATE)) / RATE
        phase = TAU * f * (t + bend * .019 * (1 - np.exp(-t / .019)))
        y = sum(a * np.sin(phase * i) * np.exp(-(i-1) * t * 4 / length)
                for i, a in enumerate(partials, 1) if f*i < 16000)
        env = (1 - np.exp(-t / attack)) * np.exp(-t * decay / length)
        self.add(at, amp * y * env * np.minimum(1, (length-t) * 200), pan)

    def grit(self, at, length, lo, hi, amp, pan=0, swell=False):
        n = round(length * RATE)
        t = np.arange(n) / n
        y = band(self.rng.normal(size=n), lo, hi)
        env = np.sin(np.pi*t)**1.6 if swell else np.exp(-7*t) * np.minimum(t * n / 24, 1)
        self.add(at, amp * y / max(.001, y.std()) * env, pan)

    def bell(self, at, f, gain, length, pan=0):
        for ratio, amp in [(1, 1), (2.007, .38), (3.98, .17), (5.42, .08)]:
            self.note(at, f * ratio, length / ratio**.45, gain * amp, pan,
                      attack=.003, partials=(1.,))

    def finish(self, path, peak=.65, room=.38, wet=.13, loop=None):
        # Independent diffusion tails, centered low end and gentle transient limiting.
        track = band(self.data, 39, 14800)
        t = np.arange(round(room * RATE)) / RATE
        for channel in range(2):
            ir = band(self.rng.normal(size=len(t)), 170, 6300)
            ir *= np.exp(-6.2 * t / room) * (t > .014)
            ir /= np.linalg.norm(ir)
            src = track[:, channel].copy()
            track[:, channel] += wet * fftconvolve(src, ir)[:len(src)]
        if loop:
            n = round(loop * RATE)
            track[:len(track)-n] += track[n:]
            track = track[:n]
        else:
            track[-800:] *= np.linspace(1, 0, 800)[:, None]
        track = np.tanh(track * 1.45 / max(.0001, np.max(np.abs(track))))
        track *= peak / np.max(np.abs(track))
        # libsndfile on Windows needs bounded Vorbis write blocks for full tracks.
        pending = path.with_suffix('.tmp')
        with sf.SoundFile(pending, 'w', RATE, 2, format='OGG', subtype='VORBIS') as out:
            for start in range(0, len(track), 8192):
                out.write(track[start:start+8192])
        decoded, rate = sf.read(pending)
        assert rate == RATE and decoded.shape == track.shape and np.isfinite(decoded).all(), path
        assert .001 < np.sqrt(np.mean(decoded**2)) and np.max(np.abs(decoded)) < .97, path
        if loop:
            assert np.max(np.abs(decoded[0]-decoded[-1])) < .06, path
        pending.replace(path)


# Closely spaced cues share a pitch center. Each voice has its own attack,
# body and decay. Third parameter controls register, not playback speed.
VOICES = {
    'contact': {'strike_iron': 0, 'strike_bone': 0, 'strike_arcane': 0, 'strike_hide': 0},
    'wood': {'ui_hover': 590, 'ui_click': 355, 'ui_open': 440, 'ui_close': 294},
    'impact': {'enemy_hit': 122, 'enemy_death': 87, 'player_hurt': 103, 'crit_hit': 154,
               'shield_block': 218, 'sk_iron_wall': 174, 'shield_up': 261, 'auto_pulse': 125},
    'blade': {'auto_slash': 305, 'sk_backstab': 490, 'sk_eviscerate': 252, 'sk_flame_cleave': 139,
              'sk_poison_blade': 690, 'sk_shadow_clone': 190},
    'ash': {'fire_impact': 71, 'fire_cast': 142, 'elite_death': 80, 'explosion_heavy': 57,
            'sk_lava_blast': 63, 'sk_earthquake': 51},
    'storm': {'lightning_hit': 132, 'lightning_cast': 198, 'sk_thunderstorm': 78},
    'glass': {'ice_cast': 740, 'ice_shatter': 1046, 'sk_frost_barrier': 523,
              'auto_crystal': 587, 'sk_arcane_barrage': 660},
    'choir': {'heal_cast': 294, 'holy_buff': 392, 'auto_holy': 440, 'sk_purify': 494,
              'sk_guardian_angel': 349, 'sk_resurrection': 220, 'sk_holy_wrath': 196,
              'pickup_magic': 740, 'coin_pickup': 1175, 'item_pickup': 880,
              'level_up': 392, 'wave_complete': 330, 'boss_clear': 294, 'evolve_magic': 262},
    'horn': {'boss_arrival': 73, 'boss_roar': 65, 'boss_phase': 98,
             'wave_start': 110, 'sk_war_cry': 147},
}
SHORT = {'level_up', 'wave_complete', 'wave_start', 'boss_roar'}
SINGLE = {'boss_arrival', 'boss_clear', 'boss_phase'}


def weapon(key, index):
    """Dry weapon transients and independent, short contact resonances."""
    name = f'{key}_{index:03d}'
    m = Mix(name, .58)
    f = m.rng.uniform(.956, 1.044)
    if key == 'auto_pulse':
        m.grit(0, .134, 125, 1350, .26, -.19, True)
        m.note(.036, 78*f, .31, .6, bend=2.4)
        for i, hz_ in enumerate((323, 514, 859, 1302)):
            m.note(.045, hz_*f, .34, .23/(i+1), .12, partials=(1.,))
    elif key == 'auto_slash':
        for at, pan in [(0, -.45), (.057, .42)]:
            m.grit(at, .112, 940, 6100, .16, pan, True)
            m.note(at+.035, 535*f, .113, .15, pan, bend=1.9, partials=(1., .1))
        m.grit(.056, .124, 165, 821, .22)
    elif key == 'auto_crystal':
        m.grit(0, .15, 2100, 6800, .1, -.12, True)
        for i, ratio in enumerate((1, 1.498, 2.19)):
            m.note(i*.023, 625*f*ratio, .35, .28/(i+1), .24*i-.2, bend=-.82)
    elif key == 'auto_holy':
        for i, ratio in enumerate((1, 1.25, 1.5)):
            m.bell(.022*i, 392*ratio, .24, .46, (i-1)*.29)
        m.grit(.012, .22, 600, 2040, .05, 0, True)
    elif key == 'strike_iron':
        m.grit(0, .072, 1150, 7150, .34)
        for i, hz_ in enumerate((249, 713, 1237, 2533, 3880)):
            m.note(.003, hz_*f, .43/(1+i*.31), .42/(1+i*.25), partials=(1.,))
    elif key == 'strike_bone':
        for i in range(4):
            at = .019*i + m.rng.uniform(0, .009)
            m.grit(at, .07, 750, 3200, .25/(i+1))
            m.note(at, f*(271+138*i), .1, .31, bend=.4)
    elif key == 'strike_arcane':
        for i in range(6):
            m.bell(i*.013, 840*m.rng.choice([1, 1.5, 2, 2.5])*f, .21, .28, m.rng.uniform(-.35,.35))
        m.grit(0, .16, 380, 2800, .16)
    elif key == 'strike_hide':
        m.grit(0, .107, 175, 1060, .34)
        m.grit(.014, .068, 1060, 3810, .135)
        m.note(.004, 88*f, .21, .62, bend=1.93)
    else:
        raise ValueError(key)
    m.finish(BANK / (name + '.ogg'), .55, .34, .11)


def effect(family, key, pitch, index):
    if key.startswith(('auto_', 'strike_')):
        return weapon(key, index)
    name = f'{key}_{index:03d}'
    small = key.startswith('auto_') or 'pickup' in key or key in ('enemy_hit', 'enemy_death')
    length = .45 if small else 1.35
    if family == 'wood':
        length = .24 if key in ('ui_click', 'ui_hover') else .48
    if family == 'horn' or key in SINGLE:
        length = 1.85
    m = Mix(name, length)
    u = m.rng.uniform
    f = pitch * (u(.954, 1.046) if family not in ('choir', 'horn') else 1.)
    pan = u(-.24, .24)
    if family == 'wood':
        m.grit(0, .045, 680, 5800, .15, pan)
        m.note(.001, f, .074, .75, bend=.32)
        m.bell(.009, f * 2.07, .14, length * .7, -pan)
        if length > .3:
            m.grit(.003, .18, 190, 1100, .09, -pan, True)
            m.note(.08, f * (1.5 if key == 'ui_open' else .75), .31, .32)
    elif family == 'impact':
        m.note(0, f, length * .39, .92, bend=1.9)
        m.grit(0, .09, 600, 5100, .26, pan)
        m.grit(.014, length * .61, 90, 480, .21)
        if 'shield' in key or key == 'sk_iron_wall':
            for i, r in enumerate([1.75, 2.4, 4.75, 6.28]):
                m.bell(.009 * i, f*r, .34 / (i+1), .74, u(-.4, .4))
        elif key == 'enemy_death':
            for i in range(6):
                m.grit(u(.01, .16), .082, 330, u(770, 2400), .085, u(-.6, .6))
        elif key in ('crit_hit', 'player_hurt'):
            m.note(.043, f*.7, .32, .43, bend=.5)
            m.grit(.026, .26, 1000, 6700, .15, -pan)
    elif family == 'blade':
        for i in range(6):
            m.grit(.014*i, .122, 110+i*110, 620+i*465, .15, -.5+i*.2, True)
        m.note(.05, f*.61, .19, .42, bend=1.6, attack=.016)
        m.bell(.086, f*2.02, .096, length*.59, pan)
        if not small:
            m.grit(.094, .28, 160, 1400, .21)
            m.note(.101, f*.46, .44, .75, bend=1.1)
    elif family == 'ash':
        m.grit(0, .28, 160, 3000, .32, pan)
        m.note(.006, f, .7, .88, bend=2.65)
        for i in range(5):
            m.grit(.047*i, .87, 51, 760-i*140, .24, u(-.46, .46))
        for _ in range(24):
            m.grit(u(.01, .66), u(.012, .09), 900, 5500, u(.012, .082), u(-.86, .86))
    elif family == 'storm':
        m.note(.004, f*.76, .49, .81, bend=1.8)
        for i in range(12):
            at = u(.012, .31) if i else 0
            m.grit(at, u(.03, .15), 540, 8450, .24, u(-.6, .6))
            m.note(at, f*u(2.3, 4.7), .045, .27, bend=1.6)
        m.grit(.13, .91, 62, 355, .19)
    elif family == 'glass':
        m.grit(0, .14, 1020, 7200, .185)
        m.note(0, f/4, .24, .44, bend=.85)
        for i in range(5 if small else 15):
            m.bell(i**1.26*.013, f*u(.91, 2.9), .18/(1+i*.21), u(.22, .69), u(-.71, .71))
    elif family == 'choir':
        m.grit(0, .105, 730, 4600, .075)
        for i, step in enumerate([0, 7] if small else [0, 7, 12, 16]):
            m.bell(i*(.052 if small else .113), f*2**(step/12), .43/(1+i*.35), length*.76, (-1)**i*.21)
        if not small:
            m.note(.012, f*.5, 1.24, .44, attack=.11, decay=3.8)
            m.grit(0, .62, 760, 5600, .018, pan, True)
    else:
        m.grit(0, 1.45, 69, 880, .27)
        for i, ratio in enumerate([1., .993, 1.5, 2.003]):
            m.note(i*.023, f*ratio, 1.74, .33, (-1)**i*.32, bend=.22, attack=.075,
                   decay=3.7, partials=(1, .63, .54, .35, .26, .18, .12))
        m.note(.034, 63, .85, .78, bend=1.6)
    peak = .36 if family == 'wood' else (.46 if small else .66)
    m.finish(BANK / (name + '.ogg'), peak, min(.86, length*.8), .16 if small else .24)


# Voice, fundamental, rhythmic score (onset in milliseconds, semitone offset).
# These are contact/activation layers, separate from the longer casting sounds.
IMPACTS = {
    'shield_bash': ('plate', 162, [(0,0),(32,12)]),
    'whirlwind': ('cut', 226, [(0,3),(69,-2)]),
    'taunt': ('horn', 132, [(0,0),(97,7)]),
    'charge': ('plate', 116, [(0,5),(39,0),(78,-2)]),
    'ground_slam': ('stone', 72, [(0,0),(50,-3),(117,-5)]),
    'reflect_aura': ('plate', 332, [(0,0),(73,7),(132,12)]),
    'earthquake': ('stone', 53, [(0,0),(81,2),(150,-1)]),
    'iron_wall': ('plate', 195, [(0,0),(80,0),(131,5)]),
    'war_cry': ('horn', 104, [(0,0),(69,5),(130,12)]),
    'flame_cleave': ('ember', 142, [(0,7),(37,0),(87,-5)]),
    'fireball': ('ember', 92, [(0,0),(55,-4)]),
    'ice_lance': ('ice', 783, [(0,12),(26,7),(66,0)]),
    'frost_nova': ('ice', 518, [(0,0),(37,5),(74,9),(110,17)]),
    'chain_lightning': ('arc', 246, [(0,0),(26,5),(57,12),(99,17)]),
    'meteor': ('ember', 62, [(0,0),(51,-1),(169,-4)]),
    'storm_field': ('arc', 161, [(0,12),(68,0)]),
    'thunderstorm': ('arc', 107, [(0,7),(12,2),(61,0),(170,-2)]),
    'frost_barrier': ('ice', 330, [(0,0),(66,12),(150,7)]),
    'arcane_barrage': ('ice', 622, [(0,0),(44,4),(88,7),(132,12)]),
    'lava_blast': ('ember', 83, [(0,0),(60,5),(133,9),(179,-2)]),
    'shadow_step': ('shade', 198, [(0,12),(32,0)]),
    'fan_of_knives': ('cut', 396, [(0,5),(29,0),(67,-3)]),
    'death_mark': ('shade', 295, [(0,0),(105,-6)]),
    'blade_flurry': ('cut', 343, [(0,0),(23,7),(63,0),(99,7)]),
    'smoke_bomb': ('shade', 116, [(0,0),(66,7),(136,12)]),
    'execute': ('cut', 136, [(0,12),(71,-4)]),
    'eviscerate': ('cut', 179, [(0,7),(31,0),(89,-7)]),
    'shadow_clone': ('shade', 185, [(0,0),(97,0)]),
    'backstab': ('cut', 265, [(0,12),(19,-5)]),
    'poison_blade': ('venom', 416, [(0,0),(36,-6),(96,-2)]),
    'holy_nova': ('sun', 349, [(0,0),(39,7),(86,12)]),
    'smite': ('sun', 196, [(0,12),(25,0),(129,7)]),
    'sanctuary': ('chime', 392, [(0,0),(95,7),(191,16)]),
    'divine_shield': ('chime', 523, [(0,7),(50,0),(92,12)]),
    'blessing': ('chime', 440, [(0,0),(65,4),(133,7)]),
    'divine_intervention': ('chime', 330, [(0,0),(68,7),(132,12),(222,19)]),
    'guardian_angel': ('chime', 294, [(0,12),(80,7),(152,12),(215,16)]),
    'purify': ('sun', 494, [(0,7),(49,12),(117,19)]),
    'resurrection': ('chime', 262, [(0,0),(80,7),(169,16),(250,24)]),
    'holy_wrath': ('sun', 147, [(0,0),(31,12),(61,19),(108,24)]),
}


# A short two-note lift leaves space for the skill impact. The finish resolves
# its interval with a different attack and register for each branch.
def chain_cues():
    for key, base, notes in (
        ('link', 69, (0, 7)), ('citadel', 43, (0, 7, 12)), ('quake', 38, (12, 7, 0)),
        ('solar', 45, (0, 12, 19)), ('polar', 74, (7, 0, 12)),
        ('hunt', 57, (12, 0, 3)), ('venom', 50, (7, 6, 0)),
        ('dawn', 65, (0, 4, 7, 14)), ('verdict', 55, (12, 7, 0, 19)),
    ):
        name = 'chain_' + key + '_000'
        m = Mix(name, .52 if key == 'link' else 1.12)
        for j, step in enumerate(notes):
            at, f, pan = j*.058, hz(base+step), .28*(-1)**j
            if key in ('link', 'polar', 'dawn', 'verdict'):
                m.bell(at, f, .31, .32 if key == 'link' else .75, pan)
                m.grit(at, .08, 3700, 9300, .04, -pan)
            elif key in ('hunt', 'venom'):
                m.grit(at, .13, 1800-j*440, 6700, .12, pan, swell=True)
                m.note(at+.027, f, .30, .36, -pan, bend=.84 if key == 'hunt' else -.45)
            else:
                m.note(at, f, .55, .42, pan, bend=.36, partials=(1, .47, .28, .16))
                m.grit(at, .19, 73, 990, .13, -pan)
        if key in ('citadel', 'verdict'):
            m.bell(.12, 587, .17, .62)
        if key in ('solar', 'quake', 'verdict', 'venom'):
            m.note(.12, 61, .54, .65, bend=1.1)
            m.grit(.12, .4, 90, 1260, .23)
        if key in ('polar', 'solar', 'dawn'):
            for j in range(10):
                m.bell(.17+j*.038, hz(base+notes[j % len(notes)]+12), .032, .29, .54*(-1)**j)
        m.finish(BANK/(name+'.ogg'), .39 if key == 'link' else .58, .48, .17)
    print('[Audio.Forge] verified link and eight finishers')


def skill_impacts():
    for key, (voice, base, score_) in IMPACTS.items():
        for index in range(3):
            name = f'impact_{key}_{index:03d}'
            m = Mix(name, .85 if voice in ('sun', 'chime') else .56)
            drift = m.rng.uniform(.972, 1.028) if voice != 'chime' else 1.
            for i, (ms, step) in enumerate(score_):
                at = ms/1000
                f = base * drift * 2**(step/12)
                gain = .6/(1+i*.46)
                pan = (i%2-.5)*.47 if i else 0
                def noise(t, low, high, amp):
                    m.grit(at, t, low, high, amp*gain, pan)
                if voice == 'plate':
                    noise(.08, 1300, 6800, .52)
                    for ratio in (1, 2.59, 4.31, 6.82):
                        m.note(at, f*ratio, .37, gain/ratio**.74, pan, partials=(1.,))
                elif voice == 'stone':
                    noise(.38, 70, 510, .68)
                    noise(.076, 821, 3666, .39)
                    m.note(at, f, .36, gain, bend=1.8)
                elif voice == 'horn':
                    m.note(at, f, .32, gain, pan, -.22, .012, partials=(1.,.74,.51,.32,.24))
                    noise(.18, 126, 840, .18)
                elif voice == 'ember':
                    m.note(at, f, .32, gain, bend=2.3)
                    noise(.32, 140, 1280, .72)
                    for j in range(9):
                        m.grit(at+m.rng.random()*.22, .024, 2100, 7800, gain*.24, pan)
                elif voice == 'ice':
                    m.bell(at, f, gain, .29, pan)
                    noise(.068, 3100, 11200, .47)
                    m.note(at+.011, f*1.42, .12, gain*.28, -pan, -.3)
                elif voice == 'arc':
                    for j in range(4):
                        m.grit(at+j*.006, .022, 720, 9900, gain*.58, pan)
                    m.note(at, f, .17, gain, pan, 4.8, partials=(1.,.53,.32,.22))
                elif voice == 'cut':
                    noise(.11, 1400, 7820, .67)
                    m.note(at, f, .122, gain, pan, 2.2)
                    m.note(at, f*3.1, .17, gain*.27, -pan, -.3)
                elif voice == 'shade':
                    noise(.24, 224, 1420, .51)
                    m.note(at, f, .22, gain, pan, 1.57)
                    m.grit(at+.035, .16, 1600, 4900, gain*.16, -pan, True)
                elif voice == 'venom':
                    noise(.18, 1310, 8100, .32)
                    m.note(at, f, .125, gain, pan, -.86)
                elif voice in ('sun', 'chime'):
                    m.bell(at, f, gain, .55, pan)
                    m.note(at, f*1.5, .49, gain*.4, -pan, attack=.022)
                    noise(.21, 3200, 7200, .13 if voice == 'sun' else .044)
                else:
                    raise ValueError(voice)
            if voice not in ('chime', 'horn'):
                m.note(0, 88*drift, .22, .57, bend=2.36)
            m.finish(BANK/(name+'.ogg'), .54, .36, .19)
    print(f'[Audio.Impacts] verified {len(IMPACTS)} skills x 3 stereo variations')


def effects():
    skill_impacts()
    chain_cues()
    BANK.mkdir(parents=True, exist_ok=True)
    count = 0
    for family, voices in VOICES.items():
        for key, pitch in voices.items():
            variants = 1 if key in SINGLE else (3 if key.startswith(('ui_', 'sk_')) or key in SHORT else 5)
            for i in range(variants):
                effect(family, key, pitch, i)
                count += 1
    print(f'[Audio.Forge] verified {count} stereo effects')


def strings(m, at, length, note, amp, pan):
    # Independent string sections drift around the center pitch.
    t = np.arange(round(length*RATE)) / RATE
    swell = np.sin(np.pi*t/length)**1.32
    for offset in [-.0031, .0028]:
        phase = TAU * hz(note) * (t * (1+offset) + .00009*np.sin(TAU*4.7*t+note))
        wave = sum(np.sin(i*phase + m.rng.uniform(0, TAU)) / i**1.38 for i in range(1, 8))
        m.add(at, wave * amp * swell, pan + offset*60)


def score():
    MUSIC.mkdir(exist_ok=True, parents=True)
    # 16 bars at 80 bpm. The final bar resolves into the opening D minor.
    chords = [(38, 53, 57, 64), (34, 53, 57, 62), (41, 53, 60, 69), (36, 52, 55, 62),
              (38, 53, 57, 65), (34, 50, 57, 62), (31, 50, 58, 65), (33, 52, 57, 61)]
    lead = [[(0, 69), (1.5, 72), (2, 74)], [(0, 77), (2, 76)], [(1, 72), (2.5, 69)],
            [(0, 67)], [(0, 65), (1, 69), (3, 72)], [(0, 74)], [(0, 70), (2.5, 67)],
            [(0, 64), (3, 61)]]
    m = Mix('rift-at-dusk', 57)
    beat = .75
    for bar in range(16):
        at = bar*3
        chord = chords[bar%8]
        for i, note in enumerate(chord):
            strings(m, at, 4.45, note, .132 if not i else .045, [0, -.46, .38, .11][i])
        m.note(at, hz(chord[0]), 3.12, .32, attack=.018, decay=3.4)
        for k, (pos, note) in enumerate(lead[bar%8]):
            m.bell(at+pos*beat, hz(note), .146 if bar < 8 else .117, 4.42, .21)
            if bar >= 8:
                strings(m, at+pos*beat, 1.64 if k else 2.28, note-12, .087, -.27)
        for i, idx in enumerate([1, 2, 3, 2, 1, 3]):
            if i % 2 and bar < 8:
                continue
            m.note(at + .375*(i+1), hz(chord[idx]), 1.93, .075, -.31, attack=.008)
        if bar >= 8 or bar % 4 == 0:
            m.note(at, 58, 1.23, .44, bend=1.7)
            m.grit(at, .91, 70, 450, .042)
            m.grit(at+1.45, 1.54, 420, 3600, .009, -.45, True)
    m.finish(MUSIC/'menu.ogg', .76, 2.92, .46, 48)
    for name, notes in [('victory', [50, 57, 62, 65, 69, 74]), ('defeat', [65, 64, 60, 57, 53, 50])]:
        m = Mix(name, 6.5)
        for i, pitch in enumerate(notes):
            m.bell(.34*i, hz(pitch), .26, 3.92, .16)
            strings(m, .34*i, 3.72, pitch-12, .095, -.17)
        m.note(0, 61, 1.23, .57, bend=1.4)
        m.finish(MUSIC/(name+'.ogg'), .71, 1.96, .37)
    # Layer lengths stay locked to exactly four bars of their parent recording.
    for i, region in enumerate(('ashen_city', 'frost_wastes', 'sand_ruins', 'dark_forest')):
        for state in ('battle', 'boss'):
            key = region+'_'+state
            loop = sf.info(MUSIC/(key+'.ogg')).duration/8
            step = loop/16
            m = Mix(key, loop+2.5)
            drum = [73, 82, 110, 92][i]
            rhythm = [0, 2.5, 4, 7, 8, 10.5, 12, 14, 15]
            if state == 'boss':
                rhythm += [1.5, 5.5, 9.5, 13, 14.5, 15.5]
            for pos in rhythm:
                down = pos % 4 == 0
                m.note(pos*step, drum if down else drum*1.496, .48 if down else .26,
                       .8 if down else .36, bend=.69)
                m.grit(pos*step, .24, 130, 1380, .104 if down else .065, -.16)
            for bar in range(4):
                m.bell((bar*4+2)*step, drum*[4, 8, 3, 2][i], .11, .69, .34)
                m.grit((bar*4+3.5)*step, .16, 2600, 7300, .045, -.28)
            m.finish(MUSIC/(key+'_pulse.ogg'), .68, .78, .21, loop)
    print('[Audio.Forge] verified menu, endings and 8 four-bar layers')


if __name__ == '__main__':
    effects()
    score()
