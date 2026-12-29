const std = @import("std");

const common = @import("build/common.zig");
const openssl = @import("build/openssl.zig");
const zlib = @import("build/zlib.zig");
const xz = @import("build/xz.zig");
const zstd = @import("build/zstd.zig");
const libevent = @import("build/libevent.zig");
const tor = @import("build/tor.zig");
const codec2 = @import("build/codec2.zig");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const ndk_root = b.option(
        []const u8,
        "ndk",
        "Android NDK root",
    );

    const openssl_source = b.dependency("openssl", .{}).path(".");
    const zlib_source = b.dependency("zlib", .{}).path(".");
    const xz_source = b.dependency("xz", .{}).path(".");
    const zstd_source = b.dependency("zstd", .{}).path(".");
    const libevent_source = b.dependency("libevent", .{}).path(".");
    const tor_source = b.dependency("libtor", .{}).path(".");
    const codec2_source = b.dependency("Codec2", .{}).path(".");

    const openssl_artifact = openssl.add(
        b,
        target,
        optimize,
        openssl_source,
        ndk_root,
    );
    const zlib_artifact = zlib.add(
        b,
        target,
        zlib_source,
        ndk_root,
    );
    const xz_artifact = xz.add(
        b,
        target,
        xz_source,
        ndk_root,
    );
    const zstd_artifact = zstd.add(
        b,
        target,
        zstd_source,
        ndk_root,
    );
    const libevent_artifact = libevent.add(
        b,
        target,
        libevent_source,
        ndk_root,
    );

    libevent_artifact.install.step.dependOn(
        &openssl_artifact.install.step,
    );

    const tor_artifact = tor.add(
        b,
        target,
        tor_source,
        openssl_artifact,
        zlib_artifact,
        xz_artifact,
        zstd_artifact,
        libevent_artifact,
        ndk_root,
    );

    const codec2_artifact = codec2.add(
        b,
        target,
        codec2_source,
        ndk_root,
    );

    const install = b.getInstallStep();

    install.dependOn(&openssl_artifact.install.step);
    install.dependOn(&zlib_artifact.install.step);
    install.dependOn(&xz_artifact.install.step);
    install.dependOn(&zstd_artifact.install.step);
    install.dependOn(&libevent_artifact.install.step);
    install.dependOn(&tor_artifact.install.step);
    install.dependOn(&codec2_artifact.install.step);
}
