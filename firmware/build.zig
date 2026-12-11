const std = @import("std");
const microzig = @import("microzig");

const MicroBuild = microzig.MicroBuild(.{
    .rp2xxx = true,
});

pub fn build(b: *std.Build) void {
    const mz_dep = b.dependency("microzig", .{});
    const mb = MicroBuild.init(b, mz_dep) orelse return;
    const target = mb.ports.rp2xxx.boards.raspberrypi.pico;
    const optimize = b.standardOptimizeOption(.{});

    // geq: the mount firmware.  jog: bench jig for one TMC2209 (src/jog.zig).
    for ([_][]const u8{ "geq", "jog" }, [_][]const u8{ "src/main.zig", "src/jog.zig" }) |name, file| {
        const firmware = mb.add_firmware(.{
            .name = name,
            .target = target,
            .optimize = optimize,
            .root_source_file = b.path(file),
        });

        mb.install_firmware(firmware, .{});
        mb.install_firmware(firmware, .{ .format = .elf });
    }
}
