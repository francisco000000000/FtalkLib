const std = @import("std");

pub const Artifact = struct {
    stage: std.Build.LazyPath,
    install: *std.Build.Step,
    compile: ?*std.Build.Step.Compile = null,
};

pub fn expandRange(b: *std.Build, pattern: []const u8) []const []const u8 {
    const open = std.mem.indexOf(u8, pattern, "{") orelse {
        const single = b.allocator.alloc([]const u8, 1) catch @panic("OOM");
        single[0] = pattern;
        return single;
    };
    const dots_rel = std.mem.indexOf(u8, pattern[open + 1 ..], "..") orelse
        @panic("Esperado '..' dentro de {}");
    const dots = open + 1 + dots_rel;
    const close_rel = std.mem.indexOf(u8, pattern[dots + 2 ..], "}") orelse
        @panic("Esperado '}' no intervalo");
    const close = dots + 2 + close_rel;

    const prefix = pattern[0..open];
    const start_str = pattern[open + 1 .. dots];
    const end_str = pattern[dots + 2 .. close];
    const suffix = pattern[close + 1 ..];

    const start = std.fmt.parseInt(usize, start_str, 10) catch @panic("Numero inicial invalido");
    const end = std.fmt.parseInt(usize, end_str, 10) catch @panic("Numero final invalido");
    if (end < start) @panic("Intervalo invalido: fim menor que inicio");

    const pad_len = if (start_str.len > 1 and start_str[0] == '0') start_str.len else 0;
    const count = end - start + 1;

    var result = b.allocator.alloc([]const u8, count) catch @panic("OOM");
    var i: usize = 0;
    var current: usize = start;

    while (current <= end) : (current += 1) {
        var num_buf: [32]u8 = undefined;
        const num_slice = std.fmt.bufPrint(&num_buf, "{d}", .{current}) catch unreachable;

        if (pad_len > num_slice.len) {
            const zeros = pad_len - num_slice.len;
            var padded: [32]u8 = undefined;
            @memset(padded[0..zeros], '0');
            @memcpy(padded[zeros .. zeros + num_slice.len], num_slice);
            result[i] = b.fmt("{s}{s}{s}", .{ prefix, padded[0..pad_len], suffix });
        } else {
            result[i] = b.fmt("{s}{s}{s}", .{ prefix, num_slice, suffix });
        }
        i += 1;
    }

    return result;
}

pub const Toolchain = struct {
    cc: []const u8,
    cxx: []const u8,
    ar: []const u8,
    ranlib: []const u8,
    host: []const u8,
    android: bool,
};

pub fn toolchain(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    ndk_root: ?[]const u8,
) Toolchain {
    const arch = target.result.cpu.arch;
    const abi = target.result.abi;

    if (abi == .android or abi == .androideabi) {
        const ndk = ndk_root orelse
            "/opt/android-sdk/ndk/28.0.13004108";

        const bin = b.fmt(
            "{s}/toolchains/llvm/prebuilt/linux-x86_64/bin",
            .{ndk},
        );

        if (arch == .aarch64) {
            return .{
                .cc = b.fmt("{s}/aarch64-linux-android26-clang", .{bin}),
                .cxx = b.fmt("{s}/aarch64-linux-android26-clang++", .{bin}),
                .ar = b.fmt("{s}/llvm-ar", .{bin}),
                .ranlib = b.fmt("{s}/llvm-ranlib", .{bin}),
                .host = "aarch64-linux-android",
                .android = true,
            };
        }

        if (arch == .arm) {
            return .{
                .cc = b.fmt("{s}/armv7a-linux-androideabi26-clang", .{bin}),
                .cxx = b.fmt("{s}/armv7a-linux-androideabi26-clang++", .{bin}),
                .ar = b.fmt("{s}/llvm-ar", .{bin}),
                .ranlib = b.fmt("{s}/llvm-ranlib", .{bin}),
                .host = "arm-linux-androideabi",
                .android = true,
            };
        }
    }

    if (target.result.os.tag == .linux and arch == .x86_64) {
        return .{
            .cc = "zig cc",
            .cxx = "zig c++",
            .ar = "zig ar",
            .ranlib = "zig ranlib",
            .host = "x86_64-linux-gnu",
            .android = false,
        };
    }

    @panic("Target não suportado pelo FtalkLib");
}
