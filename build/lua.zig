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

    const stage_path = b.fmt("zig-out/lua-{s}", .{name});

    const install = b.addInstallDirectory(.{
        .source_dir = b.path(stage_path),
        .install_dir = .prefix,
        .install_subdir = b.fmt("prebuilt/{s}/lua", .{name}),
    });

    const build = b.addSystemCommand(&.{ "sh", "-c" });
    build.addArg(
        \\set -eu
        \\ROOT="$PWD"
        \\SOURCE="$0"
        \\STAGE="$ROOT/$1"
        \\CC="$2"
        \\AR="$3"
        \\RANLIB="$4"
        \\NAME="$5"
        \\WORK="$ROOT/zig-out/lua-build-$NAME"
        \\
        \\rm -rf "$WORK" "$STAGE"
        \\mkdir -p "$WORK" "$STAGE/include" "$STAGE/lib"
        \\cp -a "$SOURCE/." "$WORK/"
        \\
        \\make -C "$WORK/src" generic CC="$CC" AR="$AR rcu" RANLIB="$RANLIB" MYCFLAGS="-fPIC"
        \\
        \\cp "$WORK/src/liblua.a" "$STAGE/lib/"
        \\cp "$WORK/src/lua.h" "$WORK/src/luaconf.h" "$WORK/src/lualib.h" "$WORK/src/lauxlib.h" "$STAGE/include/"
        \\
        \\test -f "$STAGE/lib/liblua.a"
        \\test -f "$STAGE/include/lua.h"
    );
    build.addDirectoryArg(source);
    build.addArg(stage_path);
    build.addArg(tc.cc);
    build.addArg(tc.ar);
    build.addArg(tc.ranlib);
    build.addArg(name);

    const step = b.step("lua", "Build Lua static library");
    step.dependOn(&build.step);
    install.step.dependOn(&build.step);

    return .{
        .stage = b.path(stage_path),
        .install = install,
    };
}
