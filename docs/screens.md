# Screens

How the front end is put together, as far as it is known. Everything here is read from the game's own data and from the
tables of its executable (addresses of the retail image, `0x82......`).

The screens are drawn on a 640 x 480 picture; sprite positions below are in that picture. The angle of a camera is stored as
the horizontal angle of that picture (65536 units per turn); the port uses the matching vertical angle so that a wider window
shows more at the sides.

## Start-up

The PC release starts four tasks one after the other: the rating screen (`esrb.png` on black; `cesa.png` and `PSE_J.png` on white
in the Japanese region), the "Sega Heritage" film (`Heritage.ogv`, `Heritage_4_3.ogv` for a 4:3 window) and the logo of the port
(`blit_big.png`) and a notice about graffiti (the crossed out figures and the text, cut by `tools/pcdata.py` from the
console game's logo pack `U_SEGALOGO.AFS`). Fades are 30 frames at 60 a second (1/30 of the alpha a frame), the rating screen stays 90 frames (120 outside
Japan) and the logo 60. A button skips a step. The pictures and films are not in the console release: `tools/pcdata.py` copies them
from the PC folder, and `scripts/screens/intro.gd` shows them before the title. Without them the title starts directly.

## Demonstration

After 20 seconds on "press start" the title plays one of the game's recorded demonstrations (`PLAYDEMO.AFS`,
written by `tools/demos.py`): a stage with the skater driven by recorded input instead of the pad (stick angle and strength,
jump and boost as button bits). Any button returns to the title. Only the first demonstration is known to be stage 1; the
other four start in places of other stages and are not used.

## Title

Block `E_TITLE.AFS` member 0 at `0x8CF00000`.

| Slot | Content |
| --- | --- |
| `0x00` | camera path, 260 frames; the camera does not move (position -10.6, 28.2, 605.0, looking at 3.2, 4.5, -2.2, angle 100 degrees) |
| `0x04` `0x08` `0x0C` `0x10` | object trees: the logo (22 objects), the trade mark, the small print, the mascot |
| `0x14` ... `0x20` | their motions, 260 frames each: the logo is assembled from pieces |
| `0x24` | camera set-up: angle at +0x1C, near and far planes at +0x20 and +0x24 |
| `0x28` ... `0x3C` | sprites: "NEW GAME", the logo, "PRESS START BUTTON" (two places), "LOAD", "TUTORIAL" |

The trees are drawn 5 units in front of the camera and scaled down: translation (-10.6, 28.15, 600.0), scale 0.017. Once the
intro is over the game draws only the first tree, moved to y 30.15 and scaled 0.0085. The trees use the 128 x 128 texture of
`TITLE.AFS`; the sprites use the 512 x 512 sheet of `SEGALOGO.AFS` member 2. The title starts talk 157 of `SND_DJTALK.AFS`,
the call of the station, and no music.

## Loading

Block `E_LOAD.AFS` member 0 at `0x8CF70000`: slots 0 and 2 are object trees (20 and 21 objects), slots 1 and 3 their motions of
101 frames, played in a loop. The camera is the identity with an angle of 0x3C71 (85 degrees), the trees 80 units away. Neither
tree has textures: the yellow figure and the blue rings are one tree, the letters of "NOW LOADING" the other.

## Garage

Block `E_GARAGE.AFS` member 1 at `0x8C800000`. The start of the block is a table of 0x4C0 bytes of pointers; tables in the
executable select from it:

| Table | Content |
| --- | --- |
| slot 0 | the room (one tree), textured by the list `0x82D62650` |
| `0x82D7CDFC` | per character, a slot with its tree (slots `0x1F8` to `0x230` of the block) |
| `0x82D7CDC0` | per character, a slot with an object record: where it stands (position at +8, angles at +0x14) |
| `0x82D7CD48` | per character, the texture list patch array |
| `0x82D7CEB0`, `0x82D7CEEC` | per character, two idle motions (slots `0x268` and `0x290`) |
| `0x82CEB368`, `0x82CEB3A4` | per selection slot, an object record: camera position, camera target |
| `0x82CEB3E0` | per character, its selection slot |
| `0x82CEB2F0`, `0x82CEB32C` | per character, slots of the name plate and of the small name tag (sprites) |

There are 15 garage characters. Ids 0 to 9 are the ten skaters in the order Beat, Gum, Tab, Combo, Slate, Piranha, Cube, Mew,
Yo-Yo, Garam (the names are at `0x82D846D8`; the ids are those of the character containers of `PLAYER.AFS`); 10 to 14 are the
rivals. `E_GARAGE.AFS` member 0 has the six sheets (the map of Tokyo-to, the name
plates, the rival plates, the street / system / graffiti / radio titles, the second map and a text page).

The first screen (`garage.gd`) is a camera path (slot 8, 150 frames) with a stop for every entry: 0 graffiti, 17 the uptown, 30 the
town, 60 the yard where somebody asks to join, 90 records, 105 radio, 120 settings. While the uptown is new the path of slot 0xC is
used, and the uptown takes the place of the town. The yard is not an entry; the camera goes there from the map, which only shows the
notice of slot 0x1C0 as long as somebody waits. Slot 0x34C is a table of 76 texts; every name and line of the garage is in it.

| step | what it does |
|------|--------------|
| map (`garage_map.gd`) | a sign for every mission the story offers, 24 in the town and 9 in the uptown. The stick takes the nearest open sign within 45 degrees of its direction, then within 67.5 |
| skater | the row starts at Beat and leaves out who has not joined. 20 ticks from one to the next, the view turns in 5. The figures shown are power / 150, technique and graffiti out of the character's own numbers |
| greeting | motion 0x2BC + 4 * id at the first skater's place, seen by the camera path 0x314 + 4 * id |
| race | the rival is set by the mission, cannot be chosen, and greets after the skater |
| yard | who asks dances (0x2E8 + 4 * id) on the path of slot 0x19C; Combo and Cube come together and take no answer |
| results (`garage_records.gd`) | 20 tabs, five areas with chapters, races and two kinds of tagging; 12 while chapter 3 is not done. The parts are those of `E_SYSOPTION.AFS`, seen from 450 away |
| songs (`garage_tunes.gd`) | 27 songs on a radio, playlist 0x89 + n. The dial turns for 82 frames before the name shows; leaving goes back to playlist 1 |
| graffiti (`garage_graffiti.gd`) | `E_MARKEDIT.AFS` member 1 at `0x8C900000`. The picture for each size out of the 37, 35 and 35 of the game: only those that were found; one that was never sprayed is grey. The choice and what was sprayed are kept with the game |
| letters of a new graffiti (`graffiti_letters.gd`) | after the size: up to seven letters or katakana are typed, pulled into shape with the stick, moved, sized and turned one by one or together, seen through one of four lenses and covered with one of 128 patterns. What comes of it lies between the two painted layers |
| painting a new graffiti (`graffiti_painter.gd`) | painting by hand on two layers: 125 colours and five greys, a thin and a thick can by the triggers (`Z` and `C`), erase, clear, enlarge two or four times. The last stroke lies on a layer of its own and can be taken back. A stored picture is a file of `user://graffiti` and comes after those of the game in the list, 23 to a size |

The bars slide in and out as a quarter turn of a sine over 15 ticks. The garage has three sound banks of its own (members 60 to 62 of
`E_SND_SE.AFS`): effects, greetings, and what those say who ask to join.

Two stops open a list of the PC release (`list_page.gd`): LEADERBOARDS and ACHIEVEMENTS, or HELP & OPTIONS, STAGE SCORE (the results),
BONUS and RETURN TO TITLE. Its picture is 1280 x 720 with the eye 720 away from the middle; the title and the entries are turned by 30
degrees about their upright axis, so they get larger to one side.

The achievements (`achievements.gd`, `achievements_page.gd`) hold for all saved games. Some of them bring the songs of the bonus menu
(`bonus_page.gd`), which also shows the documentary. There is no service behind the leaderboards: the page says that they could not be loaded.

## Help and options

`options_page.gd`, from the title or the garage: HOW TO PLAY and the credits are `instructions.txt` and `credits.txt` of the PC release
(`assets/texts.json`), CONTROLS shows the picture of the pad, or the keys if no pad is connected. What is set lies in
`user://settings.json` (`Settings`):

| setting | what it does |
|---------|--------------|
| Music Volume | a balance: 50 is the middle, below it the music gets lower, above it the effects |
| Center Camera | the spray button puts the camera behind the skater anywhere, not only at a spot |
| Graffiti Camera | the picture of a small spot is taken from the wall in the lessons that are shown as well |
| Invert X Axis, Invert Y Axis | turn the right stick round; nothing uses its up and down yet |

## Characters

`PLAYER.AFS` holds, for each character, a `PLAY` container (five trees, 176 motions) and a `PTEX` container (textures). The load
lists in the executable give the order of the characters: member 8 (Beat), 12, 6, 4, 2, 14, 22, 0 (Mew), 32, 18, then the rivals
28, 24, 26, 30, 10 and 20. Tree 0 is the figure with its outline shell (inverted faces, drawn single sided), trees 1 to 3 are
variants for other states.

The motions come in forward and backward pairs (see [formats.md](formats.md#character-motions)); the game's table of which one
plays when was not found. The port picks by looking: 0 standing, 53 to 59 idle gestures, 60 and 62 the push, 38 and 46 gliding
and boosting, 8 braking, 97 in the air (142 leans far back), 10 landing, 13 and 14 falling.

## Stage

Stages are read as described in [formats.md](formats.md). The start of a stage is the point most of its missions share
(`+0x70` of the mission data); when nothing is under it the other places missions start at are tried, then the nearest floor.
The skater is tested against the stage's own triangles, seen from both sides, except the cut-out cards of tree leaves (see
[movement.md](movement.md)). The game's own collision data was not found; the volume chunks in the stage files are zones (columns
up to 750 units tall that tile the stage) and do not collide (`F1` shows them as red glass).

The movement and the camera of free skating are the game's own, ported from its player code (see [movement.md](movement.md)). The stick
turns the skater towards the direction it points in, relative to the camera; the camera trails the skater. `Shift`
(button X) boosts, `Space` (button A) jumps, `Q` `E` `R` `F` (right stick) move the camera, `M`, `Tab` or `Y` in the garage opens
the map of areas, `Esc` goes back. A hit on a wall at boost speed knocks the skater down. Spray cans float along the streets, walkways and stairs; touching one takes it (the count is in the `F1` text). Rails are not placed: the data for them was not found. `F1` shows the debug text (with what the skater last ran into) and the zones; with it on `[`
and `]` step through the motions.

The sky is the stage's backdrop trees, scaled up and kept on the camera. Which texture list each of them uses comes from the
call that sets the sky up in the stage's start routine, not from the object tables (`SKY_LISTS` in `tools/extract.py`). The light
is the garage's: a blue-grey ambient colour and one white directional light from above the camera.

### Shadows

Whoever skates has a second body made of volumes. It is pulled out 500 along the light, and whatever lies inside,
the skater too and the street below a roof as well, gets one sheet of black at 127/255: after the solid things and before those that are seen
through, once even where two shadows meet. Somebody farther than 300 from the eye casts none. `shadows.gd` finds the inside with a camera that
looks along the light at these bodies. The shadows of the buildings in stages 1, 2 and 5 are bodies of the stage and take part in the
same sheet; there the shader counts the faces above a point. Helicopters and tanks
cast theirs from any distance, seen by a camera of their own, and are never darkened themselves.

The enemies and their vehicles have a small closed body instead, turned with the light and with its tip put where the light goes; a point is in
it when an odd number of its faces is above. The people of the crowds only get a flat picture along the light, half clear. The way of the
light is that of the block of the stage the skater is in (`stage_light.gd`) and goes over in 10 or 30 ticks. The figures have the two
colours of that light, one on the side it comes from and one on the other, with a hard edge between them.

### What the skates leave behind

The heels of the player pull two streaks of light from a speed of 2.78 on, in some turns at every speed. A streak is the last ten places of a
line, kept where they were on the screen, so it hangs on the camera (`streak.gd`). A boost has two short white strips at the skates, and
every push of a skate leaves a black line on the ground, darker the more the skater leans, which goes away after three seconds
(`skate_lines.gd`). Rivals only have the strips of the boost.

The rest are small models that move by themselves (`tools/items.py`, `skate_model.gd`, `skate_effects.gd`). The marks of a motion call them:
sparks on a rail and while braking, dust at the wheels, paint from the can. Water has rings instead of dust. A heavy blow has a burst and
makes the camera nod, a light one a star, gas four puffs at the mouth, the current sixteen pictures in turn. In front of a spot that can be
sprayed, a balloon with the chosen graffiti of its size comes up over the head of the player, as long as there is paint.

## Sound

The title has no music, only a talk of the DJ (157). The garage plays playlist 0, the save slots 1, a stage in free play one of the two of
its pair: 5 or 6, 13 or 14, 21 or 22, 120 or 121, 122 or 123. System effect 0 is the cursor, 1 confirms, 3 goes back (`sys_se_e_s000`,
`s001`, `s003`).

The 59 files of `SOUNDS.ARC` are renders of the sound sets the retail build plays by (set, sound) number: `e_se_seq`
(19 sounds of the common bank, `SND_SE.AFS` member 5), `sys_se` (16, the menu), and a few per stage. Listening showed that
`e_se_seq` holds events of the world (a barking dog, gunfire and the like), not the skater's own sounds; picking jump, landing,
fall and boost from it was wrong and those effects are now silent. The skater's sounds are in sample banks (`SOSB`, AICA ADPCM)
that the retail build decodes itself. `tools/sosb.py --export` decodes them the way the build does (see formats.md): the common bank
and the two banks of every character, 259 different sounds. Sounds 0 to 9 and 14 of the character banks are the same for all
characters, the rest are the character's voice. Which sound is the jump, the landing, the roll and so on is not known yet.

With F1 on, `,` and `.` step through the sounds of the common bank and of the chosen character's banks (shown as bank and sound
number with the length) and then through the effect files; `/` plays the current one again. The names to put in
`scripts/core/sound.gd` are the `JUMP`, `LAND`, `FALL` and `BOOST` constants. There is no rolling or push sound yet.

## Menus of the PC release

The title shows the game's demonstration (the recorded input of `PLAYDEMO`) in a window behind the logo, a second
transparent window holds the logo trees. Menu: NEW GAME, LOAD, TUTORIAL, ACHIEVEMENTS, LEADERBOARDS, HELP & OPTIONS,
BONUS, EXIT GAME in the menu font (`main_menu.gd`), 40 apart from (640, 320) of 1280 x 720, the chosen one bright and the others at 0.65.
NEW GAME and LOAD lead to ten save slots on the green zigzag picture (`slots.gd`), each with the day it was stored; storing over one asks first. A new game plays the opening strip (`cutscene.gd`, `DEMO30`) before the garage. The
other entries open the pages of the PC release (`pages.gd`); HELP & OPTIONS is described below. The loading screen shows `loading_EN.png` on black.
The head-up display of a stage is `hud.gd`. All of it comes from the table of pictures at the start of `E_GAME.AFS` (`hud` in
`assets/screens.json`) and is placed in the 640 x 480 picture: the frame of the bar (slot `0x214`) with the bar from (34, 36), 240 wide for a
health of 150, the score right-aligned at (200, 65), the clock at (600, 32), the cans from (50, 420), and the window of the police radio
at (192, 415), where the text of a message runs six pixels a tick after the sign has flashed for a second. In a window wider than 4:3
the left part and the clock move 100 pixels outwards. The flags of a mission leave out the bar (2), the score (4), the clock (8) or the
cans (`0x10`).

A health item that is taken flies to the bar within a second, turning. A graffiti soul is there until the player has its picture; it is
counted and announced when it is taken, and the player's once the mission is won.

When somebody joins after a won try-out, a scene in the stage follows the results: the newcomer stands there and says a line, which is
typed letter by letter under the name (`captions.gd`), while the camera goes there and back. Then the next part, the story or the garage follows.

The vehicles that drive (`vehicle.gd`) throw a skater they touch. One sounds its horn when the skater comes within 102 and is ahead of it, and
in stage 3 its two lamps grow for a moment with that. Event 0x29 sends the two trains of stage 5 by, once each; event 0xA takes a vehicle
away again.

Some lines of a mission show the last three seconds once more (event 0xF, `replay.gd`): the game stands still, the last 90 ticks are drawn
again, the oldest first, seen by one fixed camera of the event that looks at the skater, between two black bars that come and go in 15 ticks.
Only the stage is drawn then, not the display. The ticks are kept as the places, the visibility and the bone poses of what moves, and only
while a line that may ask for them is open.

TUTORIAL on the title starts mission 4 of the first area (`practice.gd`): 23 moves asked for one after the other, each told in the window of the
radio with the picture LESSON n over it (`practice_view.gd`). A move that is made brings OK!! and the next one; the cans and the graffiti are
left out when they were done before. The marks of the controls in the texts are written as the keys, or the buttons while a pad is there.

The tricks are called over it (`trick_view.gd`): the name comes in from the left to (100, 140) with its points at (100, 96). They are worth 10
to 100 by how many there have been without a break, three times that for a jump with a motion of its own or a hop, six times for one
after the stick was thrown round and twice for the five grinds after a hop. A rail calls one every 35 units, a wall every 10. A clean
landing counts them and adds 50 to 1000 from the third on; a wall, a hit or a loss of health ends the row without.

## The beginning and the end of a mission

The three camera motions a mission can open with and the two it can end with belong to the character (`cameras` in `assets/skaters.json`)
and are given in the space of its figure. The stick is not read while the first one runs. A mission that is won ends once the skater
stands: the skater is put at the place the mission has for the district of the stage (`ends` in `assets/missions.json`; the districts are
the groups of `assets/props.json`) and plays motion 21; one that is lost ends on the spot with motion 19, or 20 without health.

`mission_end.gd` draws what follows, with the solid lettering of `assets/models/titles.glb` (`title_models.gd`). A won mission darkens the
picture and shows what the kind of the mission counts: the points with 30 for every second left, 30 for every percent of health and 3000
for a full bar, and 100 for every can; or the time of a race. Then the six ranks turn in one after the other up to the one the limits of
the mission give, and the title. The missions of the story that go on by themselves leave after a second and a half, the others ask for
another try or the garage. A lost mission waits a second and a half and asks the same.

The tunes are chosen by `mission_music.gd`. A mission of the first three stages has two tunes and takes one by chance; another try after a
lost one takes the other. A won mission ends with a jingle that belongs to the tune, a lost one with tune 119.
