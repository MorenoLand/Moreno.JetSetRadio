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

Screens can be checked by starting the game at one and saving a picture (see the README for the arguments):

```
redot --path . --minimized --audio-driver Dummy -- --screen=garage --shot=garage.png --wait=2
```
