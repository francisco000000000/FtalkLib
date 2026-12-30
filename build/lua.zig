const std = @import("std");
const common = @import("common.zig");

const lua_sources = &[_][]const u8{
    "lapi.c",
    "lcode.c",
    "lctype.c",
    "ldebug.c",
    "ldo.c",
    "ldump.c",
    "lfunc.c",
    "lgc.c",
    "llex.c",
    "lmem.c",
    "lobject.c",
    "lopcodes.c",
    "lparser.c",
    "lstate.c",
    "lstring.c",
    "ltable.c",
    "ltm.c",
    "lundump.c",
    "lvm.c",
    "lzio.c",
    "lauxlib.c",
    "lbaselib.c",
    "lcorolib.c",
    "ldblib.c",
    "liolib.c",
    "lmathlib.c",
    "loadlib.c",
    "loslib.c",
    "lstrlib.c",
    "ltablib.c",
    "lutf8lib.c",
    "linit.c",
};

const public_headers = &[_][]const u8{
    "lua.h",
    "luaconf.h",
    "lauxlib.h",
    "lualib.h",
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

    const stage_subdir = b.fmt("prebuilt/{s}/lua", .{name});

    const lib = b.addLibrary(.{
        .name = "lua",
        .linkage = .static,
        .root_module = b.createModule(.{
            .target = target,
            .optimize = .ReleaseFast,
            .link_libc = true,
        }),
    });

    common.setAndroidLibC(b, target, ndk_root, lib);

    const c_flags = &[_][]const u8{
        "-std=gnu99",
        "-O2",
        "-fPIC",
        "-DLUA_COMPAT_5_3",
    };

    lib.root_module.addIncludePath(source);

    for (lua_sources) |file| {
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

    const install = b.step("lua-install", "Install Lua library and headers");

    install.dependOn(&install_lib.step);

    for (public_headers) |header| {
        const install_header = b.addInstallFile(
            source.path(b, b.fmt("src/{s}", .{header})),
            b.fmt("{s}/include/lua/{s}", .{ stage_subdir, header }),
        );

        install.dependOn(&install_header.step);
    }

    const step = b.step("lua", "Build Lua static library");
    step.dependOn(install);

    return .{
        .stage = b.path(b.fmt("zig-out/{s}", .{stage_subdir})),
        .install = install,
        .compile = lib,
    };
}
