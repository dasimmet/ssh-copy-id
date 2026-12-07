#compdef ssh-copy-id

_ssh_copy_id_identities() {
    local bin="${words[1]}"
    if ! (( $+commands[$bin] )) && [[ ! -x "$bin" ]]; then
        bin="ssh-copy-id"
    fi
    local -a keys
    keys=(${(f)"$("$bin" _complete --keys "" 2>/dev/null)"})
    if (( ${#keys} > 0 )); then
        _describe -t identity-files 'SSH public key' keys
    fi
    _files
}

_ssh_copy_id_hosts() {
    local bin="${words[1]}"
    if ! (( $+commands[$bin] )) && [[ ! -x "$bin" ]]; then
        bin="ssh-copy-id"
    fi
    local -a hosts
    hosts=(${(f)"$("$bin" _complete --hosts "$PREFIX" 2>/dev/null)"})
    if (( ${#hosts} > 0 )); then
        local expl
        _wanted hosts expl 'remote host' compadd -Q -a hosts
    fi
}

_ssh_copy_id_ssh_options() {
    local -a opts
    opts=(
        'StrictHostKeyChecking=:host key checking mode'
        'UserKnownHostsFile=:known hosts file path'
        'IdentityFile=:identity file path'
        'IdentitiesOnly=:use only configured identities'
        'Port=:port number'
        'User=:remote login user'
        'ProxyJump=:jump host'
        'ForwardAgent=:forward ssh-agent'
        'ConnectTimeout=:connection timeout in seconds'
        'ServerAliveInterval=:keepalive interval in seconds'
        'PubkeyAuthentication=:enable public key auth'
        'PreferredAuthentications=:auth method order'
        'BatchMode=:disable interactive prompts'
    )
    _describe -t ssh-options 'ssh option' opts -S ''
}

_ssh-copy-id() {
    local -a shells
    shells=(auto sh bash zsh fish powershell pwsh cmd netscreen)

    _arguments -s -S \
        '(-h -? --help)'{-h,-\?,--help}'[Print help summary]' \
        '(-h -? --help)--version[Print version information]' \
        '-f[Forced mode: do not check if keys are already installed]' \
        '-n[Dry-run: print keys that would be installed]' \
        '-s[SFTP mode: install keys using sftp instead of remote shell]' \
        '-x[Debug mode: trace ssh/sftp/ssh-add commands]' \
        '-i::identity file:_ssh_copy_id_identities' \
        '-t+[Remote authorized_keys path]:remote target path:' \
        '-F+[Pass configuration file to ssh/sftp]:ssh config file:_files' \
        '*-o+[Pass option to ssh/sftp]:ssh option:_ssh_copy_id_ssh_options' \
        '-p+[Connect to specified port on the remote host]:port:' \
        "--remote-shell=[Force remote shell]:remote shell:(${shells[*]})" \
        '*:remote host:_ssh_copy_id_hosts'
}

if [[ "${funcstack[1]}" == "_ssh-copy-id" ]]; then
    _ssh-copy-id "$@"
else
    (( $+functions[compdef] )) && compdef _ssh-copy-id ssh-copy-id
fi
