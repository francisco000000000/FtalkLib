const std = @import("std");
const common = @import("common.zig");

pub fn add(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    source: std.Build.LazyPath,
    ndk_root: ?[]const u8,
) common.Artifact {
    const tc = common.toolchain(b, target, ndk_root);
    const arch = target.result.cpu.arch;

    const name = if (tc.android)
        (if (arch == .aarch64) "android-aarch64" else "android-arm")
    else
        "linux-x86_64";

    const stage_path = b.fmt("zig-out/zstd-{s}", .{name});

    const install = b.addInstallDirectory(.{
        .source_dir = b.path(stage_path),
        .install_dir = .prefix,
        .install_subdir = b.fmt("prebuilt/{s}", .{name}),
    });

    const build = b.addSystemCommand(&.{ "sh", "-c" });

    build.addArg(
        \\set -eu
        \\ROOT="$PWD"
        \\SOURCE="$0"
        \\STAGE="$ROOT/$1"
        \\CC="$2"
        \\AR="$3"
        \\NAME="$4"
        \\WORK="$ROOT/zig-out/zstd-build-$NAME"
        \\
        \\rm -rf "$WORK" "$STAGE"
        \\mkdir -p "$WORK" "$STAGE/lib" "$STAGE/include"
        \\cp -a "$SOURCE/." "$WORK/"
        \\
        \\make -C "$WORK/lib" -j4 \
        \\    CC="$CC" AR="$AR" \
        \\    CFLAGS="-O2 -fPIC" libzstd.a
        \\
        \\cp "$WORK/lib/libzstd.a" "$STAGE/lib/"
        \\cp "$WORK/lib/zstd.h" "$STAGE/include/"
        \\cp "$WORK/lib/zdict.h" "$STAGE/include/"
        \\cp "$WORK/lib/zstd_errors.h" "$STAGE/include/"
        \\
        \\test -f "$STAGE/lib/libzstd.a"
        \\test -f "$STAGE/include/zstd.h"
    );

    build.addDirectoryArg(source);
    build.addArg(stage_path);
    build.addArg(tc.cc);
    build.addArg(tc.ar);
    build.addArg(name);

    const step = b.step("zstd", "Build Zstandard static library");
    step.dependOn(&build.step);
    install.step.dependOn(&build.step);

    return .{
        .stage = b.path(stage_path),
        .install = install,
    };
}
