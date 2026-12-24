# File formats

What is known about the game's data files so far. All offsets are in bytes; the executable image is big-endian PowerPC, the
archive tables are little-endian, and most data blobs are big-endian.

## AFS archives

The game data lives in `DATA_BE/JETRADIO/*.AFS`. An archive is:

```
0x00  "AFS\0"
0x04  u32  number of members              (little endian)
0x08  n x { u32 offset, u32 size }        (little endian)
...   zero padding; the first member starts at 0x80000
```

Members are aligned to 0x800 and are not named; they are addressed by index. A member can have size 0.
The executable keeps a table that names each archive and its member count (see Partitions below).

Archives come in language variants that carry a prefix: none (the base set), `E_`, `F_`, `G_`, `S_`. The `U_*` archives are
not used by the executable.

## Partitions and load lists

Every archive is a numbered partition (0 to 81). Six tables in the executable list the 82 partitions for each language slot
(unprefixed, `E_`, `G_`, `F_`, `S_`, and `E_` again); the partition number is the same in every slot, only the file name changes.
`tools/manifest.py` writes them to `partitions.tsv`.

What each member is, and where it is loaded, is not in the archives. It is in the executable, as "load lists": runs of 0x20-byte
records, each ending the list with a record whose first word is `0x52`:

| Word | Meaning |
| --- | --- |
| 0 | partition number |
| 1 | member index |
| 2 | destination in the game's memory window (0 = none) |
| 3 | descriptor pointer (textures only) |
| 4 | descriptor count (textures only) |
| 5 | type |
| 6 | tag for sound banks (`SOSB`, `SMSB`, `SMPB`, `SFPB`, `SFOB`) |
| 7 | flags |

Types: 0 and 1 texture packs, 2 and 3 plain data, 4 and 5 sound banks, 6 `PLAY` (character model container), 7 `PTEX`
(character texture container), 8 `XTFE` (effect textures). `tools/manifest.py` writes the lists to `load_lists.tsv`.

## Pointers and `.OFS` files

Data that contains pointers stores them as Dreamcast addresses (`0x8C000000` and up, big endian). A blob is meant to sit at a
fixed address: the destination in its load record maps to a base address by

```
base = 0x8C000000 | (destination & 0x01FFFFFF)        # destination 0x20F00000 -> base 0x8CF00000
```

and a pointer `p` inside the blob refers to byte `p - base` of the blob. Pointers that point outside the blob refer to other
blobs loaded in the same scene.

A `.OFS` file next to an archive lists which words are pointers: an array of little-endian u32, ascending, each an absolute
offset into the `.AFS` file. When there is no `.OFS`, every word in `0x8C800000..0x8CFFFFFF` is treated as a pointer.

## Textures

Texture packs hold Dreamcast PVR textures: a sequence of blocks, each

```
"GBIX"  u32 length (8)  u32 global index  u32 index again
"PVRT"  u32 length      u8 pixel format   u8 data format   u16 pad   u16 width   u16 height   data...
```

All little endian. Pixel formats are the usual PVR ones (ARGB1555, RGB565, ARGB4444, YUV422, bump, 4 and 8 bit palette). Data
formats seen as mip-mapped: 0x02, 0x04, 0x11 and 0x12. Vector-quantised data has a 256-entry codebook of 8 bytes before the
indices; pixels are stored in Morton (twiddled) order.

The length in a `PVRT` header is sometimes wrong (larger than the texture), and the blocks of a pack are 0x20-aligned, so a pack
is read by finding every `GBIX` block that is followed by `PVRT`, and a texture ends at the earlier of its stated length and
the start of the next block. Small vector-quantised textures (data formats 0x10 and 0x11) use 16, 32, 64, 128 or 256 code book
entries depending on the width and on whether mip maps are present.

### Texture lists and bindings

A model refers to a texture by a number (the 13-bit id of its texture chunk). The number is a slot of a texture list: a header
`{array pointer, count}` in the executable's data. Which pack texture fills which slot is stored in the executable, per pack,
as a *descriptor*:

- type 1 (most stage packs): pairs of `(patch array, address)`. A patch array is a list of `(list header, slot)` entries ending
  with a zero header; `address` is where one texture of the pack sits once the pack is loaded.
- type 0 (the later stages): pairs of `(record, address array)`. A record is `(list header, count)`; the addresses fill slots
  `0 .. count - 1` of that list.

The load address of a pack is not the destination of its load record, so the base is found by trying each texture start of the
member and keeping the one that puts the most addresses on texture starts. Packs of areas replace one another in the same
slots, so a stage uses one area pack for each slot.

Each object has its own list. The executable keeps, per stage, arrays of object pointers (in the host form `0x20xxxxxx`)
directly followed by an array of list headers of the same length; entry `i` of the second array is the list of object `i`.

### Material colours

A material chunk in a polygon list carries its colour as a 32-bit field. Because the list is made of 16-bit units the halves
are exchanged: read as a big-endian word the value is `0xGGBBAARR`. Colours in the vertex list are plain `0xAARRGGBB`.

## Object placement

A stage archive holds object trees modelled around their own origin (their evaluation flags usually say "ignore position,
rotation and scale"). The game places them from lists of entries, in the archive itself:

```
s32 id            -1 = unused, below -1 = end of a run
f32 x, y, z
s32 rx, ry, rz    65536 per turn
f32 sx, sy, sz    scale, only in the lists of 13 words
...               10 or 13 words per entry in all
```

An id selects an object pointer in an object table and a texture list in a parallel list table, both in the executable's data.
Entry lists are reached through a block table (one pointer per block of the stage: 63, 114, 46, 71 and 81 in stages 1, 2, 3, 5 and 6): either each pointer
leads to a null-terminated array of entry pointers, or to entries laid out one after another. The addresses of the block,
object and list tables are those of the retail executable and are listed in `tools/layout.py`.

The placement matrix is `T * Rz * Ry * Rx * S` (the point is turned about X first). Objects with their own rotation use the same
order, or Y, X, Z when the evaluation flag `0x20` is set.

Besides these lists, the game creates **props** as tasks when the player enters a block (traffic cones, bicycles, signs, bins). Their
entries have the same first seven words and ten or more in all; the object and list tables are indexed by a type number
(28 types in stage 1, up to 92 in stage 2). `tools/layout.py` reads them like the other families, `tools/props.py` adds what the
game does with them.

A third table per stage gives each type its **hull**, a tree of 0x44-byte nodes in the space of the placement:

```
u16 shape         0 none, 2 sphere, 3 capsule, 4 box, 6 mesh
u16 category
u32 data          sphere: centre and radius; capsule: two points and radius; box: eight corners;
                  mesh: {points, strip records, u16, u16 number of records}, the records of the stage collision
u32 marks
f32 x, y, z       s32 rx, ry, rz        f32 sx, sy, sz        f32 the point its movement is taken from
u32 child, u32 sibling
```

A character has such a tree too (`+0x6C` of its record in the `PLAY` container): the objects of its first tree in the same order, a
sphere each. The spheres move with the bones, and a prop is hit when one of them touches its hull.

**Blocks**: a variable of the executable points to `{records, count}`, the zones of the stage. A record is 0x38 bytes: bounds (six
floats), `{cells, count}` the zone is made of, `{cells, count}` cut out of it, the group and the number of the block in its group
(the sizes of the groups are set by the stage's start routine). A cell is six points and six normals; a point is inside when it is
behind all of them. Another table lists for each block the ones that are switched on with it. A mission names the block it begins
in at `+0xD4` of its data block.

The objects of the family with no list table (stage 1: the fourth family of `layout.FAMILIES`) hold only volume chunks: closed
bodies of 100 to 800 units, up to 750 units tall, placed once or up to 38 times. They are the shadows of the buildings: each is drawn
with its block, and whatever lies inside of one is darkened with black at 127/255, like the shadow of the skater. All their edges run
one way in one face and the other way in its neighbour, so above a point inside there is one more face that looks up than down.

Vehicles come from the mission sets (see "Mission blocks"). Some trees are collision meshes drawn in flat debug colours; they are
left out of the exported stages.

## Collision

What the skater runs on and into is not the drawn geometry: each stage file holds a grid of 32 x 32 cells of 128 units (the cell
of a point is `x >> 7`, `z >> 7`, modulo 32). A pointer to it is a variable of the executable, set by the stage's start routine
(`tools/collision.py` lists them). A cell is `{pointer, count}` of entries of 16 bytes:

| Offset | Content |
| --- | --- |
| 0 | pointer to the vertex array the strip indexes (three floats a vertex) |
| 4 | pointer to the record of the strip |
| 8 | two s16, the height range of the strip |
| 12 | u16 key of the tile of cells the entry is for |

and a record is 0x24 bytes: six floats (the bounds of the strip), a pointer to s16 vertex indices (a triangle strip, the first two
are the first two vertices), u16 flags (`0x4000`: the first triangle is wound as written), u16 triangle count, u16 mask and u16
surface type. The mask says which of the game's tests see the strip, and each test carries a mask of its own: the ground ray of the
skater `0x81`, its spheres 2 on the ground and 3 in the air, the camera's ray 3. The masks seen in stage 1 are 1 (ground: types 0, 5,
6, 9, 10, 12, 16, 17, 30, 32), 2 (walls: types 1, 2, 4, 18, and ceilings: type 11), 4 (types 3, 15 and 57, thin strips along
ledges and rails), 8, 16 and 64. A stage has 5,000 to 17,000 triangles. The volume chunks inside the object trees (chunk types
56 to 58, see above) are not this.

## Character containers

`PLAY`, `PTEX` and `XTFE` start with `{tag, offset A, offset B}`; offsets are relative to the start of the member and are turned
into pointers by adding the member's address. The tags are stored in the file as `YALP`, `XETP` and `XTFE`.

`PLAY`: table A is a list of `{kind, offset}` pairs ending with kind 0. Kinds 1 and 2 are object trees (kind 1 five times, the
same figure in different states, kind 2 once), 3 is an array of 176 motion pointers for the first kind 1 tree, 4 an array of
three for the kind 2 tree, 5 and 6 are structures not read yet, 7 a list.

Table B is made of records of 35 words, ended by a record whose first word is negative (there is one record per container):

| Words | Content |
| --- | --- |
| 0 | a number (0) |
| 1 to 24 | six groups of four pointers; each group repeats one pointer (the five trees and the effect tree) |
| 25, 26 | the motion array of kind 3 and the three motions of kind 4 |
| 27, 28 | kind 5 (twice) |
| 29 | kind 6 |
| 30 to 33 | four small tables of motion numbers: `1 1 5 5 7 7`, `11 11 11 12 12 12`, `10 13 15 24`, `3 14 17 21` (Beat); what selects them is not known |
| 34 | kind 7 |

The game's loader turns the offsets into pointers by adding the address of the member and treats a zero pointer in these
records as an error. Between the small tables and the structure of kind 6 lie records that start `0x25110002, 0xFFFFFFFF` and
carry lists of frame numbers and float triples tagged `0xFF02`; they are not decoded.

Object trees use the Ninja object layout: flags, model pointer, position, angles and scale (three floats each), child and
sibling pointers (0x34 bytes). A model starts with its vertex list and polygon list pointers.

## Models

A model is a Ninja chunk model: a vertex list and a polygon list. Models in this game use only a few chunk types.

Vertex list: 32-bit words, ended by a word whose low byte is `0xFF`. Each chunk is

```
word 0   size << 16 | flags << 8 | type       size = number of words that follow
word 1   count << 16 | index offset
...      count vertices
```

Types 34 (position, 12 bytes per vertex), 35 (position and a colour word, 16), 41 (position and normal, 24) and 42 (position,
normal and a colour word, 28) occur. Strips refer to vertices by `index offset + n`.

Polygon list: 16-bit units, ended by `0xFF`. A header is `type | flags << 8`.

| Type | Meaning | Length in 16-bit units |
| --- | --- | --- |
| 0 to 5 | bits chunks (type 1 sets the alpha blend modes from the flags) | 1 |
| 8, 9 | texture id in the second word, bits 0 to 12 | 2 |
| 16 to 23 | material; one `0xAARRGGBB` word each for diffuse, ambient, specular as selected by bits 0 to 2 of `type - 16` | 2 + size |
| 56 to 58 | volume chunks (seen only as type 56, triangles of three indices); a body whose inside is dark: the shadow of a building, see above, or of a figure | 2 + size |
| 64 | strip, no texture coordinates | 2 + size |
| 65 | strip with texture coordinates in 1/256 units | 2 + size |
| 66 | strip with texture coordinates in 1/1024 units | 2 + size |

`size` is the second 16-bit word and counts the units after it. A strip chunk has a word `userOffset << 14 | strip count` and then
the strips: a signed 16-bit length (negative means reversed winding), then per vertex a 16-bit index, a signed `u` and `v` for
types 65 and 66, and `userOffset` user-flag words.

### Shared vertices

Objects of a tree do not each have their own vertex numbers. The game keeps the vertices of the objects it has drawn in one
buffer indexed by the numbers of the vertex lists (`index offset + n`), and the strips of an object may use vertices an earlier
object of the same tree wrote there. Objects are drawn parent first, children before siblings. This is how the limbs of a
character are joined to the body: a strip of the thigh refers to vertices of the hip. Reading each model on its own leaves out
about a quarter of the triangles of a character. `ninja.read_tree` reads a tree in drawing order and records, for each vertex,
the object that wrote it, so that a skinned mesh can follow the objects.

## Object motions

Characters, the garage figures, the title and the loading screen are moved by motions of one layout (not a list of keyframes
per channel). A motion is a header of `u16 flags` (`0x0011`, or `0x0015` with scale), `u16 frames` and a `u32` pointer to a key
table. The table has one entry per object of the tree it is made for, in drawing order, and sits right before the header:

```
u32 mask       0x01 position keys, 0x10 angle keys, 0x04 scale keys
u32 position   frames * 3 floats
u32 angles     frames * 3 s16, 65536 per turn
u32 scale      frames * 3 floats
```

A channel that is missing keeps the value of the object. The key data lies before the table. In the character containers the
pointers are offsets into the member, in the scene blocks absolute addresses. Frames run at 30 per second.

When a motion is played by an engine that keeps the last value of a channel nobody sets, every channel has to be written, the
missing ones with the value of the object; otherwise whatever the previous motion left on a joint stays there.

### Character motions

A character has 176 motions of 2 to 160 frames. The root object of most of them has no angle channel, in the others the root
carries an angle of half a turn. The motions come in pairs of which the second has that half turn: the figure is the same, but it
faces the other way, which is how the game skates backwards. Motions without the half turn face the way the skater moves (the
rest pose faces +Z). A few start with 0 and end with a half turn (turn arounds: 1, 4, 89, 90) and 33 and 34 are a quarter turn
either way. Ranges seen in the data of Beat (all characters share the numbering):

| Motions | Looks like |
| --- | --- |
| 0 to 3 | standing, small weight shifts (0 and 2 face forward, 1 turns round, 3 is the backwards one) |
| 4 to 7 | getting up, crouching |
| 8, 9 | leaning back, arms forward |
| 10 to 12 | crouch that rises, balance recovery |
| 13 to 15 | a fall and the way up again (49, 64 and 68 frames) |
| 16 to 27 | tumbling, lying on the ground, getting up |
| 28, 51, 60 to 65, 68 to 71 | one push of 28 frames and the glide that follows (forward); 66, 67 and 83 to 86 the backwards ones |
| 29 to 50 | groups of four to six short motions with a 14 or 16 frame loop in a deep skating crouch (29 to 32 backwards, 35 to 50 forward) |
| 53 to 59 | standing with a gesture, 20 frames each |
| 76, 77, 91 to 96 | landing from a height, falling flat, sliding, getting up |
| 97 to 112 | deep crouch (the pairs 97/98, 99/100 ...) |
| 113 to 118 | strides, in pairs (113/114, 115/116, 117/118) |
| 119 to 126 | 48 frame spins (half and full turns, both ways) |
| 127 to 141 | grinding: groups of three (12 frame start, 59 frame loop, 4 frame end) |
| 142 to 175 | tricks and graffiti, 10 to 81 frames |

The three motions of kind 4 (176 to 178) are made for the second tree and are not played on the figure. This table was made by
looking at the motions, and the game's own table of what plays when was not found; the port picks from it (see
[screens.md](screens.md)).

Camera paths are a plainer record `{u32 data, u32 frames, u16 0x01C1, u16 interpolation}`; `data` points to four channel
pointers (position, target, roll, field of view) followed by four counts. Position and target have 16-byte keys
`{frame, x, y, z}`, roll and field of view 8-byte keys `{frame, angle}`. The counts of the two angle channels are not reliable;
their keys run to the last frame.

## Menu data blocks

The title, loading, garage, game and tutorial screens each have one block loaded at a fixed address. The block starts with a
table of pointers: object trees, motions, camera paths and sprites, in an order only the drawing code knows. A sprite is a
header `{u32 element, u32 1, ... six floats of 1.0 ...}` that points to an element:

```
u32 texture << 16 | attributes
f32 x, y, width, height        in a 640 x 480 picture
f32 0
f32 pivot x, pivot y
u32 colour * 4                 ARGB per corner
f32 u0, v0, u1, v1             rectangle of the texture, 0 to 1
```

The texture number is a slot of the texture list the drawing code sets before it draws the sprite. See
[screens.md](screens.md) for the screens.

## Sound

`CUSTOM/MUSIC.ARC`, `SOUNDS.ARC`, `IMAGES.ARC` and `FONTS.ARC` are containers of the Xbox 360 release: `ARCB`, a big endian
`u16` count, and `count` entries of 0x48 bytes (a 64-byte name, `u32` offset, `u32` size, big endian). The entries are scrambled
with a byte stream: the minimal standard generator `x' = 48271 * x mod (2^31 - 1)` seeded with the count, each byte XORed with
`(x' + x' / 255) & 0xFF`. The members are stored as they are; the music and the sound effects are Ogg Vorbis.

Music file names are the names of the original's streams with the ending changed (`ROCK_M.ADX` is `ROCK_M.OGG`). The executable
keeps the stream names in a table of 24-byte records at `0x82C910C8`, in alphabetical order.

The game starts its music by the number of a playlist. The PC executable has 200 of them at `0x820D78`, 12 bytes each:
`{first entry, mode, flag}`. An entry is `{track, next entry}`, the track an index into the names (`0x804000` there), and the last entry
leads back into the list or to nothing: a stage starts with a burst of noise and the station call and then goes round its songs with
the short pieces that join them. The talks of the DJ are the members of `SND_DJTALK.AFS`, by number.

### Sound banks

`SND_SE.AFS` and `E_SND_SE.AFS` hold, after five Ogg streams, the one-shot banks (`SOSB`, members 5 to 66), the sequence banks
(`SMSB`, `SMPB`) and two more. A bank is little endian: `{"SOSB", u32 version (2), u32 size, u32 count, u32 offsets[count]}`, and
each offset leads to a 64-byte record `"SOSP" ... "ENDP"`:

| Offset | Size | Content |
| --- | --- | --- |
| +4 | 2 | bits 0 to 2: bits 16 to 18 of the sample offset; bits 7 and 8: format (0 16-bit, 1 8-bit, 2 4-bit ADPCM); bit 9: loops |
| +6 | 2 | low 16 bits of the sample offset (from the start of the bank) |
| +8, +10 | 2, 2 | loop start and end, in samples |
| +16 | 2 | pitch: bits 0 to 9 fraction, bits 11 to 14 octave (bit 14 set: below the base rate) |
| +23 | 1 | level, low four bits: steps of 3 dB below full |
| +52 | 2 | length in samples |

The sample rate is `((pitch & 0x3FF | 0x400) * 44100 >> 10)` shifted by the octave. The ADPCM is decoded low nibble first with a
step that starts at 127 and is multiplied by 230 230 230 230 307 409 512 614 over 256 after every nibble (between 127 and 24576);
the difference of a nibble is `(2n + 1) * step / 8` with the sign in bit 3, truncated toward zero. The executable's decoder is at
`0x824ED6D0`, the record reader at `0x824ED990`.

A sound is started with a bank number below 8 and a sound number (`0x824ED098`). The bank a list loads into is the byte at +0x1C
of its load record (sound lists carry bank 0 to 6, or 255 for the lists that take the next free one). `0x82D79938` is a table of
the 78 sound lists: list 0 is the common bank (member 5, bank 0), then the first bank of each character (even members 6 to 34,
16 sounds, bank 1) and the second (6 and the odd members 9 to 35, 15 sounds, bank 2). The sound manager (`0x823651C0`) takes a
kind and a sound number; the kind selects the bank and a static record (`0x82363560`).

## Mission blocks

`MISSIONDATA.AFS` and `MISSIONSET.AFS` members are chains of blocks, loaded at base addresses `0x8CDE0000` and `0x8CDE6000`.
Data blocks start with `JMDc` and version 2, with the next block's pointer at `+0xEC`. Set blocks start with `JMSc` and
version 1, with the next pointer at `+0x50`. A zero next pointer ends the chain.

A data block holds about 40 words from `+0x08`; the word at `+0x14` is the mission type (0 to 9). Further out are vectors at
`+0x70`, `+0xA4` and `+0xB0`, and four pointers (`+0xBC`, `+0xC0`, `+0xC4`, `+0xC8`) to arrays of 12-byte elements.

A set block has pointers at `+0x10` to `+0x48`. The ones at `+0x18`, `+0x1C`, `+0x20`, `+0x24`, `+0x28`, `+0x30` and `+0x44` point
to arrays of record pointers that end with a null pointer.

Some members (tagged `JMSb`, and four of the data members) were left as raw little-endian data.

### What is known inside a block

The word at `+0x10` of a data block is the number of the set member the mission uses in most stages (for stage 1 the data
members 0 to 11 name the sets 1 to 8, 0, 40, 41 and 42). It is not reliable for every stage, so `tools/mission.py` gives a set
to the stage whose placed objects lie closest to nearly all of its spawn records.

| Block | Offset | Content |
| --- | --- | --- |
| data | `+0x70` | where the mission starts (three floats); the point most missions of a stage share is the start of the stage |
| data | `+0xA4` | what the mission's camera looks at |
| set | `+0x34` | table of sector entries; each is a null-terminated array of pointers to **vehicle spawn records** |
| set | `+0x38` | like `+0x34`, 16-byte entries `{x, y, z, flag}` (positions of things placed by the mission) |
| set | `+0x3C` | 20-byte entries `{x, y, z, flag, handle}` |
| set | `+0x40` | 24-byte entries `{x, y, z, flag, type, handle}` |
| set | `+0x2C` | table of sectors filled in by the game while running (empty in the file) |
| data | `+0x5C` | list of commands, 8 words each, ended by a zero command; the mission runner switches on the first word |

A vehicle spawn record is

```
s32 type          index into the stage's vehicle tables
f32 x, y, z
s32 rx, ry, rz   65536 per turn
...
u32 handle        filled in by the game
```

Vehicle types select a model from tables in the executable (high detail, low detail, texture list; a second set follows).

## People of the stages

`ENEMY.AFS` holds pairs of members: a texture pack (even) and a model blob (odd). Four of the blobs (members 47, 49, 51 and 53,
loaded at `0x20AD0000`) are the people of the stages: 17 to 23 object trees of eleven parts each, 64 to 100 triangles, about 16
units tall, each with its own face and clothing sheet (128x128). A table in the executable gives the model and the texture
list for every character type. The trees are in their rest pose; motions and the code that places people were not decoded.

The other blobs are the enemies, a texture pack and after it the models and motions of a kind, loaded at `0x20A00000`. Which tree, which
motions and which numbers a kind has is in the executable (`tools/enemies.py`). Members 44 and 45 are the pictures and models of the effects all
kinds share, loaded at `0x20FF0000` with addresses from `0x8CFF0000`.

Not decoded yet: motions, where people are spawned, and the sound bank layouts.

## Spray cans

The mission set blocks (`JMSc`, see "Mission blocks") have three tables of sector entries, at `+0x38`, `+0x3C` and `+0x40`. Each
entry leads to a null-terminated array of pointers to records. The game makes one pickup task (size `0xD0`) for every record
of the first table (`0x82383588`; update `0x823758D0`, draw `0x82375608`):

| Offset | Size | Content |
| --- | --- | --- |
| +0 | 12 | x, y, z |
| +12 | 4 | kind: 0 is the small yellow can, anything else the larger teal one |

A small can is a sphere of radius 5, a large one of 7.5. Either comes back 3600 updates (two minutes) after it was touched, unless an
enemy threw it down. They spin once in 29 frames. The models, the spin motions and the picture are not in the stage files: the objects are in the
`main` block of `PLAYER.AFS` (member 16, loaded at `0x8C8E1000`; the small can at `0x8C8E1AEC` with its motion at `0x8C8EADD0`, the
large one at `0x8C8E283C` and `0x8C8EAE98`), drawn with the first picture of the `XTFE` block after it (member 17, a 256x256
sheet of item faces). Each mission set has cans of its own; `tools/mission.py` joins them (`stages.json`, `cans`).

`XTFE` is `{tag, offset of the picture lists, count, offset of an array of count offsets}`; the entries of the array are the picture
lists the item tasks pick by number (the cans use 8 to 11).

The two other tables are 20-byte records `{x, y, z, kind, taken}` (tasks `0x82386718`) and 24-byte records
`{x, y, z, kind, type, taken}` (tasks `0x82385EE8`). The types (10 to 14, 44 to 48, 78 to 82) select a flag in the saved progress
when the item is taken. The 24-byte records are the Graffiti Souls (the missions ask to collect them all). The 20-byte records are
health: kind 0 gives 20 % (radius 5), the other one 50 % (7.5), once. Both have an edge, a shell whose back faces are seen. They are placed in the stages (`items_b`, `items_c` in `stages.json`, models `item_b0`, `item_b1`,
`item_c` in `items.glb`) and taken for good.

## Story scenes (`DEMO01.AFS` .. `DEMO35.AFS`)

The talks of the DJ, the comic strips and the films between the chapters share one layout: member 0 is a data block at
`0x8C800000` (big endian), member 1 holds the pictures. The block starts with pointers to the commands, the shots and the texture
lists.

A shot is `{camera, light, objects}`: `{camera record, camera motion}` (tag `0x01C1`, see Menu data blocks), two light pointers and
a null-terminated list of pointers to objects `{tree, motion or 0, texture list or 0, flags}`. Without a texture list the last one
stays. A shot lasts as long as its longest motion, 30 frames a second.

| Object flag | Drawing |
| --- | --- |
| `0x01` | brightness per corner, `max(v, 0) + ambient` up to 1, `v` the light from the front times its strength; corners with a colour of their own keep it |
| `0x02` | hard edge: where `v + bias` is not below 0 the light colour, elsewhere the shade colour |
| `0x20` | like `0x01`; strips can ignore the light or the ambient part, and strips with flag `0x40` take their texture from the normal: `(n.xy + 1) / 2` |
| `0x08` | shadow volumes (chunk 58), pulled out along the light; what lies inside is darkened with black at 127/255 |
| `0x10` | the motion starts again at its end |
| `0x40`, `0x80`, `0x100` | a wall with the small, large or extra large graffiti the player has chosen in place of its texture |

A light is `vec3 direction, f32 strength, f32 ambient, u32 colour`, the second of the pair with a `u32` shade colour after it. The
first is for the flags `0x01` and `0x20`, the second for `0x02` and `0x08`.

Commands are 28-byte records `{type, shot, frame, ...}`: 4 is a line of text `{text, length in frames, language}` (0 Japanese in Shift
JIS, 1 English, 2 German, 3 French, 4 Spanish; `$n` breaks the line), 13 starts a voice `{number}`, 16 ends the list.

The PC executable has the rest: the pictures of the texture lists (`0x854BF0`, a list for each scene of pairs `{{list, count}, addresses}`
in the order of the lists of the block, an address is the place in member 1 plus `0x8C800000`), the voice of each shot (`0x854AC0`, members
of `SND_DJTALK.AFS`, -1 none) and the table of the scenes (`0x8DDB18`, 0x4C bytes each: number, area, chapter mask, order, name, at
`+0x44` the scene that follows or -1, at `+0x48` flags: 1 can be skipped, 2 comes back to the mission).

A shot counts as over 14 frames after its last one, and the next is brought in 30 frames before that; the last one fades to black
over its final 31. The picture is framed by black bars of 70 and 90 lines (of 480).

## Bitmap fonts (PC release)

`CUSTOM/FONTS.ARC` holds 13 fonts, little endian: `FNT1`, line height, three more metrics, the size of the picture,
the number of table entries plus one, a table from UTF-16 code to glyph number plus one (`u16`), the glyphs (12 bytes:
`i16` x offset, `u16` advance, `u16` left, top, right, bottom) and the picture (two bytes a pixel: luminance, then
alpha). The advance of the italic menu font is not the width of a letter: letters are drawn as wide as their rectangle.

## Letters of a graffiti (`FONT3DE.AFS`, `FONT3DJ.AFS`, `FONT3DTEX.AFS`)

One member is one letter: 62 Latin ones (the digits, then the letters, each after its forms with an accent) and 72 katakana. A member
is loaded at `0x8C800000` and holds five object trees one after the other: the plain shape, then the ones for left, up, right and down.
Their strips are the same, so that the vertices can be blended by number; the place of the root is not used. A voiced katakana has a second
object for its mark. The strips name the texture 0, 1 or 2 (face, edge, side) of a pattern; a member of `FONT3DTEX.AFS` is one of the
128 patterns with these three textures. The game draws the letters without light.

`tools/letters.py` writes them to `ui/letters.bin` (little endian). A part of a letter in `screens.json` says where it begins (`at`) and
holds `corners` places for each of the five shapes (three floats), `corners` texture coordinates (two floats) and `triangles` times three
corner numbers (`int32`).

## Graffiti spots

Each stage archive has a table of six pointers, one for each district of the stage, to null-terminated lists of spot records (its place
is in `tools/spots.py`). A mission names a spot by district and number. Words (big endian): `+0x00` size class (1 small, 2 square, 3 wide:
the small, large and extra large pictures), `+0x04` position, `+0x34` the direction out of the wall, `+0x40` place and scale of the
marker, `+0x58` a point on each of the six sides of its volume and `+0xA0` their outward normals, `+0xE8` mask of the gestures' pictures,
`+0xEC` pointer to the standing points (0x20 bytes each, first three floats the position) with the count at `+0xF0`, `+0xF4` pointer to
0xB0 byte stroke records with the count at `+0xF8`, `+0xFC` an object tree with the frame of the spot and the triangles of the picture.
A small spot has no points: it is sprayed in passing.
The pictures are 16 bit ARGB 4-4-4-4 words without a
header in `E_GRF.AFS` members 5 to 115: 37 each of 512 x 128, 256 x 128 and 128 x 128 pixels (by member size). Members 0 to 4 are what
the rivals have on the walls: 256 x 256, compressed.

`+0x100` points at a second tree of the same shape for the paint, its nodes {words, child, sibling}: a word a vertex, the stroke that
covers it in the high half and how far into the stroke (0 to 288) in the low half. Stroke 25 is the square of the rivals' mark, which is there from the
start; the mission's `load` says whose it is. The record of a character has a spot of the same layout at `+0x74`: the piece on the back of
a rival, whose triangles go with the bones.

## Missions

`MISSIONDATA.AFS` holds 53 members with the rules, `MISSIONSET.AFS` 64 with the placements; `tools/missions.py` names the fields it reads.
An event is 32 bytes, the kind and seven arguments; a list ends with kind 0. The triggers that start a list:

| Table | Record | Starts when |
| --- | --- | --- |
| `+0x34` lines | corners and normal, mask, mask now, used, events | the skater crosses the four corners from a side in the mask (`0x10000` along the normal, `0x20000` against it) |
| `+0x44` scores | score, events | the score reaches it |
| `+0x3C` tags | count, district (6: all), events | as many of the counted spots are done |
| `+0x38` near | 1, number, district, -, on, events | that spot is being sprayed |
| `+0x40` taken | event, done, -, events | the rival the event (kind `0xC`) brought has been sprayed |
| `+0x48`, `+0x4C` | event, -, on, events | the group of the event woke, or is done (a car at the end of its route) |
| `+0x50` routes | event, done, events | the route of the event is done |

A set has two more tables for the enemies. `+0x10`, per district, lists the graphs they find their way by: a count, the boxes and a
4x4 matrix into the space of the boxes (or 0). A box is 44 bytes: low and high corner, middle, count and list of its ways, each the
number of the next box and the place where they meet. `+0x18` lists the groups the events `2` and `3` bring; a group is a list of squads
of five words, ended by -1: kind, the test that wakes it, the numbers of the test, a count and the place (position, turn, number of members).
The tests are 0 the skater inside four corners, 1 ahead of the squad within an angle and a distance, 2 and 3 over a line (3 one way
only), 4 near it, 5 inside four corners that turn with it. The place of the kinds `0x1A` to `0x1D` is a list of as many records of 28 bytes as
the count says, position, turn and a number: the first is the post itself, in the others the number is 0 for a guard and else a parked vehicle.
Kind `0xE` is a car: `count` records of 20 bytes, position, speed and what it does there (1 to 8 slides, 9 and 10 spins, 11 straightens up,
12 falls, 13 hits a wall, 15 stops). The kinds `8`, `0xA`, `0xD`, `0xF`, `0x18` and `0x20` have a ring of `count` records of 24 bytes:
position, speed, distance to the next and flags (1 the other way round, 2 fast from here, 4 shooting from here, 8 to rest at, `0x10`
where they come in), with the number of members in the upper half of the flags of the first. The kinds `0x11` and `0x15` have `count`
places of 16 bytes, position and turn, they go round. The kinds `0x12` to `0x14` have 28-byte records: he himself with the number of his
look, and the places of what he throws down with its number (3 and 4 a small and a large can, 5 and 6 the health items). `+0x1C` lists the spots enemies carry, records
like the spots of a stage in the space of the figure: event `3` brings group `a` with spot `b` on it, and with 1 as its fourth
word the spot would count for the mission (no mission does that).

One table is looked at in a tick, in a round of nine. Kind `0x11` wins the mission and `0x12` loses it; when the time (`+0xE4`, seconds) is
over the mission is lost, or won if its type is 2. `+0x64`, `+0x68` and `+0x6C` list, for each district, the spots that count, those the
mission leaves out and those with the other marker.
