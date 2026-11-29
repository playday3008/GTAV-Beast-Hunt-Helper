# GTA V Beast Hunt Helper

Mod for Grand Theft Auto V that will help you in completing *The Beast Hunt*
by drawing a lines from player to target checkpoint through path nodes.
So you would not need to use your hearing abilities to find path nodes anymore.
Beast Hunt have static path nodes between checkpoints, but selection of next checkpoint is random,
so video guides aren't very helpful, but this mod is.

## Building

1. Install [Zig](https://ziglang.org/download/)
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
8. Follow the single guide line and its marker. Cyan leads to the next intermediate point, or back to the last clue if the game resets the leg. Orange leads to the next clue once the intermediate points are cleared.
9. At the orange marker, approach the clue and bring it into view. The next leg starts when the game confirms that checkpoint.
10. Continue following the guide as the game moves through the route.
11. Repeat steps 9-10 until you reach the final checkpoint and meet *The Beast*, and you will have to fight it.
      - Do not try to use something like *God Mode* as game have checks for that and will:
         - Reset *The Beast* health to full.
         - Try to drop your health.
         - Make fight more difficult.
12. After defeating *The Beast*, you will be able to return to the normal world and continue playing the game.

![image](https://img.gta5-mods.com/q95/images/gtav-beast-hunt-helper/ee7850-Screenshot_20250701_093903-min.png)

## Troubleshooting

On GTA V Legacy `1.0.3095.0`, the guide reads the hunt's current target from `player_controller`, including when the game resets a leg. Other supported versions, and installations where the script table cannot be located, use a proximity-based guide that follows the game's stored direction for each leg. If a clue is not acknowledged in proximity mode, use the Beast's reply to locate the point the game expects.

## Optional shorter route

The guide uses the game's normal route selection by default. On GTA V Legacy `1.0.3095.0`, create `BeastHuntHelper.ini` beside `GTA5.exe` to make it choose the fewest remaining checkpoint transitions:

```ini
[BeastHuntHelper]
ShortRoute=1
```

Restart the game to apply the setting. Remove the setting or set it to `0` to restore normal route selection on the next launch. The option uses existing routes and keeps the ordinary clue checks and final fight. It requires native target tracking and only adjusts the next choice while the hunt is active.

## How to obtain offsets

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
   - sBHPath: `{ Global_(\d+)\[(?:num3|iVar2) \/\*14\*\/]\.f_1\[\(?iParam1 - 1\)? \/\*3\*\/] };`
     - First captured number is the offset
     - Usually it's `iBHPathIndexes` offset + 266

## Contributing

Feel free to open issues or pull requests if you have any suggestions or improvements.

But remember: [Talk is cheap, send patches.](https://fxtwitter.com/FFmpeg/status/1762805900035686805)
