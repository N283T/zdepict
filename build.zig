const std = @import("std");

const version = "0.7.0";

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    // Debug information is three quarters of a program for Linux.
    const strip = b.option(bool, "strip", "Leave out debug information (default: in fast and small builds)") orelse
        (optimize == .fast or optimize == .small);

    const commons = b.dependency("zbiokit_commons", .{ .target = target, .optimize = optimize });

    const mod = b.addModule("zdepict", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "zbiokit_bcif", .module = commons.module("bcif") },
        },
    });

    const options = b.addOptions();
    options.addOption([]const u8, "version", version);

    // The viewer's WebAssembly build of the library, embedded in the
    // executable so that it can write self-contained HTML.
    const wasm_target = b.resolveTargetQuery(.{
        .cpu_arch = .wasm32,
        .os_tag = .freestanding,
        // Every current browser has these, and the pixel loops
        // are much faster with them.
        .cpu_features_add = std.Target.wasm.featureSet(&.{ .simd128, .bulk_memory, .nontrapping_fptoint, .sign_ext }),
    });
    // The library for the viewer, and the command line's options (`cli.zig`)
    // read with it, as the program reads them.
    const wasm_commons = b.dependency("zbiokit_commons", .{ .target = wasm_target });
    const wasm_lib = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = wasm_target,
        .optimize = .ReleaseFast,
        .strip = true,
        .imports = &.{
            .{ .name = "zbiokit_bcif", .module = wasm_commons.module("bcif") },
        },
    });
    const wasm_traj = wasm_commons.module("traj");
    // Makes molecules of SMILES. It runs once for each, so it is built
    // small: every page carries it.
    const wasm_zchem = b.dependency("zchem", .{ .target = wasm_target, .optimize = .ReleaseSmall }).module("zchem");
    wasm_zchem.strip = true;
    const wasm = b.addExecutable(.{
        .name = "zdepict",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/wasm.zig"),
            .target = wasm_target,
            .optimize = .ReleaseFast,
            .strip = true,
            .imports = &.{
                // The viewer reads dropped trajectory files from memory
                // with the same readers as the program.
                .{ .name = "zbiokit_traj", .module = wasm_traj },
                .{ .name = "zdepict", .module = wasm_lib },
                .{ .name = "zchem", .module = wasm_zchem },
            },
        }),
    });
    wasm.entry = .disabled;
    wasm.rdynamic = true;

    // zchem for SMILES 2D/3D molecules.

    const zchem = b.dependency("zchem", .{ .target = target, .optimize = optimize });

    const exe = b.addExecutable(.{
        .name = "zdepict",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .strip = strip,
            .imports = &.{
                .{ .name = "zdepict", .module = mod },
                .{ .name = "build_options", .module = options.createModule() },
                .{ .name = "zbiokit_traj", .module = commons.module("traj") },
                .{ .name = "zchem", .module = zchem.module("zchem") },
            },
        }),
    });
    // Gzipped, as every page carries it; the page unpacks it.
    const gzip = b.addRunArtifact(b.addExecutable(.{
        .name = "gzip",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/gzip.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseFast,
        }),
    }));
    gzip.addFileArg(wasm.getEmittedBin());
    const zipped = gzip.addOutputFileArg("viewer.wasm.gz");
    exe.root_module.addAnonymousImport("viewer.wasm.gz", .{ .root_source_file = zipped });
    b.installArtifact(exe);

    // `zig build lib`: the program as a shared library with a C ABI
    // (`capi.zig`), for the Python package. It runs the program's own code,
    // options and all, so it needs what the program needs.
    const lib = b.addLibrary(.{
        .name = "zdepict",
        .linkage = .dynamic,
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/capi.zig"),
            .target = target,
            .optimize = optimize,
            .strip = strip,
            .imports = &.{
                .{ .name = "zdepict", .module = mod },
                .{ .name = "build_options", .module = options.createModule() },
                .{ .name = "zbiokit_traj", .module = commons.module("traj") },
                .{ .name = "zchem", .module = zchem.module("zchem") },
            },
        }),
    });
    lib.root_module.addAnonymousImport("viewer.wasm.gz", .{ .root_source_file = zipped });
    const lib_step = b.step("lib", "Build the shared library for the Python package");
    lib_step.dependOn(&b.addInstallArtifact(lib, .{}).step);

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());
    b.step("run", "Run zdepict").dependOn(&run_cmd.step);

    const tests = b.addTest(.{ .root_module = mod });
    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&b.addRunArtifact(tests).step);
    // The program's own tests.
    const exe_tests = b.addTest(.{ .root_module = exe.root_module });
    test_step.dependOn(&b.addRunArtifact(exe_tests).step);
    // The shared library's, which runs the program in memory.
    const lib_tests = b.addTest(.{ .root_module = lib.root_module });
    test_step.dependOn(&b.addRunArtifact(lib_tests).step);
}
