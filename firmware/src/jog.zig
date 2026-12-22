//! Bench jig: jog one TMC2209 module either way with two buttons, over UART.
//!
//! The driver's internal step generator does the moving (VACTUAL), so STEP
//! and DIR are left unconnected. Build with `zig build`, flash jog.uf2.
//!
//! Wiring (the same single-wire bus as the board: TX through 1k, RX direct):
//!
//!          Pico                             TMC2209 module
//!   +--------------------+                  +-----------------+
//!   | GP8  (11) UART1 TX |--[ 1k ]--+------>| PDN_UART        |
//!   | GP9  (12) UART1 RX |----------+       |                 |
//!   | 3V3  (36)          |----------------->| VIO             |
//!   | GND  (38)          |----------------->| GND (logic)     |
//!   |                    |                  | EN       -> GND |
//!   | GP14 (19)          |--[FWD]-- GND     | MS1, MS2 -> GND |  address 0
//!   | GP15 (20)          |--[REV]-- GND     | STEP, DIR  (nc) |
//!   | GP0  (1)  UART0 TX |--> USB-serial RX |                 |
//!   +--------------------+   (logs, 115200) | VM              |<--- +12-24 V
//!                                           | GND (power)     |<--- supply -
//!                                           | 1A, 1B          |---> coil A
//!                                           | 2A, 2B          |---> coil B
//!                                           +-----------------+
//!
//!   - Put >= 100 uF across VM/GND right at the module.
//!   - For address 1, tie MS1 to VIO instead and set `address = 1`.
//!   - The UART pin may be labeled PDN_UART, UART or PDN, and some modules
//!     need a solder jumper bridged to bring it out; check the silkscreen.
//!   - The driver's logic runs off VM, so it won't answer until VM is on.
//!   - Set the current with the module's Vref pot first.
//!   - Don't plug or unplug the motor with VM on.

const std = @import("std");
const microzig = @import("microzig");
const rp2xxx = microzig.hal;
const gpio = rp2xxx.gpio;
const time = rp2xxx.time;

const UART_StreamDevice = rp2xxx.drivers.UART_StreamDevice;
const TMC2209 = microzig.drivers.stepper.TMC2209;

const address = 0;
const rpm = 30;
const microsteps = 8;
const accel_ms = 2000; // stopped to full speed
const tick_ms = 10;

const log_uart = rp2xxx.uart.instance.num(0);
const log_tx_pin = gpio.num(0);

const tmc_uart = rp2xxx.uart.instance.num(1);
const tmc_tx_pin = gpio.num(8);
const tmc_rx_pin = gpio.num(9);

const forward = gpio.num(14);
const reverse = gpio.num(15);

pub const std_options = microzig.std_options(.{
    .log_level = .debug,
    .logFn = rp2xxx.uart.log,
});

comptime {
    _ = microzig.export_startup();
}

pub fn panic(message: []const u8, _: ?*std.lang.StackTrace, _: ?usize) noreturn {
    std.log.err("panic: {s}", .{message});
    @breakpoint();
    while (true) {}
}

pub fn main() !void {
    init();

    var stream = UART_StreamDevice.init(tmc_uart, .from_ms(10));
    var driver = TMC2209.init(.{ .stream = stream.stream_device(), .address = address });

    while (true) {
        setup(&driver) catch |err| {
            std.log.err("driver {}: {t}, retrying (is VM on?)", .{ address, err });
            time.sleep_ms(1000);
            continue;
        };
        jog(&driver) catch |err| std.log.err("driver {}: {t}, starting over", .{ address, err });
    }
}

/// Checks that the driver answers and takes writes, then sets it up.
fn setup(driver: *TMC2209) !void {
    const ioin = try driver.read(TMC2209.IOIN);
    const before = try driver.read(TMC2209.IFCNT);
    try driver.begin(microsteps);
    const after = try driver.read(TMC2209.IFCNT);
    if (after.count -% before.count != 2) {
        std.log.err("writes not taken (IFCNT {} -> {})", .{ before.count, after.count });
        return error.WritesNotTaken;
    }
    std.log.info("driver {} ok, version 0x{x}, {} microsteps", .{ address, ioin.version, driver.microsteps });
}

/// Ramps toward full speed while a button is held, and back to a stop
/// when it's released.
fn jog(driver: *TMC2209) !void {
    const step = @as(f32, rpm) * tick_ms / accel_ms;
    var current: f32 = 0;
    var pressed: struct { f: bool, r: bool } = .{ .f = false, .r = false };
    try driver.set_rpm(0);

    while (true) {
        const f = forward.read() == 0;
        const r = reverse.read() == 0;
        if (f != pressed.f or r != pressed.r) {
            std.log.info("buttons: fwd {s}, rev {s}", .{ if (f) "down" else "up", if (r) "down" else "up" });
            pressed = .{ .f = f, .r = r };
        }
        const target: f32 = if (f and !r) rpm else if (r and !f) -rpm else 0;

        if (current != target) {
            current = if (current < target) @min(current + step, target) else @max(current - step, target);
            try driver.set_rpm(current);
        }
        time.sleep_ms(tick_ms);
    }
}

fn init() void {
    log_tx_pin.set_function(.uart);
    log_uart.apply(.{ .clock_config = rp2xxx.clock_config });
    rp2xxx.uart.init_logger(log_uart);

    // Route the pins before enabling the UART, or its receiver starts out
    // seeing a break and the first read fails.
    tmc_tx_pin.set_function(.uart);
    tmc_rx_pin.set_function(.uart);
    tmc_uart.apply(.{ .clock_config = rp2xxx.clock_config });

    inline for (.{ forward, reverse }) |pin| {
        pin.set_function(.sio);
        pin.set_direction(.in);
        pin.set_pull(.up);
    }
}
