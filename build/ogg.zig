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

    const c_flags = &[_][]const u8{
        "-std=c99",
        "-O2",
        "-fPIC",
    };

    lib.root_module.addIncludePath(source.path(b, "include"));
    lib.root_module.addIncludePath(source.path(b, "src"));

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

    const step = b.step("ogg", "Build Ogg static library");
    step.dependOn(&install_headers.step);

    return .{
        .stage = b.path(b.fmt("zig-out/{s}", .{stage_subdir})),
        .install = &install_headers.step,
        .compile = lib,
    };
}
