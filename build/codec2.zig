const std = @import("std");
const common = @import("common.zig");

const codec2_sources = &[_][]const u8{
    "dump.c",                "lpc.c",            "nlp.c",            "postfilter.c",
    "sine.c",                "codec2.c",         "codec2_fft.c",     "cohpsk.c",
    "codec2_fifo.c",         "fdmdv.c",          "fm.c",             "fsk.c",
    "fmfsk.c",               "kiss_fft.c",       "kiss_fftr.c",      "linreg.c",
    "interp.c",              "lsp.c",            "mbest.c",          "newamp1.c",
    "ofdm.c",                "ofdm_mode.c",      "phase.c",          "quantise.c",
    "pack.c",                "golay23.c",        "freedv_api.c",     "freedv_1600.c",
    "freedv_700.c",          "freedv_2020.c",    "freedv_fsk.c",     "freedv_vhf_framing.c",
    "freedv_data_channel.c", "varicode.c",       "modem_stats.c",    "mpdecode_core.c",
    "phi0.c",                "gp_interleaver.c", "interldpc.c",      "filter.c",
    "HRA_112_112.c",         "HRA_56_56.c",      "HRAb_396_504.c",   "H_256_768_22.c",
    "H_256_512_4.c",         "HRAa_1536_512.c",  "H_128_256_5.c",    "H_2064_516_sparse.c",
    "H_4096_8192_3d.c",      "H_16200_9720.c",   "H_1024_2048_4f.c", "H_212_158.c",
    "ldpc_codes.c",          "lpcnet_freq.c",    "reliable_text.c",
};

const public_headers = &[_][]const u8{
    "codec2.h",      "codec2_fdmdv.h", "codec2_cohpsk.h", "codec2_fm.h",
    "codec2_ofdm.h", "fsk.h",          "codec2_fifo.h",   "comp.h",
    "modem_stats.h", "freedv_api.h",   "reliable_text.h", "codec2_math.h",
};

const version_h_content =
    \\#ifndef CODEC2_HAVE_VERSION
    \\#define CODEC2_HAVE_VERSION
    \\#define CODEC2_VERSION_MAJOR 1
    \\#define CODEC2_VERSION_MINOR 3
    \\#define CODEC2_VERSION_PATCH 0
    \\#define CODEC2_VERSION "1.3.0"
    \\#endif
    \\
;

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

    const stage_subdir = b.fmt("prebuilt/{s}/codec2", .{name});

    const gen_cb_exe = b.addExecutable(.{
        .name = "generate_codebook",
        .root_module = b.createModule(.{
            .target = b.graph.host,
            .optimize = .ReleaseFast,
            .link_libc = true,
        }),
    });
    gen_cb_exe.root_module.addCSourceFile(.{
        .file = source.path(b, "src/generate_codebook.c"),
        .flags = &.{ "-std=gnu11", "-O2" },
    });

    const gen_files = b.addWriteFiles();
    const ver_header = gen_files.add("codec2/version.h", version_h_content);

    const cb_specs = [_]struct {
        cb_name: []const u8,
        out_name: []const u8,
        inputs: []const []const u8,
    }{
        .{
            .cb_name = "lsp_cb",
            .out_name = "codebook.c",
            .inputs = common.expandRange(b, "src/codebook/lsp{1..10}.txt"),
        },
        .{
            .cb_name = "lsp_cbd",
            .out_name = "codebookd.c",
            .inputs = common.expandRange(b, "src/codebook/dlsp{1..10}.txt"),
        },
        .{
            .cb_name = "lsp_cbjmv",
            .out_name = "codebookjmv.c",
            .inputs = common.expandRange(b, "src/codebook/lspjmv{1..3}.txt"),
        },
        .{
            .cb_name = "ge_cb",
            .out_name = "codebookge.c",
            .inputs = common.expandRange(b, "src/codebook/gecb.txt"),
        },
        .{
            .cb_name = "newamp1vq_cb",
            .out_name = "codebooknewamp1.c",
            .inputs = &.{
                "src/codebook/train_120_1.txt",
                "src/codebook/train_120_2.txt",
            },
        },
        .{
            .cb_name = "newamp1_energy_cb",
            .out_name = "codebooknewamp1_energy.c",
            .inputs = common.expandRange(b, "src/codebook/newamp1_energy_q.txt"),
        },
    };

    var generated_c_files: [cb_specs.len]std.Build.LazyPath = undefined;

    for (cb_specs, 0..) |spec, i| {
        const run = b.addRunArtifact(gen_cb_exe);
        run.addArg(spec.cb_name);
        for (spec.inputs) |inp| {
            run.addFileArg(source.path(b, inp));
        }
        generated_c_files[i] = run.captureStdOut(.{});
    }

    const lib = b.addLibrary(.{
        .name = "codec2",
        .linkage = .static,
        .root_module = b.createModule(.{
            .target = target,
            .optimize = .ReleaseFast,
            .link_libc = true,
        }),
    });

    common.setAndroidLibC(b, target, ndk_root, lib);
    const c_flags = &[_][]const u8{
        "-std=gnu11",
        "-O2",
        "-fPIC",
        "-DGIT_HASH=\"zig-build\"",
    };

    lib.root_module.addIncludePath(source.path(b, "src"));
    lib.root_module.addIncludePath(source);
    lib.root_module.addIncludePath(gen_files.getDirectory());

    for (codec2_sources) |file| {
        lib.root_module.addCSourceFile(.{
            .file = source.path(b, b.fmt("src/{s}", .{file})),
            .flags = c_flags,
        });
    }

    for (cb_specs, 0..) |spec, i| {
        const copied_cb = gen_files.addCopyFile(generated_c_files[i], spec.out_name);
        lib.root_module.addCSourceFile(.{
            .file = copied_cb,
            .flags = &.{ "-std=gnu11", "-O2", "-fPIC" },
        });
    }
    const install_ver = b.addInstallFile(
        ver_header,
        b.fmt("{s}/include/codec2/version.h", .{stage_subdir}),
    );

    const install_lib = b.addInstallArtifact(lib, .{
        .dest_dir = .{ .override = .{ .custom = b.fmt("{s}/lib", .{stage_subdir}) } },
    });

    const install_dir = b.addInstallDirectory(.{
        .source_dir = gen_files.getDirectory(),
        .install_dir = .prefix,
        .install_subdir = stage_subdir,
    });
    install_dir.step.dependOn(&install_lib.step);
    install_dir.step.dependOn(&install_ver.step);
    for (public_headers) |hdr| {
        const inst_hdr = b.addInstallFile(
            source.path(b, b.fmt("src/{s}", .{hdr})),
            b.fmt("{s}/include/codec2/{s}", .{ stage_subdir, hdr }),
        );
        install_dir.step.dependOn(&inst_hdr.step);
    }

    const step = b.step("codec2", "Build Codec2 static library");
    step.dependOn(&install_dir.step);

    return .{
        .stage = b.path(b.fmt("zig-out/{s}", .{stage_subdir})),
        .install = &install_dir.step,
    };
}
