const fp = @import("fp.zig");

// 64 bytes are available at out. Return the number of bytes written.
export fn zig_format(single: u32, raw: u64, out: [*]u8) usize {
    const buf = out[0..64];
    const text = if (single != 0)
        fp.render(buf, @as(f32, @bitCast(@as(u32, @truncate(raw)))), .{})
    else
        fp.render(buf, @as(f64, @bitCast(raw)), .{});
    return (text catch unreachable).len;
}

// All-ones is outside the finite encoding domain and denotes invalid text.
export fn zig_parse(single: u32, ptr: [*]const u8, len: usize) u64 {
    if (single != 0) {
        const f = fp.parse(f32, ptr[0..len]) catch return ~@as(u64, 0);
        return @as(u32, @bitCast(f));
    }
    const f = fp.parse(f64, ptr[0..len]) catch return ~@as(u64, 0);
    return @bitCast(f);
}

export fn port_format(raw: u64, out: [*]u8) usize {
    return @import("zmij.zig").dtoa(@bitCast(raw), out);
}
