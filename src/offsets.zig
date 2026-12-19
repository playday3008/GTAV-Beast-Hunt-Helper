//! Global indexes of the Beast Hunt globals for each supported game version.

const std = @import("std");

const ScriptHookZig = @import("ScriptHookZig");
const Hook = ScriptHookZig.Hook;

const globals = @import("globals.zig");

/// Edition of GTA V: Legacy and Enhanced number their builds independently and each has its own offsets table.
pub const Edition = enum {
    legacy,
    enhanced,

    /// Name of the edition as players know it, "Legacy" or "Enhanced".
    pub fn name(edition: Edition) []const u8 {
        return switch (edition) {
            .legacy => "Legacy",
            .enhanced => "Enhanced",
        };
    }
};

/// Offsets of the globals in the given game, or null if its build and revision are not in the edition's table.
pub fn lookup(
    /// Edition of the running game.
    edition: Edition,
    /// File version of the game executable; only build and revision are compared.
    version: Hook.GameVersionInfo,
) ?globals.Offsets {
    const groups: []const Group = switch (edition) {
        .legacy => &legacy,
        .enhanced => &enhanced,
    };
    for (groups) |group| {
        for (group.builds) |build| {
            if (build.build == version.build and build.revision == version.revision) return group.offsets;
        }
    }
    return null;
}

test lookup {
    const legacy3095 = lookup(.legacy, .{ .major = 1, .minor = 0, .build = 3095, .revision = 0 }) orelse return error.TestUnexpectedResult;
    try std.testing.expectEqual(111121, legacy3095.vBHCheckpoints);
    const enhanced1013 = lookup(.enhanced, .{ .major = 1, .minor = 0, .build = 1013, .revision = 17 }) orelse return error.TestUnexpectedResult;
    try std.testing.expectEqual(111680, enhanced1013.vBHCheckpoints);

    // Builds of one group share its offsets.
    const legacy3258 = lookup(.legacy, .{ .major = 1, .minor = 0, .build = 3258, .revision = 0 }) orelse return error.TestUnexpectedResult;
    try std.testing.expectEqual(legacy3258, lookup(.legacy, .{ .major = 1, .minor = 0, .build = 3323, .revision = 0 }));
    const enhanced811 = lookup(.enhanced, .{ .major = 1, .minor = 0, .build = 811, .revision = 8 }) orelse return error.TestUnexpectedResult;
    try std.testing.expectEqual(enhanced811, lookup(.enhanced, .{ .major = 1, .minor = 0, .build = 814, .revision = 9 }));

    // Revisions of one build can share a group.
    const legacy2699 = lookup(.legacy, .{ .major = 1, .minor = 0, .build = 2699, .revision = 0 }) orelse return error.TestUnexpectedResult;
    try std.testing.expectEqual(legacy2699, lookup(.legacy, .{ .major = 1, .minor = 0, .build = 2699, .revision = 16 }));

    // The oldest build with the Beast Hunt.
    const legacy757 = lookup(.legacy, .{ .major = 1, .minor = 0, .build = 757, .revision = 2 }) orelse return error.TestUnexpectedResult;
    try std.testing.expectEqual(98118, legacy757.vBHCheckpoints);

    // A build is only found under its own edition.
    try std.testing.expectEqual(null, lookup(.enhanced, .{ .major = 1, .minor = 0, .build = 3095, .revision = 0 }));
    // Unknown revision of a known build.
    try std.testing.expectEqual(null, lookup(.legacy, .{ .major = 1, .minor = 0, .build = 3889, .revision = 1 }));
    // Unknown build.
    try std.testing.expectEqual(null, lookup(.enhanced, .{ .major = 1, .minor = 0, .build = 1200, .revision = 0 }));
}

/// Newest build of an edition's offsets table, with its offsets.
pub const Latest = struct {
    /// Game version of the build, `1.0.<build>.<revision>`.
    version: Hook.GameVersionInfo,
    /// Offsets of the globals in the build.
    offsets: globals.Offsets,
};

/// Build with the highest build and revision in the edition's table, with its offsets.
pub fn latest(
    /// Edition whose table to search.
    edition: Edition,
) Latest {
    const groups: []const Group = switch (edition) {
        .legacy => &legacy,
        .enhanced => &enhanced,
    };
    var newest = groups[0].builds[0];
    var newestOffsets = groups[0].offsets;
    for (groups) |group| {
        for (group.builds) |build| {
            if (build.build > newest.build or (build.build == newest.build and build.revision > newest.revision)) {
                newest = build;
                newestOffsets = group.offsets;
            }
        }
    }
    return .{
        .version = .{ .major = 1, .minor = 0, .build = newest.build, .revision = newest.revision },
        .offsets = newestOffsets,
    };
}

test latest {
    const legacy3889: Hook.GameVersionInfo = .{ .major = 1, .minor = 0, .build = 3889, .revision = 0 };
    const legacyLatest = latest(.legacy);
    try std.testing.expectEqual(legacy3889, legacyLatest.version);
    try std.testing.expectEqual(lookup(.legacy, legacy3889), legacyLatest.offsets);

    const enhanced1158: Hook.GameVersionInfo = .{ .major = 1, .minor = 0, .build = 1158, .revision = 16 };
    const enhancedLatest = latest(.enhanced);
    try std.testing.expectEqual(enhanced1158, enhancedLatest.version);
    try std.testing.expectEqual(lookup(.enhanced, enhanced1158), enhancedLatest.offsets);
}

/// Game version `1.0.<build>.<revision>`.
const Build = struct { build: u16, revision: u16 };

/// Builds that share one set of offsets.
const Group = struct { builds: []const Build, offsets: globals.Offsets };

const legacy = [_]Group{
    // Sources:
    // - https://github.com/calamity-inc/GTA-V-Decompiled-Scripts
    // - https://github.com/root-cause/v-decompiled-scripts
    // - https://github.com/PlayboyPrime/GTAV-Decompiled-Scripts (legacy branch)
    // - https://github.com/Tessio/v-decompiled-scripts
    // - Scripts of builds up to 3751 from the official Steam data depot, paired with the GTA5.exe of the executable depot by build number and publish time: decompiled player_controller, cross-checked against the static global data in standard_global_init
    .{
        .builds = &.{
            .{ .build = 757, .revision = 2 },
            .{ .build = 757, .revision = 4 },
        },
        .offsets = .{
            .iSPInitBitset = 101154 + 8706 + 25,
            .vBHCheckpoints = 98118,
            .iBHPathIndexes = 98118 + 463,
            .bBHPathReversed = 98118 + 463 + 133,
            .sBHPath = 98118 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 791, .revision = 2 },
        },
        .offsets = .{
            .iSPInitBitset = 101186 + 8782 + 25,
            .vBHCheckpoints = 98150,
            .iBHPathIndexes = 98150 + 463,
            .bBHPathReversed = 98150 + 463 + 133,
            .sBHPath = 98150 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 877, .revision = 1 },
        },
        .offsets = .{
            .iSPInitBitset = 101553 + 8871 + 25,
            .vBHCheckpoints = 98517,
            .iBHPathIndexes = 98517 + 463,
            .bBHPathReversed = 98517 + 463 + 133,
            .sBHPath = 98517 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 944, .revision = 2 },
        },
        .offsets = .{
            .iSPInitBitset = 101652 + 8959 + 25,
            .vBHCheckpoints = 98616,
            .iBHPathIndexes = 98616 + 463,
            .bBHPathReversed = 98616 + 463 + 133,
            .sBHPath = 98616 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 1011, .revision = 1 },
            .{ .build = 1032, .revision = 1 },
        },
        .offsets = .{
            .iSPInitBitset = 101700 + 8975 + 25,
            .vBHCheckpoints = 98664,
            .iBHPathIndexes = 98664 + 463,
            .bBHPathReversed = 98664 + 463 + 133,
            .sBHPath = 98664 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 1103, .revision = 2 },
        },
        .offsets = .{
            .iSPInitBitset = 103236 + 9797 + 25,
            .vBHCheckpoints = 100200,
            .iBHPathIndexes = 100200 + 463,
            .bBHPathReversed = 100200 + 463 + 133,
            .sBHPath = 100200 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 1180, .revision = 2 },
        },
        .offsets = .{
            .iSPInitBitset = 104439 + 9877 + 25,
            .vBHCheckpoints = 101191,
            .iBHPathIndexes = 101191 + 463,
            .bBHPathReversed = 101191 + 463 + 133,
            .sBHPath = 101191 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 1290, .revision = 1 },
        },
        .offsets = .{
            .iSPInitBitset = 104551 + 9986 + 25,
            .vBHCheckpoints = 101303,
            .iBHPathIndexes = 101303 + 463,
            .bBHPathReversed = 101303 + 463 + 133,
            .sBHPath = 101303 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 1365, .revision = 1 },
        },
        .offsets = .{
            .iSPInitBitset = 104555 + 9986 + 25,
            .vBHCheckpoints = 101307,
            .iBHPathIndexes = 101307 + 463,
            .bBHPathReversed = 101307 + 463 + 133,
            .sBHPath = 101307 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 1493, .revision = 0 },
            .{ .build = 1493, .revision = 1 },
        },
        .offsets = .{
            .iSPInitBitset = 105220 + 9987 + 25,
            .vBHCheckpoints = 101972,
            .iBHPathIndexes = 101972 + 463,
            .bBHPathReversed = 101972 + 463 + 133,
            .sBHPath = 101972 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 1604, .revision = 0 },
            .{ .build = 1604, .revision = 1 },
        },
        .offsets = .{
            .iSPInitBitset = 106070 + 9988 + 25,
            .vBHCheckpoints = 102822,
            .iBHPathIndexes = 102822 + 463,
            .bBHPathReversed = 102822 + 463 + 133,
            .sBHPath = 102822 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 1734, .revision = 0 },
            .{ .build = 1737, .revision = 0 },
            .{ .build = 1737, .revision = 6 },
        },
        .offsets = .{
            .iSPInitBitset = 106565 + 10010 + 25,
            .vBHCheckpoints = 103317,
            .iBHPathIndexes = 103317 + 463,
            .bBHPathReversed = 103317 + 463 + 133,
            .sBHPath = 103317 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 1868, .revision = 0 },
            .{ .build = 1868, .revision = 1 },
        },
        .offsets = .{
            .iSPInitBitset = 111560 + 10011 + 25,
            .vBHCheckpoints = 108312,
            .iBHPathIndexes = 108312 + 463,
            .bBHPathReversed = 108312 + 463 + 133,
            .sBHPath = 108312 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 2060, .revision = 0 },
            .{ .build = 2060, .revision = 1 },
        },
        .offsets = .{
            .iSPInitBitset = 111638 + 10011 + 25,
            .vBHCheckpoints = 108390,
            .iBHPathIndexes = 108390 + 463,
            .bBHPathReversed = 108390 + 463 + 133,
            .sBHPath = 108390 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 2189, .revision = 0 },
            .{ .build = 2215, .revision = 0 },
            .{ .build = 2245, .revision = 0 },
        },
        .offsets = .{
            .iSPInitBitset = 111858 + 10012 + 25,
            .vBHCheckpoints = 108610,
            .iBHPathIndexes = 108610 + 463,
            .bBHPathReversed = 108610 + 463 + 133,
            .sBHPath = 108610 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 2372, .revision = 0 },
            .{ .build = 2372, .revision = 2 },
        },
        .offsets = .{
            .iSPInitBitset = 112293 + 10014 + 25,
            .vBHCheckpoints = 109045,
            .iBHPathIndexes = 109045 + 463,
            .bBHPathReversed = 109045 + 463 + 133,
            .sBHPath = 109045 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 2545, .revision = 0 },
        },
        .offsets = .{
            .iSPInitBitset = 112915 + 10016 + 25,
            .vBHCheckpoints = 109667,
            .iBHPathIndexes = 109667 + 463,
            .bBHPathReversed = 109667 + 463 + 133,
            .sBHPath = 109667 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 2612, .revision = 1 },
            .{ .build = 2628, .revision = 2 },
        },
        .offsets = .{
            .iSPInitBitset = 112922 + 10016 + 25,
            .vBHCheckpoints = 109674,
            .iBHPathIndexes = 109674 + 463,
            .bBHPathReversed = 109674 + 463 + 133,
            .sBHPath = 109674 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 2699, .revision = 0 },
            .{ .build = 2699, .revision = 16 },
        },
        .offsets = .{
            .iSPInitBitset = 113386 + 10016 + 25,
            .vBHCheckpoints = 110138,
            .iBHPathIndexes = 110138 + 463,
            .bBHPathReversed = 110138 + 463 + 133,
            .sBHPath = 110138 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 2802, .revision = 0 },
            .{ .build = 2824, .revision = 0 },
            .{ .build = 2845, .revision = 0 },
        },
        .offsets = .{
            .iSPInitBitset = 113648 + 10018 + 25,
            .vBHCheckpoints = 110400,
            .iBHPathIndexes = 110400 + 463,
            .bBHPathReversed = 110400 + 463 + 133,
            .sBHPath = 110400 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 2944, .revision = 0 },
            .{ .build = 3028, .revision = 0 },
        },
        .offsets = .{
            .iSPInitBitset = 113810 + 10019 + 25,
            .vBHCheckpoints = 110561,
            .iBHPathIndexes = 110561 + 463,
            .bBHPathReversed = 110561 + 463 + 133,
            .sBHPath = 110561 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 3095, .revision = 0 },
        },
        .offsets = .{
            .iSPInitBitset = 114370 + 10019 + 25,
            .vBHCheckpoints = 111121,
            .iBHPathIndexes = 111121 + 463,
            .bBHPathReversed = 111121 + 463 + 133,
            .sBHPath = 111121 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 3179, .revision = 0 },
        },
        .offsets = .{
            .iSPInitBitset = 114372 + 10019 + 25,
            .vBHCheckpoints = 111121,
            .iBHPathIndexes = 111121 + 463,
            .bBHPathReversed = 111121 + 463 + 133,
            .sBHPath = 111121 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 3258, .revision = 0 },
            .{ .build = 3274, .revision = 0 },
            .{ .build = 3323, .revision = 0 },
            .{ .build = 3337, .revision = 0 },
            .{ .build = 3351, .revision = 0 },
        },
        .offsets = .{
            .iSPInitBitset = 113969 + 10019 + 25,
            .vBHCheckpoints = 110718,
            .iBHPathIndexes = 110718 + 463,
            .bBHPathReversed = 110718 + 463 + 133,
            .sBHPath = 110718 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 3407, .revision = 0 },
            .{ .build = 3411, .revision = 0 },
            .{ .build = 3442, .revision = 0 },
            .{ .build = 3504, .revision = 0 },
            .{ .build = 3521, .revision = 0 },
        },
        .offsets = .{
            .iSPInitBitset = 114135 + 10020 + 25,
            .vBHCheckpoints = 110884,
            .iBHPathIndexes = 110884 + 463,
            .bBHPathReversed = 110884 + 463 + 133,
            .sBHPath = 110884 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 3570, .revision = 0 },
            .{ .build = 3586, .revision = 0 },
        },
        .offsets = .{
            .iSPInitBitset = 114344 + 10020 + 25,
            .vBHCheckpoints = 111093,
            .iBHPathIndexes = 111093 + 463,
            .bBHPathReversed = 111093 + 463 + 133,
            .sBHPath = 111093 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 3717, .revision = 0 },
            .{ .build = 3725, .revision = 0 },
            .{ .build = 3751, .revision = 0 },
            .{ .build = 3788, .revision = 0 },
        },
        .offsets = .{
            .iSPInitBitset = 114904 + 10023 + 25,
            .vBHCheckpoints = 111653,
            .iBHPathIndexes = 111653 + 463,
            .bBHPathReversed = 111653 + 463 + 133,
            .sBHPath = 111653 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 3889, .revision = 0 },
        },
        .offsets = .{
            .iSPInitBitset = 114963 + 10025 + 25,
            .vBHCheckpoints = 111710,
            .iBHPathIndexes = 111710 + 463,
            .bBHPathReversed = 111710 + 463 + 133,
            .sBHPath = 111710 + 463 + 266,
        },
    },
};

const enhanced = [_]Group{
    // Sources:
    // - Me
    // - https://github.com/kurumimeow/gtav-enhanced-decompiled-scripts
    // - https://github.com/acidlabsdev/gtav-enhanced-scripts
    // - https://github.com/Tessio/v-decompiled-scripts
    // - https://github.com/PlayboyPrime/GTAV-Decompiled-Scripts (enhanced branch)
    // - Scripts of builds up to 1013.29 from the official Steam depot, whose manifests ship GTA5_Enhanced.exe together with the scripts: decompiled player_controller, cross-checked against the static global data in standard_global_init
    .{
        .builds = &.{
            .{ .build = 811, .revision = 5 },
            .{ .build = 811, .revision = 8 },
            .{ .build = 811, .revision = 11 },
            .{ .build = 811, .revision = 14 },
            .{ .build = 811, .revision = 16 },
            .{ .build = 812, .revision = 6 },
            .{ .build = 812, .revision = 8 },
            .{ .build = 813, .revision = 11 },
            .{ .build = 814, .revision = 9 },
        },
        .offsets = .{
            .iSPInitBitset = 114162 + 10020 + 25,
            .vBHCheckpoints = 110911,
            .iBHPathIndexes = 110911 + 463,
            .bBHPathReversed = 110911 + 463 + 133,
            .sBHPath = 110911 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 889, .revision = 15 },
            .{ .build = 889, .revision = 19 },
            .{ .build = 889, .revision = 22 },
        },
        .offsets = .{
            .iSPInitBitset = 114370 + 10020 + 25,
            .vBHCheckpoints = 111119,
            .iBHPathIndexes = 111119 + 463,
            .bBHPathReversed = 111119 + 463 + 133,
            .sBHPath = 111119 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 1013, .revision = 17 },
            .{ .build = 1013, .revision = 20 },
            .{ .build = 1013, .revision = 29 },
            .{ .build = 1013, .revision = 33 },
            .{ .build = 1013, .revision = 34 },
        },
        .offsets = .{
            .iSPInitBitset = 114931 + 10023 + 25,
            .vBHCheckpoints = 111680,
            .iBHPathIndexes = 111680 + 463,
            .bBHPathReversed = 111680 + 463 + 133,
            .sBHPath = 111680 + 463 + 266,
        },
    },
    .{
        .builds = &.{
            .{ .build = 1158, .revision = 13 },
            // No public decompile; checked in game: with the same save, its globals dump matched Legacy 3889's.
            .{ .build = 1158, .revision = 16 },
        },
        .offsets = .{
            .iSPInitBitset = 114990 + 10025 + 25,
            .vBHCheckpoints = 111737,
            .iBHPathIndexes = 111737 + 463,
            .bBHPathReversed = 111737 + 463 + 133,
            .sBHPath = 111737 + 463 + 266,
        },
    },
};

comptime {
    @setEvalBranchQuota(10_000);
    for ([_]struct { Edition, []const Group }{ .{ .legacy, &legacy }, .{ .enhanced, &enhanced } }) |table| {
        const edition, const groups = table;
        // `lookup` returns the first match, so a build listed twice would silently shadow its later entry.
        var builds: []const Build = &.{};
        for (groups) |group| builds = builds ++ group.builds;
        for (builds, 1..) |build, i| {
            for (builds[i..]) |other| {
                if (build.build == other.build and build.revision == other.revision) {
                    @compileError(std.fmt.comptimePrint("{t} offsets list build {d}.{d} twice", .{ edition, build.build, build.revision }));
                }
            }
        }
        for (groups) |group| {
            // This held in every decompiled player_controller from Legacy 757.2, the first build with the Beast Hunt, to Enhanced 1158.13; a build that breaks it changed the global layout.
            const first = group.builds[0];
            if (group.offsets.iBHPathIndexes != group.offsets.vBHCheckpoints + 463) {
                @compileError(std.fmt.comptimePrint("iBHPathIndexes of {t} build {d}.{d} is not vBHCheckpoints + 463", .{ edition, first.build, first.revision }));
            }
            if (group.offsets.bBHPathReversed != group.offsets.iBHPathIndexes + globals.CHECKPOINT_MATRIX_SLOTS) {
                @compileError(std.fmt.comptimePrint("bBHPathReversed of {t} build {d}.{d} is not iBHPathIndexes + {d}", .{ edition, first.build, first.revision, globals.CHECKPOINT_MATRIX_SLOTS }));
            }
            if (group.offsets.sBHPath != group.offsets.bBHPathReversed + globals.CHECKPOINT_MATRIX_SLOTS) {
                @compileError(std.fmt.comptimePrint("sBHPath of {t} build {d}.{d} is not bBHPathReversed + {d}", .{ edition, first.build, first.revision, globals.CHECKPOINT_MATRIX_SLOTS }));
            }
        }
    }
}
