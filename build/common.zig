const std = @import("std");

pub const Artifact = struct {
    stage: std.Build.LazyPath,
    install: *std.Build.Step.InstallDir,
};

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
