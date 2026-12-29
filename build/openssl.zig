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
        \\if [ "$NAME" != "linux-x86_64" ]; then
        \\    NDK_BIN=$(dirname "$CC")
        \\    NDK_ROOT=$(realpath "$NDK_BIN/../../../../..")
        \\    TOOL_BIN="$WORK/ndk-tools"
        \\    mkdir -p "$TOOL_BIN"
        \\
        \\    case "$NAME" in
        \\        android-aarch64)
        \\            CROSS=aarch64-linux-android
        \\            ;;
        \\        android-arm)
        \\            CROSS=arm-linux-androideabi
        \\            ;;
        \\    esac
        \\
        \\    ln -sf "$CC" "$TOOL_BIN/$CROSS-clang"
        \\    ln -sf "$AR" "$TOOL_BIN/$CROSS-ar"
        \\    ln -sf "$RANLIB" "$TOOL_BIN/$CROSS-ranlib"
        \\
        \\    export ANDROID_NDK_ROOT="$NDK_ROOT"
        \\    export ANDROID_NDK="$NDK_ROOT"
        \\    export PATH="$TOOL_BIN:$NDK_BIN:$PATH"
        \\fi
        \\
        \\case "$NAME" in
        \\    android-aarch64) TARGET=android-arm64 ;;
        \\    android-arm) TARGET=android-arm ;;
        \\    linux-x86_64) TARGET=linux-x86_64-clang ;;
        \\    *) echo "Target não suportado: $NAME"; exit 1 ;;
        \\esac
        \\
        \\echo "===== LIBEVENT OPENSSL CHECK ====="
        \\echo "OPENSSL=$OPENSSL"
        \\ls -ld "$OPENSSL" "$OPENSSL/include" "$OPENSSL/lib/pkgconfig"
        \\ls -l "$OPENSSL/include/openssl/ssl.h"
        \\ls -l "$OPENSSL/lib/pkgconfig/openssl.pc"
        \\if [ "$NAME" = "linux-x86_64" ]; then
        \\    CC="$CC" AR="$AR" RANLIB="$RANLIB" \
        \\    ./Configure "$TARGET" \
        \\        no-shared no-tests no-apps no-ubsan no-asan \
        \\        -fPIC --prefix="$STAGE" --libdir=lib
        \\else
        \\    CC="$CC" AR="$AR" RANLIB="$RANLIB" \
        \\    ./Configure "$TARGET" \
        \\        no-shared no-tests no-apps no-ubsan no-asan \
        \\        -D__ANDROID_API__=26 \
        \\        -fPIC --prefix="$STAGE" --libdir=lib
        \\fi
        \\
        \\make -j4 CC="$CC" AR="$AR" RANLIB="$RANLIB" CFLAGS="-O2 -fPIC"
        \\make install_sw
        \\echo "===== OPENSSL INSTALL CHECK ====="
        \\find "$STAGE" -maxdepth 4 \( -name ssl.h -o -name openssl.pc -o -name libssl.a \) -print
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
