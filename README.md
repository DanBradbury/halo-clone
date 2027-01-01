# Vector Fall

A Godot 4.8 multiplayer arena FPS with five maps, nine weapons, bots and eight modes, for 2 to 16 players.

| [The Arena](#the-arena) | [Four Shrines](#four-shrines) |
| :---: | :---: |
| [<img src="docs/the_arena.jpg" alt="The Arena from above: an open court around a reactor, between a red base and a blue one" width="410">](#the-arena) | [<img src="docs/four_shrines.jpg" alt="Four Shrines from above: a square temple with a colored shrine in each corner" width="410">](#four-shrines) |
| Up to 10 players. Two mirrored bases, one reactor. | Up to 16 players. Four equal sides, four gates. |
| **[Overgrowth](#overgrowth)** | **[Slipstream](#slipstream)** |
| [<img src="docs/overgrowth.jpg" alt="Overgrowth from above: jungle ruins around a raised stone disc" width="410">](#overgrowth) | [<img src="menu/slipstream.jpg" alt="Slipstream’s orange and teal towers above the clouds" width="410">](#slipstream) |
| Up to 16 players. Jungle ruins on three floors. | Up to 16 players. Sky station with lethal drops. |
| **[Copperhead](#copperhead)** | |
| [<img src="docs/copperhead.jpg" alt="Copperhead from above: a winding red canyon with a stone arch in the middle" width="410">](#copperhead) | |
| Up to 16 players. Box canyon, a base at each end. | |

**Jump to:** [Weapons and kill times](#weapons) · [Maps](#maps) · [Modes](#modes) · [Movement and health](#movement-and-health) · [Run from source](#run-from-source) · [Controls](#controls)

## Weapons

Everyone has 80 shield and 40 health, so 120 damage kills.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/kill_times_dark.svg">
  <img src="docs/kill_times_light.svg" alt="Chart of the time each weapon takes to kill. The same numbers are in the table below." width="840">
</picture>

| Weapon | Kill time | Hits to kill | Damage per hit | Loaded / spare | Reload |
| --- | --- | --- | --- | --- | --- |
| <img src="docs/gun_br.png" alt="" width="120"><br>**Battle&nbsp;rifle**<br>Three-round bursts, 2× zoom | 1.52&nbsp;s&nbsp;head<br>2.07&nbsp;s&nbsp;body | 11 head<br>15 body | 8, or a kill to the head without shield | 36 / 108 | 1.45 s |
| <img src="docs/gun_pistol.png" alt="" width="120"><br>**Pistol**<br>One shot per click | 1.70&nbsp;s&nbsp;head<br>2.27&nbsp;s&nbsp;body | 7 head<br>9 body | 14, or a kill to the head without shield | 12 / 36 | 1.45 s |
| <img src="docs/gun_smg.png" alt="" width="120"><br>**SMG**<br>Fully automatic | 1.10&nbsp;s&nbsp;head<br>1.70&nbsp;s&nbsp;body | 12 head<br>18 body | 10 head<br>7 body | 32 / 96 | 1.45 s |
| <img src="docs/gun_shotgun.png" alt="" width="120"><br>**Shotgun**<br>Ten pellets, best within 4 m | Instant&nbsp;to&nbsp;4&nbsp;m<br>0.88&nbsp;s&nbsp;at&nbsp;6&nbsp;m<br>2.65&nbsp;s&nbsp;at&nbsp;10&nbsp;m | 1 up to 4 m<br>2 at 6 m<br>4 at 10 m | 12.5 a pellet, fading from 4 m to a fifth at 14 m | 8 / 24 | 0.65 s, then 0.45 s a shell |
| <img src="docs/gun_sniper.png" alt="" width="120"><br>**Sniper**<br>A headshot always kills | Instant&nbsp;head<br>0.90&nbsp;s&nbsp;body | 1 head<br>2 body | 90 body | 4 / 12 | 1.45 s |
| <img src="docs/gun_rocket.png" alt="" width="120"><br>**Rocket&nbsp;launcher**<br>6 m blast | 0.08&nbsp;s&nbsp;at&nbsp;3&nbsp;m<br>0.52&nbsp;s&nbsp;at&nbsp;14&nbsp;m | 1 direct | Up to 168, falling to 20 at the edge | 2 / 6 | 1.21 s, then 0.89 s a rocket |
| <img src="docs/gun_sword.png" alt="" width="120"><br>**Sword**<br>Lunges up to 10 m | Instant&nbsp;at&nbsp;1.5&nbsp;m<br>0.23&nbsp;s&nbsp;at&nbsp;8&nbsp;m | 1 | Always kills | Never runs out | None |
| <img src="docs/gun_repeater.png" alt="" width="120"><br>**Energy&nbsp;repeater**<br>Lightning beam, 15 m reach | 1.20&nbsp;s | 9 | 17 to shield<br>11 to health | 26 / 78 | 1.45 s |
| <img src="docs/gun_crystal.png" alt="" width="120"><br>**Crystal&nbsp;seeker**<br>Homing shards | 1.52&nbsp;s&nbsp;at&nbsp;3&nbsp;m<br>1.97&nbsp;s&nbsp;at&nbsp;14&nbsp;m | 8 | 16 | 18 / 54 | 1.45 s |
| **Melee**<br>Lunges from about 4 m | 0.80&nbsp;s | 2, or 1 without shield or from behind | 70 |  |  |
| <img src="docs/gun_frag.png" alt="" width="70"><br>**Frag&nbsp;grenade**<br>Bounces, 6 m blast |  | 2 | Strips the whole shield, or up to 75 to health | Carry 2 |  |
| <img src="docs/gun_sticky.png" alt="" width="70"><br>**Sticky&nbsp;grenade**<br>Sticks, blows after 1.6 s | 1.6&nbsp;s&nbsp;if&nbsp;stuck | 1 if stuck | Kills the wearer, otherwise as a frag | Carry 2 |  |

Kill times start at the first shot and assume that nothing misses. `tests/kill_times.gd` measures them.

### How they handle

- Each life starts with a battle rifle, a pistol and two frag grenades.
- The **battle rifle** fires its bursts at 15 rounds per second with a 0.35-second pause after each, about 372 rounds per minute. The second round of the fourth burst kills with perfect headshots, or five full bursts to the body.
- A shield takes the same damage from a **battle rifle** or **pistol** round wherever it lands. Once the shield is down, one round from either to the head kills.
- A **sniper** body shot takes a full shield and 10 health, so switch and finish with a single headshot.
- The **pistol** fires once per click, up to three or four shots per second; holding fire does nothing more. It is always a little behind the rifle.
- The **shotgun** and **rocket launcher** reload one round at a time. Once a round is in, press fire to stop reloading and lower the gun, which takes 0.3 seconds, then press again to shoot.
- The **rocket launcher** and **sniper** start reloading by themselves after the last loaded round, if there is spare ammo. Aim a rocket at the floor to trade some health for extra height.
- Hold fire with the **energy repeater** and sweep the beam onto an enemy. Cover stops the arc, and firing into open space still spends charge.
- Every weapon's reticle turns red when it points at a visible enemy.

Press Q once to switch, even in the middle of a burst or a melee swing: the switch happens as soon as that is over, without waiting for the gun to recover. The new gun is ready a quarter of a second later. A gun keeps recovering while it is away, so switching back and forth does not make it fire faster.

### Melee

Press melee (default **F**) within about four meters of an enemy in your sights to lunge at them. Two blows kill, one finishes anyone whose shield is down, and a blow from behind always kills. A blow can follow a shot immediately, so a rifle burst and then a melee is the quickest finish up close.

### Grenades

Aim and press G to throw. Frags bounce off the arena before detonating. An exposed player with shield loses the shield and keeps their health. Against an unshielded player, damage falls off with distance. Solid cover blocks the blast.

You can carry two frags and two stickies. Press C to choose which G throws; the lit counter at the top left is next. When one type runs out, the other takes over.

A sticky glows blue and holds on to the first thing it touches, whether a wall, the floor or a player. It goes off 1.6 seconds later. Whoever is wearing it dies, full shield or not, and anyone close by is hurt as they would be by a frag. If its victim dies first it drops to the ground and still goes off.

#### Grenade jumping

Your own grenade lifts you if it goes off beneath you, like a smaller rocket jump. Look straight down, throw, and jump about a third of a second before it blows. A good one reaches 5 to 6 metres, against 2.3 for a normal jump. The push is straight up, so steer in the air. Stickies stay where they land, so they are easier to line up than frags, which roll.

It costs 20 to 35 points of shield, and more the closer you are to the blast. Your own grenades do half damage to you, and no longer strip your whole shield. Other players' grenades hurt as much as ever and never lift you. The numbers are the `BLAST_` constants and `FRAG_SELF` in `player.gd`.

### Weapons and grenades on the ground

Press E to pick up a gun. It replaces the one in your hands, which is left on the ground with the rounds it had, so you can swap back. To keep your rifle, hold the sidearm first. If you already carry a power weapon in either slot, walk over a matching gun or pad to refill its reserve automatically. Any rounds from a dropped gun that won’t fit stay on the ground. You can also press E to collect ammo from a little farther away.

Special guns are never lost with their owner. When someone dies, theirs drop where they stood and stay until taken. Only an empty gun disappears. Up to 40 guns can lie on a map at once; past that the oldest goes, starting weapons first. The sword never runs out, so its pad waits until the last one is gone. Everything resets between rounds.

Run over grenades to fill up to two of that type. There is no need to press anything.

## Maps

| | The Arena | Four Shrines | Overgrowth | Slipstream | Copperhead |
| --- | --- | --- | --- | --- | --- |
| **Vehicles** | | | | | 6 |
| **Players** | 2 to 10, built for 2 to 4 | 2 to 16, built for 6 to 8 | 2 to 16, built for 6 to 8 | 2 to 16, built for 8 to 16 | 2 to 16, built for 8 to 16 |
| **Size** | 80 × 60 m | 96 × 96 m | 84 × 74 m | 144 × 120 m | 240 × 110 m |
| **Levels** | 4 | 2 | 3 | 3 | 2 |
| **Ways up** | Ramps, 6 lifts, jumps | Ramps, 4 lifts, 4 gates | Ramps, 2 lifts | Ramps, 5 lifts, 4 man cannons | Ramps, slopes |

Weapons on each map, and the seconds each takes to come back:

| | The Arena | Four Shrines | Overgrowth | Slipstream | Copperhead |
| --- | --- | --- | --- | --- | --- |
| **Rocket launcher** | 1 (60 s) | 1 (120 s) | 1 (120 s) | 1 (45 s) | 1 (120 s) |
| **Sniper** | 1 (60 s) | 1 (75 s) | 1 (70 s) | 1 (35 s) | 2 (90 s) |
| **Sword** | 1 (75 s) | | 1 (100 s) | 1 (90 s) | |
| **Camouflage** | | 1 (120 s) | 1 (120 s) | | |
| **Shotgun** | 1 (45 s) | 4 (60 s) | 2 (60 s) | 2 (25 s, 45 s) | 2 (60 s) |
| **Energy repeater** | 2 (35 s) | 4 (35 s) | 1 (35 s) | 1 (35 s) | 2 (35 s) |
| **Crystal seeker** | 2 (40 s) | 4 (40 s) | 2 (40 s) | 2 (40 s) | 2 (40 s) |
| **SMG** | 2 (25 s) | 4 (25 s) | 2 (25 s) | 2 (25 s) | 2 (25 s) |
| **Battle rifle** | 2 (25 s) | 8 (25 s) | 5 (25 s) | 2 (25 s) | 4 (25 s) |
| **Pistol** | | 4 (20 s) | 1 (20 s) | | 2 (20 s) |
| **Frags** | 4 (30 s) | 8 (35 s) | 5 (35 s) | 2 (18 s), 2 (25 s) | 6 (30 s) |
| **Stickies** | 2 (40 s) | 4 (40 s) | 4 (40 s) | 4 (30 s) | 4 (40 s) |

In the plans below, paler blue is higher ground, the palest shapes are walls, and darker areas are the floors below. Select a plan to enlarge it.

### The Arena

![The Arena from above with its roofs off: an open court around a reactor, a red base in the west and a blue one in the east](docs/the_arena.jpg)

![Plan of The Arena. Lower floors: rockets on the Core, shotgun in the north hall, sword in the Forge pit, and a crystal seeker, SMG and repeater on each side. Upper floor: sniper on the Overlook and a battle rifle in each base.](docs/the_arena_plan.png)

A dueling ground over the sea. The west half is red, the east half is blue, and each is an exact mirror of the other, so both sides have the same run to every weapon.

- **The Core** is the round deck under the reactor, with the rockets. It has a ramp on each side, a bridge from the terrace and a jump down from the Overlook. Everyone can see you take them.
- **The Overlook** is the long gallery on the north side, with the sniper. The hall beneath it has the shotgun and is the quiet way across. Two lifts join them.
- **The Forge** is the indoor foundry on the south side. The sword lies in the pit beside the crucible, the lowest spot on the map. A ramp and a lift on each side get you out.
- **The bases** have two floors each, with the flag below and a battle rifle above. Stairs in the north corner and a lift in the south one lead up.

The blocks in the north of the court are a shortcut to the upper floor, in three jumps. There are no lethal drops.

### Four Shrines

![Four Shrines from above, with a glowing relic over each corner](docs/four_shrines.jpg)

![Plans of both floors of Four Shrines, with every weapon, flag, lift and gate](docs/four_shrines_plan.png)

The temple is 96 by 96 meters inside its walls, on two levels six meters apart. All four sides are identical, so no team has the better half; colors, stone and a relic floating over each corner tell you where you are. North-east is Ember, north-west Root, south-west Tide and south-east Dawn.

A covered walk runs around the outside on both levels. In each corner stands a shrine: a walled chamber with four doors, open to the sky, with a terrace on its roof. Four causeways lead from the upper walk to the round deck in the middle, and stepping stones lead there from the terraces. Each side has a ramp to its causeway and another to the upper walk, and each corner has a lift.

Gates in the middle of each side connect straight across the map. An occupied exit causes a telefrag. Camouflage waits in the passage through the spire on the deck. It lasts up to 20 seconds and firing reveals the carrier. The Root terrace holds a sniper rifle and the Dawn terrace a rocket launcher, equally far from both flags.

### Overgrowth

![Overgrowth from above, with the trees in front left out](docs/overgrowth.jpg)

![Plans of the three floors of Overgrowth, with every weapon, flag and lift](docs/overgrowth_plan.png)

An ancient complex deep in the rainforest, 84 by 74 meters inside its walls, on three levels six meters apart. Four districts stand at the corners:

- **Sunspire** (north-west, gold): a three-floor tower. The sniper rifle is on the top gallery, reached by a ramp or a lift.
- **Archive** (north-east, blue): dark enclosed rooms on two floors, with a shotgun behind the lower stacks.
- **Cistern** (south-east, teal): a gallery around a flooded hall with a lift. Active camouflage is in the far upper corner.
- **Rootworks** (south-west, green): an open garden around a giant tree. Jump from the terrace to the shelf on its trunk for the rocket launcher.

Wide corridors on two levels join neighboring districts. The northern one opens into a nave two floors high. Four different bridges lead to the Heart, the raised disc in the middle, and two pillars cross to it from the eastern walkway. The energy sword is in the chamber beneath it. The southern upper gallery and the Cistern bridge are broken and have to be jumped. In the west yard, a crouch jump onto the tall block, a walk up the boulder on top and a second crouch jump lead up to the Rootway balcony. In team games red starts in the west and blue in the east; after that, spawns move away from enemies.

The leaf textures in `overgrowth/` are generated by `python tools/foliage_atlas.py`.

### Slipstream

![Slipstream’s orange and teal towers above the clouds](menu/slipstream.jpg)

![Plans of the three decks of Slipstream, with every weapon, lift and man cannon](docs/slipstream_plan.png)

The station spans 144 by 120 meters across three levels, with room for two teams of eight. Every lobby size works, and 8 to 16 players suit it best. To start a four-player match with three bots, run `godot --path . -- --host --map=Slipstream --bots`.

- **Switchyard** is the open middle deck. Follow the YARD signs through either covered gallery. Low walls close its corners, and the sides are open to the drop. Tall walls shield the rocket launcher from both towers. The Oddball starts on the central ring.
- **Machinery bay** sits below the Switchyard and holds the energy sword. Take the enclosed ramp from either spawn hall, which has a long window over the drop, and ride one of the two white lifts into the yard. They land at opposite ends of the central walls.
- **Tower 01** overlooks the west side from its orange wing. **Tower 02** has a teal roof with an extra ramp from Intake. Both towers have a lift and a narrow ramp straight to the Switchyard.
- **Intake** holds the north end of the sniper bridge, a covered gallery with windows. **Service** opens onto the lower shotgun crossing in the south, which is roofed at both ends and open to the sky in the middle. Solid walls protect both pickups from distant fire. Check both ends of the crossing before stopping for a weapon.
- **Relay** (north-west, yellow) links Tower 01’s hall to Intake across a covered bridge. One ramp climbs from it to the orange wing and another drops to the machinery bay.
- **Dynamo** (south-east, purple) links Tower 02’s hall to Service. Its terrace looks down on an open generator floor, reached by two ramps and a lift, with a side door to the shotgun crossing.

Two pairs of **man cannons** save the longest walks, about 20 seconds on foot and under 4 by air. Step between the rails of one and it throws you over the drop:

- The orange pair flies between Tower 01’s lift courtyard and the Dynamo floor, along the south side.
- The teal pair flies between the room north of Tower 02’s courtyard and Relay, along the north side.

Left alone, the arc ends on a glowing mark. The movement keys bend it: a little on the way up, and much more on the way down, so you can pick your landing, pull up short or drift off to one side. Steer too far and you miss the deck. You can look around, shoot, throw and melee on the way. You are easy to see up there, and a rocket or another rider in your path can knock you off course into the clouds, unless you steer back in time. Grenades thrown into a cannon fly the same arc and go off after they land. Bots use the cannons too. They are placed in `_man_cannons()` in `slipstream.gd`, and the steering is the `FLIGHT_` constants in `player.gd`.

The exposed ramps and bridge ends have lethal drops.

### Copperhead

![Copperhead from above, with a blockhouse at each end and a stone arch over the hill in the middle](docs/copperhead.jpg)

![Plan of Copperhead. Rockets under the arch in the middle, a sniper on each ledge, a shotgun in each slot and the rest in and around the two bases.](docs/copperhead_plan.png)

A box canyon, 240 meters from end to end and about 100 across, with a blockhouse at each end. It looks the same after half a turn, so whatever one team has on its left, the other has on its left too. The canyon bends, and nobody can see from one base to the other.

- **The bases** have the flag on the ground floor behind a screen, a wide door in front and a small one on each side at the back. A ramp on either side leads up to the roof and its battle rifle. A pillar of light in the team's color marks each one from anywhere.
- **The Arch** spans the hill in the middle, with the rocket launcher under it. Every way through the canyon passes in sight of it.
- **The ledge**, on your left as you leave your base, is a broad shelf eight meters up the wall with a sniper rifle. It slopes down to the floor at both ends.
- **The slot**, on your right, runs behind a ridge of rock. Fallen slabs roof parts of it, which makes it the covered way across. The shotgun is inside.

There are no lethal drops, and the walls cannot be climbed. The ground is a formula in `canyon/terrain.gd`, so moving a hill means changing a number there; `canyon/canyon.gd` builds the rest on top of it.

## Vehicles

Copperhead has room to drive. Press **E** beside a seat to take it and **E** again to get out. **Ctrl** moves you on to the next free seat. You can only share with your own side, and whoever carries a flag or the skull can ride but not drive or man the guns.

### Mastiff

![A Mastiff with a driver, a passenger and a gunner firing from the back](docs/mastiff.jpg)

A light armored truck for three. Each base has one.

- **The driver** steers by looking: hold **W** and the truck turns to where you look. **S** brakes and backs up, **A** and **D** swing the view around, and **Space** is the handbrake, which also throws the back out in a corner.
- **The passenger** keeps their own guns and grenades, and looks around freely.
- **The gunner** stands in the back behind a pair of heavy machine guns that turn all the way around and never run dry.

| | Mastiff |
| --- | --- |
| **Top speed** | 20 m/s, or 72 km/h |
| **Strength** | 600 |
| **The guns** | 10 rounds a second, 8 damage each |
| **To wreck it** | 2 rockets, 3 stuck sticky grenades or 9 sniper rounds |

### Wisp

![A Wisp at full speed, out in front of its base](docs/wisp.jpg)

A light hover craft for one. Each base has two.

It faces where you look. **W**, **A**, **S** and **D** move it any way you like, and **left click** fires a pair of plasma guns. Their bolts take time to arrive, so aim ahead of anyone moving. **Space** boosts: it is much faster and carries the Wisp over gaps, but the guns stay off.

| | Wisp |
| --- | --- |
| **Top speed** | 21 m/s, or 29 m/s boosting |
| **Strength** | 260 |
| **The guns** | 6 bolts a second, 14 damage each |
| **To wreck it** | 1 rocket, 1 stuck sticky grenade or 4 sniper rounds |

### Damage

Anyone can be shot out of their seat, though a driver and a passenger only show from the chest up. Running someone over hurts from 5.5 m/s and kills from about 11. Teammates are only pushed aside. Your own side cannot damage a vehicle you are in. A damaged one smokes, then burns; when it blows up it takes everyone in it along.

One that lands on its back throws everyone out after a moment. Press **E** beside it to roll it over. A wreck is replaced at its base after 30 seconds, and one that nobody has been near for 40 seconds goes back there by itself.

### Bots

Bots use all of it. On their way somewhere far off they take a free vehicle, drive it around the boulders, circle the enemy when they have guns and run people over when they don't. They climb in with you: take the wheel near a teammate and someone mans the gun. They leave an empty vehicle to you if you are standing next to it, and get out near a flag, a skull or a hill. What they do is in `vehicles/bot_rider.gd`, and the map they steer by is made in `vehicles/roads.gd`.

Each vehicle has a file of its own in `vehicles/`. `vehicles/fleet.gd` looks after seats, damage and the network for all of them, and a map lists its parking spots in `vehicle_spots`. The sounds are made by `tools/vehicle_audio.py`.

## Modes

| Mode | To win | The Arena | Four Shrines | Overgrowth | Slipstream | Copperhead |
| --- | --- | :---: | :---: | :---: | :---: | :---: |
| **Death Match** (Slayer on Four Shrines) | 25 kills | ✓ | ✓ | ✓ | ✓ | ✓ |
| **Team Death Match** | 50 team kills | ✓ | | ✓ | ✓ | ✓ |
| **King of the Hill** | 150 team points | ✓ | ✓ | ✓ | ✓ | ✓ |
| **Oddball** | Hold the skull for 60 s | ✓ | ✓ | ✓ | ✓ | ✓ |
| **Capture the Flag** | 3 captures | ✓ | ✓ | ✓ | | ✓ |
| **Shotty/Sniper** | 25 kills | ✓ | ✓ | ✓ | ✓ | ✓ |
| **Shotties & Swords** | 25 kills | ✓ | ✓ | ✓ | ✓ | ✓ |
| **Rockets & Grenades** | 25 kills | ✓ | ✓ | ✓ | ✓ | ✓ |

After six seconds the next round starts in the same lobby.

### Objectives

Markers on screen show where the flags, the skull or the hill are and how far away. They fade out near your crosshair.

In **Oddball**, pick up the skull at the center of the map and hold it for 60 total seconds. A dropped skull tumbles through the arena and returns to the center after 18 seconds if nobody takes it.

In **Capture the Flag**, press E beside the enemy flag to take it. It fills your hands in place of your gun: fire swings it, and E throws it a short way ahead and brings the gun back. Your speed goes with the throw, so a toss from the top of a running jump flies furthest. Teammates can press E to catch it in the air. Bring the enemy flag to your own stand while your flag is home. The first team to three captures wins. Walking over a friendly dropped flag returns it. Teams always respawn on their own side. In The Arena each flag stands on the ground floor of its base. On Four Shrines they stand in Ember and Tide. On Overgrowth red defends the ground floor of the Sunspire and blue the pool in the Cistern. On Copperhead red has the west base and blue the east one.

**King of the Hill** is red against blue. A team scores a point for every second it has someone standing in the ring and the other side does not. While both are in it, nobody scores. The first team to 150 wins.

- A round opens with ten seconds to get to the first hill, which is marked but does not count yet.
- Each hill lasts 60 seconds. For the last ten, the next one is marked with a countdown, and it opens the moment the old one closes. The old one still scores until then.
- The first hill is always the one in the middle. After that all the others come up once, in random order, before any comes back.
- The ring shows who holds it: pale for nobody, red or blue for a side, and both colors chasing each other while it is contested. The dial along its edge is the time left. A readout under the health bar shows the same from anywhere.
- After dying you come back away from the hill.

| Map | First hill | The others |
| --- | --- | --- |
| The Arena | The Core | The Overlook, the Forge, west and east court |
| Four Shrines | The round deck | The four shrines |
| Overgrowth | The Heart | Sunspire, Archive (upper floor), Cistern, Rootworks |
| Slipstream | Switchyard | Intake, Relay, Service, Dynamo |
| Copperhead | The Arch | Both ledges, both slots |

The places are in `hills` in each map's script, the timing is at the top of `hill/hill.gd`, and the ring is `hill/ring.gd` with its shaders.

### Loadout modes

These three are free-for-alls.

| Mode | You spawn with | Grenades | On the map |
| --- | --- | --- | --- |
| **Shotty/Sniper** | Sniper, shotgun | None | No weapons or grenades |
| **Shotties & Swords** | Shotgun, sword | 2 frags | No weapons or grenades |
| **Rockets & Grenades** | Rocket launcher, sword | 2 frags, 2 stickies | Stickies where the weapons would be; frags where a map has them |

Camouflage stays where a map has it. The fallen leave their guns, which refill your ammunition, but not their swords.

- In **Shotties & Swords** the two frags have to last a whole life. Bots shoot on the way in. Up close some draw the sword, and others stay with the shotgun until it is empty.
- In **Rockets & Grenades** bots throw grenades too.

These modes are defined in `LOADOUTS` in `match_options.gd`.

### Custom matches

Any mode can be played with your own weapons. Pick a map and a mode under **Create match**, then **Customize…**. The mode keeps its rules, so Capture the Flag is still first to three captures.

- **Everyone spawns with** sets both starting guns and how many frags and stickies each life gets.
- The plan shows every weapon spot on the map, one floor at a time. Click one, then choose what it holds and how long it takes to come back. **Copy to all…** gives the same to every spot that normally holds that weapon, and **Copy to every spot** to the whole map.
- A **random gun** to spawn with is drawn for every player and every life, and is never the same as their other gun. On the map a random spot changes each time it refills.
- A spot set to **Nothing** disappears.

Custom weapons carry over when you switch to another mode, except to the three loadout modes above, which start from their own weapons and can then be customized too. The game remembers the last setup for each map and mode. The server browser marks these matches as custom.

### Medals

Earn a Double Kill by getting two kills within 4.5 seconds. Each new kill resets that timer. The stars on the medal count your chain up to ten, from Double Kill through Godlike. Only you hear your multikill calls. If several kills land while the announcer is speaking, the highest new tier plays next. Death ends the chain.

Earn a **Perfect** by killing an enemy who had full shield and health in the fewest shots possible, every one of them to the head: 11 rounds in a row with the battle rifle, which is the second round of the fourth burst, or 7 with the pistol. A miss, a body shot, a change of gun or help from anyone else costs you the medal.

## Movement and health

| | |
| --- | --- |
| **Shield / health** | 80 / 40 |
| **Shield and health recharge** | Both start 4.5 s after the last hit, full 4 s later |
| **Run / walk / crouch** | 5.6 / 3.0 / 1.9 m/s |
| **Jump height** | 2.3 m, or 5 to 6 m with a grenade |
| **Weapon switch** | 0.25 s |
| **Respawn** | 2.5 s |
| **Camouflage** | 20 s, or until you fire |
| **Motion tracker range** | 20 m |

You hear your own shield. It cracks when it breaks, an alarm pulses for as long as it is down, and a rising hum means it is charging again. Being hit cuts the hum off. Nobody else hears any of these.

### Footsteps and the motion tracker

The round tracker in the bottom left corner covers 20 meters, with the way you face at the top. Enemies who move at speed show as red dots and teammates as yellow ones. An arrow instead of a dot means they are on a floor above or below you. Camouflage does not hide a runner.

Walk (hold **Shift**, or push the stick about halfway), crouch or stand still to stay off it. Slowing down leaves a dot that fades within a second where you were last noticed. Jumping and falling show.

Running footsteps and landings can be heard up to 30 meters away and come from where the player is. Walking is slower and much quieter, and crouched steps are silent. Your own steps are kept low so you can hear everyone else's.

The range and colors are at the top of `player/motion_tracker.gd`, and the speed that gives you away is `QUIET_SPEED` in `player.gd`.

## Run from source

Clone this repository and open `project.godot` in the Godot 4.8 standard editor on Windows, Linux, or macOS. Wait for the initial asset import, then press **F5**. The project uses the Forward+ renderer (falling back to OpenGL where Vulkan, Direct3D 12 or Metal is unavailable) and ENet networking.

**Settings → Video** has four quality presets, plus display mode, frame rate limit, vertical sync, a performance bar and render scale. The performance bar runs along the top of the screen with FPS, frame time, CPU and GPU times and a UTC clock, plus ping and packet loss when joined to someone else's match. *Competitive* gives the highest frame rate and the cleanest image; map geometry, armour colours and distance fog are the same in every preset.

The pictures and plans in `docs/` and the floors in `menu/floors/` come from the game itself. After moving a weapon, rebalancing one or changing a map, run `python tools/readme_art.py --godot <path to Godot>` (needs NumPy and Pillow) to remake them, then update the tables above.

The surface detail textures in `look/` are generated. To change them, edit and run `python tools/surface_maps.py` (needs NumPy and Pillow).

If the Godot executable is on your PATH as `godot`, you can also run it from a terminal.

```sh
git clone https://github.com/DanBradbury/halo-clone.git
cd halo-clone
godot --headless --path . --import
godot --path .
```

## Play a packaged build

For the Windows playtest, extract the entire zip and run **VectorFall.exe** beside **VectorFall.pck**. If you have only the portable pack, run `godot --main-pack VectorFall.pck` with Godot 4.8. See the [packaging guide](packaging/README.md) to build desktop clients.

## Start or join a match

Choose **Create match**, select the lobby size, select a map and mode, and start. Set **Starting bots** after choosing the size to play alone or fill out teams. Choose **Bot difficulty** (Easy, Normal, Heroic or Insane) to set how well bots aim. Lower levels react later, track a strafing target with a lag and pause between bursts. Insane bots aim almost perfectly. The host can add or remove bots and change their difficulty from the Esc menu during play. Each bot occupies one slot and a joining human can replace a bot in a full match. A second player on the same LAN can open **Server browser**, refresh, select the host, and join. Hosts must allow inbound UDP 27660 for the game and UDP 27661 for LAN discovery. Internet players can use **Direct connect** with a reachable host address and UDP 27660. Home hosts behind NAT may need port forwarding. LAN discovery does not provide a global Steam lobby list.

### With Steam

When the game runs under Steam, **Create match** also asks who can join: anyone, friends only, or the local network. Public matches appear in everyone's server browser, and **Invite friends** in the match menu opens the Steam overlay. Traffic goes through Valve's relay, so no ports need opening. Players on a different version are told which one the host runs.

Running from the editor uses Valve's sample app (480) until `steam/app_id` is set in `project.godot`. An exported build started outside Steam needs `-- --steam-sample` for that, and `-- --no-steam` turns Steam off. The lobby code is in `steam.gd`; without Steam the game falls back to the local network.

## Controls

| Action | Default |
| --- | --- |
| Run / walk | WASD / hold Shift |
| Jump / crouch | Space / Ctrl |
| Fire / aim | Left / right mouse |
| Melee / reload | F / R |
| Throw grenade / switch grenade type | G / C |
| Switch weapon / take nearby weapon | Q / E |
| Get in or out of a vehicle / change seat | E / Ctrl |
| Scoreboard / settings | Tab / Esc |

### Controller

Plug one in and use it; menus and prompts follow whichever you touched last.

| Action | Default button |
| --- | --- |
| Move / look | Left stick / right stick |
| Fire / zoom | Right trigger / left trigger |
| Jump / crouch | A / click left stick |
| Melee | B or right bumper |
| Reload / pick up, take or throw a flag | X / hold X |
| Switch weapon | Y |
| Get in or out of a vehicle / change seat | Hold X / click left stick |
| Throw grenade / switch grenade type | Left bumper / D-pad left |
| Scoreboard / match menu | Back / Start |

In menus, the D-pad or left stick moves, A selects, B goes back and the bumpers step through everything on the page. **Settings → Controller** has stick sensitivity, inverted look, the aim assist and the buttons.

Each action there takes up to two buttons or triggers. Select one and press what it should be. If another action was using that button, the two trade places. Reload and pick up can share a button, and then picking up is a hold; on a button of its own it is a press. Pressing the button an action already has removes it, if the action has another. Names follow the controller, so a PlayStation one reads Cross rather than A. **Reset buttons** restores the defaults. The sticks, Start and the menu buttons are fixed.

The aim assist only works while a controller is in use. Near a visible enemy the look slows down, and while a stick is held the view follows part of their movement. It never bends a shot, turns the view by itself or reacts to cloaked enemies. Its strength and range are set at the top of `player/gamepad.gd`.

## Run the tests

After importing the project, run these checks from the repository root. Close any running match first so the presentation test can host a lobby.

```sh
godot --headless --fixed-fps 60 --path . --script res://tests/battle_rifle.gd
godot --headless --fixed-fps 60 --path . --script res://tests/pistol.gd
godot --headless --fixed-fps 60 --path . --script res://tests/perfect_kill.gd
godot --headless --fixed-fps 60 --path . --script res://tests/reloads.gd
godot --headless --fixed-fps 60 --path . --script res://tests/kill_times.gd
godot --headless --fixed-fps 60 --path . --script res://tests/weapon_switch.gd
godot --headless --fixed-fps 60 --path . --script res://tests/gamepad.gd
godot --headless --fixed-fps 60 --path . --script res://tests/the_arena.gd
godot --headless --fixed-fps 60 --path . --script res://tests/four_shrines.gd
godot --headless --fixed-fps 60 --path . --script res://tests/overgrowth.gd
godot --headless --fixed-fps 60 --path . --script res://tests/slipstream.gd
godot --headless --fixed-fps 60 --path . --script res://tests/copperhead.gd
godot --headless --fixed-fps 60 --path . --script res://tests/vehicles.gd
godot --headless --fixed-fps 60 --path . --script res://tests/sword_lunge.gd
godot --headless --fixed-fps 60 --path . --script res://tests/melee.gd
godot --headless --fixed-fps 60 --path . --script res://tests/sniper.gd
godot --headless --fixed-fps 60 --path . --script res://tests/locomotion.gd
godot --headless --fixed-fps 60 --path . --script res://tests/ragdoll.gd
godot --headless --fixed-fps 60 --path . --script res://tests/shotgun.gd
godot --headless --path . --script res://tests/objectives.gd
godot --headless --fixed-fps 60 --path . --script res://tests/hill.gd
godot --headless --path . --script res://tests/pickups.gd
godot --headless --fixed-fps 60 --path . --script res://tests/shotty_sniper.gd
godot --headless --fixed-fps 60 --path . --script res://tests/shotties_swords.gd
godot --headless --fixed-fps 60 --path . --script res://tests/sticky_grenades.gd
godot --headless --fixed-fps 60 --path . --script res://tests/motion_tracker.gd
godot --headless --fixed-fps 60 --path . --script res://tests/crouch.gd
godot --headless --fixed-fps 60 --path . --script res://tests/grenade_jump.gd
godot --headless --fixed-fps 240 --path . --script res://tests/smooth_motion.gd
godot --headless --path . --script res://tests/match_presentation.gd
godot --headless --path . --script res://tests/steam_lobby.gd
godot --headless --path . --script res://tests/menu_scroll.gd
godot --headless --path . --script res://tests/custom.gd
godot --headless --path . --script res://tests/hud.gd
godot --headless --fixed-fps 60 --path . --script res://tests/recharge.gd
```

To test a local connection, run `godot --headless -- --host` in one terminal and `godot --headless -- --loopback` in another. Add `--bots` to the host command for three bots and `--bot-difficulty=Heroic` to pick their level. The default is Normal. To host Four Shrines headlessly, run `godot --headless -- --host "--map=Four Shrines" "--mode=Oddball"`.

## The HUD and menus

`player/hud.gd` draws the player's readouts and `look/hud_style.gd` holds the look they share with the scoreboard (`look/scoreboard.gd`) and the menus. The menus' buttons and panels are in `look/plate.gd`, and their sliders, switches and map cards in `menu/widgets.gd`. The weapon and grenade drawings are traced from the game's own models; `tools/hud_icons.py` explains how to make them again after a model changes. The lettering is [Saira](https://github.com/Omnibus-Type/Saira) by Omnibus-Type, under the SIL Open Font License in `look/fonts/OFL.txt`.

## Audio credits

The nine multikill calls come from [Old-school arena FPS announcer voice lines by jkerman](https://freesound.org/people/jkerman/sounds/718360/), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The excerpts were trimmed, faded, level-adjusted, sped up 12% and converted to mono.

The sniper reloads layer three [CC0](https://creativecommons.org/publicdomain/zero/1.0/) recordings from Freesound. Both takes use excerpts from [Bolt Action Rifle Reload by AugustSandberg](https://freesound.org/people/AugustSandberg/sounds/508747/), [LoadMagazine.wav by TampaJoey](https://freesound.org/people/TampaJoey/sounds/588734/) and [Assault Rifle Reload by qubodup](https://freesound.org/people/qubodup/sounds/815879/). The clips were trimmed, pitch-shifted, filtered and mixed to fit the 1.45-second animation.

The other reloads are also cut from CC0 Freesound recordings, by `tools/reload_audio.py`:

- **Battle rifle:** [AK-47 unloaded and reloaded](https://freesound.org/people/ser%C3%B8ut%C5%8Dnin--depriv%C9%99d/sounds/674742/) and [M16 reloaded while empty](https://freesound.org/people/ser%C3%B8ut%C5%8Dnin--depriv%C9%99d/sounds/725397/) by serøutōnin//deprivəd, and [Assault Rifle Manipulation 01](https://freesound.org/people/GreenFireSound/sounds/348157/) by GreenFireSound.
- **Pistol:** [Browning Hi-Power reloaded while empty](https://freesound.org/people/ser%C3%B8ut%C5%8Dnin--depriv%C9%99d/sounds/674569/) by serøutōnin//deprivəd and [Beretta pistol reload](https://freesound.org/people/Physon712/sounds/580869/) by Physon712.
- **Shotgun:** [SPAS 12 loaded with 3 shells](https://freesound.org/people/ser%C3%B8ut%C5%8Dnin--depriv%C9%99d/sounds/882671/) by serøutōnin//deprivəd and [Loading Shotgun](https://freesound.org/people/Dentrabert/sounds/673317/) by Dentrabert.
- **Rocket launcher:** [Inserting a rocket into an RPG-7](https://freesound.org/people/ser%C3%B8ut%C5%8Dnin--depriv%C9%99d/sounds/725401/) by serøutōnin//deprivəd and [Mortar Shell Loading Slide 3](https://freesound.org/people/qubodup/sounds/854481/) by qubodup.
- **SMG:** [Uzi reloaded while empty](https://freesound.org/people/ser%C3%B8ut%C5%8Dnin--depriv%C9%99d/sounds/677160/) by serøutōnin//deprivəd.
- **Crystal seeker:** [SciFi Gun Magazine In and Out](https://freesound.org/people/Lilrandy2009/sounds/836546/) by Lilrandy2009, [Ice dropped into glass](https://freesound.org/people/dr19/sounds/427090/) by dr19 and [Atonal Crystal Chime Transition](https://freesound.org/people/newlocknew/sounds/773403/) by newlocknew.
- **Energy repeater:** [SciFi Gun Magazine In and Out](https://freesound.org/people/Lilrandy2009/sounds/836546/) by Lilrandy2009, [Arming a Sci-Fi Gun](https://freesound.org/people/jackolous/sounds/645778/) by jackolous, [Tesla Tower Zap](https://freesound.org/people/el_boss/sounds/853286/) by el_boss and [Mortar Shell Loading Slide 3](https://freesound.org/people/qubodup/sounds/854481/) by qubodup.

The footsteps and landings are cut by the same script from a CC0 Freesound recording, [Running_Boots_medium_speed](https://freesound.org/people/jcdecha/sounds/235470/) by jcdecha.

The King of the Hill cues are synthesized by `tools/hill_audio.py`. Its opening call is spoken by the `am_onyx` voice of [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M) (Apache 2.0) and processed by the same script to match the others.

## Distribution

The native build and SteamPipe workflow, OS-specific launch paths, and Playtest onboarding steps are in [the packaging guide](packaging/README.md). Publishing through Steam requires the publisher's Steamworks application, depot assignments, and Valve review.
