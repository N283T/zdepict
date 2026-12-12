const std = @import("std");

const version = "0.2.0";

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const mod = b.addModule("zdepict", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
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
    const wasm_lib = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = wasm_target,
        .optimize = .ReleaseFast,
        .strip = true,
    });
    const wasm_ztraj = b.dependency("ztraj", .{ .target = wasm_target, .io_only = true }).module("ztraj-io");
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
                .{ .name = "ztraj-io", .module = wasm_ztraj },
                .{ .name = "zdepict", .module = wasm_lib },
            },
        }),
    });
    wasm.entry = .disabled;
    wasm.rdynamic = true;

    // Trajectory readers, for the program's movies and for the viewer.
    // The library itself has no dependencies.
    const ztraj = b.dependency("ztraj", .{ .target = target, .io_only = true });

    const exe = b.addExecutable(.{
        .name = "zdepict",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "zdepict", .module = mod },
                .{ .name = "build_options", .module = options.createModule() },
                .{ .name = "ztraj-io", .module = ztraj.module("ztraj-io") },
            },
        }),
    });
    exe.root_module.addAnonymousImport("viewer.wasm", .{ .root_source_file = wasm.getEmittedBin() });
    b.installArtifact(exe);

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());
    b.step("run", "Run zdepict").dependOn(&run_cmd.step);

    const tests = b.addTest(.{ .root_module = mod });
    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&b.addRunArtifact(tests).step);
    // The program's own tests.
    const exe_tests = b.addTest(.{ .root_module = exe.root_module });
    test_step.dependOn(&b.addRunArtifact(exe_tests).step);
}
