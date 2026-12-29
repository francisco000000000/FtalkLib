const std = @import("std");
const common = @import("common.zig");

pub fn add(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    source: std.Build.LazyPath,
    ndk_root: ?[]const u8,
) common.Artifact {
    _ = optimize;

    const tc = common.toolchain(b, target, ndk_root);
    const arch = target.result.cpu.arch;

    const name = if (tc.android)
        (if (arch == .aarch64) "android-aarch64" else "android-arm")
    else
        "linux-x86_64";

    const stage_path = b.fmt("zig-out/openssl-{s}", .{name});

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
        \\RANLIB="$4"
        \\NAME="$5"
        \\WORK="$ROOT/zig-out/openssl-build-$NAME"
        \\
        \\rm -rf "$WORK" "$STAGE"
        \\mkdir -p "$WORK" "$STAGE"
        \\cp -a "$SOURCE/." "$WORK/"
        \\cd "$WORK"
        \\
        \\case "$NAME" in
        \\    android-aarch64) TARGET=android-arm64 ;;
        \\    android-arm) TARGET=android-arm ;;
        \\    linux-x86_64) TARGET=linux-x86_64-clang ;;
        \\    *) echo "Target não suportado: $NAME"; exit 1 ;;
        \\esac
        \\
        \\CC="$CC" AR="$AR" RANLIB="$RANLIB" \
        \\./Configure "$TARGET" \
        \\    no-shared no-tests no-apps no-ubsan no-asan \
        \\    -fPIC --prefix="$STAGE" --libdir=lib
        \\
        \\make -j4 CC="$CC" AR="$AR" RANLIB="$RANLIB" CFLAGS="-O2 -fPIC"
        \\make install_sw
        \\
        \\if [ -d "$STAGE/lib64" ] && [ ! -d "$STAGE/lib" ]; then
        \\    mv "$STAGE/lib64" "$STAGE/lib"
        \\fi
        \\
        \\test -f "$STAGE/lib/libssl.a"
        \\test -f "$STAGE/lib/libcrypto.a"
    );

    build.addDirectoryArg(source);
    build.addArg(stage_path);
    build.addArg(tc.cc);
    build.addArg(tc.ar);
    build.addArg(tc.ranlib);
    build.addArg(name);

    const step = b.step("openssl", "Build OpenSSL static libraries");
    step.dependOn(&build.step);
    install.step.dependOn(&build.step);

    return .{
        .stage = b.path(stage_path),
        .install = install,
    };
}
