const std = @import("std");

const Counts = struct {
    warnings: usize = 0,
    errors: usize = 0,
};

fn containsIgnoreCase(haystack: []const u8, needle: []const u8) bool {
    if (haystack.len < needle.len) return false;

    for (0..haystack.len - needle.len + 1) |i| {
        if (std.ascii.eqlIgnoreCase(
            haystack[i .. i + needle.len],
            needle,
        )) return true;
    }

    return false;
}

fn classify(line: []const u8) enum { info, warning, err } {
    if (containsIgnoreCase(line, ": fatal error:") or
        containsIgnoreCase(line, ": error:") or
        containsIgnoreCase(line, "[ERROR]"))
    {
        return .err;
    }

    if (containsIgnoreCase(line, ": warning:") or
        containsIgnoreCase(line, "[WARNING]") or
        containsIgnoreCase(line, "[WARN]"))
    {
        return .warning;
    }

    return .info;
}

fn printFiltered(
    io: std.Io,
    line: []const u8,
    counts: *Counts,
) void {
    const stdout = std.Io.File.stdout();

    switch (classify(line)) {
        .info => return,
        .warning => {
            counts.warnings += 1;
            stdout.writeStreamingAll(io, "[WARNING] ") catch {};
        },
        .err => {
            counts.errors += 1;
            stdout.writeStreamingAll(io, "[ERROR] ") catch {};
        },
    }

    stdout.writeStreamingAll(io, line) catch {};
    stdout.writeStreamingAll(io, "\n") catch {};
}

pub fn main(init: std.process.Init) void {
    const args = init.minimal.args.vector;

    if (args.len < 4) {
        std.process.fatal(
            "Uso: ftalk-logger <Nome do pacote> <arquivo.log> <comando> [argumentos...]",
            .{},
        );
    }

    const allocator = init.gpa;
    const namecomp = std.mem.span(args[1]);
    const log_path = std.mem.span(args[2]);

    if (std.mem.lastIndexOfScalar(u8, log_path, '/')) |index| {
        if (index > 0) {
            std.Io.Dir.cwd().createDirPath(
                init.io,
                log_path[0..index],
            ) catch |err| {
                std.process.fatal(
                    "Falha criando diretório de log: {s}",
                    .{@errorName(err)},
                );
            };
        }
    }

    const log_file = std.Io.Dir.cwd().createFile(
        init.io,
        log_path,
        .{ .truncate = true },
    ) catch |err| {
        std.process.fatal(
            "Falha criando log: {s}",
            .{@errorName(err)},
        );
    };
    defer log_file.close(init.io);

    const argv = allocator.alloc([]const u8, args.len - 3) catch {
        std.process.fatal("Falha alocando argumentos.", .{});
    };
    defer allocator.free(argv);

    for (args[3..], 0..) |arg, i| {
        argv[i] = std.mem.span(arg);
    }

    var child = std.process.spawn(init.io, .{
        .argv = argv,
        .stdout = .{ .file = log_file },
        .stderr = .{ .file = log_file },
    }) catch |err| {
        std.process.fatal(
            "Falha iniciando processo: {s}",
            .{@errorName(err)},
        );
    };

    const term = child.wait(init.io) catch |err| {
        std.process.fatal(
            "Falha aguardando processo: {s}",
            .{@errorName(err)},
        );
    };

    const exit_code: u8 = switch (term) {
        .exited => |code| code,
        else => 1,
    };

    const input_file = std.Io.Dir.cwd().openFile(
        init.io,
        log_path,
        .{},
    ) catch {
        std.process.exit(exit_code);
    };
    defer input_file.close(init.io);

    var buffer: [4096]u8 = undefined;
    var reader = input_file.readerStreaming(init.io, &buffer);

    var counts = Counts{};
    var line_buffer: [4096]u8 = undefined;
    var line_len: usize = 0;

    const stdout = std.Io.File.stdout();

    //stdout.writeStreamingAll(init.io, "\n====================================\n") catch {};

    const linha = "===================================="; // 36 caracteres
    const largura = linha.len;

    stdout.writeStreamingAll(init.io, "\n" ++ linha ++ "\n") catch {};

    if (namecomp.len >= largura) {
        // Se a entrada for maior ou igual à linha, imprime sem espaços
        stdout.writeStreamingAll(init.io, namecomp) catch {};
    } else {
        // Calcula o espaçamento esquerdo para centralizar
        const padding_esq = (largura - namecomp.len) / 2;

        for (0..padding_esq) |_| {
            stdout.writeStreamingAll(init.io, " ") catch {};
        }
        //stdout.writeStreamingAll(init.io, espacos) catch {};
        stdout.writeStreamingAll(init.io, namecomp) catch {};
    }

    stdout.writeStreamingAll(init.io, "\n" ++ linha ++ "\n") catch {};

    while (true) {
        const amount = reader.interface.readSliceShort(&buffer) catch break;
        if (amount == 0) break;

        for (buffer[0..amount]) |byte| {
            if (byte == '\n') {
                printFiltered(
                    init.io,
                    line_buffer[0..line_len],
                    &counts,
                );
                line_len = 0;
            } else if (line_len < line_buffer.len) {
                line_buffer[line_len] = byte;
                line_len += 1;
            }
        }
    }

    if (line_len > 0) {
        printFiltered(
            init.io,
            line_buffer[0..line_len],
            &counts,
        );
    }

    stdout.writeStreamingAll(init.io, "Warnings: ") catch {};

    var number_buffer: [32]u8 = undefined;
    const warning_text = std.fmt.bufPrint(
        &number_buffer,
        "{d}",
        .{counts.warnings},
    ) catch "0";

    stdout.writeStreamingAll(init.io, warning_text) catch {};
    stdout.writeStreamingAll(init.io, "\nErrors: ") catch {};

    const error_text = std.fmt.bufPrint(
        &number_buffer,
        "{d}",
        .{counts.errors},
    ) catch "0";

    stdout.writeStreamingAll(init.io, error_text) catch {};
    stdout.writeStreamingAll(init.io, "\nFull log: ") catch {};
    stdout.writeStreamingAll(init.io, log_path) catch {};

    std.process.exit(exit_code);
}
