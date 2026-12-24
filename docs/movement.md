# Movement of the skater

The player code of the PC release runs in ticks, thirty to the second (the main loop waits 32 ms for each). Every speed and
distance in it is a number for one tick; `scripts/game/skater.gd` keeps speeds as units a second (the number times 30) and
steps the movement once in each physics tick (`project.godot` sets 30).

The numbers come from two blocks in the executable, written by `tools/physics.py` to `assets/physics.json`: one every skater
shares (the angles of the walls, the take-off turn) and one for each character (the speeds, the turn, the jump, the shapes). The
script reads them by their offset in the block, the way the code does, and says which one in its comments.

## The order of a tick

In every state (ground, air, rail, wall, down) a tick first takes the step the tick before has prepared, and finds what the skater
meets there. When that ends the state (a landing, a fall, a rail, a crash) the tick is over. Otherwise the stick and the buttons are read
and prepare the next step. So a press on the ground still ends with the skater on the ground, and the first step into the air is that of the
next tick. The first tick of a skater, and the ones in which the camera shows how a mission begins, move nothing; the stick is noted in them
as if the camera looked along angle 0.

The recorded demonstrations are the measure of this: `tests/demo_check.gd` plays the first one, and with this order the skater lands on the
rail behind the canopy and leaves it with the press of the recording, a tick before its end.

## On the ground

After the step (3 and 4) a tick of the ground goes on in this order.

1. A press of the jump button (held now, not held a tick ago) takes off. Nothing is buffered.
2. The stick, the boost and the speed (`_move_tick`). The speed closes three percent of the gap to the speed asked for each
   tick; the speed asked for is the stick's length times 1.85185 (2.5 with the boost), and the slope under the skater changes it:
   from 3 degrees uphill it falls by up to 1.38889 at 35 degrees and turns backwards beyond, downhill it rises by up to 5.55556.
   The speed is never over 4.62963.
3. The step. The skater goes ahead by its speed along the ground it stands on (the step is turned to lie in the surface: the
   ground normal gives a turn about the side axis and one about the front axis). A ray from five above to five below the new
   place finds the ground there, and the skater is put on it. A kerb under five high is climbed that way; a ground that is not
   there makes the skater fall.
4. Two spheres of radius 3, at the heights of the body (3.5 and 8.4 for most characters), are pushed out of the walls and
   ceilings they overlap. The speed is not lost in that: the skater goes along a wall at the speed it had.

What a wall does depends on how the skater met it, measured against the line of the wall.

* Within 45 degrees of it the heading is turned along the wall.
* Over 45 degrees (nearly face on) and at ordinary speed, nothing more than the push; with the stick let go it brakes (`+0x5B4`).
* Over 2.3148 a tick (the boost, a downhill) and between 45 and 60 degrees, the heading is turned along the wall and nine
  tenths of the speed is lost, and the skater is tired for as long as the motion lasts. Face on, it turns to face the wall and is
  thrown back: the speed reversed, brought to nothing in 18 ticks, the skater down for as long as the motion plays.

## In the air

A jump lifts 17 units: the rise is 18 ticks, the speed at the start 18 steps of 17/171 and one step less each tick. Letting go
of the button after the sixth tick stops the rise there, which makes the shortest jump 9.2 units. The fall has the same step; with
the button let go it is twice as strong. After 17 units of fall from the highest point the fall starts again from 1.789 a tick,
and over 56 units it is a long fall. The fastest fall is 5.5556 a tick.

The take-off multiplies the speed by 1.333 (to 3.333 at most), keeps it at least 0.463 with the stick held and turns the heading
up to 30 degrees towards the stick. In the air the speed is kept; the stick turns the skater a degree a tick towards where
it points and keeps the speed from dropping under 0.463, and pulled against the way of travel it takes 0.0617 a tick off.
Leaving a slope going up carries the slope's angle into the flight for the first 18 ticks (a ramp throws the skater along its
surface).

Coming down, a ray from five above the feet to the feet finds the ground, the speed loses a third (it is multiplied by 0.642, not
under 0.463), and the height fallen from the highest point says how hard the landing is: under 5 none, 5 to 20 motion 70, 20 to 40
motion 67, over 40 motion 64.

## Quarter pipes

A jump off the lip of a type 10 ramp goes along the ramp's plane with the part of the velocity that lies in it, and the body stays
turned as it was on the ramp. While the skater is up, a vertical ray against mask 16 finds the strip that lies under the lip (types 21
and 22): the skater is put on its middle line and carried along it. Landing on the ramp gives back the vertical speed; any wall ends
the flight without speed.

## Doorways

Some passages join parts of a stage that lie apart (`doors` in `assets/props/stage<N>.json`, `doorways.gd`): a way through the four
corners against the normal moves the skater, everything it remembers and the camera by the offset of the record, a tick later.

## The camera

The camera of free skating keeps a line to the skater and does not rotate by itself: it keeps the eye on the line from the skater
it already has, never nearer than 30 units nor further than 43 (so it trails the skater's path and swings round behind it as it
turns), 18 units above the ground the skater last stood on (it does not follow a jump up), and looks at the point 43 units on from
the eye along that line, 14 above the ground, or at the skater when that is higher. The picture is a third of the way a tick (0.3)
from where it was to the camera's view. Something in the way, found with a ray to the eye from 10 up the figure as it is drawn (it leans with the
skater), stands the eye 4 in front of it. Every skater has such a camera, seen or not (`chase_camera.gd`): the stick needs it. The look keys (`Q`, `E`, the right stick, the mouse with the right button) turn the line about the skater;
that is the port's own. The spray button puts the camera behind the skater at once: 30 back, 18 up, looking 14 above the feet. While
the motion of a small spot plays the picture is taken from 30 out of the wall, at the middle between the spot and the chest, 90
degrees wide. The field of view, 0x3555 of a turn in the game's camera, is taken as the width of a 4:3 picture
(75 degrees), a height of 59.7 degrees.

The stick is an angle against the way the camera looks, so whatever turns the camera turns the skater.

## What the skater is tested against

The ground ray and the spheres are tested against the collision data of the stage (`tools/collision.py`, see
[formats.md](formats.md#collision)), not against what is drawn. A surface has a mask and a type: the ray (mask `0x81`) sees the
ground, the spheres of the body see the walls (mask 2; ceilings, type 11, push down), and in the air the surfaces of type 10 are
walls too. The vehicles of the stage are walls only. A stage with no collision file falls back to the drawn triangles: a surface is
ground when its normal points up, a wall when it leans less than 45 degrees either way.

## Hits, health and pits

What touches the skater is noted at the end of a tick and answered in the next one, once: after it nothing counts for 120 ticks. On the ground
and in the air the answer goes by the part that was touched (body, arms, legs), the side, whether the skater is faster than 1.389 and
whether the other is faster than 0.463 units a tick. From the front the body is thrown back, the rest only halves the speed. On a rail or a wall
any hit takes the skater off and costs nothing. Up to three officers can hang on: held, the skater is slower and loses health every 60 ticks, three
bring him down until he has struggled free, sooner with the jump button. The gas costs health and tires him for 90 ticks.
Below the low mark of the character he stands, skates and coasts with other motions, and his face shows it, as it does right after a hit.

In the air over a pit (`tools/pits.py`) the skater sinks for 30 ticks and comes back at the place of the pit.

Who has fallen more than 56 units and for 18 ticks after that goes down hard (motion 77) and loses health; until then it is a landing with
motion 75.

Leaving a rail or a wall without a jump is a fall of its own: pushed 5 units aside and without speed off a rail that has stopped, 3 units off a wall.

## What is not carried

The routes, the conveyors (type 12), the reverse jump, and the hits of the other objects, whose collision shapes are
trees of spheres and boxes that the placements of a stage point to.

## Props

Props exist while their block is on (`scripts/game/stage_props.gd`). The skater hits with a sphere on every bone; the sphere nearest to
the prop counts, and a prop that flies off takes the movement of that bone in the last tick, so a kick with the leg throws further
than a brush with the shoulder.

| behaviour | what it does |
| --- | --- |
| thrown | speed of the bone times 1.0, 0.6 or 1.2, half of it upwards, 0.098 a tick of gravity, gone after 30, 45 or 60 ticks |
| swinging | plays its motion once; some only from one side, mirrored by the side, or turned to the direction of the skater |
| held | stays in the last frame, runs back when the skater is 65, 100 or 200 units away, or blinks or fades out |
| turned | turns by a quarter to a third of a turn, once |
| doors, gate | open when the skater is near |
| holders | have no model: everything standing in their hull goes with the first hit |
