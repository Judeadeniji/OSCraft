//! OSCraft — Privileged Daemon Entry Point (`oscraftd`)
//!
//! Parses daemon flags (`--socket`, `--cli-bin`, `--once`, `--help`) and runs
//! the Unix-domain socket server.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const OSCraft = @import("OSCraft");

const Io = std.Io;

const usage =
    \\Usage: oscraftd [options]
    \\
    \\Options:
    \\  --socket <path>     Unix socket path (default: /run/oscraftd.sock)
    \\  --cli-bin <path>    OSCraft CLI binary (default: /usr/bin/oscraft)
    \\  --once              Handle one request and exit
    \\  --help              Show this help
    \\
;

pub fn main(init: std.process.Init) !void {
    const io = init.io;

    var wbuf: [2048]u8 = undefined;
    var stdout_writer = Io.File.Writer.init(.stdout(), io, &wbuf);
    const stdout = &stdout_writer.interface;
    defer stdout.flush() catch {};

    var config = OSCraft.daemon.server.Config{};

    var args_iter = init.minimal.args.iterate();
    _ = args_iter.next(); // program name
    while (args_iter.next()) |arg| {
        if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            try stdout.writeAll(usage);
            return;
        } else if (std.mem.eql(u8, arg, "--once")) {
            config.once = true;
        } else if (std.mem.eql(u8, arg, "--socket")) {
            config.socket_path = args_iter.next() orelse {
                try stdout.print("Error: --socket requires a path\n", .{});
                return error.MissingSocketPath;
            };
        } else if (std.mem.eql(u8, arg, "--cli-bin")) {
            config.cli_bin = args_iter.next() orelse {
                try stdout.print("Error: --cli-bin requires a path\n", .{});
                return error.MissingCliBinPath;
            };
        } else {
            try stdout.print("Error: Unknown option '{s}'\n\n{s}", .{ arg, usage });
            return error.UnknownOption;
        }
    }

    try OSCraft.daemon.server.serve(init.gpa, io, config);
}

test {
    _ = OSCraft;
}
