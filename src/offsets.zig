//! Global indexes of the Beast Hunt globals for each supported game version.

const std = @import("std");

const ScriptHookZig = @import("ScriptHookZig");
const Hook = ScriptHookZig.Hook;

const globals = @import("globals.zig");

/// Offsets of the globals in `version`, or null if the version is not in the table.
pub fn lookup(version: Hook.GameVersionGTAV) ?globals.Offsets {
    for (table) |entry| {
        if (entry.version == version) return entry.offsets;
    }
    return null;
}

test lookup {
    try std.testing.expectEqual(111121, lookup(.VER_1_0_3095_0).?.vBHCheckpoints);
    try std.testing.expectEqual(111680, lookup(.VER_EN_1_0_1013_17).?.vBHCheckpoints);
    try std.testing.expectEqual(null, lookup(.VER_UNKNOWN));
    try std.testing.expectEqual(null, lookup(@enumFromInt(9999)));
}

const table = [_]struct {
    version: Hook.GameVersionGTAV,
    offsets: globals.Offsets,
}{
    // Legacy
    // Sources:
    // - https://github.com/calamity-inc/GTA-V-Decompiled-Scripts
    // - https://github.com/root-cause/v-decompiled-scripts
    .{ .version = .VER_1_0_2699_16, .offsets = .{
        .iSPInitBitset = 113386 + 10016 + 25,
        .vBHCheckpoints = 110138,
        .iBHPathIndexes = 110138 + 463,
        .sBHPath = 110138 + 463 + 266,
    } },
    .{ .version = .VER_1_0_2802_0, .offsets = .{
        .iSPInitBitset = 113648 + 10018 + 25,
        .vBHCheckpoints = 110400,
        .iBHPathIndexes = 110400 + 463,
        .sBHPath = 110400 + 463 + 266,
    } },
    .{ .version = .VER_1_0_2824_0, .offsets = .{
        .iSPInitBitset = 113648 + 10018 + 25,
        .vBHCheckpoints = 110400,
        .iBHPathIndexes = 110400 + 463,
        .sBHPath = 110400 + 463 + 266,
    } },
    .{ .version = .VER_1_0_2845_0, .offsets = .{
        .iSPInitBitset = 113648 + 10018 + 25,
        .vBHCheckpoints = 110400,
        .iBHPathIndexes = 110400 + 463,
        .sBHPath = 110400 + 463 + 266,
    } },
    .{ .version = .VER_1_0_2944_0, .offsets = .{
        .iSPInitBitset = 113810 + 10019 + 25,
        .vBHCheckpoints = 110561,
        .iBHPathIndexes = 110561 + 463,
        .sBHPath = 110561 + 463 + 266,
    } },
    .{ .version = .VER_1_0_3095_0, .offsets = .{
        .iSPInitBitset = 114370 + 10019 + 25,
        .vBHCheckpoints = 111121,
        .iBHPathIndexes = 111121 + 463,
        .sBHPath = 111121 + 463 + 266,
    } },
    .{ .version = .VER_1_0_3179_0, .offsets = .{
        .iSPInitBitset = 114372 + 10019 + 25,
        .vBHCheckpoints = 111121,
        .iBHPathIndexes = 111121 + 463,
        .sBHPath = 111121 + 463 + 266,
    } },
    .{ .version = .VER_1_0_3258_0, .offsets = .{
        .iSPInitBitset = 113969 + 10019 + 25,
        .vBHCheckpoints = 110718,
        .iBHPathIndexes = 110718 + 463,
        .sBHPath = 110718 + 463 + 266,
    } },
    .{ .version = .VER_1_0_3274_0, .offsets = .{
        .iSPInitBitset = 113969 + 10019 + 25,
        .vBHCheckpoints = 110718,
        .iBHPathIndexes = 110718 + 463,
        .sBHPath = 110718 + 463 + 266,
    } },
    .{ .version = .VER_1_0_3323_0, .offsets = .{
        .iSPInitBitset = 113969 + 10019 + 25,
        .vBHCheckpoints = 110718,
        .iBHPathIndexes = 110718 + 463,
        .sBHPath = 110718 + 463 + 266,
    } },
    .{ .version = .VER_1_0_3407_0, .offsets = .{
        .iSPInitBitset = 114135 + 10020 + 25,
        .vBHCheckpoints = 110884,
        .iBHPathIndexes = 110884 + 463,
        .sBHPath = 110884 + 463 + 266,
    } },
    .{ .version = .VER_1_0_3504_0, .offsets = .{
        .iSPInitBitset = 114135 + 10020 + 25,
        .vBHCheckpoints = 110884,
        .iBHPathIndexes = 110884 + 463,
        .sBHPath = 110884 + 463 + 266,
    } },
    .{ .version = .VER_1_0_3570_0, .offsets = .{
        .iSPInitBitset = 114344 + 10020 + 25,
        .vBHCheckpoints = 111093,
        .iBHPathIndexes = 111093 + 463,
        .sBHPath = 111093 + 463 + 266,
    } },
    .{ .version = .VER_1_0_3586_0, .offsets = .{
        .iSPInitBitset = 114904 + 10023 + 25,
        .vBHCheckpoints = 111653,
        .iBHPathIndexes = 111653 + 463,
        .sBHPath = 111653 + 463 + 266,
    } },
    .{ .version = .VER_1_0_3717_0, .offsets = .{
        .iSPInitBitset = 114904 + 10023 + 25,
        .vBHCheckpoints = 111653,
        .iBHPathIndexes = 111653 + 463,
        .sBHPath = 111653 + 463 + 266,
    } },
    // Enhanced
    // Source: Me
    .{ .version = .VER_EN_1_0_814_9, .offsets = .{
        .iSPInitBitset = 114162 + 10020 + 25,
        .vBHCheckpoints = 110911,
        .iBHPathIndexes = 110911 + 463,
        .sBHPath = 110911 + 463 + 266,
    } },
    .{ .version = .VER_EN_1_0_889_15, .offsets = .{
        .iSPInitBitset = 114370 + 10020 + 25,
        .vBHCheckpoints = 111119,
        .iBHPathIndexes = 111119 + 463,
        .sBHPath = 111119 + 463 + 266,
    } },
    .{ .version = .VER_EN_1_0_889_19, .offsets = .{
        .iSPInitBitset = 114370 + 10020 + 25,
        .vBHCheckpoints = 111119,
        .iBHPathIndexes = 111119 + 463,
        .sBHPath = 111119 + 463 + 266,
    } },
    .{ .version = .VER_EN_1_0_889_22, .offsets = .{
        .iSPInitBitset = 114370 + 10020 + 25,
        .vBHCheckpoints = 111119,
        .iBHPathIndexes = 111119 + 463,
        .sBHPath = 111119 + 463 + 266,
    } },
    .{ .version = .VER_EN_1_0_1013_17, .offsets = .{
        .iSPInitBitset = 114931 + 10023 + 25,
        .vBHCheckpoints = 111680,
        .iBHPathIndexes = 111680 + 463,
        .sBHPath = 111680 + 463 + 266,
    } },
};
