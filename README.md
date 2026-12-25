# Vector Fall

A Godot 4.5 multiplayer arena FPS with three maps. The Arena hosts 2, 4, 6, 8, or 10 players for Death Match (25 kills) or Team Death Match (50 team kills). Four Shrines hosts up to 8 players for Slayer, Oddball, or Capture the Flag. Overgrowth hosts up to 16 players for Death Match or Team Death Match and is built for 6 to 8. After six seconds the next round starts in the same lobby.

## Run from source

Clone this repository and open `project.godot` in the Godot 4.5 standard editor on Windows, Linux, or macOS. Wait for the initial asset import, then press **F5**. The project uses the Forward+ renderer (falling back to OpenGL where Vulkan, Direct3D 12 or Metal is unavailable) and ENet networking.

**Settings → Video** has four quality presets, plus display mode, frame rate limit, vertical sync, a frame rate counter and render scale. *Competitive* gives the highest frame rate and the cleanest image; map geometry, armour colours and distance fog are the same in every preset.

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

## Controls

| Action | Default |
| --- | --- |
| Run / walk | WASD / hold Shift |
| Jump / crouch | Space / Ctrl |
| Fire / aim | Left / right mouse |
| Melee / reload | F / R |
| Throw frag grenade | G |
| Switch weapon / take nearby weapon | Q / E |
| Scoreboard / settings | Tab / Esc |

Each life starts with a battle rifle, a pistol, and two frag grenades. Aim and press G to throw. Frags bounce off the arena before detonating. An exposed player with shield loses the shield and keeps their health. Against an unshielded player, damage falls off with distance. Solid cover blocks the blast. Pickups refill the acquired weapon and replace the second slot when needed. On The Arena, the shotgun sits beneath the central platform. Take a perimeter ramp for the sniper or sword, then jump the exposed gap to the rocket launcher. To climb the striped cover blocks directly, jump toward an edge and tuck your legs with Ctrl near the apex.

The 36-round battle rifle fires three-round bursts at 15 rounds per second within each burst. There is a 0.35-second pause after the last shot before the next burst, averaging about 372 rounds per minute. The rifle has 2× zoom. Headshots deal 9 damage and body shots 7, so a fully shielded player falls to the second round of the fifth burst with perfect headshots (2.0 seconds) or to six bursts of body shots (2.55 seconds). A close-range shotgun blast can kill in one shot. Every weapon's reticle turns red when it points at a visible enemy. Aim a rocket at the floor to trade some health for extra height.

## Melee

Press melee (default **F**) within about four meters of an enemy in your sights to lunge at them. Two blows kill, one finishes anyone whose shield is down, and a blow from behind always kills. A blow can follow a shot immediately, so a rifle burst and then a melee is the quickest finish up close.

## Overgrowth

An ancient complex deep in the rainforest, 84 by 74 meters inside its walls, on three levels six meters apart. Four districts stand at the corners:

- **Sunspire** (north-west, gold): a three-floor tower. The sniper rifle is on the top gallery, reached by a ramp or a lift.
- **Archive** (north-east, blue): dark enclosed rooms on two floors, with a shotgun behind the lower stacks.
- **Cistern** (south-east, teal): a gallery around a flooded hall with a lift. Active camouflage is in the far upper corner.
- **Rootworks** (south-west, green): an open garden around a giant tree. Jump from the terrace to the shelf on its trunk for the rocket launcher.

Wide corridors on two levels join neighboring districts. The northern one opens into a nave two floors high. Four different bridges lead to the Heart, the raised disc in the middle, and two pillars cross to it from the eastern walkway. The energy sword is in the chamber beneath it. The southern upper gallery and the Cistern bridge are broken and have to be jumped. In team games red starts in the west and blue in the east; after that, spawns move away from enemies.

The leaf textures in `overgrowth/` are generated by `python tools/foliage_atlas.py`.

## Four Shrines

Choose **Four Shrines** in a lobby of up to 8 players. The temple spans 60 by 60 meters. Slayer ends at 25 kills. In Oddball, pick up the skull beneath the center deck and hold it for 60 total seconds. A dropped skull tumbles through the arena and returns to the center after 18 seconds if nobody takes it. The HUD tracks possession and hold time, and announces pickups, drops, and returns. In Capture the Flag, bring the enemy flag to your own stand while your flag is home. The first team to three captures wins. Walking over a friendly dropped flag returns it.

Hold fire with the Energy Repeater on the side platforms to project lightning up to 15 meters. Sweep the beam onto an enemy to deal damage. Cover stops the arc, and firing into open space still spends charge.

Each shrine has a ramp, a lift to its rear ledge, and a turret. Use the interact key (default **E**) to take an item or mount and leave a turret. Opposite gates connect across the map. An occupied exit causes a telefrag. Jump from a side platform to the center deck to reach camouflage inside the spire. It lasts up to 20 seconds and firing reveals the carrier.

## Run the tests

After importing the project, run these checks from the repository root. Close any running match first so the presentation test can host a lobby.

```sh
godot --headless --fixed-fps 60 --path . --script res://tests/battle_rifle.gd
godot --headless --fixed-fps 60 --path . --script res://tests/four_shrines.gd
godot --headless --fixed-fps 60 --path . --script res://tests/overgrowth.gd
godot --headless --fixed-fps 60 --path . --script res://tests/sword_lunge.gd
godot --headless --fixed-fps 60 --path . --script res://tests/melee.gd
godot --headless --path . --script res://tests/match_presentation.gd
```

To test a local connection, run `godot --headless -- --host` in one terminal and `godot --headless -- --loopback` in another. Add `--bots` to the host command for three bots and `--bot-difficulty=Heroic` to pick their level. The default is Normal. To host Four Shrines headlessly, run `godot --headless -- --host "--map=Four Shrines" "--mode=Oddball"`.

## Distribution

The native build and SteamPipe workflow, OS-specific launch paths, and Playtest onboarding steps are in [the packaging guide](packaging/README.md). Publishing through Steam requires the publisher's Steamworks application, depot assignments, and Valve review.
