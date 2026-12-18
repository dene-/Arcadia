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
python3 tools/audio/score.py
python3 tools/audio/effects.py
python3 -B tools/audio/check.py
"${GODOT:-godot}" --headless --path . --import
```

The score has 20 pieces. Each row in `SCORES` gives a tonic in MIDI note numbers,
tempo, mode, chord roots, two melodic phrases and the lead instrument. Digits are
scale degrees starting from zero. A dash extends a note and a dot is a rest.
The render wraps the reverb tails. Preserve the Godot import flags when replacing
files. The tracks `fallen` and `farewell` play once. All other Ogg files loop.
WAV cues are one-shots. Encoding can change Ogg serial numbers between runs.

## Playback and checks

- `world_audio.gd` listens for events and blends the score with local ambience.
  Nearby combat, death and burial can override a location theme. A short delay
  filters transient changes near area boundaries. Dialogue lowers music gain.
- `soundscape.gd` maps world cells and interior floor zones to materials.
  `actor_audio.gd` tracks animation contacts, swings, activity and speech.
  Nearby bubbles use the existing dialogue oscillator for up to 32 characters.
- `audio_mix.gd` owns the voice pool and loop players. Use the existing single
  cue list, three numbered variations, or four variants for each footstep.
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
