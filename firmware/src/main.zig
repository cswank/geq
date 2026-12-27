const std = @import("std");
const microzig = @import("microzig");
const ptime = rp2xxx.time;
const time = microzig.drivers.time;

const rp2xxx = microzig.hal;
const gpio = rp2xxx.gpio;

const uart1 = rp2xxx.uart.instance.num(0);
const uart2 = rp2xxx.uart.instance.num(1);
const baud_rate = 115200;
const uart1_tx_pin = gpio.num(0);
const uart2_rx_pin = gpio.num(9);
const mc = rp2xxx.multicore;

const dec_output = gpio.num(12);
const dec_index = gpio.num(13);

const ra_output = gpio.num(14);
const ra_index = gpio.num(15);

pub const std_options = microzig.std_options(.{
    .log_level = .debug,
    .logFn = rp2xxx.uart.log,
});

comptime {
    _ = microzig.export_startup();
}

var ra_steps: u16 = 0;
const msg_size = @sizeOf(message);

var core1_stack: [1024]u32 = undefined;
var buf: [256]u8 = @splat(0);
const address: u8 = 0x11;

const timeout_ms = 100;

// count gives up when an axis goes this long without an index pulse (the
// controller stopped the motor mid-slew, or it stalled).  The controller's
// settleTime (mount.go) has to be longer than this.
const stall_ms = 1000;

// The least time between two toggles of an output.  The controller sees them
// as interrupts, and closer together it can miss one and lose its place.
const toggle_ms = 10;

pub const message = packed struct {
    sync: u8 = 0,
    address: u8 = 0,
    right_ascension_steps: u16 = 0,
    declination_steps: u16 = 0,
    crc: u8 = 0,
};

pub fn main() !void {
    init();

    while (true) {
        const msg = recv() catch |err| {
            std.log.debug("recv error: {}", .{err});
            continue;
        };

        if (msg.address != address) {
            continue;
        }

        std.log.debug("address: {d}, steps: {d}", .{ msg.address, msg.right_ascension_steps });

        ra_steps = msg.right_ascension_steps;
        mc.fifo.write_blocking(1);
        const dec_done = count(msg.declination_steps, dec_output, dec_index);
        const ra_done = mc.fifo.read_blocking() == 1;
        if (!ra_done or !dec_done) {
            std.log.info("gave up counting (stopped or stalled): ra {}, dec {}", .{ !ra_done, !dec_done });
        }
    }
}

fn recv() !message {
    try read();

    for (0.., buf) |x, element| {
        if (x + msg_size <= buf.len and element == 0x5 and buf[x + 1] == address) {
            const raw = buf[x..][0..msg_size];
            var xor: u8 = 0;
            for (raw[0 .. msg_size - 1]) |b| xor ^= b;
            if (xor != raw[msg_size - 1]) return error.BadCrc;
            return std.mem.bytesToValue(message, raw);
        }
    }

    return error.NoMessage;
}

fn read() !void {
    buf = @splat(0);

    var deadline: time.Deadline = .no_deadline;

    var idx: usize = 0;
    while (idx < 256) {
        uart2.read_blocking(buf[idx .. idx + 8], deadline) catch |err| {
            uart2.clear_errors();
            if (err != error.Timeout) {
                return err;
            }
            return;
        };
        deadline = ptime.deadline_in_ms(timeout_ms);
        idx += 8;
    }
}

fn ra_counter() void {
    while (true) {
        _ = mc.fifo.read_blocking();
        mc.fifo.write_blocking(@intFromBool(count(ra_steps, ra_output, ra_index)));
    }
}

/// Counts target index pulses, telling the controller when to start, slow
/// down and stop.  Returns false if it gave up because the pulses stopped
/// coming; the controller still gets the rest of its toggles.  An axis with
/// nothing to count gets no toggles: the controller doesn't wait for any (see
/// slew in the controller).
fn count(target: u16, output: gpio.Pin, index: gpio.Pin) bool {
    if (target == 0) return true;

    var i: u32 = 0;
    var state: u1 = 0;
    var slowed = target <= 100; // short moves start slow (see slew in the controller)
    var deadline = ptime.deadline_in_ms(stall_ms);

    output.toggle(); //tell controller to start motor

    while (i < target) {
        if (deadline.is_reached_by(ptime.get_time_since_boot())) {
            break;
        }

        ptime.sleep_us(100);
        if (index.read() != state) {
            state = 1 - state;
            deadline = ptime.deadline_in_ms(stall_ms);
            if (state == 1) {
                i += 1;
                if (!slowed and target - i == 100) {
                    output.toggle(); //tell controller to slow down
                    slowed = true;
                }
            }
        }
    }

    if (!slowed) {
        output.toggle(); //the slow-down it never got, so the stop lines up
        ptime.sleep_ms(toggle_ms);
    }

    output.toggle(); //tell controller to stop
    return i == target;
}

fn init() void {
    dec_index.set_direction(.in);
    dec_index.set_function(.sio);

    dec_output.set_direction(.out);
    dec_output.set_function(.sio);

    ra_index.set_direction(.in);
    ra_index.set_function(.sio);

    ra_output.set_direction(.out);
    ra_output.set_function(.sio);

    uart1_tx_pin.set_function(.uart);
    uart2_rx_pin.set_function(.uart);

    uart1.apply(.{
        .baud_rate = baud_rate,
        .clock_config = rp2xxx.clock_config,
    });

    uart2.apply(.{
        .baud_rate = baud_rate,
        .clock_config = rp2xxx.clock_config,
    });

    rp2xxx.uart.init_logger(uart1);

    mc.launch_core1_with_stack(ra_counter, &core1_stack);
}

pub fn panic(txt: []const u8, _: ?*std.lang.StackTrace, _: ?usize) noreturn {
    std.log.err("panic: {s}", .{txt});
    @breakpoint();
    while (true) {}
}
