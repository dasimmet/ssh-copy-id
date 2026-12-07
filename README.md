# ssh-copy-id

A cross-platform Zig implementation of [`ssh-copy-id(1)`](https://man7.org/linux/man-pages/man1/ssh-copy-id.1.html) that uses the system `ssh`, `ssh-add`, and `sftp` commands and embeds remote-side installation scripts for multiple target shells and operating systems.

Visit [https://dasimmet.github.io/ssh-copy-id/](https://dasimmet.github.io/ssh-copy-id/) for setup instructions.

## Features

- **Cross-platform native binary**: Built with Zig (`0.17.1+`) using `std.process` and `std.Io`; works across Windows, Linux, macOS, FreeBSD, OpenBSD, NetBSD, and other Zig-supported targets without running shell scripts locally.
- **Compatible CLI**: Implements standard Linux `ssh-copy-id(1)` flags and behavior:
  - `-i [identity_file]` — Install keys from `identity_file` (appends `.pub` if omitted), or use `default_ID_file` (`~/.ssh/id*.pub`, newest non-certificate file) when `identity_file` is omitted. Without `-i`, queries `ssh-add -L` first and falls back to `default_ID_file`.
  - `-f` — Force mode: skip checking whether keys are already installed on the remote host.
  - `-n` — Dry-run: print keys that would be installed without modifying the remote host.
  - `-s` — SFTP mode: download, update, and upload the remote `authorized_keys` file via `sftp`.
  - `-x` — Debug trace: print `ssh-add`, `ssh`, and `sftp` invocations to `stderr`.
  - `-t target_path` — Remote path to update (defaults to `.ssh/authorized_keys`).
  - `-p port` — Remote SSH/SFTP port (`-p` for `ssh`, `-P` for `sftp`).
  - `-F ssh_config` — Pass SSH configuration file through to `ssh`/`sftp`.
  - `-o ssh_option` — Pass SSH option through to `ssh`/`sftp` (repeatable).
  - `-h`, `-?`, `--help` — Print usage and option summary.
  - `--version` — Print embedded version string.
  - `--remote-shell <shell>` — Override remote target detection (`auto`, `sh`, `bash`, `zsh`, `fish`, `powershell`, `pwsh`, `cmd`, `netscreen`).
  - `_complete <shell>` — Print or install shell completion scripts (`bash`, `zsh`, `fish`, `powershell`, `pwsh`).
- **Compiled-in embedded remote scripts** (`@embedFile`):
  - [remote_posix.sh](src/scripts/remote_posix.sh) — POSIX `sh` script (`sh`, `dash`, `ash`, `bash`, `ksh`, plus `zsh`/`fish`/`csh` via `exec sh -c`), handles `~/` expansion, `umask 077`, trailing newline normalization, and SELinux `restorecon`.
  - [remote_zsh.zsh](src/scripts/remote_zsh.zsh) — Zsh-native remote script.
  - [remote_fish.fish](src/scripts/remote_fish.fish) — Fish-native remote script.
  - [remote_powershell.ps1](src/scripts/remote_powershell.ps1) — PowerShell remote script for Windows OpenSSH (`powershell.exe` 5.1 / `pwsh` 7+), writes UTF-8 without BOM.
  - [remote_cmd.cmd](src/scripts/remote_cmd.cmd) — Windows `cmd.exe` fallback template.
  - [remote_netscreen.txt](src/scripts/remote_netscreen.txt) — NetScreen ScreenOS (`set ssh pka-dsa key ...` / `save`) command template.


## Building

Requires Zig `0.17.1` (matching `build.zig.zon`):

```sh
zig build
```

The binary is installed to `zig-out/bin/ssh-copy-id` (`zig-out/bin/ssh-copy-id.exe` on Windows). Pass `-Dversion-string=<version>` to override the embedded Git version string.

### Cross-compiling

```sh
zig build -Dtarget=x86_64-linux-gnu
zig build -Dtarget=aarch64-linux-musl
zig build -Dtarget=aarch64-macos
zig build -Dtarget=x86_64-freebsd
zig build -Dtarget=x86_64-openbsd
zig build -Dtarget=x86_64-netbsd
zig build -Dtarget=x86_64-windows
```

## Usage

```sh
ssh-copy-id [-h|-?|-f|-n|-s|-x] [-i [identity_file]] [-t target_path] [-F ssh_config] [[-o ssh_option] ...] [-p port] [user@]hostname
```

Examples:

```sh
# Install default or ssh-agent key(s) on a Linux/macOS/BSD/Windows host
ssh-copy-id user@example.com

# Install a specific key on a custom port
ssh-copy-id -i ~/.ssh/id_ed25519.pub -p 2222 user@example.com

# Dry-run without modifying the remote server
ssh-copy-id -n -i ~/.ssh/id_ed25519 user@example.com

# Install via SFTP when remote shell execution is restricted
ssh-copy-id -s user@example.com
```

### Shell completion

The `install.sh` and `install.ps1` installers can optionally set up shell completion when passed `--completions` (or `--completions=<shell>`) / `-Completions`.

With just the `ssh-copy-id` binary installed, you can set up completion automatically:

```sh
ssh-copy-id _complete --install
```

Or configure your shell manually using `ssh-copy-id _complete <shell>`:

```sh
# Bash (~/.bashrc)
eval "$(ssh-copy-id _complete bash)"

# Zsh (~/.zshrc, after compinit)
eval "$(ssh-copy-id _complete zsh)"

# Fish
mkdir -p ~/.config/fish/completions
ssh-copy-id _complete fish > ~/.config/fish/completions/ssh-copy-id.fish
```

```powershell
# PowerShell ($PROFILE)
ssh-copy-id _complete powershell | Out-String | Invoke-Expression
```

## Testing

Run the unit test suite:

```sh
zig build test
```

## License

MIT — see [LICENSE](LICENSE).
