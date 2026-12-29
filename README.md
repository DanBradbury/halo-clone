# Vector Fall

A Godot 4.5 multiplayer arena FPS with four maps. The Arena hosts 2, 4, 6, 8, or 10 players for Death Match (25 kills) or Team Death Match (50 team kills). Four Shrines hosts up to 16 players for Slayer, Oddball, or Capture the Flag. Overgrowth hosts up to 16 players for Death Match, Team Death Match, Oddball, or Capture the Flag. Both are built for 6 to 8. Slipstream hosts 2 to 8 players for Death Match, Team Death Match, or Oddball. Every map also has Shotty/Sniper, Shotties & Swords and Rockets & Grenades. After six seconds the next round starts in the same lobby.

## Run from source

Clone this repository and open `project.godot` in the Godot 4.5 standard editor on Windows, Linux, or macOS. Wait for the initial asset import, then press **F5**. The project uses the Forward+ renderer (falling back to OpenGL where Vulkan, Direct3D 12 or Metal is unavailable) and ENet networking.

**Settings → Video** has four quality presets, plus display mode, frame rate limit, vertical sync, a performance bar and render scale. The performance bar runs along the top of the screen with FPS, frame time, CPU and GPU times and a UTC clock, plus ping and packet loss when joined to someone else's match. *Competitive* gives the highest frame rate and the cleanest image; map geometry, armour colours and distance fog are the same in every preset.

The surface detail textures in `look/` are generated. To change them, edit and run `python tools/surface_maps.py` (needs NumPy and Pillow).

If the Godot executable is on your PATH as `godot`, you can also run it from a terminal.

```sh
git clone https://github.com/DanBradbury/halo-clone.git
cd halo-clone
godot --headless --path . --import
godot --path .
```

## Play a packaged build

For the Windows playtest, extract the entire zip and run **VectorFall.exe** beside **VectorFall.pck**. If you have only the portable pack, run `godot --main-pack VectorFall.pck` with Godot 4.5. See the [packaging guide](packaging/README.md) to build desktop clients.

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
| Throw grenade / switch grenade type | Left bumper / D-pad left |
| Scoreboard / match menu | Back / Start |

In menus, the D-pad or left stick moves, A selects, B goes back and the bumpers step through everything on the page. **Settings → Controller** has stick sensitivity, inverted look, the aim assist and the buttons.

Each action there takes up to two buttons or triggers. Select one and press what it should be. If another action was using that button, the two trade places. Reload and pick up can share a button, and then picking up is a hold; on a button of its own it is a press. Pressing the button an action already has removes it, if the action has another. Names follow the controller, so a PlayStation one reads Cross rather than A. **Reset buttons** restores the defaults. The sticks, Start and the menu buttons are fixed.

The aim assist only works while a controller is in use. Near a visible enemy the look slows down, and while a stick is held the view follows part of their movement. It never bends a shot, turns the view by itself or reacts to cloaked enemies. Its strength and range are set at the top of `player/gamepad.gd`.

Each life starts with a battle rifle, a pistol, and two frag grenades. Aim and press G to throw. Frags bounce off the arena before detonating. An exposed player with shield loses the shield and keeps their health. Against an unshielded player, damage falls off with distance. Solid cover blocks the blast. You can also carry two sticky grenades, found on every map. On The Arena, the shotgun sits beneath the central platform. Take a perimeter ramp for the sniper or sword, then jump the exposed gap to the rocket launcher. To climb the striped cover blocks directly, jump toward an edge and tuck your legs with Ctrl near the apex.

The 36-round battle rifle fires three-round bursts at 15 rounds per second within each burst. There is a 0.35-second pause after the last shot before the next burst, averaging about 372 rounds per minute. The rifle has 2× zoom. Headshots deal 12 damage and body shots 8, so a fully shielded player falls to the first round of the fourth burst with perfect headshots (1.45 seconds) or to five bursts of body shots (2.07 seconds). A sniper headshot always kills, whatever the target's health and shield; a body shot deals 70 damage. The rocket launcher and sniper start reloading by themselves after the last loaded round, if there is spare ammo. The shotgun and rocket launcher reload one round at a time. Once a round is in, press fire to stop reloading and lower the gun, which takes 0.3 seconds, then press again to shoot. A centred shotgun blast kills in one shot up to 4 metres. Beyond that its pellets fade as well as spread, down to a fifth of their damage at 14 metres: two blasts kill at 6 metres and four at 10. The pistol fires once per click, up to three or four shots per second; holding fire does nothing more. Headshots deal 18 damage and body shots 14, so it needs seven headshots (1.70 seconds) or nine body shots (2.27 seconds), always a little behind the rifle. Every weapon's reticle turns red when it points at a visible enemy. Aim a rocket at the floor to trade some health for extra height.

Press Q once to switch, even in the middle of a burst or a melee swing: the switch happens as soon as that is over, without waiting for the gun to recover. The new gun is ready a quarter of a second later. A gun keeps recovering while it is away, so switching back and forth does not make it fire faster.

## Medals

Earn a Double Kill by getting two kills within 4.5 seconds. Each new kill resets that timer. The stars on the medal count your chain up to ten, from Double Kill through Godlike. Only you hear your multikill calls. If several kills land while the announcer is speaking, the highest new tier plays next. Death ends the chain.

## Weapons and grenades on the ground

Press E to pick up a gun. It replaces the one in your hands, which is left on the ground with the rounds it had, so you can swap back. To keep your rifle, hold the sidearm first. If you already carry a power weapon in either slot, walk over a matching gun or pad to refill its reserve automatically. Any rounds from a dropped gun that won’t fit stay on the ground. You can also press E to collect ammo from a little farther away.

Special guns are never lost with their owner. When someone dies, theirs drop where they stood and stay until taken. Only an empty gun disappears. Up to 40 guns can lie on a map at once; past that the oldest goes, starting weapons first. The sword never runs out, so its pad waits until the last one is gone. Everything resets between rounds.

Run over grenades to fill up to two of that type. There is no need to press anything.

## Sticky grenades

You can carry two frags and two stickies. Press C to choose which G throws; the lit counter at the top left is next. When one type runs out, the other takes over.

A sticky glows blue and holds on to the first thing it touches, whether a wall, the floor or a player. It goes off 1.6 seconds later. Whoever is wearing it dies, full shield or not, and anyone close by is hurt as they would be by a frag. If its victim dies first it drops to the ground and still goes off.

## Grenade jumping

Your own grenade lifts you if it goes off beneath you, like a smaller rocket jump. Look straight down, throw, and jump about a third of a second before it blows. A good one reaches 5 to 6 metres, against 2.3 for a normal jump. The push is straight up, so steer in the air. Stickies stay where they land, so they are easier to line up than frags, which roll.

It costs 20 to 35 points of shield, and more the closer you are to the blast. Your own grenades do half damage to you, and no longer strip your whole shield. Other players' grenades hurt as much as ever and never lift you. The numbers are the `BLAST_` constants and `FRAG_SELF` in `player.gd`.

## Shotty/Sniper

A free-for-all to 25 kills, on every map. Everyone spawns with a sniper rifle and a shotgun, and no grenades. The map holds no weapons or grenades. The only guns on the ground are those of the fallen, which refill your ammunition. Camouflage stays where a map has it.

## Shotties & Swords

A free-for-all to 25 kills, on every map. Everyone spawns with a shotgun, a sword and two frag grenades. The map holds no weapons or grenades, so the two frags have to last a whole life. The fallen leave their shotguns, which refill your ammunition, but not their swords. Bots shoot on the way in. Up close some draw the sword, and others stay with the shotgun until it is empty.

## Rockets & Grenades

A free-for-all to 25 kills, on every map. Everyone spawns with a rocket launcher, a sword, two frags and two stickies. Sticky grenades lie where the weapons would be; frags and camouflage stay where a map has them. The fallen leave their rocket launchers, which refill your ammunition, but not their swords. In this mode bots throw grenades too.

Custom modes are defined in `LOADOUTS` in `match_options.gd`.

## Melee

Press melee (default **F**) within about four meters of an enemy in your sights to lunge at them. Two blows kill, one finishes anyone whose shield is down, and a blow from behind always kills. A blow can follow a shot immediately, so a rifle burst and then a melee is the quickest finish up close.

## Footsteps and the motion tracker

The round tracker above your shield covers 20 meters, with the way you face at the top. Enemies who move at speed show as red dots and teammates as yellow ones. An arrow instead of a dot means they are on a floor above or below you. Camouflage does not hide a runner.

Walk (hold **Shift**, or push the stick about halfway), crouch or stand still to stay off it. Slowing down leaves a dot that fades within a second where you were last noticed. Jumping and falling show.

Running footsteps and landings can be heard up to 30 meters away and come from where the player is. Walking is much quieter, and crouched steps are silent. Your own steps are kept low so you can hear everyone else's.

The range and colors are at the top of `player/motion_tracker.gd`, and the speed that gives you away is `QUIET_SPEED` in `player.gd`.

## Slipstream

![Slipstream’s orange and teal towers above the clouds](menu/slipstream.jpg)

The station spans 96 by 80 meters across three levels. Choose 2, 4, 6, or 8 slots in **Create match**. To start a four-player match with three bots, run `godot --path . -- --host --map=Slipstream --bots`.

- **Switchyard** is the open middle deck. Follow the YARD signs through either covered gallery. Tall walls shield the rocket launcher from both towers. The Oddball starts on the central ring.
- **Machinery bay** sits below the Switchyard. Take the descending ramp from either spawn hall and ride one of the two white lifts into the yard. They land at opposite ends of the central walls.
- **Tower 01** overlooks the west side from its orange wing. **Tower 02** has a teal roof with an extra ramp from Intake. Both towers have a lift and a narrow ramp straight to the Switchyard.
- **Intake** holds the north end of the sniper bridge. **Service** opens onto the lower shotgun crossing in the south. Side walls protect both pickups from distant fire. Check both ends of the crossing before stopping for a weapon.

The exposed ramps and bridge ends have lethal drops.

## Overgrowth

An ancient complex deep in the rainforest, 84 by 74 meters inside its walls, on three levels six meters apart. Four districts stand at the corners:

- **Sunspire** (north-west, gold): a three-floor tower. The sniper rifle is on the top gallery, reached by a ramp or a lift.
- **Archive** (north-east, blue): dark enclosed rooms on two floors, with a shotgun behind the lower stacks.
- **Cistern** (south-east, teal): a gallery around a flooded hall with a lift. Active camouflage is in the far upper corner.
- **Rootworks** (south-west, green): an open garden around a giant tree. Jump from the terrace to the shelf on its trunk for the rocket launcher.

Wide corridors on two levels join neighboring districts. The northern one opens into a nave two floors high. Four different bridges lead to the Heart, the raised disc in the middle, and two pillars cross to it from the eastern walkway. The energy sword is in the chamber beneath it. The southern upper gallery and the Cistern bridge are broken and have to be jumped. In the west yard, a crouch jump onto the tall block, a walk up the boulder on top and a second crouch jump lead up to the Rootway balcony. In team games red starts in the west and blue in the east; after that, spawns move away from enemies.

The leaf textures in `overgrowth/` are generated by `python tools/foliage_atlas.py`.

## Four Shrines

The temple is 96 by 96 meters inside its walls, on two levels six meters apart. All four sides are identical, so no team has the better half; colors, stone and a relic floating over each corner tell you where you are. North-east is Ember, north-west Root, south-west Tide and south-east Dawn.

A covered walk runs around the outside on both levels. In each corner stands a shrine: a walled chamber with four doors, open to the sky, with a terrace on its roof. Four causeways lead from the upper walk to the round deck in the middle, and stepping stones lead there from the terraces. Each side has a ramp to its causeway and another to the upper walk, and each corner has a lift.

Gates in the middle of each side connect straight across the map. An occupied exit causes a telefrag. Camouflage waits in the passage through the spire on the deck. It lasts up to 20 seconds and firing reveals the carrier. The Root terrace holds a sniper rifle and the Dawn terrace a rocket launcher, equally far from both flags.

Hold fire with the Energy Repeater to project lightning up to 15 meters. Sweep the beam onto an enemy to deal damage. Cover stops the arc, and firing into open space still spends charge.

## Objectives

Markers on screen show where the flags or the skull are and how far away. They fade out near your crosshair.

In **Oddball**, pick up the skull at the center of the map and hold it for 60 total seconds. A dropped skull tumbles through the arena and returns to the center after 18 seconds if nobody takes it.

In **Capture the Flag**, press E beside the enemy flag to take it. It fills your hands in place of your gun: fire swings it, and E throws it a short way ahead and brings the gun back. Your speed goes with the throw, so a toss from the top of a running jump flies furthest. Teammates can press E to catch it in the air. Bring the enemy flag to your own stand while your flag is home. The first team to three captures wins. Walking over a friendly dropped flag returns it. Teams always respawn on their own side. On Four Shrines the flags stand in Ember and Tide. On Overgrowth red defends the ground floor of the Sunspire and blue the pool in the Cistern.

## Run the tests

After importing the project, run these checks from the repository root. Close any running match first so the presentation test can host a lobby.

```sh
godot --headless --fixed-fps 60 --path . --script res://tests/battle_rifle.gd
godot --headless --fixed-fps 60 --path . --script res://tests/pistol.gd
godot --headless --fixed-fps 60 --path . --script res://tests/reloads.gd
godot --headless --fixed-fps 60 --path . --script res://tests/kill_times.gd
godot --headless --fixed-fps 60 --path . --script res://tests/weapon_switch.gd
godot --headless --fixed-fps 60 --path . --script res://tests/gamepad.gd
godot --headless --fixed-fps 60 --path . --script res://tests/four_shrines.gd
godot --headless --fixed-fps 60 --path . --script res://tests/overgrowth.gd
godot --headless --fixed-fps 60 --path . --script res://tests/slipstream.gd
godot --headless --fixed-fps 60 --path . --script res://tests/sword_lunge.gd
godot --headless --fixed-fps 60 --path . --script res://tests/melee.gd
godot --headless --fixed-fps 60 --path . --script res://tests/sniper.gd
godot --headless --fixed-fps 60 --path . --script res://tests/locomotion.gd
godot --headless --fixed-fps 60 --path . --script res://tests/ragdoll.gd
godot --headless --fixed-fps 60 --path . --script res://tests/shotgun.gd
godot --headless --path . --script res://tests/objectives.gd
godot --headless --path . --script res://tests/pickups.gd
godot --headless --fixed-fps 60 --path . --script res://tests/shotty_sniper.gd
godot --headless --fixed-fps 60 --path . --script res://tests/shotties_swords.gd
godot --headless --fixed-fps 60 --path . --script res://tests/sticky_grenades.gd
godot --headless --fixed-fps 60 --path . --script res://tests/motion_tracker.gd
godot --headless --fixed-fps 60 --path . --script res://tests/grenade_jump.gd
godot --headless --path . --script res://tests/match_presentation.gd
godot --headless --path . --script res://tests/steam_lobby.gd
godot --headless --path . --script res://tests/menu_scroll.gd
```

To test a local connection, run `godot --headless -- --host` in one terminal and `godot --headless -- --loopback` in another. Add `--bots` to the host command for three bots and `--bot-difficulty=Heroic` to pick their level. The default is Normal. To host Four Shrines headlessly, run `godot --headless -- --host "--map=Four Shrines" "--mode=Oddball"`.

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

The footsteps and landings are cut by the same script from a CC0 Freesound recording, [Jogging Past Footsteps Back and Forth in Tennis Shoes on Sidewalk 2](https://freesound.org/people/dhallcomposer/sounds/505296/) by dhallcomposer.

## Distribution

The native build and SteamPipe workflow, OS-specific launch paths, and Playtest onboarding steps are in [the packaging guide](packaging/README.md). Publishing through Steam requires the publisher's Steamworks application, depot assignments, and Valve review.
