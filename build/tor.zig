const std = @import("std");
const common = @import("common.zig");

pub fn add(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    source: std.Build.LazyPath,
    openssl: common.Artifact,
    zlib: common.Artifact,
    xz: common.Artifact,
    zstd: common.Artifact,
    libevent: common.Artifact,
    ndk_root: ?[]const u8,
    logger: *std.Build.Step.Compile,
) common.Artifact {
    const tc = common.toolchain(b, target, ndk_root);
    const arch = target.result.cpu.arch;

    const name: []const u8 = if (tc.android)
        (if (arch == .aarch64) "android-aarch64" else "android-arm")
    else
        "linux-x86_64";

    const work_path = b.fmt("zig-out/tor-build-{s}", .{name});
    const stage_path = b.fmt("zig-out/tor-{s}", .{name});

    const copy = b.addSystemCommand(&.{
        "sh",
        "-c",
        "set -eu; " ++
            "mkdir -p \"$2\"; " ++
            "cp -a \"$1\"/. \"$2\"",
        "sh",
    });
    copy.addDirectoryArg(source);
    copy.addArg(work_path);

    const tools_script =
        \\set -eu
        \\mkdir -p .ftalk-tools
        \\printf '#!/bin/sh\nexec zig ar "$@"\n' > .ftalk-tools/ar
        \\printf '#!/bin/sh\nexec zig ranlib "$@"\n' > .ftalk-tools/ranlib
        \\chmod +x .ftalk-tools/ar .ftalk-tools/ranlib
    ;

    const tools = b.addSystemCommand(&.{ "sh", "-c", tools_script });
    tools.setCwd(.{ .cwd_relative = work_path });
    tools.step.dependOn(&copy.step);

    const autogen = common.addLoggedCommand(
        b,
        logger,
        "Tor autogen",
        b.fmt("logs/{s}/tor-autogen.log", .{name}),
        "sh",
    );
    autogen.addArg("-c");
    autogen.addArg("exec ./autogen.sh");
    autogen.setCwd(.{ .cwd_relative = work_path });
    autogen.step.dependOn(&tools.step);
    autogen.setEnvironmentVariable("CC", tc.cc);
    autogen.setEnvironmentVariable("CXX", tc.cxx);

    const configure = common.addLoggedCommand(
        b,
        logger,
        "Tor configure",
        b.fmt("logs/{s}/tor-configure.log", .{name}),
        "sh",
    );

    configure.setEnvironmentVariable(
        "TOR_PREFIX",
        b.fmt("../tor-{s}", .{name}),
    );
    configure.setEnvironmentVariable("CC", tc.cc);
    configure.addArg("-c");
    configure.addArg(
        "set -eu; " ++
            "export AR=\"$PWD/.ftalk-tools/ar\"; " ++
            "openssl=\"$1\"; " ++
            "libevent=\"$2\"; " ++
            "zlib=\"$3\"; " ++
            "xz=\"$4\"; " ++
            "zstd=\"$5\"; " ++
            "shift 5; " ++
            "prefix=\"$PWD/$TOR_PREFIX\"; " ++
            "export CPPFLAGS=\"-O2 -fPIC " ++
            "-I$openssl/include " ++
            "-I$libevent/include " ++
            "-I$zlib/include " ++
            "-I$xz/include " ++
            "-I$zstd/include\"; " ++
            "export LDFLAGS=\"" ++
            "-L$libevent/lib " ++
            "-L$openssl/lib " ++
            "-L$zlib/lib " ++
            "-L$xz/lib " ++
            "-L$zstd/lib\"; " ++
            "export PKG_CONFIG_PATH=\"" ++
            "$libevent/lib/pkgconfig:" ++
            "$openssl/lib/pkgconfig:" ++
            "$zlib/lib/pkgconfig:" ++
            "$xz/lib/pkgconfig:" ++
            "$zstd/lib/pkgconfig\"; " ++
            "export PKG_CONFIG_LIBDIR=\"$PKG_CONFIG_PATH\"; " ++
            "export LZMA_CFLAGS=\"-I$xz/include\"; " ++
            "export LZMA_LIBS=\"-L$xz/lib -llzma\"; " ++
            "export ZSTD_CFLAGS=\"-I$zstd/include\"; " ++
            "export ZSTD_LIBS=\"-L$zstd/lib -lzstd\"; " ++
            "exec ./configure \"$@\" \"--prefix=$prefix\"",
    );
    configure.addArg("sh");

    configure.setCwd(.{ .cwd_relative = work_path });

    configure.addDirectoryArg2(
        openssl.stage,
        .{ .make_absolute = true },
    );
    configure.addDirectoryArg2(
        libevent.stage,
        .{ .make_absolute = true },
    );
    configure.addDirectoryArg2(
        zlib.stage,
        .{ .make_absolute = true },
    );
    configure.addDirectoryArg2(
        xz.stage,
        .{ .make_absolute = true },
    );
    configure.addDirectoryArg2(
        zstd.stage,
        .{ .make_absolute = true },
    );

    configure.addArg(b.fmt("--host={s}", .{tc.host}));
    configure.addArg("--enable-gpl");
    configure.addArg("--enable-pic");
    configure.addArg("--enable-static-openssl");
    configure.addArg("--enable-static-libevent");
    configure.addArg("--enable-static-zlib");
    configure.addArg("--enable-lzma");
    configure.addArg("--enable-zstd");
    configure.addArg("--disable-asciidoc");
    configure.addArg("--disable-tool-name-check");

    configure.addDirectoryArg2(
        openssl.stage,
        .{
            .prefix = "--with-openssl-dir=",
            .make_absolute = true,
        },
    );
    configure.addDirectoryArg2(
        libevent.stage,
        .{
            .prefix = "--with-libevent-dir=",
            .make_absolute = true,
        },
    );
    configure.addDirectoryArg2(
        zlib.stage,
        .{
            .prefix = "--with-zlib-dir=",
            .make_absolute = true,
        },
    );

    if (tc.android) {
        configure.addArg("--enable-android");
        configure.addArg("--disable-systemd");
    }

    configure.setEnvironmentVariable("CC", tc.cc);
    configure.setEnvironmentVariable("CXX", tc.cxx);
    configure.setEnvironmentVariable(
        "CFLAGS",
        "-O2 -fPIC -U_FORTIFY_SOURCE -UNDEBUG",
    );

    configure.step.dependOn(&autogen.step);
    configure.step.dependOn(openssl.install);
    configure.step.dependOn(zlib.install);
    configure.step.dependOn(xz.install);
    configure.step.dependOn(zstd.install);
    configure.step.dependOn(libevent.install);

    const make = common.addLoggedCommand(b, logger, "Tor make", b.fmt("logs/{s}/tor-make.log", .{name}), "sh");
    make.addArg("-c");
    make.addArg(
        "set -eu; " ++
            "export AR=\"$PWD/.ftalk-tools/ar\"; " ++
            "export RANLIB=\"$PWD/.ftalk-tools/ranlib\"; " ++
            "exec make -j4 libtor.a",
    );
    make.setCwd(.{ .cwd_relative = work_path });
    make.step.dependOn(&configure.step);
    make.setEnvironmentVariable("CC", tc.cc);

    const stage_script =
        \\set -eu
        \\rm -rf "$1"
        \\mkdir -p "$1/lib" "$1/include"
        \\cp "$0/libtor.a" "$1/lib/"
        \\cp "$0/src/feature/api/tor_api.h" "$1/include/"
    ;

    const stage_files = common.addLoggedCommand(
        b,
        logger,
        "Tor stage",
        b.fmt("logs/{s}/tor-stage.log", .{name}),
        "sh",
    );
    stage_files.addArg("-c");
    stage_files.addArg(stage_script);
    stage_files.addDirectoryArg(.{ .cwd_relative = work_path });
    stage_files.addArg(stage_path);
    stage_files.step.dependOn(&make.step);

    const install = b.addInstallDirectory(.{
        .source_dir = b.path(stage_path),
        .install_dir = .prefix,
        .install_subdir = b.fmt("prebuilt/{s}/tor", .{name}),
    });
    install.step.dependOn(&stage_files.step);

    const step = b.step("tor", "Build Tor static library");
    step.dependOn(&install.step);

    return .{
        .stage = b.path(stage_path),
        .install = &install.step,
    };
}
