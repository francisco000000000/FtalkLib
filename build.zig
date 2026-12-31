const std = @import("std");
const lua = @import("build/lua.zig");
const ogg = @import("build/ogg.zig");
const vorbis = @import("build/vorbis.zig");
const opus = @import("build/opus.zig");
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
    const ndk_root = b.option([]const u8, "ndk", "Android NDK root");
    const logger = common.addLogger(b);


    //Sources
    const lua_source = b.dependency("lua", .{}).path(".");
    const ogg_source = b.dependency("libogg", .{}).path(".");
    const vorbis_source = b.dependency("libvorbis", .{}).path(".");
    const opus_source = b.dependency("opus", .{}).path(".");
    const openssl_source = b.dependency("openssl", .{}).path(".");
    const zlib_source = b.dependency("zlib", .{}).path(".");
    const xz_source = b.dependency("xz", .{}).path(".");
    const zstd_source = b.dependency("zstd", .{}).path(".");
    const libevent_source = b.dependency("libevent", .{}).path(".");
    const tor_source = b.dependency("libtor", .{}).path(".");
    const codec2_source = b.dependency("Codec2", .{}).path(".");
    //Artifacts
    const lua_artifact = lua.add(b, target, lua_source, ndk_root);
    const ogg_artifact = ogg.add(b, target, ogg_source, ndk_root);
    const vorbis_artifact = vorbis.add(b, target, vorbis_source, ogg_artifact, ndk_root);
    const opus_artifact = opus.add(b, target, opus_source, ndk_root);
    const openssl_artifact = openssl.add(b, target, optimize, openssl_source, ndk_root, logger);
    const zlib_artifact = zlib.add(b, target, zlib_source, ndk_root, logger);
    const xz_artifact = xz.add(b, target, xz_source, ndk_root, logger);
    const zstd_artifact = zstd.add(b, target, zstd_source, ndk_root);
    const libevent_artifact = libevent.add(b, target, libevent_source, openssl_artifact, ndk_root, logger);
    const tor_artifact = tor.add(b, target, tor_source, openssl_artifact, zlib_artifact, xz_artifact, zstd_artifact, libevent_artifact, ndk_root, logger);
    const codec2_artifact = codec2.add(b, target, codec2_source, ndk_root);
    //Installs
    const install = b.getInstallStep();
    install.dependOn(&logger.step);
    install.dependOn(lua_artifact.install);
    install.dependOn(ogg_artifact.install);
    install.dependOn(vorbis_artifact.install);
    install.dependOn(opus_artifact.install);
    install.dependOn(openssl_artifact.install);
    install.dependOn(zlib_artifact.install);
    install.dependOn(xz_artifact.install);
    install.dependOn(zstd_artifact.install);
    install.dependOn(libevent_artifact.install);
    install.dependOn(tor_artifact.install);
    install.dependOn(codec2_artifact.install);
}
