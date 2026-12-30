const std = @import("std");
const common = @import("common.zig");

const ogg_sources = &[_][]const u8{
    "bitwise.c",
    "framing.c",
};

pub fn add(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    source: std.Build.LazyPath,
    ndk_root: ?[]const u8,
) common.Artifact {
    const tc = common.toolchain(b, target, ndk_root);
    const generated = b.addWriteFiles();
    const config_types = generated.add("include/ogg/config_types.h",
        \\#ifndef __CONFIG_TYPES_H__
        \\#define __CONFIG_TYPES_H__
        \\#include <stdint.h>
        \\typedef int16_t ogg_int16_t;
        \\typedef uint16_t ogg_uint16_t;
        \\typedef int32_t ogg_int32_t;
        \\typedef uint32_t ogg_uint32_t;
        \\typedef int64_t ogg_int64_t;
        \\typedef uint64_t ogg_uint64_t;
        \\#endif
        \\
    );
    const arch = target.result.cpu.arch;

    const name = if (tc.android)
        (if (arch == .aarch64) "android-aarch64" else "android-arm")
    else
        "linux-x86_64";

    const stage_subdir = b.fmt("prebuilt/{s}/ogg", .{name});

    const lib = b.addLibrary(.{
        .name = "ogg",
        .linkage = .static,
        .root_module = b.createModule(.{
            .target = target,
            .optimize = .ReleaseFast,
            .link_libc = true,
        }),
    });
    common.setAndroidLibC(b, target, ndk_root, lib);

    const c_flags = &[_][]const u8{
        "-std=c99",
        "-O2",
        "-fPIC",
    };

    lib.root_module.addIncludePath(source.path(b, "include"));
    lib.root_module.addIncludePath(source.path(b, "src"));
    lib.root_module.addIncludePath(generated.getDirectory().path(b, "include"));

    for (ogg_sources) |file| {
        lib.root_module.addCSourceFile(.{
            .file = source.path(b, b.fmt("src/{s}", .{file})),
            .flags = c_flags,
        });
    }

    const install_lib = b.addInstallArtifact(lib, .{
        .dest_dir = .{
            .override = .{
                .custom = b.fmt("{s}/lib", .{stage_subdir}),
            },
        },
    });

    const install_headers = b.addInstallDirectory(.{
        .source_dir = source.path(b, "include/ogg"),
        .install_dir = .prefix,
        .install_subdir = b.fmt("{s}/include/ogg", .{stage_subdir}),
    });

    install_headers.step.dependOn(&install_lib.step);

    const install_config = b.addInstallFile(
        config_types,
        b.fmt("{s}/include/ogg/config_types.h", .{stage_subdir}),
    );
    install_config.step.dependOn(&install_lib.step);
    install_config.step.dependOn(&install_headers.step);

    const step = b.step("ogg", "Build Ogg static library");
    step.dependOn(&install_config.step);

    return .{
        .stage = b.path(b.fmt("zig-out/{s}", .{stage_subdir})),
        .install = &install_config.step,
        .compile = lib,
    };
}
