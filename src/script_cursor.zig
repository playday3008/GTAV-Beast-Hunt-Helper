const std = @import("std");
const windows = std.os.windows;

const thread_signature = [_]u8{ 0x45, 0x33, 0xF6, 0x8B, 0xE9, 0x85, 0xC9, 0xB8 };
const max_threads = 1024;
const hunt_local = 183 * @sizeOf(u64);

fn read(address: usize, buffer: []u8) bool {
    if (address < 0x10000 or address > 0x7fff_ffff_ffff) return false;
    const bytes = windows.ReadProcessMemory(windows.GetCurrentProcess(), @ptrFromInt(address), buffer) catch return false;
    return bytes.len == buffer.len;
}

pub fn findThreadArray() ?usize {
    const module = @intFromPtr(windows.kernel32.GetModuleHandleW(null) orelse return null);
    var dos: [64]u8 = undefined;
    if (!read(module, &dos) or !std.mem.eql(u8, dos[0..2], "MZ")) return null;
    const pe_offset = std.mem.readInt(u32, dos[60..64], .little);
    if (pe_offset > 0x10000) return null;
    const pe = module + pe_offset;
    var coff: [24]u8 = undefined;
    if (!read(pe, &coff) or !std.mem.eql(u8, coff[0..4], "PE\x00\x00")) return null;
    const section_count = std.mem.readInt(u16, coff[6..8], .little);
    const section_table = pe + coff.len + std.mem.readInt(u16, coff[20..22], .little);
    if (section_count > 96) return null;

    for (0..section_count) |i| {
        var section: [40]u8 = undefined;
        if (!read(section_table + i * section.len, &section)) return null;
        if (!std.mem.eql(u8, section[0..8], ".text\x00\x00\x00")) continue;
        const size = std.mem.readInt(u32, section[8..12], .little);
        const address = module + std.mem.readInt(u32, section[12..16], .little);
        if (size < thread_signature.len + 4 or size > 128 * 1024 * 1024) return null;
        return scanThreads(address, size);
    }
    return null;
}

fn scanThreads(address: usize, size: usize) ?usize {
    const allocator = std.heap.page_allocator;
    const code = allocator.alloc(u8, size) catch return null;
    defer allocator.free(code);
    if (!read(address, code)) return null;
    var offset: usize = 4;
    while (std.mem.indexOfPos(u8, code, offset, &thread_signature)) |match| {
        offset = match + thread_signature.len;
        const displacement = std.mem.readInt(i32, code[match - 4 ..][0..4], .little);
        const array_address = @as(i64, @intCast(address + match - 8)) + displacement;
        if (array_address < 0) continue;
        const candidate: usize = @intCast(array_address);
        if (array(candidate) != null) return candidate;
    }
    return null;
}

const ThreadArray = struct { data: usize, size: u16 };

fn array(address: usize) ?ThreadArray {
    var bytes: [12]u8 = undefined;
    if (!read(address, &bytes)) return null;
    const data = std.mem.readInt(u64, bytes[0..8], .little);
    const size = std.mem.readInt(u16, bytes[8..10], .little);
    const capacity = std.mem.readInt(u16, bytes[10..12], .little);
    if (data < 0x10000 or size == 0 or size > capacity or capacity > max_threads) return null;
    return .{ .data = data, .size = size };
}

pub const Reader = struct {
    threads: ?usize = null,
    thread: ?usize = null,

    pub fn get(self: *Reader, hash: u32) ?u32 {
        if (self.thread) |thread| {
            if (readCursor(thread, hash)) |local| return local;
            self.thread = null;
        }
        const threads = array(self.threads orelse return null) orelse return null;
        var addresses: [max_threads * @sizeOf(u64)]u8 = undefined;
        if (!read(threads.data, addresses[0 .. @as(usize, threads.size) * @sizeOf(u64)])) return null;
        for (0..threads.size) |i| {
            const thread = std.mem.readInt(u64, addresses[i * @sizeOf(u64) ..][0..8], .little);
            const local = readCursor(thread, hash) orelse continue;
            self.thread = thread;
            return local;
        }
        return null;
    }
};

fn readCursor(thread: usize, hash: u32) ?u32 {
    var bytes: [0x124]u8 = undefined;
    if (!read(thread, &bytes)) return null;
    if (std.mem.readInt(u32, bytes[0x08..0x0c], .little) == 0) return null;
    if (std.mem.readInt(u32, bytes[0x0c..0x10], .little) != hash and
        std.mem.readInt(u32, bytes[0x120..0x124], .little) != hash) return null;
    const stack = std.mem.readInt(u64, bytes[0xb0..0xb8], .little);
    // The thread context's stack size does not bound the compiled script's static locals.
    // Validate the exact slot with ReadProcessMemory after identifying the script thread.
    if (stack < 0x10000 or stack > 0x7fff_ffff_ffff - hunt_local or stack % @alignOf(u64) != 0) return null;
    var local: [4]u8 = undefined;
    if (!read(stack + hunt_local, &local)) return null;
    return std.mem.readInt(u32, &local, .little);
}
