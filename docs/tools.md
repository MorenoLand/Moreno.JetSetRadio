# Tools

The repository contains no game data. These tools read your own copy of the game and write only into `build/` and `assets/`,
both ignored by git. Python 3.11 or newer; standard library only.

## stfs.py

Lists and unpacks an Xbox 360 STFS package, the container the game is distributed in.

```
python tools/stfs.py PACKAGE
python tools/stfs.py PACKAGE --extract DIR
python tools/stfs.py PACKAGE --extract DIR --only "DATA_BE/JETRADIO/*.AFS"
```

`PACKAGE` is the long hex-named file inside `<title id>/000D0000/`. Without `--extract` it prints the header and the file list.
`--only` takes a glob on the path inside the package and can be repeated. Paths that would leave `DIR` are refused.

The unpacked game has these parts:

| Path | Contents |
| --- | --- |
| `default.xex` | the executable |
| `DATA_BE/JETRADIO/` | `.AFS` archives and `.OFS` index files, the game data |
| `DATA_BE/VIDEOS/` | `.wmv` movies and `.srt` subtitles |
| `CUSTOM/` | `.ARC` archives, `STRINGS.STR`, instruction and credits text |

## xex.py

Unpacks an XEX2 executable: decrypts it, decompresses it and checks the result. Only the analysis in Ghidra needs it.

```
python tools/xex.py build/xbla/default.xex --out build/exe
```

| Output | Contents |
| --- | --- |
| `image.bin` | the executable as it sits in memory, to be loaded at `0x82000000` (big-endian PowerPC) |
| `functions.tsv` | function table: address, size in bytes, prolog length |
| `imports.tsv` | import slots and thunks: address, kind, library, ordinal |
| `xex_info.json` | headers, sections, import counts and the results of the checks |

It checks the SHA-1 of every compressed block, that the page types match the sections, and that the function table agrees with the
code. The exit code is 0 only if all of those pass. The per-page digests stored in the file are not checked.

## manifest.py

Reads the archive partition tables and the load lists out of the PC executable (see [formats.md](formats.md)).

```
python tools/manifest.py build/exe/jetsetradio.exe --out build/exe
```

| Output | Contents |
| --- | --- |
| `partitions.tsv` | slot, partition number, archive name, member count |
| `load_lists.tsv` | list address, record index, partition, member, destination, base address, descriptor, count, type, tag, flags |

The tools read all their tables from this executable by address; this one stops with an error if it looks different.

## afs.py, pvr.py

```
python tools/afs.py build/xbla/DATA_BE/JETRADIO/STAGE1.AFS            # list members
python tools/pvr.py build/xbla/DATA_BE/JETRADIO/STAGE1TXP_ALL.AFS --check   # decode every texture, report problems
python tools/pvr.py build/xbla/DATA_BE/JETRADIO/STAGE1TXP_ALL.AFS --out build/tex   # write PNG files
```

## texbind.py

Prints, for a texture list, the pack texture that fills each slot (see [formats.md](formats.md)). Needs `build/exe` and the
unpacked package.

```
python tools/texbind.py --list 82CB5808
```

## layout.py

Prints how many objects of each stage have a placement and the extent they cover (see [formats.md](formats.md)). The
tables it reads are in the executable image.

```
python tools/layout.py --stage 1
```

## props.py

The props of the stages: where they stand, their hulls, motions and sounds, and which behaviour the game gives each type. Writes
`assets/props/stage<N>.json`, with the blocks of the stage; `extract.py` calls it and puts one model per type into the stage file.
`cars` holds the hulls of the parked cars by kind: a car can be ridden on, its roof is ground.

```
python tools/props.py [--game DIR] [--exe DIR] [--out DIR] [--stage N ...]
```

## mission.py

Prints, per stage, the mission sets that belong to it and its vehicle spawn points (see [formats.md](formats.md)); `cans()` reads
the spray can records.

```
python tools/mission.py --stage 1
```

## missions.py

Writes the rules and placements of all missions to `assets/missions.json`: `data` holds the members of `MISSIONDATA.AFS` (their blocks with
the triggers and event lists, and the events they name by number), `sets` the members of `MISSIONSET.AFS` (paint cans, items and graffiti
pieces for each of the six districts). A block's `set` is the member of `sets` it uses, its `slot` the stage. `ranks` are the limits
of its ranks, `intro` the camera motion it opens with and `ends` the places of the pose at its end. A heading is the way the skater
looks turned by half a turn, as in the recorded demonstrations. A set also has its parked `cars` (kind, place, turn), its
`recordings` (the parts a recorded skater plays, each with its records, how near the player has to be and flags) and the `goals` of a
lesson (the moves asked for, each with the boxes it has to be made in and the boxes that must not be entered). `leaps` are the marks
enemies leap from roof to roof at, each with the places it leads to, and a group of charges has the place of each. `escapes` are the ways out
after a chase: the places with the links between them and the exits with their sign and arrow; `closings` the figures and the camera of the
scene when an exit is closed. The game changes a few records of
five recordings while it plays them; the tool reads those words from the executable (`--exe`) and writes the recordings corrected.

Next to it `assets/models/flare.glb` is the light that marks an exit.

```
python tools/missions.py
```

## crowds.py

Writes `assets/crowds.json`: the people the missions put in the blocks of a stage. `lists` holds every different crowd once, one record a
person (type, way to walk, whether it falls over after a leap aside, three angles, the places it walks between), `sets` the crowds by
member of `MISSIONSET.AFS`, and `reacts` the motions of those who leap aside.

```
python tools/crowds.py [--game DIR] [--exe DIR] [--out DIR]
```

## enemies.py

Writes the enemies on foot, those who stand at fixed posts, the vehicles parked there, the vehicles that drive with their smoke and wrecks, the helicopters with their missiles and what is left of them, the flyers with the flames of their packs, the captain, those who blow up, shock or spray with their effects, the rivals at a wall in their three looks, the dogs, the gunmen with their parachutes, the snipers, the tanks with their small gun, the one with the ribbon and the one with the current and its wave, the flashes of the guns, and the clouds of the gas: one model per kind with its
motions (`assets/models/enemies/`) and `assets/enemies.json` with the length of
every motion, the parts it moves, the numbers a squad goes by, its formations for one to five members and the motion a kind `stands` in when an exit is closed. `drawn` has the shadow bodies and the distances
from which a model gets clearer, by file.

```
python tools/enemies.py [--game DIR] [--exe DIR] [--out DIR]
```

## events.py

Writes the scenes the missions play inside the stages (`EVENT.AFS`, 25 of them): `assets/events.json` has the commands of each in three
lists (loading, scene, end) with the ways its figures and models take, the camera motions and the motions of the skater, and
`assets/models/events/` the figures and models with the motions a scene gives them. Needs `assets/missions.json`.

```
python tools/events.py [--game DIR] [--exe DIR] [--out DIR]
```

## pits.py

Writes `assets/pits.json`: the boxes in which a falling skater is lost, by stage and district, and the place where it comes back. The
tables are in the executable, only the second stage has them.

```
python tools/pits.py [--exe DIR] [--out DIR]
```

## lights.py

Writes `assets/lights.json`: the colours of the lit and of the other side of the figures and the way of the light, which the shadows
follow, by stage and block, and the ticks it takes to go over to those of the next block.

```
python tools/lights.py [--exe DIR] [--out DIR]
```

## extract.py

Converts stage geometry into glTF files under `assets/models/` and writes `assets/index.json`, which the viewer reads. Next to
each stage it writes lineups of the vehicles (`stage<N>_vehicles.glb`) and of the people (`stage<N>_people.glb`) of the stage,
and `assets/stages.json` with the place where the missions of each stage begin. The parked cars are in the stage file as one model per
kind; the game places those of the mission. The people are there as one figure per type, with a skin over its bones. What the game
shows only at times is in nodes of its own: `far_<district>` and `inside`, with the box of the latter in `stages.json`; what some missions put there or take away in
`on_<bit>` and `off_<bit>`.

```
python tools/extract.py                # stages 1 2 3 5 6
python tools/extract.py --stage 3      # one stage (the last stage is made by arena.py)
```

Options: `--game DIR` (unpacked package or the folder of the PC release, default `build/xbla`), `--exe DIR` (default `build/exe`), `--out DIR` (default
`assets`), `--flip-z` to mirror the geometry.

Besides `stage<N>.glb` it writes `stage<N>_zones.glb` for the stages that have volume chunks (types 56 to 58 in the objects of
the placement family with no texture list; stages 1, 2 and 5): the shadows of the buildings (see formats.md), and from these with
`shades.py` `assets/shades/stage<N>.bin`, their faces by cells of the ground for the shader; and `assets/stages.json` with the places missions start at and the spray cans.

## interface.py

Writes the menu screens: the title, the garage, the loading screen and the in-game display. The 3D parts become glTF files
with a joint hierarchy, a skin and animations; the 2D parts become sheets and a list of sprites.

```
python tools/interface.py
```

| Output | Contents |
| --- | --- |
| `assets/models/title.glb`, `loading.glb`, `garage.glb` | the 3D parts; one animation per object motion |
| `assets/models/radio.glb`, `assets/models/records/*.glb` | the songs page and the parts of the results page of the garage |
| `assets/models/sheet/` | the boards of the pause, the pieces of the maps and the marks on them, one file each |
| `assets/ui/<screen>_<n>.png` | the texture sheets of each screen |
| `assets/ui/letters.bin`, `assets/ui/patterns/` | the letters and the patterns a graffiti can be made of (`tools/letters.py`) |
| `assets/screens.json` | per screen: trees and their animations, cameras, camera slots, sprites (position, size, texture rectangle) |

The addresses of the executable's tables that tell which tree, texture list and motion belong together are constants at the top
of the script; [screens.md](screens.md) says what they are.

## skaters.py

Writes the 16 characters of `PLAYER.AFS` as skinned glTF files with their 176 motions (`m000`, `m001` ...). Every motion
keys every joint (a channel the game leaves out is written with the object's own value), so that switching between motions in an
engine that keeps the last value does not leave a joint where the previous motion put it. `<name>_face.glb` is the face, a part of its own on
the head (object 11): `m000` after a hit or with little health, `m001` speaking or glad, `m002` everyday. The three of a gang
have looks of their own: `looks` in the listing names the pictures of the first to the third rival in `assets/images/skaters/`.
`<name>_far.glb` is the simpler body of a rival more than 500 ahead of the eye, on the same bones.
`images/skaters/<name>_streak.png` is the light the heels leave behind.
`<name>_shadow` in the model is the body that casts the shadow, a tree of volumes (`+0x44` of the record) on the same joints.

```
python tools/skaters.py              # assets/models/skaters/<name>.glb and assets/skaters.json
python tools/skaters.py --only 7     # one character by id
```

The character ids and the order of the containers come from the load lists in the executable.

## items.py

Writes `assets/models/items.glb`: the two spray cans (`can0`, `can1`), the health items (`item_b0`, `item_b1`) and the soul
(`item_c`) with their spin (`spin0` ... `spin4`); `marker0.glb` and `marker1.glb`, the arrow over a spot and over one a mission has marked;
and `spray.glb`, the cloud at a can; `exit.glb`, the arrow at a way out; `gestures/gesture<N>.glb` and `gestures/missed<N>.glb`, the sign of each
gesture of the spraying and what becomes of it after a miss. `piece0` and `piece1` are the cans somebody throws. `skates/` holds what the
skaters leave in the air and on the ground and the signs over their heads, with the frames of each in `skates.json`; the pictures of the current go to
`images/skates/`.

```
python tools/items.py
```
It also writes `spray_views.json`, the camera motions a large spot is sprayed with.

## sosb.py

Decodes the one-shot sound banks of `E_SND_SE.AFS` (`SND_SE.AFS` with `--archive`). `--export` writes the common bank and the banks of
the characters, the stages and the enemies as WAV files to `assets/audio/sfx/` and lists them in `assets/audio/sfx.json`, with the part that repeats (`loop`) of those that go on; without it a bank is listed on the
console and written with `--out`.

```
python tools/sosb.py --export
python tools/sosb.py --member 5 --out build/sfx
```

## motion.py, rig.py, scene.py

Libraries used by the scripts above: `motion.py` reads object motions and camera paths, `rig.py` writes a tree as a skinned mesh,
`scene.py` reads the pointer table at the start of a menu data block (trees, motions, camera paths, sprites).

## arc.py, audio.py

`arc.py` lists and extracts the `ARCB` containers of the `CUSTOM` folder; `audio.py` writes the music and the sound effects as
Ogg files under `assets/audio/` and an index `assets/audio.json`.

```
python tools/arc.py build/xbla/CUSTOM/MUSIC.ARC            # list
python tools/audio.py                                      # assets/audio/music, assets/audio/sounds
```

## cars.py

What the parked cars of the stages react to: per kind whether a blast, a tank or fire does something to it, whether it rocks when it is
touched, and the solid of the flattened car; the jump of a car that blows up, the sparks, the puff and the pictures of the flames. The
wrecks and the flat cars are nodes `wreck_<kind>` and `flat_<kind>` in the model of the stage, beside `car_<kind>` (extract.py).

```
python tools/cars.py                 # assets/cars.json, assets/models/cars/ and assets/images/cars/
```

## arena.py

Writes the last stage, which has no blocks and placements: a turning record, four towers and the figure in the middle, each a tree of
objects with motions, and solids that are trees with motions as well.

```
python tools/arena.py                # assets/models/arena/<name>.glb and assets/arena.json
```

`arena.json` has the file and the frames of the motions of every model, the shapes of every node of the solids, the five spots and the pictures of the fire.

## spots.py / graffiti.py

`spots.py` finds the graffiti spots of the stages (their layout is in the header of the tool), with the cameras that watch them; `extract.py` writes them to
`assets/stages.json` (`spots`: district, number, size class, position, the points the skater stands on while spraying, `quad` the triangles of the
picture and `mark` those of the rivals' mark, each corner with place, texture coordinates, stroke, paint and object). `graffiti.py` writes the
111 pictures of `E_GRF.AFS` and the five marks as PNG files and `assets/graffiti.json`. In a stage, the skater presses spray near a spot (`C`, `Z` or the
left trigger) and the picture comes up stroke by stroke.

## gestures.py

Reads the tables of the spraying gestures, the per character parameters (size class of the gestures, most spray cans) and the
spraying motion numbers from the PC release's executable and writes `assets/gestures.json`. The code that uses them is
described in the header of the tool; `scripts/game/stage.gd` ports the state machine.

```
python tools/gestures.py "path/to/PC release"
```

## physics.py

Reads the movement parameters of the skaters (the block they share and the block of each of the 16 characters) from the PC
release's executable and writes `assets/physics.json`: every block as the integers and as the floats of the same dwords, and the
names and points of the tricks (`tricks`; the lists of each character are in `assets/skaters.json`). The movement in `scripts/game/skater.gd` reads them by their offset; [movement.md](movement.md) says what they do.

```
python tools/physics.py "path/to/PC release"
```

## collision.py

Reads the collision geometry of the stages (the grid the game's player code tests its ray and spheres against, see
[formats.md](formats.md#collision)) and writes `assets/collision/stage<N>.bin`: the triangles of the stage in groups of one mask
and one surface type. `-v` lists how many there are of each. The solids the game adds to the grid are in it as well: the meshes that
stand by themselves and those of placed objects. `stage<N>_on_<bit>.bin` and `stage<N>_off_<bit>.bin` hold those of the objects a
mission puts into a block or takes away (`SWAPS` in `layout.py`); the bits are `swaps` in the rules of the mission.

```
python tools/collision.py [--stage 1] [-v]
```

## fnt.py

Reads the bitmap fonts (`FNT1`) of the PC release's `FONTS.ARC` and writes `assets/fonts/<name>.png` (white letters, dark
edge) and `<name>.json` (line height, `glyphs`: character code to x offset, advance, rectangle). See the header of the
tool for the layout. `scripts/core/bitmap_text.gd` draws text with them.

```
python tools/fnt.py "path/to/PC release/CUSTOM/FONTS.ARC"
```

## playlists.py

Writes the 200 playlists of the music to `assets/playlists.json`, `{tracks, again}` for each number the game starts its music with (`again`: where
the round starts). `Sound.tune(number)` plays one.

```
python tools/playlists.py --exe "path/to/PC release"
```

## story.py

Exports the 35 scenes of the story (`DEMO01.AFS` .. `DEMO35.AFS`): the talks of the DJ, the comic strips and the films. Each becomes
`assets/models/story_NN.glb` (a node for every object of every shot, an animation for each shot; the name of a material says how it is
shaded, see `scripts/core/model_shade.gd`) and `assets/story/NN.json` (cameras, lights, text in five languages, voices). `assets/story.json`
is the table of the scenes, the voices go to `assets/audio/voices/dj_NNN.ogg`. It needs `jetsetradio.exe` of the PC release in `--exe`.
`scripts/screens/cutscene.gd` plays the scenes; `-- --screen=cutscene --scene=5` starts one.

```
python tools/story.py --exe "path/to/PC release" [--scene 1 5 30]
```

## comic.py

The first exporter of the opening alone (`assets/models/comic_30.glb`, `assets/comic.json`). `story.py` covers it and the game no longer
reads its files.

## ghidra/

Ghidra scripts for the unpacked image. Import `image.bin` as a raw binary at `0x82000000` with the language
`PowerPC:BE:64:A2ALT-32addr`, set it up, store the analysis options, and only then analyse. That is three runs of
`analyzeHeadless`:

```
analyzeHeadless build/ghidra jsr -import build/exe/image.bin -loader BinaryLoader -loader-baseAddr 0x82000000 \
	-processor PowerPC:BE:64:A2ALT-32addr -scriptPath tools/ghidra -noanalysis \
	-preScript SetupImage.java build/exe/functions.tsv build/exe/imports.tsv \
	-preScript AnalysisOptions.java
analyzeHeadless build/ghidra jsr -process image.bin
analyzeHeadless build/ghidra jsr -process image.bin -noanalysis -scriptPath tools/ghidra -postScript NameFromStrings.java
```

| Script | What it does |
| --- | --- |
| `SetupImage.java` | splits the image into one memory block per PE section, creates the functions from `functions.tsv`, names the import slots and thunks `<library>_<ordinal>` |
| `AnalysisOptions.java` | turns off the non-returning function analyzer, which otherwise deletes the code of about a fifth of the functions; the setting only applies to the next run, hence the separate analysis step |
| `NameFromStrings.java` | run after analysis; names functions after `Class::method` assertion strings and `name: ...` trace messages they use |

Ghidra's stock PowerPC definition does not know the Xbox 360's VMX128 vector instructions, so functions that use them are only
partly disassembled.

## pictures.py
Finds the textures the files in `assets/images/*/` were written from and lists archive, member and number in `assets/pictures.json`; the game
decodes them from there (`scripts/core/pvr.gd`). Run it last, on the release the files were written from.

## recipe.py
Not run by itself: while the other tools write models it notes the trees, textures and motions of each file with their archive, member and
address in `assets/models.json`. The game makes those files from the archives (`scripts/core/recipe_model.gd`); `tests/models_check.gd` compares
them with the exported ones. The stages have a listing each, `assets/recipes/stage<n>.json`: every placed object with its place and textures,
then the trees of the props, cars and people (`scripts/core/stage_model.gd`).
