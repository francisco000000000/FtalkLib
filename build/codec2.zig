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

    const stage_path = b.fmt("zig-out/codec2-{s}", .{name});

    const install = b.addInstallDirectory(.{
        .source_dir = b.path(stage_path),
        .install_dir = .prefix,
        .install_subdir = b.fmt("prebuilt/{s}", .{name}),
    });

    const build = b.addSystemCommand(&.{ "sh", "-c" });

    build.addArg(
        \\set -eu
        \\
        \\ROOT="$PWD"
        \\SOURCE="$0"
        \\STAGE="$ROOT/$1"
        \\CC="$2"
        \\NAME="$3"
        \\
        \\WORK="$ROOT/zig-out/codec2-build-$NAME"
        \\
        \\rm -rf "$WORK" "$STAGE"
        \\mkdir -p "$WORK" "$STAGE/lib" "$STAGE/include/codec2"
        \\cp -a "$SOURCE/." "$WORK/"
        \\cd "$WORK"
        \\
        \\mkdir -p .ftalk-tools generated obj
        \\
        \\ZIG="$(command -v zig)"
        \\
        \\printf '#!/bin/sh\nexec "%s" cc "$@"\n' "$ZIG" > .ftalk-tools/native-cc
        \\printf '#!/bin/sh\nexec "%s" ar "$@"\n' "$ZIG" > .ftalk-tools/ar
        \\printf '#!/bin/sh\nexec "%s" ranlib "$@"\n' "$ZIG" > .ftalk-tools/ranlib
        \\
        \\if [ "$CC" = "zig cc" ]; then
        \\    printf '#!/bin/sh\nexec "%s" cc "$@"\n' "$ZIG" > .ftalk-tools/cc
        \\    CC="$PWD/.ftalk-tools/cc"
        \\else
        \\    printf '#!/bin/sh\nexec "%s" "$@"\n' "$CC" > .ftalk-tools/cc
        \\    CC="$PWD/.ftalk-tools/cc"
        \\fi
        \\
        \\chmod +x .ftalk-tools/*
        \\
        \\# Native codebook generator.
        \\./.ftalk-tools/native-cc \
        \\    -std=gnu11 -O2 \
        \\    src/generate_codebook.c \
        \\    -lm -o generate_codebook
        \\
        \\# Generate all six codebooks.
        \\./generate_codebook lsp_cb \
        \\    src/codebook/lsp1.txt \
        \\    src/codebook/lsp2.txt \
        \\    src/codebook/lsp3.txt \
        \\    src/codebook/lsp4.txt \
        \\    src/codebook/lsp5.txt \
        \\    src/codebook/lsp6.txt \
        \\    src/codebook/lsp7.txt \
        \\    src/codebook/lsp8.txt \
        \\    src/codebook/lsp9.txt \
        \\    src/codebook/lsp10.txt \
        \\    > generated/codebook.c
        \\
        \\./generate_codebook lsp_cbd \
        \\    src/codebook/dlsp1.txt \
        \\    src/codebook/dlsp2.txt \
        \\    src/codebook/dlsp3.txt \
        \\    src/codebook/dlsp4.txt \
        \\    src/codebook/dlsp5.txt \
        \\    src/codebook/dlsp6.txt \
        \\    src/codebook/dlsp7.txt \
        \\    src/codebook/dlsp8.txt \
        \\    src/codebook/dlsp9.txt \
        \\    src/codebook/dlsp10.txt \
        \\    > generated/codebookd.c
        \\
        \\./generate_codebook lsp_cbjmv \
        \\    src/codebook/lspjmv1.txt \
        \\    src/codebook/lspjmv2.txt \
        \\    src/codebook/lspjmv3.txt \
        \\    > generated/codebookjmv.c
        \\
        \\./generate_codebook ge_cb \
        \\    src/codebook/gecb.txt \
        \\    > generated/codebookge.c
        \\
        \\./generate_codebook newamp1vq_cb \
        \\    src/codebook/train_120_1.txt \
        \\    src/codebook/train_120_2.txt \
        \\    > generated/codebooknewamp1.c
        \\
        \\./generate_codebook newamp1_energy_cb \
        \\    src/codebook/newamp1_energy_q.txt \
        \\    > generated/codebooknewamp1_energy.c
        \\
        \\# Generate Codec2 version header before compilation.
        \\mkdir -p codec2
        \\printf '%s\n' \
        \\    '#ifndef CODEC2_HAVE_VERSION' \
        \\    '#define CODEC2_HAVE_VERSION' \
        \\    '#define CODEC2_VERSION_MAJOR 1' \
        \\    '#define CODEC2_VERSION_MINOR 3' \
        \\    '#define CODEC2_VERSION_PATCH 0' \
        \\    '#define CODEC2_VERSION "1.3.0"' \
        \\    '#endif' \
        \\    > codec2/version.h
        \\
        \\# Compile Codec2.
        \\set -- \
        \\    dump.c lpc.c nlp.c postfilter.c sine.c \
        \\    codec2.c codec2_fft.c cohpsk.c codec2_fifo.c \
        \\    fdmdv.c fm.c fsk.c fmfsk.c kiss_fft.c kiss_fftr.c \
        \\    linreg.c interp.c lsp.c mbest.c newamp1.c \
        \\    ofdm.c ofdm_mode.c phase.c quantise.c pack.c \
        \\    golay23.c freedv_api.c freedv_1600.c freedv_700.c \
        \\    freedv_2020.c freedv_fsk.c freedv_vhf_framing.c \
        \\    freedv_data_channel.c varicode.c modem_stats.c \
        \\    mpdecode_core.c phi0.c gp_interleaver.c interldpc.c \
        \\    filter.c HRA_112_112.c HRA_56_56.c HRAb_396_504.c \
        \\    H_256_768_22.c H_256_512_4.c HRAa_1536_512.c \
        \\    H_128_256_5.c H_2064_516_sparse.c H_4096_8192_3d.c \
        \\    H_16200_9720.c H_1024_2048_4f.c H_212_158.c \
        \\    ldpc_codes.c lpcnet_freq.c reliable_text.c
        \\
        \\for file do
        \\    "$CC" -std=gnu11 -O2 -fPIC \
        \\        -DGIT_HASH='"zig-build"' \
        \\        -I"$WORK/src" \
        \\        -I"$WORK" \
        \\        -c "$WORK/src/$file" \
        \\        -o "$WORK/obj/$file.o"
        \\done
        \\
        \\for file in \
        \\    codebook.c \
        \\    codebookd.c \
        \\    codebookjmv.c \
        \\    codebookge.c \
        \\    codebooknewamp1.c \
        \\    codebooknewamp1_energy.c
        \\do
        \\    "$CC" -std=gnu11 -O2 -fPIC \
        \\        -I"$WORK/src" \
        \\        -I"$WORK" \
        \\        -c "$WORK/generated/$file" \
        \\        -o "$WORK/obj/$file.o"
        \\done
        \\
        \\# Create the static library.
        \\./.ftalk-tools/ar rcs "$STAGE/lib/libcodec2.a" "$WORK"/obj/*.o
        \\./.ftalk-tools/ranlib "$STAGE/lib/libcodec2.a"
        \\
        \\# Install public headers.
        \\for file in \
        \\    codec2.h \
        \\    codec2_fdmdv.h \
        \\    codec2_cohpsk.h \
        \\    codec2_fm.h \
        \\    codec2_ofdm.h \
        \\    fsk.h \
        \\    codec2_fifo.h \
        \\    comp.h \
        \\    modem_stats.h \
        \\    freedv_api.h \
        \\    reliable_text.h \
        \\    codec2_math.h
        \\do
        \\    cp "$WORK/src/$file" "$STAGE/include/codec2/$file"
        \\done
        \\
        \\# Codec2 version header.
        \\printf '%s\n' \
        \\    '#ifndef CODEC2_HAVE_VERSION' \
        \\    '#define CODEC2_HAVE_VERSION' \
        \\    '#define CODEC2_VERSION_MAJOR 1' \
        \\    '#define CODEC2_VERSION_MINOR 3' \
        \\    '#define CODEC2_VERSION_PATCH 0' \
        \\    '#define CODEC2_VERSION "1.3.0"' \
        \\    '#endif' \
        \\    > "$STAGE/include/codec2/version.h"
        \\
        \\test -s "$STAGE/lib/libcodec2.a"
        \\test -s "$STAGE/include/codec2/codec2.h"
        \\test -s "$STAGE/include/codec2/version.h"
    );

    build.addDirectoryArg(source);
    build.addArg(stage_path);
    build.addArg(tc.cc);
    build.addArg(name);

    const step = b.step("codec2", "Build Codec2 static library");
    step.dependOn(&build.step);
    install.step.dependOn(&build.step);

    return .{
        .stage = b.path(stage_path),
        .install = install,
    };
}
