# Perth Drive (Godot 4.8)

Drive and walk around Perth, from the city centre south to Willetton, alone or with up to seven friends. Main scene: `scenes/main.tscn`.

**Career:** start on L plates in a cheap hatch. Parcels, passengers, express jobs, police getaways and seven races earn money and licence points for six cars, repairs, paint and upgrades. 53 places to find. Crashes dent the car and cost health. Progress saves by itself.

**Free drive:** every car at once, including the 300 km/h one.

Play, from the project folder (needs the free [Godot 4.8](https://godotengine.org/download/archive/4.8-stable/); the commands here assume it sits in `tools/godot/`):

```bash
tools/godot/Godot.app/Contents/MacOS/Godot --path godot
```

Open in the editor (press F5 to play):

```bash
tools/godot/Godot.app/Contents/MacOS/Godot --path godot --editor
```

| Key | Controller | Action |
|---|---|---|
| W / S or up / down | Right / left trigger | Accelerate / brake, then reverse. On foot: walk |
| A / D or left / right | Left stick | Steer |
| Space | A | Handbrake drift. On foot: jump |
| F | X | Get out of or into the car |
| Shift | Right stick button | Run |
| E | B | Talk to the nearest person |
| X | | Hands up, to surrender |
| G | D-pad up | Horn |
| Mouse | | Look around |
| C | Left shoulder | Camera: close, far, bonnet |
| R | Y | Back to the nearest road |
| Tab | Right shoulder | Next of 15 starting places |
| J | | Go to a friend |
| N / B | D-pad down / none | Day or night / weather (the host decides in a shared game) |
| M | | Map: choose where to start, search a street, set the sat nav |
| T / K / H | | Traffic and people / sound / help |
| Y / V | | Jobs and races / garage |
| U / O | | Radio / photo mode |
| F11 | | Full screen |
| P | | Mark a spot for a Blender model |
| Esc | | Menu: friends, settings, controls (every key can be changed), quit |

## What is real and what is estimated

- Roads, street names, shoreline and parks come from OpenStreetMap. Elevation comes from AWS Terrain Tiles.
- South of the river every building has a real outline in its real place: 28,779 from OpenStreetMap and 25,805 that Microsoft traced from satellite pictures. Around Willetton that is 379 and 4,253. No houses are invented any more. Traced outlines can be a little simplified, and buildings the tracing missed are absent. 103 were moved up to a few metres off a street.
- Names on street signs and buildings are real. Wall colours, windows, shopfronts, awnings, house styles, trees in gardens, fences, traffic lights (454 junctions, chosen by road type) and most building heights are estimated. Many suburban houses get one or two storeys from Microsoft's measured height; taller buildings do not, because those measurements are far too low for them.

## Police

Hitting people, ramming cars, running red lights and heavy speeding are crimes. Police who see one react at once; otherwise a witness may phone it in. Stars (1 to 5) set how many cars come. Hide until the countdown ends to lose them. Stop, or press X on foot, and an officer arrests you.

## Your own Blender models

Yes, models can be imported. The original file is only read.

```bash
sh scripts/import_model.sh path/to/tower.blend --at -31.9555,115.8600
```

- Leave out `--at` to use the spot you marked with P in the game.
- `--car` makes it your car (nose towards -Y in Blender; it is scaled to 4.5 m long and keeps the game's wheels).
- Also `--turn DEGREES`, `--scale NUMBER`, `--name NAME`. Works with .blend, .glb, .gltf, .fbx and .obj.
- 1 Blender unit is 1 metre. Models become solid. Remove one by deleting its entry in `models/places.json`.
- Textures need to be image textures on a Principled BSDF; procedural materials must be baked first.

## Playing with friends

Free, for up to eight players, over UDP port 24560. Everyone needs the same version.

- **Host online** in the menu hosts the game and asks the home router to let friends in, then shows a ten-character join code. Friends type it under "Friend's join code". The router opening ends when the host quits. Joining retries four times, over about half a minute.
- **Host on my Wi-Fi only** leaves the router alone.
- If the router refuses, or the internet provider shares one address between homes, forward the port by hand or put everyone on a private network app such as Tailscale.
- The code holds the host's internet address and there is no password: only give it to people you trust.

Guests start next to the host. To race each other, any player presses Y and picks a race: everybody is put on the start line.

To keep a game open without playing, run a server. It has no window and needs very little power:

```bash
tools/godot/Godot.app/Contents/MacOS/Godot --headless --path godot -- --server --router
```

Leave out `--router` to keep the router closed; add `--port=NUMBER` for another port. The downloads contain "Start a Server" for the same thing. Joining from a command line: `-- --join=CODE --name=NAME`.

Each player's computer runs their own car, walker and police. Players within about 300 m of each other share one set of traffic and pedestrians. `scripts/net.gd` explains the rest. Change `VERSION` there whenever the messages change.

## Downloads for friends

```bash
sh scripts/build_windows.sh
```

```bash
sh scripts/build_mac.sh
```

Run them in this order; the Mac package reuses the Windows data file. They make `builds/PerthDrive-Windows.zip` and `builds/PerthDrive-Mac.zip`.

- **Mac:** a normal app for Apple-chip Macs, made from the official Godot program. It is not registered with Apple, so the first start needs "Open Anyway" in Privacy & Security.
- **Windows:** without Godot's export templates it contains the game data and a launcher, and the friend adds the free Windows Godot 4.8 program (instructions inside). With the templates installed the same command makes a normal `PerthDrive.exe`. **Not yet run on a real Windows PC.**

## Files

| File | What it does |
|---|---|
| `scenes/car.tscn`, `scripts/car.gd` | The car. Speed, power, grip and drift are in the Inspector. The nose points along +Z |
| `scripts/world.gd`, `map/sky.gdshader` | Clock, sun, clouds, rain, wet roads, windows and lamps |
| `scripts/streamer.gd`, `south/` | Loads the 500 m suburb tiles around the player |
| `scripts/traffic.gd`, `scripts/signals.gd` | Traffic and traffic lights |
| `scripts/crowd.gd`, `scripts/person.gd`, `scripts/walker.gd` | Pedestrians, code-driven animation, walking |
| `scripts/police.gd`, `scripts/police_car.gd` | Wanted level, pursuit, arrests |
| `scripts/sat_nav.gd`, `scripts/nav_panel.gd`, `scripts/big_map.gd` | Routes and directions, the map |
| `map/facade.gdshader`, `scripts/fronts.gd` | Windows, rooms and shopfronts |
| `scripts/street_signs.gd`, `map/signs.json` | Street names and building names |
| `scripts/net.gd`, `scripts/server_net.gd`, `scripts/boot.gd`, `scripts/remote_car.gd`, `scripts/menu.gd` | Multiplayer, server and menu |
| `scripts/career.gd`, `scripts/jobs.gd`, `scripts/racer.gd` | Money, licence and saving; jobs and races; race rivals |
| `scripts/garage_cars.gd`, `scripts/damage.gd`, `scripts/phone.gd` | Cars, prices and upgrades; damage; the jobs and garage screen |
| `scripts/hud.gd`, `scripts/look.gd`, `scripts/radio.gd`, `scripts/photo.gd`, `scripts/keys.gd` | Dashboard, colours, radio, photo mode, key changes |
| `scripts/mods.gd`, `models/` | Imported Blender models |
| `scripts/map_data.gd`, `map/network.bin` | Road network, footpaths, spawns, `nearest_road()` |

Physics layers: 1 ground and roads, 2 buildings, trees and bounds, 3 cars, 4 people on foot.

## Tests

Each runs as `tools/godot/Godot.app/Contents/MacOS/Godot --headless --path godot --fixed-fps 60 res://tests/NAME.tscn`

- `gameplay`: pedestrians, walking, arrests, escape and a chase
- `career`: a test driver does jobs and races: `-- jobs=12 seed=6 race=river,flyer`, or `-- courses` to list the races
- `first_minute`: the real title screen and keys, as a new player; `-- FOLDER` for pictures (needs a window)
- `handling`: acceleration, braking, drifting and 300 km/h stability
- `traffic`: 70 cars around each place, watched for clips and jams
- `autodrive`: `-- cars=12 routes=36 secs=45 seed=3 x=3000 z=10700 reach=900` drives around one area (x east, z south, in metres). Always give `reach`, or the suburbs are not loaded
- `bumps`: measures how smooth the roads are (`-- south` for the suburbs)
- `navmap`: checks the map and follows the sat nav to Willetton (12 minutes; leave out `--fixed-fps 60`)
- `streets`: pictures of real corners, `-- FOLDER "Hay Street/William Street"` (needs a window)
- `models`: checks imported models; `imported -- FOLDER` drives with them (needs a window); `mark` tests the P key
- `together`: run two copies, one with `-- role=host`, one with `-- role=join n=0` (add `to=CODE` for a server); leave out `--fixed-fps 60`
- `fast`, `life`, `controls`, `menu` need a window: leave out `--headless --fixed-fps 60`

The on-screen OpenStreetMap and Microsoft credit must stay in anything you publish.
