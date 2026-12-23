# Tests

Run headless, with a timeout:

```
redot --headless --path . -s res://tests/smoke_boot.gd
```

`smoke_boot.gd` loads every script of the project, then `scenes/main.tscn`, and checks that the scene builds its UI. It prints
`smoke_boot: ok` and exits 0.

`props_check.gd` walks the spheres of a skater through the props of every stage: each type with a hull has to be hit, play what it does
to the end and ask for a sound that exists. It needs the exported assets.

`story_check.gd` plays the 35 story scenes tick by tick: each object needs its mesh, each voice its file, every shot has to be shown and
the scene has to lead where the table says.

`mission_check.gd` plays the rules of every mission without a stage: the numbered spots have to exist, the missions that are won by their
spots have to end, and every line has to answer to both directions.

`tag_check.gd` sprays in a loaded stage with the stick: a small, a square and a wide spot, one gesture missed on purpose; cans, points and
the count of the mission have to be right.

`hud_check.gd` runs every radio message of the missions through the display: the voice has to exist and the text has to pass the whole
window. With `-- --shots=FOLDER` (and without `--headless`) it saves pictures of the display.

`end_check.gd` ends missions in loaded stages, won and lost: the place of the pose, the title, the count of the bonuses, what is offered
and where it leads; also the ranks and the tunes. `-- --shots=FOLDER` saves pictures here too.

`demo_check.gd` plays the first recorded demonstration: the skater has to reach the rail and make every jump the recording asks for.
`-- --trace` prints what it does.

`lesson_check.gd` plays the recording of every lesson, the skater who shows the moves, and holds it against what the lesson asks for.
`-- --only=MEMBER,BLOCK` plays one (the whole run takes a while).

`progress_check.gd` and `garage_check.gd` check the saves and the garage.

Screens can be checked by starting the game at one and saving a picture (see the README for the arguments):

```
redot --path . --minimized --audio-driver Dummy -- --screen=garage --shot=garage.png --wait=2
```
