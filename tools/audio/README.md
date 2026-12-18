# Arcadia audio

Press **F4** outside dialogue or the inventory to open the mixer. Adjust a row
with the mouse or arrow keys. Close with **F4**, **Esc** or the Close button.
Levels persist in `user://audio.cfg`. Muting a bus has no effect on NPC hearing.

## Regenerating the bank

The game uses the checked-in WAV and Ogg Vorbis files in `assets/audio/`.
Generation uses Python 3, NumPy, SciPy and SoundFile. The scripts use oscillators,
filtered noise, impulse responses and seeded variation. No recordings, external
sample libraries or network services are inputs. From the project root run

```sh
python3 -B tools/audio/score.py
python3 -B tools/audio/field.py
python3 -B tools/audio/effects.py
python3 -B tools/audio/test_piano.py
python3 -B tools/audio/check.py
"${GODOT:-godot}" --headless --path . --import
```

The piano score has 20 pieces and 27 shorter field phrases. Each row in `SCORES` gives a tonic in MIDI note numbers,
tempo, mode, chord roots, two melodic phrases and a left-hand accompaniment. Digits are
scale degrees starting from zero. A dash extends a note and a dot is a rest.
The render wraps the reverb tails. Preserve the Godot import flags when replacing
files. The tracks `fallen`, `farewell` and `field_*` play once. All other Ogg files loop.
WAV cues are one-shots. Encoding can change Ogg serial numbers between runs.

## Sound and performance

`piano.py` simulates felt compression against vibrating strings for the first
milliseconds of each strike. The contact pulse sets the strength and phase of
the overtones. Each key retains its tuning and decay rates across six velocity
layers. The model includes a wooden key action, sympathetic vibration through
the bridge, and stereo reflections. It runs offline and uses no recordings.

Both hands follow the same tempo curve with small timing differences between
fingers. In slower pieces the pedal lifts just before each change of harmony.
Detached passages release individual keys. Field phrases have their own pedal
timing. The signal tests check tuning across velocities, brightness, damper
release and continuity across a loop.

In the wilderness, `exploration_score.gd` holds off on new phrases during
dialogue and severe storms. The rests lengthen while standing still. Sustained
travel can bring back the full arrangement after two shorter phrases. Returning
to a looping location theme resumes playback near the previous departure.

The design draws on the [Breath of the Wild composer interview](https://nintendoeverything.com/breath-of-the-wild-composers-on-changing-up-zeldas-music-formula-and-more/)
about making room for the environment, [Nintendo's developer interview](https://www.nintendo.com/my/interview/totk/index.html)
on audible distance, and [Junya Osada's account of contact sounds](https://nintendoeverything.com/zelda-tears-of-the-kingdom-dev-sounds/).
All music and sound assets are original to Arcadia.

## Playback and checks

- `world_audio.gd` listens for events and blends the score with local ambience.
  Nearby combat, death and burial can override a location theme. A short delay
  filters transient changes near area boundaries. Dialogue lowers music gain.
- `soundscape.gd` maps world cells and interior floor zones to materials.
  `actor_audio.gd` tracks animation contacts, swings, activity and speech.
  Nearby bubbles use the existing dialogue oscillator for up to 32 characters.
- `audio_mix.gd` owns the voice pool and loop players. Use the existing single
  cue list, three numbered variations, or eight variants for each footstep.
  Footfalls vary with actual travel speed, surface, wetness and landing.
  A shuffled set of takes avoids repeating the same contact. Distant or
  obstructed effects pass through low-pass filters before the ordinary mixer
  buses. River and mill ambience pan as the player crosses their positions.
  The scene owns all playback, and no audio events are sent to NPC cognition.
- Headless simulations default to silent playback. The integration test opts
  in and samples the actual master output. Run it at real time with a temporary
  home and the dummy driver. The test substitutes a fake provider and saves
  its fixture and mixer settings to temporary files.

```sh
"${GODOT:-godot}" --headless --path . --script res://tests/integration/world_audio_test.gd
```

For a rendered mixer screenshot, set `ARCADIA_AUDIO_SCREENSHOT` to an absolute
PNG path and replace `--headless` with `--audio-driver Dummy`.
