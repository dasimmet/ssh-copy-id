const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const Environ = std.process.Environ;

pub const InstallTarget = enum {
    auto,
    all,
    bash,
    zsh,
    fish,
    powershell,

    pub fn parse(raw: []const u8) ?InstallTarget {
        var buf: [16]u8 = undefined;
        if (raw.len == 0 or raw.len > buf.len) return null;
        for (raw, 0..) |c, idx| {
            buf[idx] = std.ascii.toLower(c);
        }
        const s = buf[0..raw.len];
        if (std.mem.eql(u8, s, "auto")) return .auto;
        if (std.mem.eql(u8, s, "all")) return .all;
        if (std.mem.eql(u8, s, "bash")) return .bash;
        if (std.mem.eql(u8, s, "zsh")) return .zsh;
        if (std.mem.eql(u8, s, "fish")) return .fish;
        if (std.mem.eql(u8, s, "powershell") or std.mem.eql(u8, s, "pwsh")) return .powershell;
        return null;
    }
};

pub const InstallScope = enum {
    user,
    system,
};

pub const InstallConfig = struct {
    target: InstallTarget = .auto,
    scope: InstallScope = .user,
};

pub const ShellScripts = struct {
    bash: []const u8,
    zsh: []const u8,
    fish: []const u8,
    powershell: []const u8,
};

const ShellKind = enum {
    bash,
    zsh,
    fish,
    powershell,

    fn scriptFor(self: ShellKind, scripts: ShellScripts) []const u8 {
        return switch (self) {
            .bash => scripts.bash,
            .zsh => scripts.zsh,
            .fish => scripts.fish,
            .powershell => scripts.powershell,
        };
    }
};

fn pathBasename(path: []const u8) []const u8 {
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

pub fn detectCurrentShell(environ_map: *const Environ.Map) ?InstallTarget {
    if (environ_map.get("SHELL")) |shell_env| {
        if (shell_env.len > 0) {
            const base = pathBasename(shell_env);
            const stripped = if (std.mem.endsWith(u8, base, ".exe")) base[0 .. base.len - 4] else base;
            if (InstallTarget.parse(stripped)) |t| {
                if (t != .auto and t != .all) return t;
            }
        }
    }
    if (comptime builtin.os.tag == .windows) {
        return .powershell;
    }
    return null;
}

fn getHomeDir(environ_map: *const Environ.Map) ?[]const u8 {
    if (comptime builtin.os.tag == .windows) {
        if (environ_map.get("USERPROFILE")) |p| if (p.len > 0) return p;
        if (environ_map.get("HOME")) |p| if (p.len > 0) return p;
        return null;
    } else {
        if (environ_map.get("HOME")) |p| if (p.len > 0) return p;
        return null;
    }
}

fn dirExists(io: Io, abs_path: []const u8) bool {
    var d = Io.Dir.openDirAbsolute(io, abs_path, .{}) catch return false;
    d.close(io);
    return true;
}

fn fileExists(io: Io, abs_path: []const u8) bool {
    const f = Io.Dir.openFileAbsolute(io, abs_path, .{}) catch return false;
    f.close(io);
    return true;
}

fn readFileSmall(io: Io, allocator: Allocator, abs_path: []const u8, max_bytes: usize) ?[]u8 {
    const file = Io.Dir.openFileAbsolute(io, abs_path, .{}) catch return null;
    defer file.close(io);
    var reader = file.reader(io, &.{});
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    var chunk: [4096]u8 = undefined;
    while (true) {
        const n = reader.interface.readSliceShort(&chunk) catch return null;
        if (n == 0) break;
        if (out.items.len + n > max_bytes) return null;
        out.appendSlice(allocator, chunk[0..n]) catch return null;
    }
    return out.toOwnedSlice(allocator) catch null;
}

fn writeTextFileAbsolute(io: Io, abs_path: []const u8, content: []const u8) !void {
    const parent = std.fs.path.dirname(abs_path) orelse return error.InvalidPath;
    const name = std.fs.path.basename(abs_path);
    var dir = try Io.Dir.cwd().createDirPathOpen(io, parent, .{});
    defer dir.close(io);
    try dir.writeFile(io, .{ .sub_path = name, .data = content });
}

pub fn appendLineIfMissing(
    allocator: Allocator,
    io: Io,
    abs_path: []const u8,
    line: []const u8,
) !bool {
    const existing = readFileSmall(io, allocator, abs_path, 4 * 1024 * 1024);
    defer if (existing) |e| allocator.free(e);

    if (existing) |content| {
        if (std.mem.indexOf(u8, content, line) != null) {
            return false;
        }
    }

    var buf: std.ArrayList(u8) = .empty;
    defer buf.deinit(allocator);
    if (existing) |content| {
        try buf.appendSlice(allocator, content);
        if (content.len > 0 and content[content.len - 1] != '\n') {
            try buf.append(allocator, '\n');
        }
    }
    try buf.appendSlice(allocator, line);
    try buf.append(allocator, '\n');

    try writeTextFileAbsolute(io, abs_path, buf.items);
    return true;
}

fn firstExistingDir(io: Io, candidates: []const []const u8) []const u8 {
    for (candidates) |c| {
        if (dirExists(io, c)) return c;
    }
    return candidates[0];
}

fn getXdgDataHome(allocator: Allocator, environ_map: *const Environ.Map, home: []const u8) ![]const u8 {
    if (environ_map.get("XDG_DATA_HOME")) |v| {
        if (v.len > 0) return allocator.dupe(u8, v);
    }
    return std.fs.path.join(allocator, &.{ home, ".local", "share" });
}

fn getXdgConfigHome(allocator: Allocator, environ_map: *const Environ.Map, home: []const u8) ![]const u8 {
    if (environ_map.get("XDG_CONFIG_HOME")) |v| {
        if (v.len > 0) return allocator.dupe(u8, v);
    }
    return std.fs.path.join(allocator, &.{ home, ".config" });
}

fn appendSingleQuotedPs(allocator: Allocator, out: *std.ArrayList(u8), path: []const u8) !void {
    try out.append(allocator, '\'');
    for (path) |c| {
        if (c == '\'') {
            try out.appendSlice(allocator, "''");
        } else {
            try out.append(allocator, c);
        }
    }
    try out.append(allocator, '\'');
}

fn resolveWindowsDocsDir(
    allocator: Allocator,
    io: Io,
    environ_map: *const Environ.Map,
    home: []const u8,
) ![]const u8 {
    const user_docs = try std.fs.path.join(allocator, &.{ home, "Documents" });
    if (environ_map.get("OneDrive")) |od| {
        if (od.len > 0) {
            const od_docs = try std.fs.path.join(allocator, &.{ od, "Documents" });
            const od_ps5 = try std.fs.path.join(allocator, &.{ od_docs, "WindowsPowerShell" });
            defer allocator.free(od_ps5);
            const od_ps7 = try std.fs.path.join(allocator, &.{ od_docs, "PowerShell" });
            defer allocator.free(od_ps7);
            if (dirExists(io, od_ps5) or dirExists(io, od_ps7)) {
                allocator.free(user_docs);
                return od_docs;
            }
            allocator.free(od_docs);
        }
    }
    return user_docs;
}

pub fn installShellCompletion(
    allocator: Allocator,
    io: Io,
    environ_map: *const Environ.Map,
    config: InstallConfig,
    scripts: ShellScripts,
    report: *std.ArrayList(u8),
) !void {
    var shells: std.ArrayList(ShellKind) = .empty;
    defer shells.deinit(allocator);

    switch (config.target) {
        .bash => try shells.append(allocator, .bash),
        .zsh => try shells.append(allocator, .zsh),
        .fish => try shells.append(allocator, .fish),
        .powershell => try shells.append(allocator, .powershell),
        .auto => {
            const detected = detectCurrentShell(environ_map) orelse return error.ShellNotDetected;
            switch (detected) {
                .bash => try shells.append(allocator, .bash),
                .zsh => try shells.append(allocator, .zsh),
                .fish => try shells.append(allocator, .fish),
                .powershell => try shells.append(allocator, .powershell),
                else => return error.ShellNotDetected,
            }
        },
        .all => {
            if (comptime builtin.os.tag == .windows) {
                try shells.append(allocator, .powershell);
                if (getHomeDir(environ_map)) |home| {
                    const bashrc = try std.fs.path.join(allocator, &.{ home, ".bashrc" });
                    defer allocator.free(bashrc);
                    if (fileExists(io, bashrc)) {
                        try shells.append(allocator, .bash);
                    }
                }
            } else {
                try shells.append(allocator, .bash);
                try shells.append(allocator, .zsh);
                try shells.append(allocator, .fish);
                if (getHomeDir(environ_map)) |home| {
                    const cfg_home = try getXdgConfigHome(allocator, environ_map, home);
                    defer allocator.free(cfg_home);
                    const ps_dir = try std.fs.path.join(allocator, &.{ cfg_home, "powershell" });
                    defer allocator.free(ps_dir);
                    if (dirExists(io, ps_dir)) {
                        try shells.append(allocator, .powershell);
                    }
                }
            }
        },
    }

    for (shells.items) |sh| {
        try installOneShell(allocator, io, environ_map, sh, config.scope, scripts, report);
    }
}

fn installOneShell(
    allocator: Allocator,
    io: Io,
    environ_map: *const Environ.Map,
    sh: ShellKind,
    scope: InstallScope,
    scripts: ShellScripts,
    report: *std.ArrayList(u8),
) !void {
    const script_body = sh.scriptFor(scripts);

    if (scope == .system) {
        if (comptime builtin.os.tag == .windows) {
            return error.SystemScopeUnsupportedOnWindows;
        }
        switch (sh) {
            .bash => {
                const dir = firstExistingDir(io, &.{
                    "/usr/local/share/bash-completion/completions",
                    "/usr/share/bash-completion/completions",
                    "/opt/homebrew/share/bash-completion/completions",
                    "/opt/homebrew/etc/bash_completion.d",
                });
                const dest = try std.fs.path.join(allocator, &.{ dir, "ssh-copy-id" });
                defer allocator.free(dest);
                try writeTextFileAbsolute(io, dest, script_body);
                const msg = try std.fmt.allocPrint(allocator, "Installed bash completion to {s}\n", .{dest});
                defer allocator.free(msg);
                try report.appendSlice(allocator, msg);
            },
            .zsh => {
                const dir = firstExistingDir(io, &.{
                    "/usr/local/share/zsh/site-functions",
                    "/opt/homebrew/share/zsh/site-functions",
                    "/usr/share/zsh/site-functions",
                });
                const dest = try std.fs.path.join(allocator, &.{ dir, "_ssh-copy-id" });
                defer allocator.free(dest);
                try writeTextFileAbsolute(io, dest, script_body);
                const msg = try std.fmt.allocPrint(allocator, "Installed zsh completion to {s}\n", .{dest});
                defer allocator.free(msg);
                try report.appendSlice(allocator, msg);
            },
            .fish => {
                const dir = firstExistingDir(io, &.{
                    "/usr/local/share/fish/vendor_completions.d",
                    "/usr/share/fish/vendor_completions.d",
                    "/opt/homebrew/share/fish/vendor_completions.d",
                });
                const dest = try std.fs.path.join(allocator, &.{ dir, "ssh-copy-id.fish" });
                defer allocator.free(dest);
                try writeTextFileAbsolute(io, dest, script_body);
                const msg = try std.fmt.allocPrint(allocator, "Installed fish completion to {s}\n", .{dest});
                defer allocator.free(msg);
                try report.appendSlice(allocator, msg);
            },
            .powershell => {
                const dest = "/usr/local/share/powershell/completions/ssh-copy-id.ps1";
                try writeTextFileAbsolute(io, dest, script_body);
                const msg = try std.fmt.allocPrint(allocator, "Installed PowerShell completion to {s}\n", .{dest});
                defer allocator.free(msg);
                try report.appendSlice(allocator, msg);
            },
        }
        return;
    }

    const home = getHomeDir(environ_map) orelse return error.HomeDirNotFound;
    switch (sh) {
        .bash => {
            const data_home = try getXdgDataHome(allocator, environ_map, home);
            defer allocator.free(data_home);
            const dest = try std.fs.path.join(allocator, &.{ data_home, "bash-completion", "completions", "ssh-copy-id" });
            defer allocator.free(dest);
            try writeTextFileAbsolute(io, dest, script_body);
            const msg = try std.fmt.allocPrint(allocator, "Installed bash completion to {s}\n", .{dest});
            defer allocator.free(msg);
            try report.appendSlice(allocator, msg);

            const bashrc = try std.fs.path.join(allocator, &.{ home, ".bashrc" });
            defer allocator.free(bashrc);
            const bash_profile = try std.fs.path.join(allocator, &.{ home, ".bash_profile" });
            defer allocator.free(bash_profile);
            const rc_path = if (fileExists(io, bashrc) or !fileExists(io, bash_profile)) bashrc else bash_profile;
            const hook = "[ -f \"${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions/ssh-copy-id\" ] && . \"${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions/ssh-copy-id\"";
            if (try appendLineIfMissing(allocator, io, rc_path, hook)) {
                const rc_msg = try std.fmt.allocPrint(allocator, "Enabled bash completion in {s}\n", .{rc_path});
                defer allocator.free(rc_msg);
                try report.appendSlice(allocator, rc_msg);
            }
        },
        .zsh => {
            const data_home = try getXdgDataHome(allocator, environ_map, home);
            defer allocator.free(data_home);
            const dest = try std.fs.path.join(allocator, &.{ data_home, "zsh", "site-functions", "_ssh-copy-id" });
            defer allocator.free(dest);
            try writeTextFileAbsolute(io, dest, script_body);
            const msg = try std.fmt.allocPrint(allocator, "Installed zsh completion to {s}\n", .{dest});
            defer allocator.free(msg);
            try report.appendSlice(allocator, msg);

            const zdotdir = environ_map.get("ZDOTDIR") orelse home;
            const zshrc = try std.fs.path.join(allocator, &.{ zdotdir, ".zshrc" });
            defer allocator.free(zshrc);
            const hook = "[ -f \"${XDG_DATA_HOME:-$HOME/.local/share}/zsh/site-functions/_ssh-copy-id\" ] && fpath=(\"${XDG_DATA_HOME:-$HOME/.local/share}/zsh/site-functions\" $fpath) && { (( $+functions[compdef] )) || { autoload -Uz compinit && compinit; }; } && . \"${XDG_DATA_HOME:-$HOME/.local/share}/zsh/site-functions/_ssh-copy-id\"";
            if (try appendLineIfMissing(allocator, io, zshrc, hook)) {
                const rc_msg = try std.fmt.allocPrint(allocator, "Enabled zsh completion in {s}\n", .{zshrc});
                defer allocator.free(rc_msg);
                try report.appendSlice(allocator, rc_msg);
            }
        },
        .fish => {
            const cfg_home = try getXdgConfigHome(allocator, environ_map, home);
            defer allocator.free(cfg_home);
            const dest = try std.fs.path.join(allocator, &.{ cfg_home, "fish", "completions", "ssh-copy-id.fish" });
            defer allocator.free(dest);
            try writeTextFileAbsolute(io, dest, script_body);
            const msg = try std.fmt.allocPrint(allocator, "Installed fish completion to {s}\n", .{dest});
            defer allocator.free(msg);
            try report.appendSlice(allocator, msg);
        },
        .powershell => {
            if (comptime builtin.os.tag == .windows) {
                const local_app_data = if (environ_map.get("LOCALAPPDATA")) |p|
                    try allocator.dupe(u8, p)
                else
                    try std.fs.path.join(allocator, &.{ home, "AppData", "Local" });
                defer allocator.free(local_app_data);

                const dest = try std.fs.path.join(allocator, &.{ local_app_data, "ssh-copy-id", "completions", "ssh-copy-id.ps1" });
                defer allocator.free(dest);
                try writeTextFileAbsolute(io, dest, script_body);
                const msg = try std.fmt.allocPrint(allocator, "Installed PowerShell completion to {s}\n", .{dest});
                defer allocator.free(msg);
                try report.appendSlice(allocator, msg);

                var hook_buf: std.ArrayList(u8) = .empty;
                defer hook_buf.deinit(allocator);
                try hook_buf.appendSlice(allocator, "if (Test-Path ");
                try appendSingleQuotedPs(allocator, &hook_buf, dest);
                try hook_buf.appendSlice(allocator, ") { . ");
                try appendSingleQuotedPs(allocator, &hook_buf, dest);
                try hook_buf.appendSlice(allocator, " }");

                const docs_dir = try resolveWindowsDocsDir(allocator, io, environ_map, home);
                defer allocator.free(docs_dir);
                const ps5_dir = try std.fs.path.join(allocator, &.{ docs_dir, "WindowsPowerShell" });
                defer allocator.free(ps5_dir);
                const ps7_dir = try std.fs.path.join(allocator, &.{ docs_dir, "PowerShell" });
                defer allocator.free(ps7_dir);

                const ps7_exists = dirExists(io, ps7_dir);
                const ps5_exists = dirExists(io, ps5_dir);

                if (ps5_exists or !ps7_exists) {
                    const prof5 = try std.fs.path.join(allocator, &.{ ps5_dir, "Microsoft.PowerShell_profile.ps1" });
                    defer allocator.free(prof5);
                    if (try appendLineIfMissing(allocator, io, prof5, hook_buf.items)) {
                        const rc_msg = try std.fmt.allocPrint(allocator, "Enabled PowerShell completion in {s}\n", .{prof5});
                        defer allocator.free(rc_msg);
                        try report.appendSlice(allocator, rc_msg);
                    }
                }
                if (ps7_exists) {
                    const prof7 = try std.fs.path.join(allocator, &.{ ps7_dir, "Microsoft.PowerShell_profile.ps1" });
                    defer allocator.free(prof7);
                    if (try appendLineIfMissing(allocator, io, prof7, hook_buf.items)) {
                        const rc_msg = try std.fmt.allocPrint(allocator, "Enabled PowerShell completion in {s}\n", .{prof7});
                        defer allocator.free(rc_msg);
                        try report.appendSlice(allocator, rc_msg);
                    }
                }
            } else {
                const cfg_home = try getXdgConfigHome(allocator, environ_map, home);
                defer allocator.free(cfg_home);
                const dest = try std.fs.path.join(allocator, &.{ cfg_home, "powershell", "completions", "ssh-copy-id.ps1" });
                defer allocator.free(dest);
                try writeTextFileAbsolute(io, dest, script_body);
                const msg = try std.fmt.allocPrint(allocator, "Installed PowerShell completion to {s}\n", .{dest});
                defer allocator.free(msg);
                try report.appendSlice(allocator, msg);

                const prof = try std.fs.path.join(allocator, &.{ cfg_home, "powershell", "Microsoft.PowerShell_profile.ps1" });
                defer allocator.free(prof);
                var hook_buf: std.ArrayList(u8) = .empty;
                defer hook_buf.deinit(allocator);
                try hook_buf.appendSlice(allocator, "if (Test-Path ");
                try appendSingleQuotedPs(allocator, &hook_buf, dest);
                try hook_buf.appendSlice(allocator, ") { . ");
                try appendSingleQuotedPs(allocator, &hook_buf, dest);
                try hook_buf.appendSlice(allocator, " }");
                if (try appendLineIfMissing(allocator, io, prof, hook_buf.items)) {
                    const rc_msg = try std.fmt.allocPrint(allocator, "Enabled PowerShell completion in {s}\n", .{prof});
                    defer allocator.free(rc_msg);
                    try report.appendSlice(allocator, rc_msg);
                }
            }
        },
    }
}

// ---------------- Unit Tests ----------------

test "InstallTarget.parse handles shell aliases" {
    try std.testing.expectEqual(@as(?InstallTarget, .auto), InstallTarget.parse("auto"));
    try std.testing.expectEqual(@as(?InstallTarget, .all), InstallTarget.parse("ALL"));
    try std.testing.expectEqual(@as(?InstallTarget, .bash), InstallTarget.parse("bash"));
    try std.testing.expectEqual(@as(?InstallTarget, .zsh), InstallTarget.parse("ZSH"));
    try std.testing.expectEqual(@as(?InstallTarget, .fish), InstallTarget.parse("fish"));
    try std.testing.expectEqual(@as(?InstallTarget, .powershell), InstallTarget.parse("powershell"));
    try std.testing.expectEqual(@as(?InstallTarget, .powershell), InstallTarget.parse("pwsh"));
    try std.testing.expectEqual(@as(?InstallTarget, null), InstallTarget.parse("sh"));
}

test "detectCurrentShell inspects SHELL env var" {
    const gpa = std.testing.allocator;
    var env = Environ.Map.init(gpa);
    defer env.deinit();

    try env.put("SHELL", "/usr/bin/zsh");
    try std.testing.expectEqual(@as(?InstallTarget, .zsh), detectCurrentShell(&env));

    try env.put("SHELL", "C:\\Program Files\\Git\\usr\\bin\\bash.exe");
    try std.testing.expectEqual(@as(?InstallTarget, .bash), detectCurrentShell(&env));
}

test "installShellCompletion writes completion files and idempotent rc hooks" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const tmp_abs = try tmp.dir.realPathFileAlloc(io, ".", gpa);
    defer gpa.free(tmp_abs);

    var env = Environ.Map.init(gpa);
    defer env.deinit();
    try env.put("USERPROFILE", tmp_abs);
    try env.put("HOME", tmp_abs);
    try env.put("LOCALAPPDATA", tmp_abs);
    const xdg_cfg = try std.fs.path.join(gpa, &.{ tmp_abs, ".config" });
    defer gpa.free(xdg_cfg);
    try env.put("XDG_CONFIG_HOME", xdg_cfg);
    const xdg_data = try std.fs.path.join(gpa, &.{ tmp_abs, ".local", "share" });
    defer gpa.free(xdg_data);
    try env.put("XDG_DATA_HOME", xdg_data);

    const scripts: ShellScripts = .{
        .bash = "# bash\n",
        .zsh = "# zsh\n",
        .fish = "# fish\n",
        .powershell = "# ps\n",
    };

    var report1: std.ArrayList(u8) = .empty;
    defer report1.deinit(gpa);
    try installShellCompletion(gpa, io, &env, .{ .target = .bash, .scope = .user }, scripts, &report1);
    try installShellCompletion(gpa, io, &env, .{ .target = .fish, .scope = .user }, scripts, &report1);
    try installShellCompletion(gpa, io, &env, .{ .target = .powershell, .scope = .user }, scripts, &report1);

    try std.testing.expect(std.mem.indexOf(u8, report1.items, "Installed bash completion") != null);
    try std.testing.expect(std.mem.indexOf(u8, report1.items, "Enabled bash completion") != null);
    try std.testing.expect(std.mem.indexOf(u8, report1.items, "Installed fish completion") != null);
    try std.testing.expect(std.mem.indexOf(u8, report1.items, "Installed PowerShell completion") != null);

    // Second run must be idempotent for rc hooks
    var report2: std.ArrayList(u8) = .empty;
    defer report2.deinit(gpa);
    try installShellCompletion(gpa, io, &env, .{ .target = .bash, .scope = .user }, scripts, &report2);
    try std.testing.expect(std.mem.indexOf(u8, report2.items, "Enabled bash completion") == null);
}
