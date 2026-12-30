const std = @import("std");
const common = @import("common.zig");

const zstd_include_dirs = &[_][]const u8{
    "lib",
    "lib/common",
    "lib/compress",
    "lib/decompress",
    "lib/dictBuilder",
};

const zstd_sources = &[_][]const u8{
    // lib/common
    "lib/common/debug.c",
    "lib/common/entropy_common.c",
    "lib/common/error_private.c",
    "lib/common/fse_decompress.c",
    "lib/common/pool.c",
    "lib/common/threading.c",
    "lib/common/xxhash.c",
    "lib/common/zstd_common.c",
    // lib/compress
    "lib/compress/fse_compress.c",
    "lib/compress/hist.c",
    "lib/compress/huf_compress.c",
    "lib/compress/zstd_compress.c",
    "lib/compress/zstd_compress_literals.c",
    "lib/compress/zstd_compress_sequences.c",
    "lib/compress/zstd_compress_superblock.c",
    "lib/compress/zstd_double_fast.c",
    "lib/compress/zstd_fast.c",
    "lib/compress/zstd_lazy.c",
    "lib/compress/zstd_ldm.c",
    "lib/compress/zstdmt_compress.c",
    "lib/compress/zstd_opt.c",
    "lib/compress/zstd_preSplit.c",
    // lib/decompress
    "lib/decompress/huf_decompress.c",
    "lib/decompress/zstd_ddict.c",
    "lib/decompress/zstd_decompress_block.c",
    "lib/decompress/zstd_decompress.c",
    // lib/dictBuilder
    "lib/dictBuilder/cover.c",
    "lib/dictBuilder/divsufsort.c",
    "lib/dictBuilder/fastcover.c",
    "lib/dictBuilder/zdict.c",
};

const public_headers = &[_][]const u8{
    "zstd.h",
    "zdict.h",
    "zstd_errors.h",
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

    const stage_subdir = b.fmt("prebuilt/{s}/zstd", .{name});

    const lib = b.addLibrary(.{
        .name = "zstd",
        .linkage = .static,
        .root_module = b.createModule(.{
            .target = target,
            .optimize = .ReleaseFast,
            .link_libc = true,
        }),
    });

    common.setAndroidLibC(b, target, ndk_root, lib);
    const c_flags = &[_][]const u8{
        "-O2",
        "-fPIC",
        "-DZSTD_DISABLE_ASM",
    };

    for (zstd_include_dirs) |inc| {
        lib.root_module.addIncludePath(source.path(b, inc));
    }

    for (zstd_sources) |file| {
        lib.root_module.addCSourceFile(.{
            .file = source.path(b, file),
            .flags = c_flags,
        });
    }

    const install_lib = b.addInstallArtifact(lib, .{
        .dest_dir = .{ .override = .{ .custom = b.fmt("{s}/lib", .{stage_subdir}) } },
    });

    const install_dir = b.addInstallDirectory(.{
        .source_dir = source.path(b, "lib"),
        .install_dir = .prefix,
        .install_subdir = b.fmt("{s}/include", .{stage_subdir}),
        .include_extensions = &.{".h"},
    });
    install_dir.step.dependOn(&install_lib.step);

    for (public_headers) |hdr| {
        const inst_hdr = b.addInstallFile(
            source.path(b, b.fmt("lib/{s}", .{hdr})),
            b.fmt("{s}/include/{s}", .{ stage_subdir, hdr }),
        );
        install_dir.step.dependOn(&inst_hdr.step);
    }

    const step = b.step("zstd", "Build Zstandard static library");
    step.dependOn(&install_dir.step);

    return .{
        .stage = b.path(b.fmt("zig-out/{s}", .{stage_subdir})),
        .install = &install_dir.step,
    };
}
