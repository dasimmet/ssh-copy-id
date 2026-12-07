const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const Environ = std.process.Environ;
pub const complete_install = @import("complete.zig");

pub const usage_text =
    \\Usage: ssh-copy-id [-h|-?|-f|-n|-s|-x] [-i [identity_file]] [-t target_path] [-F ssh_config] [[-o ssh_option] ...] [-p port] [user@]hostname
    \\
;

pub const help_text =
    \\Usage: ssh-copy-id [-h|-?|-f|-n|-s|-x] [-i [identity_file]] [-t target_path] [-F ssh_config] [[-o ssh_option] ...] [-p port] [user@]hostname
    \\
    \\Options:
    \\  -f                   Forced mode: do not check if keys are already installed
    \\  -n                   Dry-run: print keys that would be installed
    \\  -s                   SFTP mode: install keys using sftp instead of remote shell
    \\  -x                   Debug mode: trace ssh/sftp/ssh-add commands
    \\  -i [identity_file]   Use only key(s) in identity_file (appends .pub if missing),
    \\                       or default_ID_file when identity_file is omitted
    \\  -t target_path       Remote authorized_keys path (default: .ssh/authorized_keys)
    \\  -F ssh_config        Pass configuration file to ssh/sftp
    \\  -o ssh_option        Pass option to ssh/sftp (repeatable)
    \\  -p port              Connect to specified port on the remote host
    \\  -h, -?, --help       Print this help summary
    \\  --version            Print version information
    \\  --remote-shell <s>   Force remote shell (auto, sh, bash, zsh, fish, powershell, pwsh, cmd, netscreen)
    \\
    \\Subcommands:
    \\  _complete <shell>    Print shell completion script (bash, zsh, fish, powershell, pwsh)
    \\                       Run 'ssh-copy-id _complete --help' for setup instructions
    \\
;

pub const complete_usage_text =
    \\Usage: ssh-copy-id _complete <bash|zsh|fish|powershell|pwsh>
    \\       ssh-copy-id _complete --install [auto|all|bash|zsh|fish|powershell|pwsh] [--user|--system]
    \\
;

pub const complete_help_text =
    \\Usage: ssh-copy-id _complete <bash|zsh|fish|powershell|pwsh>
    \\       ssh-copy-id _complete --install [auto|all|bash|zsh|fish|powershell|pwsh] [--user|--system]
    \\
    \\Print or install shell completion scripts for ssh-copy-id.
    \\
    \\Supported shells:
    \\  bash                 Bash completion script
    \\  zsh                  Zsh completion script (#compdef ssh-copy-id)
    \\  fish                 Fish completion script
    \\  powershell, pwsh     PowerShell Register-ArgumentCompleter script
    \\
    \\Automatic setup (with just the binary installed):
    \\  ssh-copy-id _complete --install [shell] [--user|--system]
    \\
    \\Manual setup examples:
    \\  Bash (~/.bashrc):
    \\    eval "$(ssh-copy-id _complete bash)"
    \\    # or: mkdir -p ~/.local/share/bash-completion/completions && ssh-copy-id _complete bash > ~/.local/share/bash-completion/completions/ssh-copy-id
    \\
    \\  Zsh (~/.zshrc, after compinit):
    \\    eval "$(ssh-copy-id _complete zsh)"
    \\    # or save to a directory in $fpath as _ssh-copy-id
    \\
    \\  Fish:
    \\    mkdir -p ~/.config/fish/completions && ssh-copy-id _complete fish > ~/.config/fish/completions/ssh-copy-id.fish
    \\
    \\  PowerShell ($PROFILE):
    \\    ssh-copy-id _complete powershell | Out-String | Invoke-Expression
    \\
    \\Candidate queries (used internally by completion scripts):
    \\  --hosts [prefix]     Print matching hosts from ~/.ssh/config and ~/.ssh/known_hosts
    \\  --keys [prefix]      Print matching public key paths from ~/.ssh
    \\
;

pub const CompletionShell = enum {
    bash,
    zsh,
    fish,
    powershell,

    pub fn parse(raw: []const u8) ?CompletionShell {
        var buf: [32]u8 = undefined;
        if (raw.len == 0 or raw.len > buf.len) return null;
        for (raw, 0..) |c, idx| {
            buf[idx] = std.ascii.toLower(c);
        }
        const s = buf[0..raw.len];
        if (std.mem.eql(u8, s, "bash")) return .bash;
        if (std.mem.eql(u8, s, "zsh")) return .zsh;
        if (std.mem.eql(u8, s, "fish")) return .fish;
        if (std.mem.eql(u8, s, "powershell") or std.mem.eql(u8, s, "pwsh")) return .powershell;
        return null;
    }

    pub fn script(self: CompletionShell) []const u8 {
        return switch (self) {
            .bash => @embedFile("completions/ssh-copy-id.bash"),
            .zsh => @embedFile("completions/ssh-copy-id.zsh"),
            .fish => @embedFile("completions/ssh-copy-id.fish"),
            .powershell => @embedFile("completions/ssh-copy-id.ps1"),
        };
    }
};

pub const CompleteCommand = union(enum) {
    help: void,
    script: CompletionShell,
    hosts: []const u8,
    keys: []const u8,
    install: complete_install.InstallConfig,
    err: []const u8,
};

pub fn embeddedCompletionScripts() complete_install.ShellScripts {
    return .{
        .bash = CompletionShell.bash.script(),
        .zsh = CompletionShell.zsh.script(),
        .fish = CompletionShell.fish.script(),
        .powershell = CompletionShell.powershell.script(),
    };
}

pub const RemoteShell = enum {
    auto,
    sh,
    bash,
    zsh,
    fish,
    powershell,
    pwsh,
    cmd,
    netscreen,

    pub fn parse(raw: []const u8) ?RemoteShell {
        var buf: [32]u8 = undefined;
        if (raw.len == 0 or raw.len > buf.len) return null;
        for (raw, 0..) |c, idx| {
            buf[idx] = std.ascii.toLower(c);
        }
        const s = buf[0..raw.len];
        if (std.mem.eql(u8, s, "auto")) return .auto;
        if (std.mem.eql(u8, s, "sh") or std.mem.eql(u8, s, "posix") or std.mem.eql(u8, s, "dash") or std.mem.eql(u8, s, "ash") or std.mem.eql(u8, s, "ksh")) return .sh;
        if (std.mem.eql(u8, s, "bash")) return .bash;
        if (std.mem.eql(u8, s, "zsh")) return .zsh;
        if (std.mem.eql(u8, s, "fish")) return .fish;
        if (std.mem.eql(u8, s, "powershell")) return .powershell;
        if (std.mem.eql(u8, s, "pwsh")) return .pwsh;
        if (std.mem.eql(u8, s, "cmd")) return .cmd;
        if (std.mem.eql(u8, s, "netscreen")) return .netscreen;
        return null;
    }

    pub fn embeddedScript(self: RemoteShell) []const u8 {
        return switch (self) {
            .auto, .sh, .bash => @embedFile("scripts/remote_posix.sh"),
            .zsh => @embedFile("scripts/remote_zsh.zsh"),
            .fish => @embedFile("scripts/remote_fish.fish"),
            .powershell, .pwsh => @embedFile("scripts/remote_powershell.ps1"),
            .cmd => @embedFile("scripts/remote_cmd.cmd"),
            .netscreen => @embedFile("scripts/remote_netscreen.txt"),
        };
    }
};

pub const IdentityMode = enum {
    none,
    default_file,
    explicit_file,
};

pub const CliOptions = struct {
    prog_name: []const u8 = "ssh-copy-id",
    force: bool = false,
    dry_run: bool = false,
    sftp: bool = false,
    trace: bool = false,
    identity_mode: IdentityMode = .none,
    identity_file: ?[]const u8 = null,
    target_path: []const u8 = ".ssh/authorized_keys",
    port: ?[]const u8 = null,
    config_file: ?[]const u8 = null,
    ssh_options: []const []const u8 = &.{},
    host: ?[]const u8 = null,
    remote_shell: RemoteShell = .auto,
};

pub const ParseOutcome = union(enum) {
    help: void,
    version: void,
    complete: CompleteCommand,
    ok: CliOptions,
    err: []const u8,
};

pub fn pathBasename(path: []const u8) []const u8 {
    var end = path.len;
    while (end > 0 and (path[end - 1] == '/' or path[end - 1] == '\\')) {
        end -= 1;
    }
    var i = end;
    while (i > 0) {
        i -= 1;
        if (path[i] == '/' or path[i] == '\\') {
            return path[i + 1 .. end];
        }
    }
    return path[0..end];
}

fn isFlagArg(arg: []const u8) bool {
    return arg.len > 1 and arg[0] == '-';
}

pub fn parseCompleteArgs(allocator: Allocator, rest: []const []const u8) Allocator.Error!CompleteCommand {
    if (rest.len == 0) {
        return .{ .err = "missing shell name (expected bash, zsh, fish, powershell, pwsh, or --install)" };
    }
    const first = rest[0];
    if (std.mem.eql(u8, first, "--hosts")) {
        if (rest.len > 2) {
            return .{ .err = try std.fmt.allocPrint(allocator, "unexpected extra argument '{s}'", .{rest[2]}) };
        }
        return .{ .hosts = if (rest.len == 2) rest[1] else "" };
    }
    if (std.mem.eql(u8, first, "--keys")) {
        if (rest.len > 2) {
            return .{ .err = try std.fmt.allocPrint(allocator, "unexpected extra argument '{s}'", .{rest[2]}) };
        }
        return .{ .keys = if (rest.len == 2) rest[1] else "" };
    }

    var do_install = false;
    var install_target: ?complete_install.InstallTarget = null;
    var install_scope: complete_install.InstallScope = .user;
    var saw_scope = false;
    var positional: ?[]const u8 = null;

    for (rest) |arg| {
        if (std.mem.eql(u8, arg, "-h") or std.mem.eql(u8, arg, "-?") or std.mem.eql(u8, arg, "--help")) {
            return .help;
        }
        if (std.mem.eql(u8, arg, "--install")) {
            do_install = true;
            continue;
        }
        if (std.mem.startsWith(u8, arg, "--install=")) {
            do_install = true;
            const raw = arg["--install=".len..];
            install_target = complete_install.InstallTarget.parse(raw) orelse {
                return .{ .err = try std.fmt.allocPrint(allocator, "unsupported shell '{s}' (expected auto, all, bash, zsh, fish, powershell, or pwsh)", .{raw}) };
            };
            continue;
        }
        if (std.mem.eql(u8, arg, "--user")) {
            install_scope = .user;
            saw_scope = true;
            continue;
        }
        if (std.mem.eql(u8, arg, "--system")) {
            install_scope = .system;
            saw_scope = true;
            continue;
        }
        if (arg.len > 0 and arg[0] == '-') {
            return .{ .err = try std.fmt.allocPrint(allocator, "unknown option '{s}'", .{arg}) };
        }
        if (positional != null) {
            return .{ .err = try std.fmt.allocPrint(allocator, "unexpected extra argument '{s}'", .{arg}) };
        }
        positional = arg;
        install_target = complete_install.InstallTarget.parse(arg) orelse {
            return .{ .err = try std.fmt.allocPrint(allocator, "unsupported shell '{s}' (expected bash, zsh, fish, powershell, or pwsh)", .{arg}) };
        };
    }

    if (do_install) {
        return .{ .install = .{
            .target = install_target orelse .auto,
            .scope = install_scope,
        } };
    }

    if (saw_scope) {
        return .{ .err = "--user and --system can only be used with --install" };
    }

    if (positional) |raw| {
        if (CompletionShell.parse(raw)) |sh| {
            return .{ .script = sh };
        }
        return .{ .err = try std.fmt.allocPrint(allocator, "unsupported shell '{s}' (expected bash, zsh, fish, powershell, or pwsh)", .{raw}) };
    }

    return .{ .err = "missing shell name (expected bash, zsh, fish, powershell, pwsh, or --install)" };
}

pub fn parseArgs(allocator: Allocator, args: []const []const u8) Allocator.Error!ParseOutcome {
    if (args.len > 1 and std.mem.eql(u8, args[1], "_complete")) {
        return .{ .complete = try parseCompleteArgs(allocator, args[2..]) };
    }

    var opts: CliOptions = .{};
    if (args.len > 0 and args[0].len > 0) {
        opts.prog_name = pathBasename(args[0]);
    }

    var ssh_opts: std.ArrayList([]const u8) = .empty;
    defer ssh_opts.deinit(allocator);

    var end_of_opts = false;
    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        const arg = args[i];
        if (!end_of_opts and std.mem.eql(u8, arg, "--")) {
            end_of_opts = true;
            continue;
        }
        if (!end_of_opts and std.mem.eql(u8, arg, "--help")) {
            return .help;
        }
        if (!end_of_opts and std.mem.eql(u8, arg, "--version")) {
            return .version;
        }
        if (!end_of_opts and std.mem.eql(u8, arg, "--remote-shell")) {
            if (i + 1 >= args.len) {
                return .{ .err = "option '--remote-shell' requires an argument" };
            }
            i += 1;
            opts.remote_shell = RemoteShell.parse(args[i]) orelse {
                return .{ .err = try std.fmt.allocPrint(allocator, "unsupported remote shell '{s}'", .{args[i]}) };
            };
            continue;
        }
        if (!end_of_opts and std.mem.startsWith(u8, arg, "--remote-shell=")) {
            const val = arg["--remote-shell=".len..];
            opts.remote_shell = RemoteShell.parse(val) orelse {
                return .{ .err = try std.fmt.allocPrint(allocator, "unsupported remote shell '{s}'", .{val}) };
            };
            continue;
        }
        if (!end_of_opts and arg.len > 1 and arg[0] == '-') {
            if (arg[1] == '-') {
                return .{ .err = try std.fmt.allocPrint(allocator, "unknown option '{s}'", .{arg}) };
            }
            var j: usize = 1;
            while (j < arg.len) : (j += 1) {
                const flag = arg[j];
                switch (flag) {
                    'h', '?' => return .help,
                    'f' => opts.force = true,
                    'n' => opts.dry_run = true,
                    's' => opts.sftp = true,
                    'x' => opts.trace = true,
                    't', 'p', 'F', 'o' => {
                        const val: []const u8 = if (j + 1 < arg.len) blk: {
                            const rest = arg[j + 1 ..];
                            j = arg.len - 1;
                            break :blk rest;
                        } else if (i + 1 < args.len) blk: {
                            i += 1;
                            break :blk args[i];
                        } else {
                            return .{ .err = try std.fmt.allocPrint(allocator, "option '-{c}' requires an argument", .{flag}) };
                        };
                        switch (flag) {
                            't' => opts.target_path = val,
                            'p' => opts.port = val,
                            'F' => opts.config_file = val,
                            'o' => try ssh_opts.append(allocator, val),
                            else => unreachable,
                        }
                    },
                    'i' => {
                        if (j + 1 < arg.len) {
                            opts.identity_mode = .explicit_file;
                            opts.identity_file = arg[j + 1 ..];
                            j = arg.len - 1;
                        } else if (i + 1 < args.len and !isFlagArg(args[i + 1]) and (opts.host != null or i + 2 < args.len)) {
                            i += 1;
                            opts.identity_mode = .explicit_file;
                            opts.identity_file = args[i];
                        } else {
                            opts.identity_mode = .default_file;
                            opts.identity_file = null;
                        }
                    },
                    else => {
                        return .{ .err = try std.fmt.allocPrint(allocator, "illegal option -- {c}", .{flag}) };
                    },
                }
            }
            continue;
        }

        if (opts.host != null) {
            return .{ .err = try std.fmt.allocPrint(allocator, "unexpected extra argument '{s}'", .{arg}) };
        }
        opts.host = arg;
    }

    if (opts.host == null) {
        return .{ .err = "missing hostname" };
    }

    opts.ssh_options = try ssh_opts.toOwnedSlice(allocator);
    return .{ .ok = opts };
}

pub fn getHomeDir(environ_map: *const Environ.Map) ?[]const u8 {
    if (comptime builtin.os.tag == .windows) {
        if (environ_map.get("USERPROFILE")) |p| if (p.len > 0) return p;
        if (environ_map.get("HOME")) |p| if (p.len > 0) return p;
        return null;
    } else {
        if (environ_map.get("HOME")) |p| if (p.len > 0) return p;
        return null;
    }
}

pub fn expandTilde(allocator: Allocator, environ_map: *const Environ.Map, path: []const u8) Allocator.Error![]const u8 {
    const home = getHomeDir(environ_map) orelse return allocator.dupe(u8, path);
    if (std.mem.eql(u8, path, "~")) {
        return allocator.dupe(u8, home);
    }
    if (std.mem.startsWith(u8, path, "~/") or std.mem.startsWith(u8, path, "~\\")) {
        return std.fs.path.join(allocator, &.{ home, path[2..] });
    }
    return allocator.dupe(u8, path);
}

pub fn ensurePubSuffix(allocator: Allocator, path: []const u8) Allocator.Error![]const u8 {
    if (std.mem.endsWith(u8, path, ".pub")) {
        return allocator.dupe(u8, path);
    }
    return std.fmt.allocPrint(allocator, "{s}.pub", .{path});
}

pub fn parseKeyLines(allocator: Allocator, content: []const u8) Allocator.Error![][]const u8 {
    var list: std.ArrayList([]const u8) = .empty;
    errdefer {
        for (list.items) |item| allocator.free(item);
        list.deinit(allocator);
    }

    var it = std.mem.splitScalar(u8, content, '\n');
    while (it.next()) |raw_line| {
        const line = std.mem.trimEnd(u8, raw_line, "\r \t");
        const trimmed = std.mem.trim(u8, line, " \t");
        if (trimmed.len == 0 or trimmed[0] == '#') continue;
        if (std.mem.indexOf(u8, trimmed, "The agent has no identities") != null) continue;
        try list.append(allocator, try allocator.dupe(u8, line));
    }

    return list.toOwnedSlice(allocator);
}

pub fn isDefaultIdCandidate(name: []const u8) bool {
    return std.mem.startsWith(u8, name, "id") and
        std.mem.endsWith(u8, name, ".pub") and
        !std.mem.endsWith(u8, name, "-cert.pub");
}

pub fn findDefaultIdFile(allocator: Allocator, io: Io, environ_map: *const Environ.Map) !?[]const u8 {
    const home = getHomeDir(environ_map) orelse return null;
    const ssh_dir_path = try std.fs.path.join(allocator, &.{ home, ".ssh" });
    defer allocator.free(ssh_dir_path);

    var ssh_dir = Io.Dir.openDirAbsolute(io, ssh_dir_path, .{ .iterate = true }) catch |err| switch (err) {
        error.FileNotFound, error.NotDir => return null,
        else => return err,
    };
    defer ssh_dir.close(io);

    var best_name: ?[]const u8 = null;
    defer if (best_name) |b| allocator.free(b);
    var best_mtime: i96 = std.math.minInt(i96);

    var it = ssh_dir.iterate();
    while (try it.next(io)) |entry| {
        if (entry.kind != .file and entry.kind != .sym_link) continue;
        if (!isDefaultIdCandidate(entry.name)) continue;

        var f = ssh_dir.openFile(io, entry.name, .{}) catch continue;
        defer f.close(io);
        const st = f.stat(io) catch continue;
        if (st.kind != .file) continue;

        if (best_name == null or st.mtime.nanoseconds > best_mtime) {
            if (best_name) |old| allocator.free(old);
            best_name = try allocator.dupe(u8, entry.name);
            best_mtime = st.mtime.nanoseconds;
        }
    }

    const chosen = best_name orelse return null;
    return try std.fs.path.join(allocator, &.{ ssh_dir_path, chosen });
}

pub fn buildPosixRemoteCommand(allocator: Allocator, shell: RemoteShell) Allocator.Error![]const u8 {
    const body = std.mem.trim(u8, shell.embeddedScript(), " \t\r\n");
    return switch (shell) {
        .auto, .sh, .bash => std.fmt.allocPrint(allocator, "exec sh -c '{s}'", .{body}),
        .zsh => std.fmt.allocPrint(allocator, "exec zsh -c '{s}'", .{body}),
        .fish => std.fmt.allocPrint(allocator, "exec fish -c '{s}'", .{body}),
        else => unreachable,
    };
}

pub fn buildPosixStdinPayload(allocator: Allocator, target_path: []const u8, keys: []const []const u8) Allocator.Error![]u8 {
    var buf: std.ArrayList(u8) = .empty;
    errdefer buf.deinit(allocator);
    try buf.appendSlice(allocator, target_path);
    try buf.append(allocator, '\n');
    for (keys) |k| {
        try buf.appendSlice(allocator, k);
        try buf.append(allocator, '\n');
    }
    return buf.toOwnedSlice(allocator);
}

fn appendPsSingleQuoted(allocator: Allocator, out: *std.ArrayList(u8), s: []const u8) Allocator.Error!void {
    try out.append(allocator, '\'');
    for (s) |c| {
        if (c == '\'') {
            try out.appendSlice(allocator, "''");
        } else {
            try out.append(allocator, c);
        }
    }
    try out.append(allocator, '\'');
}

pub fn buildPowerShellRemoteScript(allocator: Allocator, target_path: []const u8, keys: []const []const u8) Allocator.Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);

    try out.appendSlice(allocator, "& {\n$t = ");
    try appendPsSingleQuoted(allocator, &out, target_path);
    try out.appendSlice(allocator, "\n$keys = @(");
    for (keys, 0..) |k, idx| {
        if (idx > 0) try out.appendSlice(allocator, ", ");
        try appendPsSingleQuoted(allocator, &out, k);
    }
    try out.appendSlice(allocator, ")\n");
    try out.appendSlice(allocator, RemoteShell.powershell.embeddedScript());
    if (out.items.len == 0 or out.items[out.items.len - 1] != '\n') {
        try out.append(allocator, '\n');
    }
    try out.appendSlice(allocator, "}\n");
    return out.toOwnedSlice(allocator);
}

fn appendCmdEscapedEcho(allocator: Allocator, out: *std.ArrayList(u8), text: []const u8) Allocator.Error!void {
    for (text) |c| {
        switch (c) {
            '^', '&', '|', '<', '>', '(', ')' => {
                try out.append(allocator, '^');
                try out.append(allocator, c);
            },
            else => try out.append(allocator, c),
        }
    }
}

pub fn buildCmdRemoteCommand(allocator: Allocator, target_path: []const u8, keys: []const []const u8) Allocator.Error![]u8 {
    var win_target: std.ArrayList(u8) = .empty;
    defer win_target.deinit(allocator);

    var rest = target_path;
    if (std.mem.eql(u8, target_path, "~")) {
        try win_target.appendSlice(allocator, "%USERPROFILE%");
        rest = "";
    } else if (std.mem.startsWith(u8, target_path, "~/") or std.mem.startsWith(u8, target_path, "~\\")) {
        try win_target.appendSlice(allocator, "%USERPROFILE%\\");
        rest = target_path[2..];
    }
    for (rest) |c| {
        try win_target.append(allocator, if (c == '/') '\\' else c);
    }

    const target_str = win_target.items;
    const last_sep = std.mem.lastIndexOfScalar(u8, target_str, '\\');
    const dir_str = if (last_sep) |pos| target_str[0..pos] else "";

    var echo_keys: std.ArrayList(u8) = .empty;
    defer echo_keys.deinit(allocator);
    for (keys, 0..) |k, idx| {
        if (idx > 0) try echo_keys.appendSlice(allocator, " & ");
        try echo_keys.appendSlice(allocator, "echo ");
        try appendCmdEscapedEcho(allocator, &echo_keys, k);
    }

    const tmpl = std.mem.trim(u8, RemoteShell.cmd.embeddedScript(), " \t\r\n");
    var single_line: std.ArrayList(u8) = .empty;
    defer single_line.deinit(allocator);
    var lit = std.mem.splitScalar(u8, tmpl, '\n');
    var first = true;
    while (lit.next()) |line_raw| {
        const line = std.mem.trim(u8, line_raw, "\r");
        if (line.len == 0) continue;
        if (!first) try single_line.appendSlice(allocator, " && ");
        first = false;
        try single_line.appendSlice(allocator, line);
    }

    const step1 = try std.mem.replaceOwned(u8, allocator, single_line.items, "{DIR}", dir_str);
    defer allocator.free(step1);
    const step2 = try std.mem.replaceOwned(u8, allocator, step1, "{ECHO_KEYS}", echo_keys.items);
    defer allocator.free(step2);
    return std.mem.replaceOwned(u8, allocator, step2, "{TARGET}", target_str);
}

pub fn buildNetScreenCommands(allocator: Allocator, keys: []const []const u8) Allocator.Error![][]const u8 {
    const tmpl = RemoteShell.netscreen.embeddedScript();
    var cmds: std.ArrayList([]const u8) = .empty;
    errdefer {
        for (cmds.items) |c| allocator.free(c);
        cmds.deinit(allocator);
    }

    var key_tmpl: []const u8 = "set ssh pka-dsa key {KEY}";
    var save_cmd: []const u8 = "save";
    var line_it = std.mem.splitScalar(u8, tmpl, '\n');
    while (line_it.next()) |raw| {
        const line = std.mem.trim(u8, raw, "\r \t");
        if (line.len == 0) continue;
        if (std.mem.indexOf(u8, line, "{KEY}") != null) {
            key_tmpl = line;
        } else {
            save_cmd = line;
        }
    }

    for (keys) |k| {
        if (!std.mem.startsWith(u8, k, "ssh-dss ")) continue;
        var tok_it = std.mem.tokenizeAny(u8, k, " \t");
        _ = tok_it.next();
        const blob = tok_it.next() orelse continue;
        const cmd = try std.mem.replaceOwned(u8, allocator, key_tmpl, "{KEY}", blob);
        try cmds.append(allocator, cmd);
    }
    if (cmds.items.len > 0) {
        try cmds.append(allocator, try allocator.dupe(u8, save_cmd));
    }
    return cmds.toOwnedSlice(allocator);
}

pub fn mergeAuthorizedKeys(
    allocator: Allocator,
    existing: []const u8,
    new_keys: []const []const u8,
    force: bool,
) Allocator.Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);

    var seen: std.StringHashMapUnmanaged(void) = .empty;
    defer seen.deinit(allocator);

    if (existing.len > 0) {
        try out.appendSlice(allocator, existing);
        if (existing[existing.len - 1] != '\n') {
            try out.append(allocator, '\n');
        }
        var it = std.mem.splitScalar(u8, existing, '\n');
        while (it.next()) |raw| {
            const line = std.mem.trimEnd(u8, raw, "\r");
            if (line.len > 0) {
                try seen.put(allocator, line, {});
            }
        }
    }

    for (new_keys) |k| {
        if (!force and seen.contains(k)) continue;
        try out.appendSlice(allocator, k);
        try out.append(allocator, '\n');
        try seen.put(allocator, k, {});
    }

    return out.toOwnedSlice(allocator);
}

pub fn isAuthFailureOutput(output: []const u8) bool {
    return containsIgnoreCase(output, "Permission denied") or
        containsIgnoreCase(output, "No more authentication methods") or
        containsIgnoreCase(output, "Authentication failed");
}

pub fn detectRemoteFallback(err_output: []const u8) ?RemoteShell {
    if (containsIgnoreCase(err_output, "The term 'exec' is not recognized") or
        containsIgnoreCase(err_output, "The term 'sh' is not recognized") or
        containsIgnoreCase(err_output, "CommandNotFoundException"))
    {
        return .powershell;
    }
    if (containsIgnoreCase(err_output, "'exec' is not recognized") or
        containsIgnoreCase(err_output, "'sh' is not recognized"))
    {
        return .cmd;
    }
    if (containsIgnoreCase(err_output, "unknown keyword")) {
        return .netscreen;
    }
    if (containsIgnoreCase(err_output, "sh: command not found") or
        containsIgnoreCase(err_output, "sh: not found"))
    {
        return .fish;
    }
    return null;
}

pub fn containsIgnoreCase(haystack: []const u8, needle: []const u8) bool {
    if (needle.len == 0) return true;
    if (needle.len > haystack.len) return false;
    var i: usize = 0;
    while (i + needle.len <= haystack.len) : (i += 1) {
        if (std.ascii.eqlIgnoreCase(haystack[i .. i + needle.len], needle)) return true;
    }
    return false;
}

pub fn getTempRoot(environ_map: *const Environ.Map) []const u8 {
    if (comptime builtin.os.tag == .windows) {
        if (environ_map.get("TMP")) |p| if (p.len > 0) return p;
        if (environ_map.get("TEMP")) |p| if (p.len > 0) return p;
        if (environ_map.get("LOCALAPPDATA")) |p| if (p.len > 0) return p;
        return "C:\\Windows\\Temp";
    } else {
        if (environ_map.get("TMPDIR")) |p| if (p.len > 0) return p;
        return "/tmp";
    }
}

pub fn createUniqueTempDir(allocator: Allocator, io: Io, environ_map: *const Environ.Map) ![]const u8 {
    const base = getTempRoot(environ_map);
    var rand_bytes: [8]u8 = undefined;
    io.random(&rand_bytes);
    const hex = std.fmt.bytesToHex(rand_bytes, .lower);
    const dir_name = try std.fmt.allocPrint(allocator, "ssh-copy-id-{s}", .{&hex});
    defer allocator.free(dir_name);

    const full_path = try std.fs.path.join(allocator, &.{ base, dir_name });
    errdefer allocator.free(full_path);

    const perms: Io.Dir.Permissions = if (comptime builtin.os.tag != .windows and std.posix.mode_t != u0)
        Io.Dir.Permissions.fromMode(0o700)
    else
        .default_dir;
    try Io.Dir.createDirAbsolute(io, full_path, perms);
    return full_path;
}

fn isValidHostCandidate(token: []const u8) bool {
    if (token.len == 0) return false;
    for (token) |c| {
        if (c == '*' or c == '?' or c == '!' or c == ' ' or c == '\t') return false;
    }
    return true;
}

fn appendUniqueHost(
    allocator: Allocator,
    seen: *std.StringHashMapUnmanaged(void),
    out: *std.ArrayList([]const u8),
    host: []const u8,
) Allocator.Error!void {
    if (!isValidHostCandidate(host)) return;
    if (seen.contains(host)) return;
    const dup = try allocator.dupe(u8, host);
    errdefer allocator.free(dup);
    try seen.put(allocator, dup, {});
    try out.append(allocator, dup);
}

fn stripSshConfigComment(raw: []const u8) []const u8 {
    var in_quotes = false;
    for (raw, 0..) |c, idx| {
        if (c == '"') {
            in_quotes = !in_quotes;
        } else if (c == '#' and !in_quotes) {
            return raw[0..idx];
        }
    }
    return raw;
}

fn trimQuotes(s: []const u8) []const u8 {
    if (s.len >= 2 and ((s[0] == '"' and s[s.len - 1] == '"') or (s[0] == '\'' and s[s.len - 1] == '\''))) {
        return s[1 .. s.len - 1];
    }
    return s;
}

pub fn parseSshConfigHosts(
    allocator: Allocator,
    content: []const u8,
    seen: *std.StringHashMapUnmanaged(void),
    out: *std.ArrayList([]const u8),
) Allocator.Error!void {
    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw_line| {
        const no_cr = std.mem.trimEnd(u8, raw_line, "\r");
        const no_comment = stripSshConfigComment(no_cr);
        const line = std.mem.trim(u8, no_comment, " \t");
        if (line.len == 0) continue;

        var key_end: usize = 0;
        while (key_end < line.len and line[key_end] != ' ' and line[key_end] != '\t' and line[key_end] != '=') {
            key_end += 1;
        }
        const keyword = line[0..key_end];
        if (!std.ascii.eqlIgnoreCase(keyword, "host")) continue;

        var rest = std.mem.trimStart(u8, line[key_end..], " \t");
        if (rest.len > 0 and rest[0] == '=') {
            rest = std.mem.trimStart(u8, rest[1..], " \t");
        }
        if (rest.len == 0) continue;

        var tok_it = std.mem.tokenizeAny(u8, rest, " \t");
        while (tok_it.next()) |tok| {
            const cleaned = trimQuotes(tok);
            try appendUniqueHost(allocator, seen, out, cleaned);
        }
    }
}

pub fn parseSshConfigIncludes(allocator: Allocator, content: []const u8) Allocator.Error![][]const u8 {
    var includes: std.ArrayList([]const u8) = .empty;
    errdefer {
        for (includes.items) |inc| allocator.free(inc);
        includes.deinit(allocator);
    }

    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw_line| {
        const no_cr = std.mem.trimEnd(u8, raw_line, "\r");
        const no_comment = stripSshConfigComment(no_cr);
        const line = std.mem.trim(u8, no_comment, " \t");
        if (line.len == 0) continue;

        var key_end: usize = 0;
        while (key_end < line.len and line[key_end] != ' ' and line[key_end] != '\t' and line[key_end] != '=') {
            key_end += 1;
        }
        const keyword = line[0..key_end];
        if (!std.ascii.eqlIgnoreCase(keyword, "include")) continue;

        var rest = std.mem.trimStart(u8, line[key_end..], " \t");
        if (rest.len > 0 and rest[0] == '=') {
            rest = std.mem.trimStart(u8, rest[1..], " \t");
        }
        var tok_it = std.mem.tokenizeAny(u8, rest, " \t");
        while (tok_it.next()) |tok| {
            const cleaned = trimQuotes(tok);
            if (cleaned.len > 0) {
                try includes.append(allocator, try allocator.dupe(u8, cleaned));
            }
        }
    }

    return includes.toOwnedSlice(allocator);
}

pub fn parseKnownHostsEntries(
    allocator: Allocator,
    content: []const u8,
    seen: *std.StringHashMapUnmanaged(void),
    out: *std.ArrayList([]const u8),
) Allocator.Error!void {
    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;
        if (line[0] == '#' or line[0] == '@' or line[0] == '|') continue;

        var tok_it = std.mem.tokenizeAny(u8, line, " \t");
        const host_field = tok_it.next() orelse continue;

        var host_it = std.mem.splitScalar(u8, host_field, ',');
        while (host_it.next()) |raw_entry| {
            var entry = raw_entry;
            if (entry.len == 0) continue;
            if (entry[0] == '[') {
                if (std.mem.indexOfScalar(u8, entry, ']')) |close_idx| {
                    entry = entry[1..close_idx];
                } else {
                    continue;
                }
            }
            try appendUniqueHost(allocator, seen, out, entry);
        }
    }
}

pub fn filterHostCandidates(
    allocator: Allocator,
    hosts: []const []const u8,
    prefix: []const u8,
) Allocator.Error![][]const u8 {
    var user_prefix: []const u8 = "";
    var host_prefix: []const u8 = prefix;
    if (std.mem.indexOfScalar(u8, prefix, '@')) |at_idx| {
        user_prefix = prefix[0 .. at_idx + 1];
        host_prefix = prefix[at_idx + 1 ..];
    }

    var filtered: std.ArrayList([]const u8) = .empty;
    errdefer {
        for (filtered.items) |item| allocator.free(item);
        filtered.deinit(allocator);
    }

    for (hosts) |h| {
        if (std.mem.startsWith(u8, h, host_prefix)) {
            const candidate = try std.fmt.allocPrint(allocator, "{s}{s}", .{ user_prefix, h });
            try filtered.append(allocator, candidate);
        }
    }

    return filtered.toOwnedSlice(allocator);
}

fn readFileMaxAbsolute(allocator: Allocator, io: Io, path: []const u8, max_bytes: usize) ?[]u8 {
    var file = Io.Dir.openFileAbsolute(io, path, .{}) catch return null;
    defer file.close(io);

    var reader = file.reader(io, &.{});
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    var chunk: [4096]u8 = undefined;
    while (true) {
        const n = reader.interface.readSliceShort(&chunk) catch return null;
        if (n == 0) break;
        if (out.items.len + n > max_bytes) break;
        out.appendSlice(allocator, chunk[0..n]) catch return null;
    }
    return out.toOwnedSlice(allocator) catch null;
}

fn collectSshIncludeHosts(
    allocator: Allocator,
    io: Io,
    environ_map: *const Environ.Map,
    ssh_dir_path: []const u8,
    pattern: []const u8,
    seen: *std.StringHashMapUnmanaged(void),
    out: *std.ArrayList([]const u8),
) !void {
    const expanded = try expandTilde(allocator, environ_map, pattern);
    defer allocator.free(expanded);

    const resolved = if (std.fs.path.isAbsolute(expanded))
        try allocator.dupe(u8, expanded)
    else
        try std.fs.path.join(allocator, &.{ ssh_dir_path, expanded });
    defer allocator.free(resolved);

    if (std.mem.endsWith(u8, resolved, "/*") or std.mem.endsWith(u8, resolved, "\\*")) {
        const dir_path = resolved[0 .. resolved.len - 2];
        var inc_dir = Io.Dir.openDirAbsolute(io, dir_path, .{ .iterate = true }) catch return;
        defer inc_dir.close(io);

        var it = inc_dir.iterate();
        while (it.next(io) catch null) |entry| {
            if (entry.kind != .file and entry.kind != .sym_link) continue;
            if (entry.name.len == 0 or entry.name[0] == '.') continue;
            const file_path = try std.fs.path.join(allocator, &.{ dir_path, entry.name });
            defer allocator.free(file_path);
            if (readFileMaxAbsolute(allocator, io, file_path, 512 * 1024)) |inc_content| {
                defer allocator.free(inc_content);
                try parseSshConfigHosts(allocator, inc_content, seen, out);
            }
        }
    } else if (std.mem.indexOfAny(u8, resolved, "*?") == null) {
        if (readFileMaxAbsolute(allocator, io, resolved, 512 * 1024)) |inc_content| {
            defer allocator.free(inc_content);
            try parseSshConfigHosts(allocator, inc_content, seen, out);
        }
    }
}

pub fn collectCompletionHosts(
    allocator: Allocator,
    io: Io,
    environ_map: *const Environ.Map,
    prefix: []const u8,
) ![][]const u8 {
    const home = getHomeDir(environ_map) orelse return allocator.alloc([]const u8, 0);
    const ssh_dir_path = try std.fs.path.join(allocator, &.{ home, ".ssh" });
    defer allocator.free(ssh_dir_path);

    var seen: std.StringHashMapUnmanaged(void) = .empty;
    defer seen.deinit(allocator);

    var hosts: std.ArrayList([]const u8) = .empty;
    defer {
        for (hosts.items) |h| allocator.free(h);
        hosts.deinit(allocator);
    }

    const config_path = try std.fs.path.join(allocator, &.{ ssh_dir_path, "config" });
    defer allocator.free(config_path);
    if (readFileMaxAbsolute(allocator, io, config_path, 512 * 1024)) |cfg| {
        defer allocator.free(cfg);
        try parseSshConfigHosts(allocator, cfg, &seen, &hosts);
        const includes = try parseSshConfigIncludes(allocator, cfg);
        defer {
            for (includes) |inc| allocator.free(inc);
            allocator.free(includes);
        }
        for (includes) |inc| {
            try collectSshIncludeHosts(allocator, io, environ_map, ssh_dir_path, inc, &seen, &hosts);
        }
    }

    const known_path = try std.fs.path.join(allocator, &.{ ssh_dir_path, "known_hosts" });
    defer allocator.free(known_path);
    if (readFileMaxAbsolute(allocator, io, known_path, 2 * 1024 * 1024)) |kh| {
        defer allocator.free(kh);
        try parseKnownHostsEntries(allocator, kh, &seen, &hosts);
    }

    return filterHostCandidates(allocator, hosts.items, prefix);
}

fn stringLessThan(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.order(u8, a, b) == .lt;
}

pub fn collectCompletionKeys(
    allocator: Allocator,
    io: Io,
    environ_map: *const Environ.Map,
    prefix: []const u8,
) ![][]const u8 {
    const home = getHomeDir(environ_map) orelse return allocator.alloc([]const u8, 0);
    const ssh_dir_path = try std.fs.path.join(allocator, &.{ home, ".ssh" });
    defer allocator.free(ssh_dir_path);

    var ssh_dir = Io.Dir.openDirAbsolute(io, ssh_dir_path, .{ .iterate = true }) catch |err| switch (err) {
        error.FileNotFound, error.NotDir => return allocator.alloc([]const u8, 0),
        else => return err,
    };
    defer ssh_dir.close(io);

    const use_absolute = std.fs.path.isAbsolute(prefix) or std.mem.startsWith(u8, prefix, home);
    var keys: std.ArrayList([]const u8) = .empty;
    errdefer {
        for (keys.items) |k| allocator.free(k);
        keys.deinit(allocator);
    }

    var it = ssh_dir.iterate();
    while (try it.next(io)) |entry| {
        if (entry.kind != .file and entry.kind != .sym_link) continue;
        if (!std.mem.endsWith(u8, entry.name, ".pub")) continue;
        if (std.mem.endsWith(u8, entry.name, "-cert.pub")) continue;

        const candidate = if (use_absolute)
            try std.fs.path.join(allocator, &.{ ssh_dir_path, entry.name })
        else
            try std.fmt.allocPrint(allocator, "~/.ssh/{s}", .{entry.name});

        if (std.mem.startsWith(u8, candidate, prefix)) {
            try keys.append(allocator, candidate);
        } else {
            allocator.free(candidate);
        }
    }

    std.mem.sort([]const u8, keys.items, {}, stringLessThan);
    return keys.toOwnedSlice(allocator);
}

// ---------------- Unit Tests ----------------

test "RemoteShell.parse and embedded scripts" {
    try std.testing.expectEqual(@as(?RemoteShell, .auto), RemoteShell.parse("auto"));
    try std.testing.expectEqual(@as(?RemoteShell, .sh), RemoteShell.parse("SH"));
    try std.testing.expectEqual(@as(?RemoteShell, .zsh), RemoteShell.parse("zsh"));
    try std.testing.expectEqual(@as(?RemoteShell, .fish), RemoteShell.parse("fish"));
    try std.testing.expectEqual(@as(?RemoteShell, .powershell), RemoteShell.parse("powershell"));
    try std.testing.expectEqual(@as(?RemoteShell, .pwsh), RemoteShell.parse("pwsh"));
    try std.testing.expectEqual(@as(?RemoteShell, .cmd), RemoteShell.parse("cmd"));
    try std.testing.expectEqual(@as(?RemoteShell, .netscreen), RemoteShell.parse("netscreen"));
    try std.testing.expectEqual(@as(?RemoteShell, null), RemoteShell.parse("invalid"));

    inline for (std.enums.values(RemoteShell)) |kind| {
        try std.testing.expect(kind.embeddedScript().len > 10);
    }
}

test "POSIX/zsh/fish embedded remote commands contain no single quotes or backslashes" {
    inline for ([_]RemoteShell{ .sh, .zsh, .fish }) |kind| {
        const body = kind.embeddedScript();
        try std.testing.expect(std.mem.indexOfScalar(u8, body, '\'') == null);
        try std.testing.expect(std.mem.indexOfScalar(u8, body, '\\') == null);
    }
}

test "parseArgs basic flags and ssh options" {
    const gpa = std.testing.allocator;
    const args = &[_][]const u8{
        "ssh-copy-id",
        "-fnxs",
        "-p",
        "2222",
        "-F",
        "/tmp/ssh_cfg",
        "-o",
        "StrictHostKeyChecking=no",
        "-oUserKnownHostsFile=/dev/null",
        "-t",
        ".ssh/custom_keys",
        "alice@example.com",
    };
    const res = try parseArgs(gpa, args);
    switch (res) {
        .ok => |opts| {
            defer gpa.free(opts.ssh_options);
            try std.testing.expect(opts.force);
            try std.testing.expect(opts.dry_run);
            try std.testing.expect(opts.sftp);
            try std.testing.expect(opts.trace);
            try std.testing.expectEqualStrings("2222", opts.port.?);
            try std.testing.expectEqualStrings("/tmp/ssh_cfg", opts.config_file.?);
            try std.testing.expectEqualStrings(".ssh/custom_keys", opts.target_path);
            try std.testing.expectEqualStrings("alice@example.com", opts.host.?);
            try std.testing.expectEqual(@as(usize, 2), opts.ssh_options.len);
            try std.testing.expectEqualStrings("StrictHostKeyChecking=no", opts.ssh_options[0]);
            try std.testing.expectEqualStrings("UserKnownHostsFile=/dev/null", opts.ssh_options[1]);
        },
        else => return error.TestUnexpectedResult,
    }
}

test "parseArgs handles optional -i argument edge cases" {
    const gpa = std.testing.allocator;

    {
        const res = try parseArgs(gpa, &.{ "ssh-copy-id", "-i", "user@host" });
        switch (res) {
            .ok => |opts| {
                defer gpa.free(opts.ssh_options);
                try std.testing.expectEqual(IdentityMode.default_file, opts.identity_mode);
                try std.testing.expectEqual(@as(?[]const u8, null), opts.identity_file);
                try std.testing.expectEqualStrings("user@host", opts.host.?);
            },
            else => return error.TestUnexpectedResult,
        }
    }

    {
        const res = try parseArgs(gpa, &.{ "ssh-copy-id", "-i", "-f", "user@host" });
        switch (res) {
            .ok => |opts| {
                defer gpa.free(opts.ssh_options);
                try std.testing.expectEqual(IdentityMode.default_file, opts.identity_mode);
                try std.testing.expect(opts.force);
                try std.testing.expectEqualStrings("user@host", opts.host.?);
            },
            else => return error.TestUnexpectedResult,
        }
    }

    {
        const res = try parseArgs(gpa, &.{ "ssh-copy-id", "-i", "~/.ssh/id_ed25519", "user@host" });
        switch (res) {
            .ok => |opts| {
                defer gpa.free(opts.ssh_options);
                try std.testing.expectEqual(IdentityMode.explicit_file, opts.identity_mode);
                try std.testing.expectEqualStrings("~/.ssh/id_ed25519", opts.identity_file.?);
                try std.testing.expectEqualStrings("user@host", opts.host.?);
            },
            else => return error.TestUnexpectedResult,
        }
    }

    {
        const res = try parseArgs(gpa, &.{ "ssh-copy-id", "user@host", "-i", "mykey" });
        switch (res) {
            .ok => |opts| {
                defer gpa.free(opts.ssh_options);
                try std.testing.expectEqual(IdentityMode.explicit_file, opts.identity_mode);
                try std.testing.expectEqualStrings("mykey", opts.identity_file.?);
                try std.testing.expectEqualStrings("user@host", opts.host.?);
            },
            else => return error.TestUnexpectedResult,
        }
    }
}

test "parseArgs handles -h, -?, --version, and errors" {
    const gpa = std.testing.allocator;
    try std.testing.expectEqual(ParseOutcome.help, try parseArgs(gpa, &.{ "ssh-copy-id", "-h" }));
    try std.testing.expectEqual(ParseOutcome.help, try parseArgs(gpa, &.{ "ssh-copy-id", "-?" }));
    try std.testing.expectEqual(ParseOutcome.help, try parseArgs(gpa, &.{ "ssh-copy-id", "--help" }));
    try std.testing.expectEqual(ParseOutcome.version, try parseArgs(gpa, &.{ "ssh-copy-id", "--version" }));

    const missing = try parseArgs(gpa, &.{"ssh-copy-id"});
    switch (missing) {
        .err => |msg| try std.testing.expectEqualStrings("missing hostname", msg),
        else => return error.TestUnexpectedResult,
    }
}

test "remote script builders format payloads correctly" {
    const gpa = std.testing.allocator;

    const ps = try buildPowerShellRemoteScript(gpa, ".ssh/authorized_keys", &.{"ssh-ed25519 AAAA user's@host"});
    defer gpa.free(ps);
    try std.testing.expect(std.mem.indexOf(u8, ps, "$t = '.ssh/authorized_keys'") != null);
    try std.testing.expect(std.mem.indexOf(u8, ps, "'ssh-ed25519 AAAA user''s@host'") != null);
    try std.testing.expect(std.mem.indexOf(u8, ps, "UTF8Encoding($false)") != null);

    const cmd = try buildCmdRemoteCommand(gpa, ".ssh/authorized_keys", &.{"ssh-ed25519 AAAA u@h"});
    defer gpa.free(cmd);
    try std.testing.expect(std.mem.indexOf(u8, cmd, "mkdir \".ssh\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, cmd, "(echo ssh-ed25519 AAAA u@h)>> \".ssh\\authorized_keys\"") != null);

    const ns = try buildNetScreenCommands(gpa, &.{ "ssh-ed25519 AAAA u@h", "ssh-dss BBBB dsa@h" });
    defer {
        for (ns) |c| gpa.free(c);
        gpa.free(ns);
    }
    try std.testing.expectEqual(@as(usize, 2), ns.len);
    try std.testing.expectEqualStrings("set ssh pka-dsa key BBBB", ns[0]);
    try std.testing.expectEqualStrings("save", ns[1]);
}

test "mergeAuthorizedKeys appends and deduplicates with LF" {
    const gpa = std.testing.allocator;
    const merged = try mergeAuthorizedKeys(gpa, "ssh-rsa AAAA old", &.{ "ssh-rsa AAAA old", "ssh-ed25519 BBBB new" }, false);
    defer gpa.free(merged);
    try std.testing.expectEqualStrings("ssh-rsa AAAA old\nssh-ed25519 BBBB new\n", merged);
}

test "detectRemoteFallback identifies Windows CMD, PowerShell, and NetScreen" {
    try std.testing.expectEqual(@as(?RemoteShell, .cmd), detectRemoteFallback("'exec' is not recognized as an internal or external command"));
    try std.testing.expectEqual(@as(?RemoteShell, .powershell), detectRemoteFallback("exec : The term 'exec' is not recognized as the name of a cmdlet"));
    try std.testing.expectEqual(@as(?RemoteShell, .netscreen), detectRemoteFallback("unknown keyword sh"));
    try std.testing.expectEqual(@as(?RemoteShell, null), detectRemoteFallback("Permission denied (publickey)."));
}

test "CompletionShell.parse and embedded completion scripts" {
    try std.testing.expectEqual(@as(?CompletionShell, .bash), CompletionShell.parse("bash"));
    try std.testing.expectEqual(@as(?CompletionShell, .zsh), CompletionShell.parse("ZSH"));
    try std.testing.expectEqual(@as(?CompletionShell, .fish), CompletionShell.parse("fish"));
    try std.testing.expectEqual(@as(?CompletionShell, .powershell), CompletionShell.parse("powershell"));
    try std.testing.expectEqual(@as(?CompletionShell, .powershell), CompletionShell.parse("pwsh"));
    try std.testing.expectEqual(@as(?CompletionShell, null), CompletionShell.parse("cmd"));

    inline for (std.enums.values(CompletionShell)) |sh| {
        try std.testing.expect(sh.script().len > 100);
    }
}

test "parseArgs and parseCompleteArgs handle _complete subcommand" {
    const gpa = std.testing.allocator;

    switch (try parseArgs(gpa, &.{ "ssh-copy-id", "_complete", "bash" })) {
        .complete => |cmd| try std.testing.expectEqual(CompleteCommand{ .script = .bash }, cmd),
        else => return error.TestUnexpectedResult,
    }
    switch (try parseArgs(gpa, &.{ "ssh-copy-id", "_complete", "--help" })) {
        .complete => |cmd| try std.testing.expectEqual(CompleteCommand.help, cmd),
        else => return error.TestUnexpectedResult,
    }
    switch (try parseArgs(gpa, &.{ "ssh-copy-id", "_complete", "--hosts", "alice@ex" })) {
        .complete => |cmd| switch (cmd) {
            .hosts => |p| try std.testing.expectEqualStrings("alice@ex", p),
            else => return error.TestUnexpectedResult,
        },
        else => return error.TestUnexpectedResult,
    }
    switch (try parseArgs(gpa, &.{ "ssh-copy-id", "_complete", "--keys" })) {
        .complete => |cmd| switch (cmd) {
            .keys => |p| try std.testing.expectEqualStrings("", p),
            else => return error.TestUnexpectedResult,
        },
        else => return error.TestUnexpectedResult,
    }
    switch (try parseArgs(gpa, &.{ "ssh-copy-id", "_complete", "--install", "--system", "zsh" })) {
        .complete => |cmd| switch (cmd) {
            .install => |cfg| {
                try std.testing.expectEqual(complete_install.InstallTarget.zsh, cfg.target);
                try std.testing.expectEqual(complete_install.InstallScope.system, cfg.scope);
            },
            else => return error.TestUnexpectedResult,
        },
        else => return error.TestUnexpectedResult,
    }
    switch (try parseArgs(gpa, &.{ "ssh-copy-id", "_complete", "--install=all" })) {
        .complete => |cmd| switch (cmd) {
            .install => |cfg| {
                try std.testing.expectEqual(complete_install.InstallTarget.all, cfg.target);
                try std.testing.expectEqual(complete_install.InstallScope.user, cfg.scope);
            },
            else => return error.TestUnexpectedResult,
        },
        else => return error.TestUnexpectedResult,
    }
    switch (try parseArgs(gpa, &.{ "ssh-copy-id", "_complete" })) {
        .complete => |cmd| switch (cmd) {
            .err => {},
            else => return error.TestUnexpectedResult,
        },
        else => return error.TestUnexpectedResult,
    }
    switch (try parseArgs(gpa, &.{ "ssh-copy-id", "_complete", "--user" })) {
        .complete => |cmd| switch (cmd) {
            .err => {},
            else => return error.TestUnexpectedResult,
        },
        else => return error.TestUnexpectedResult,
    }
}

test "SSH config and known_hosts completion host discovery" {
    const gpa = std.testing.allocator;
    var seen: std.StringHashMapUnmanaged(void) = .empty;
    defer seen.deinit(gpa);
    var hosts: std.ArrayList([]const u8) = .empty;
    defer {
        for (hosts.items) |h| gpa.free(h);
        hosts.deinit(gpa);
    }

    const cfg =
        \\# comment
        \\Include conf.d/*.conf
        \\Host alpha "beta" *.internal !ignored
        \\  HostName 10.0.0.1
        \\Host=gamma # inline comment
    ;
    try parseSshConfigHosts(gpa, cfg, &seen, &hosts);

    const includes = try parseSshConfigIncludes(gpa, cfg);
    defer {
        for (includes) |inc| gpa.free(inc);
        gpa.free(includes);
    }
    try std.testing.expectEqual(@as(usize, 1), includes.len);
    try std.testing.expectEqualStrings("conf.d/*.conf", includes[0]);

    const kh =
        \\# known hosts
        \\|1|hashed|entry ssh-ed25519 AAAA
        \\@revoked revoked.example.com ssh-ed25519 AAAA
        \\delta,[epsilon.local]:2222,alpha ssh-ed25519 AAAA
    ;
    try parseKnownHostsEntries(gpa, kh, &seen, &hosts);

    try std.testing.expectEqual(@as(usize, 5), hosts.items.len);
    try std.testing.expectEqualStrings("alpha", hosts.items[0]);
    try std.testing.expectEqualStrings("beta", hosts.items[1]);
    try std.testing.expectEqualStrings("gamma", hosts.items[2]);
    try std.testing.expectEqualStrings("delta", hosts.items[3]);
    try std.testing.expectEqualStrings("epsilon.local", hosts.items[4]);

    const filtered = try filterHostCandidates(gpa, hosts.items, "alice@e");
    defer {
        for (filtered) |f| gpa.free(f);
        gpa.free(filtered);
    }
    try std.testing.expectEqual(@as(usize, 1), filtered.len);
    try std.testing.expectEqualStrings("alice@epsilon.local", filtered[0]);
}

comptime {
    _ = complete_install;
}
