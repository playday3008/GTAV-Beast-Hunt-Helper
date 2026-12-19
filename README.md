<!-- markdownlint-disable MD033 -->

# GTA V Beast Hunt Helper

Mod for Grand Theft Auto V that will help you in completing *The Beast Hunt*
by drawing a lines from player to target checkpoint through path nodes.
So you would not need to use your hearing abilities to find path nodes anymore.
Beast Hunt have static path nodes between checkpoints, but selection of next checkpoint is random,
so video guides aren't very helpful, but this mod is.

## Building

1. Install [Zig](https://ziglang.org/download/) 0.16.0
2. Run `zig build` in the root directory of the project
3. The output will be in `./zig-out/bin/BeastHuntHelper.dll`

## Usage

1. Download and install latest version of [ScriptHookV](https://www.dev-c.com/gtav/scripthookv/)
2. Download or build this mod as described above.
3. Copy `BeastHuntHelper.dll` to root of your GTA V installation directory, and change extension to `.asi` (e.g. `BeastHuntHelper.asi`).
4. Start the game.
5. Find the last golden peyote on Saturday between 5:30 AM and 8:00 AM when the weather is foggy.
6. Save the game before eating the last golden peyote, as it will start the beast hunt quest.
7. Eat the last golden peyote to start the beast hunt quest. You will be transformed into a beast (Yeti/Sasquatch/Bigfoot) and the game will start tracking your path nodes and checkpoints.
8. Now you'll:
      - See a couple of colored lines on the screen:
         - <b style="color:yellow">Yellow</b> - line from current checkpoint to the first path node.
         - <b style="color:green">Green</b> - line between path nodes.
         - <b style="color:red">Red</b> - line from last path node to the next checkpoint.
         - <b style="color:cyan">Cyan</b> - line from player to the start checkpoint of the leg, then to the next path node (that's what you should follow).
         - <b style="color:orange">Orange</b> - line from player to the next checkpoint (that's what you should follow after all path nodes are done).
      - Meet a couple of spheres:
         - <b style="color:cyan">Cyan</b> - start checkpoint of the leg, then the next path node (that's where you need to go).
         - <b style="color:orange">Orange</b> - next checkpoint (that's where you need to go after path nodes are done).
      - Read a status line at the bottom of the screen that names the line to follow and its target, e.g. `Follow cyan: path node 2/4`, or says `Paused in vehicle`.
9. Follow the <b style="color:cyan">cyan</b> line to the start checkpoint of the leg first (the <b style="color:cyan">cyan</b> sphere), then to each path node, and when no more path nodes are left, follow the <b style="color:orange">orange</b> line to the next checkpoint (the <b style="color:orange">orange</b> sphere).
      - The game counts nothing on a leg until you have been at its start checkpoint. At a checkpoint, stand at the hint and look at it: the game only counts the checkpoint once the hint is on screen. A help text reminds you when you are near one.
      - The hunt runs only on foot, on a bicycle, or in a Voltic or a Dilettante. In any other vehicle the game pauses it, and so does the mod: the lines stay, but nothing counts until you get out. A help text says so. You can still drive or ride between targets: get out at each one (the start checkpoint, every path node and the next checkpoint), close enough that the rule below does not send you back.
      - Do not stray far from where you are heading. The game allows 70 m more than your distance to the current target when it became current, at least 105 m, and can tighten that as you get closer. Past it, the game sends you back to the start checkpoint of the leg, and the mod follows.
10. If path nodes are followed correctly up to the next checkpoint, the game will automatically progress to the next checkpoint and next set of path nodes and new checkpoint will be automatically drawn on the screen.
      - If not, try to reload save and start again from step 7 (inclusive).
      - Also check the [troubleshooting](#troubleshooting) section below.
11. Repeat steps 9-10 until you reach the final checkpoint and meet *The Beast*, and you will have to fight it.
      - Do not try to use something like *God Mode* as game have checks for that and will:
         - Reset *The Beast* health to full.
         - Try to drop your health.
         - Make fight more difficult.
12. After defeating *The Beast*, you will be able to return to the normal world and continue playing the game.

![image](https://img.gta5-mods.com/q95/images/gtav-beast-hunt-helper/ee7850-Screenshot_20250701_093903-min.png)

## Troubleshooting

The mod follows the game's own rules for the hunt, so unusual routes work as long as you keep to them: reach every target on foot or in a vehicle the hunt runs in, look at the hint at each checkpoint, and do not stray too far from the current target, which includes getting out of a vehicle too far from it.
The mod still keeps its own progress along a leg, because the game keeps that progress in script variables the mod does not read; if the two ever disagree, the steps below bring them back in line.

If the game does not move on although you followed the lines:

- Go back to the start checkpoint of the leg, stand at the hint and look at it. The mod counts the start checkpoint within 5 m of it, but it cannot see whether the hint is on screen, so it may count it before the game does.
- Press <kbd>F11</kbd> to put the mod back at the start checkpoint of the current leg, then walk the leg again. It also works while the hunt is paused in a vehicle.

The mod logs what it detects and any errors to `BeastHuntHelper.log` next to the ASI, a new file every game start; attach it when you open an issue.

## How to obtain offsets

The offsets in `src/offsets.zig` are keyed on the game's edition and the game executable's file version (build and revision, e.g. `3889.0`), not on ScriptHookV's game version enum, which can lag behind or misname new builds. The edition is Enhanced if the process has a module named `GTA5_Enhanced.exe` (in any letter case), else Legacy, and picks one of two tables, in which builds that share the same globals form one group. On a build missing from the tables, the mod checks the offsets of the latest supported build of the same edition against the array sizes the game stores with these globals, and finds the single-player bitset by the fixed arrays around it. If the offsets fit and the bitset is found, it asks whether to try them, warning that the mod may show wrong lines or wrong progress, otherwise it exits with a message.

1. Open `<game folder>/update/update2.rpf` in [OpenIV](https://openiv.com/)
2. Extract `x64/levels/gta5/script/script_rel.rpf` from `update2.rpf`
3. Open `script_rel.rpf` in [OpenIV](https://openiv.com/)
4. Extract `player_controller.ysc`
5. Open `player_controller.ysc` in [ImHex](https://imhex.werwolv.net/) and patch 5th byte from 0x0C to 0x0A
6. Export modified `player_controller.ysc` in [OpenIV](https://openiv.com/)
7. Decompile exported `player_controller.ysc.full` using [GTA-V-Script-Decompiler](https://github.com/maybegreat48/GTA-V-Script-Decompiler)
8. Search for regex patterns to find offsets:
   - iSPInitBitset: `\(Global_(\d+)\.f_(\d+)\.f_(\d+), 7\) && !(?:IS_BIT_SET|BitTest)\(Global_\1\.f_\2\.f_\3, 8\)`
     - Sum of all 3 captured numbers is the offset
   - vBHCheckpoints: `Global_(\d+)\[0 \/\*3\*\/]\.f_2 = 149\.05f;`
     - First captured number is the offset
   - iBHPathIndexes: `return Global_(\d+)\[\*uParam1 \/\*12\*\/]\[\*uParam2];`
     - First captured number is the offset
     - Usually it's `vBHCheckpoints` offset + 463
   - bBHPathReversed: `Global_(\d+)\[iParam1 \/\*12\*\/\]\[iParam2\] = 0;`
     - First captured number is the offset
     - Usually it's `iBHPathIndexes` offset + 133 (the global slots the `iBHPathIndexes` matrix takes), and it has its own entry in the tables in `src/offsets.zig`, right after `iBHPathIndexes`
     - It's the matrix written by the path definition function right after `iBHPathIndexes`, set to 1 for the checkpoint pair that walks a path from its last node to its first
     - If it's not `iBHPathIndexes` offset + 133, the global layout changed and the mod needs updating
   - sBHPath: `{ Global_(\d+)\[(?:num3|iVar2) \/\*14\*\/]\.f_1\[\(?iParam1 - 1\)? \/\*3\*\/] };`
     - First captured number is the offset
     - Usually it's `iBHPathIndexes` offset + 266

## Contributing

Feel free to open issues or pull requests if you have any suggestions or improvements.

But remember: [Talk is cheap, send patches.](https://fxtwitter.com/FFmpeg/status/1762805900035686805)
