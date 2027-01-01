# Perth Drive

An open-world driving game in a scale model of Perth, Western Australia, from the city centre south to Willetton. Play alone or online with up to seven friends, on Windows and Mac.

![Willetton in the game](renders/Willetton%20in%20the%20game.png)

## Download and play

Get the Windows or Mac zip from **Releases** on the right of this page, unzip it, and open `READ ME FIRST.txt`.

- **Mac:** Apple chip (M1 or newer). The first start needs "Open Anyway" in System Settings > Privacy & Security.
- **Windows:** 64-bit Windows 10 or 11. Also needs the free [Godot 4.8 for Windows](https://godotengine.org/download/archive/4.8-stable/) program in the same folder (one file, 70 MB). Not yet tested on a real Windows PC.

## Play with friends

1. Everyone uses the same release.
2. One player: Play with friends > Host online, then sends the join code it shows.
3. Everyone else: Play with friends > type the code > Join a friend. You start next to the host.
4. Press Y and pick a race: everybody is put on the start line together.

If the host's router refuses, the notes in the download explain the two ways around it. The code contains the host's internet address, so only give it to people you trust.

## What is in here

| Folder | Contents |
|---|---|
| `godot/` | The game. Open it with Godot 4.8. Keys, file guide and tests are in [godot/README.md](godot/README.md) |
| `scripts/` | Python and shell scripts that build the map, cars, people, sounds and downloads. They need Blender and source map data that is not in this repository |

## Map data and credits

- Roads, buildings, shoreline and parks: © OpenStreetMap contributors, [Open Database Licence](https://www.openstreetmap.org/copyright).
- Many suburban building outlines: [Microsoft GlobalMLBuildingFootprints](https://github.com/microsoft/GlobalMLBuildingFootprints), same licence.
- Elevation: AWS Terrain Tiles.
- Made with [Godot Engine](https://godotengine.org/license) (MIT licence).

Wall colours, windows, shopfronts and most building heights are estimates.
