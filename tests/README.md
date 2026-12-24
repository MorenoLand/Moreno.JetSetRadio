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

`item_check.gd` takes a can and a health item of every size, placed and thrown down: what they give, when a can is back and that the rest is
not, and the markers over the spots.

`hud_check.gd` runs every radio message of the missions through the display: the voice has to exist and the text has to pass the whole
window. With `-- --shots=FOLDER` (and without `--headless`) it saves pictures of the display.

`arena_check.gd` plays the last stage: the record that carries, the fire, bringing back who falls, the four towers, both scenes and the end.

`options_check.gd` goes through HELP & OPTIONS, and `pages_check.gd` through what brings the achievements, their page, the bonus menu with
its film and songs, and the leaderboards.

`end_check.gd` ends missions in loaded stages, won and lost: the place of the pose, the title, the count of the bonuses, what is offered
and where it leads; also the ranks and the tunes. `-- --shots=FOLDER` saves pictures here too.

`traffic_check.gd` stands in the way of a car and of a train, and looks at the horn, the lamps, the fall and the end of their way.

`replay_check.gd` has the last three seconds shown once more and looks for the old places in their order.

`practice_check.gd` makes every move of the practice in its order, and plays the first one in the stage.

`trick_check.gd` counts a row of tricks and its points, takes those of the first recorded grind and lets the skater fall from very high.

`demo_check.gd` plays the first recorded demonstration: the skater has to reach the rail and make every jump the recording asks for.
`-- --trace` prints what it does.

`lesson_check.gd` plays the recording of every lesson, the skater who shows the moves, and holds it against what the lesson asks for.
`-- --only=MEMBER,BLOCK` plays one (the whole run takes a while).

`rival_check.gd` plays the recordings of the rivals: each part has to end near the start of the next, and the back of a chased one has to take
ten presses. `-- --only=MEMBER` plays one mission.

`police_check.gd` brings a squad of each kind of officer: it has to stay away while the camera sees its place, wake when the skater comes into
its area, leap, hold on and cost him health, and leave when it is sent off. It also drops the skater into a pit, puts
him before shooters and guards, and in the way of the car. The flyers have to follow their ring and shoot, the elite ones have to be sprayed
while they rest, and all have to leave. The captain has to go round his places, fire six shots and sit dazed once his back is sprayed.
Those who blow up have to throw him, the current of a hand and the stream of a sprayer have to be felt.
The big one has to walk up to him and strike both ways, and the rivals at a wall have to run and throw down what they have.
`-- --only=people`, `leapers`, `sprayers`, `brute`, `vandals`, `flyers`, `captain` or `cars` does one part, `-- --trace` shows the way.

`progress_check.gd` and `garage_check.gd` check the saves and the garage.

Screens can be checked by starting the game at one and saving a picture (see the README for the arguments):

```
redot --path . --minimized --audio-driver Dummy -- --screen=garage --shot=garage.png --wait=2
```
