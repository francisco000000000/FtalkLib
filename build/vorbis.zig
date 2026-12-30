const std = @import("std");
const common = @import("common.zig");

const vorbis_sources = &[_][]const u8{
    "mdct.c",
    "smallft.c",
    "block.c",
    "envelope.c",
    "window.c",
    "lsp.c",
    "lpc.c",
    "analysis.c",
    "synthesis.c",
    "psy.c",
    "info.c",
    "floor1.c",
    "floor0.c",
    "res0.c",
    "mapping0.c",
    "registry.c",
    "codebook.c",
    "sharedbook.c",
    "lookup.c",
    "bitrate.c",
};

const vorbisenc_sources = &[_][]const u8{
    "vorbisenc.c",
};

const vorbisfile_sources = &[_][]const u8{
    "vorbisfile.c",
};

pub fn add(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    source: std.Build.LazyPath,
    ogg: common.Artifact,
    ndk_root: ?[]const u8,
) common.Artifact {
    const tc = common.toolchain(b, target, ndk_root);
    const arch = target.result.cpu.arch;

    const name = if (tc.android)
        (if (arch == .aarch64) "android-aarch64" else "android-arm")
    else
        "linux-x86_64";

    const stage_subdir = b.fmt("prebuilt/{s}/vorbis", .{name});

    const ogg_compile = ogg.compile orelse
        @panic("O artefato Ogg não disponibilizou sua biblioteca");

    const c_flags = &[_][]const u8{
        "-std=c99",
        "-O2",
        "-fPIC",
        "-DHAVE_ALLOCA_H",
    };

    const vorbis = b.addLibrary(.{
        .name = "vorbis",
        .linkage = .static,
        .root_module = b.createModule(.{
            .target = target,
            .optimize = .ReleaseFast,
            .link_libc = true,
        }),
    });

    common.setAndroidLibC(b, target, ndk_root, vorbis);
    vorbis.root_module.addIncludePath(source.path(b, "include"));
    vorbis.root_module.addIncludePath(source.path(b, "lib"));
    vorbis.root_module.addIncludePath(ogg.stage.path(b, "include"));
    vorbis.root_module.linkLibrary(ogg_compile);
    vorbis.root_module.linkSystemLibrary("m", .{});

    for (vorbis_sources) |file| {
        vorbis.root_module.addCSourceFile(.{
            .file = source.path(b, b.fmt("lib/{s}", .{file})),
            .flags = c_flags,
        });
    }

    const vorbisenc = b.addLibrary(.{
        .name = "vorbisenc",
        .linkage = .static,
        .root_module = b.createModule(.{
            .target = target,
            .optimize = .ReleaseFast,
            .link_libc = true,
        }),
    });
    common.setAndroidLibC(b, target, ndk_root, vorbisenc);

    vorbisenc.root_module.addIncludePath(source.path(b, "include"));
    vorbisenc.root_module.addIncludePath(source.path(b, "lib"));
    vorbisenc.root_module.addIncludePath(ogg.stage.path(b, "include"));
    vorbisenc.root_module.linkLibrary(vorbis);
    vorbisenc.root_module.linkLibrary(ogg_compile);

    for (vorbisenc_sources) |file| {
        vorbisenc.root_module.addCSourceFile(.{
            .file = source.path(b, b.fmt("lib/{s}", .{file})),
            .flags = c_flags,
        });
    }

    const vorbisfile = b.addLibrary(.{
        .name = "vorbisfile",
        .linkage = .static,
        .root_module = b.createModule(.{
            .target = target,
            .optimize = .ReleaseFast,
            .link_libc = true,
        }),
    });
    common.setAndroidLibC(b, target, ndk_root, vorbisfile);

    vorbisfile.root_module.addIncludePath(source.path(b, "include"));
    vorbisfile.root_module.linkLibrary(vorbis);
    vorbisfile.root_module.addIncludePath(ogg.stage.path(b, "include"));
    vorbisfile.root_module.linkLibrary(ogg_compile);

    for (vorbisfile_sources) |file| {
        vorbisfile.root_module.addCSourceFile(.{
            .file = source.path(b, b.fmt("lib/{s}", .{file})),
            .flags = c_flags,
        });
    }

    const install_vorbis = b.addInstallArtifact(vorbis, .{
        .dest_dir = .{
            .override = .{
                .custom = b.fmt("{s}/lib", .{stage_subdir}),
            },
        },
    });

    const install_vorbisenc = b.addInstallArtifact(vorbisenc, .{
        .dest_dir = .{
            .override = .{
                .custom = b.fmt("{s}/lib", .{stage_subdir}),
            },
        },
    });

    const install_vorbisfile = b.addInstallArtifact(vorbisfile, .{
        .dest_dir = .{
            .override = .{
                .custom = b.fmt("{s}/lib", .{stage_subdir}),
            },
        },
    });

    const install_headers = b.addInstallDirectory(.{
        .source_dir = source.path(b, "include/vorbis"),
        .install_dir = .prefix,
        .install_subdir = b.fmt("{s}/include/vorbis", .{stage_subdir}),
    });

    install_headers.step.dependOn(&install_vorbis.step);
    install_headers.step.dependOn(&install_vorbisenc.step);
    install_headers.step.dependOn(&install_vorbisfile.step);

    const step = b.step("vorbis", "Build Vorbis static libraries");
    step.dependOn(&install_headers.step);

    return .{
        .stage = b.path(b.fmt("zig-out/{s}", .{stage_subdir})),
        .install = &install_headers.step,
        .compile = vorbis,
    };
}
