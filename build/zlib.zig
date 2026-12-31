const std = @import("std");
const common = @import("common.zig");

pub fn add(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    source: std.Build.LazyPath,
    ndk_root: ?[]const u8,
    logger: *std.Build.Step.Compile,
) common.Artifact {
    const tc = common.toolchain(b, target, ndk_root);
    const arch = target.result.cpu.arch;

    const name = if (tc.android)
        (if (arch == .aarch64) "android-aarch64" else "android-arm")
    else
        "linux-x86_64";

    const stage_path = b.fmt("zig-out/zlib-{s}", .{name});

    const install = b.addInstallDirectory(.{
        .source_dir = b.path(stage_path),
        .install_dir = .prefix,
        .install_subdir = b.fmt("prebuilt/{s}/zlib", .{name}),
    });

    const build = common.addLoggedCommand(b, logger, "zlib", b.fmt("logs/{s}/zlib.log", .{name}), "sh");
    build.addArg("-c");

    build.addArg(
        \\set -eu
        \\ROOT="$PWD"
        \\SOURCE="$0"
        \\STAGE="$ROOT/$1"
        \\CC="$2"
        \\AR="$3"
        \\RANLIB="$4"
        \\NAME="$5"
        \\WORK="$ROOT/zig-out/zlib-build-$NAME"
        \\
        \\rm -rf "$WORK" "$STAGE"
        \\mkdir -p "$WORK" "$STAGE"
        \\cp -a "$SOURCE/." "$WORK/"
        \\cd "$WORK"
        \\
        \\CC="$CC" AR="$AR" RANLIB="$RANLIB" \
        \\CFLAGS="-O2 -fPIC" \
        \\./configure --static --prefix="$STAGE"
        \\
        \\make -j4
        \\make install
        \\
        \\test -f "$STAGE/lib/libz.a"
        \\test -f "$STAGE/include/zlib.h"
    );

    build.addDirectoryArg(source);
    build.addArg(stage_path);
    build.addArg(tc.cc);
    build.addArg(tc.ar);
    build.addArg(tc.ranlib);
    build.addArg(name);

    const step = b.step("zlib", "Build zlib static library");
    step.dependOn(&build.step);
    install.step.dependOn(&build.step);

    return .{
        .stage = b.path(stage_path),
        .install = &install.step,
    };
}
