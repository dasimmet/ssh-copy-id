# fish completion for ssh-copy-id

complete -c ssh-copy-id -e

function __ssh_copy_id_bin
    set -l tokens (commandline -opc)
    if test (count $tokens) -ge 1; and type -q -- $tokens[1]
        echo $tokens[1]
    else
        echo ssh-copy-id
    end
end

function __ssh_copy_id_hosts
    set -l bin (__ssh_copy_id_bin)
    set -l cur (commandline -ct)
    $bin _complete --hosts "$cur" 2>/dev/null
end

function __ssh_copy_id_keys
    set -l bin (__ssh_copy_id_bin)
    set -l cur (commandline -ct)
    $bin _complete --keys "$cur" 2>/dev/null
end

complete -c ssh-copy-id -f
complete -c ssh-copy-id -s f -d 'Forced mode: do not check if keys are already installed'
complete -c ssh-copy-id -s n -d 'Dry-run: print keys that would be installed'
complete -c ssh-copy-id -s s -d 'SFTP mode: install keys using sftp instead of remote shell'
complete -c ssh-copy-id -s x -d 'Debug mode: trace ssh/sftp/ssh-add commands'
complete -c ssh-copy-id -s i -r -F -d 'Identity file (or default_ID_file if omitted)' -a '(__ssh_copy_id_keys)'
complete -c ssh-copy-id -s t -r -d 'Remote authorized_keys path'
complete -c ssh-copy-id -s F -r -F -d 'SSH configuration file'
complete -c ssh-copy-id -s o -r -d 'SSH option (repeatable)' -a 'StrictHostKeyChecking= UserKnownHostsFile= IdentityFile= IdentitiesOnly= Port= User= ProxyJump= ForwardAgent= ConnectTimeout= ServerAliveInterval= PubkeyAuthentication= PreferredAuthentications= BatchMode='
complete -c ssh-copy-id -s p -r -d 'Remote port'
complete -c ssh-copy-id -s h -d 'Print help summary'
complete -c ssh-copy-id -l help -d 'Print help summary'
complete -c ssh-copy-id -l version -d 'Print version information'
complete -c ssh-copy-id -l remote-shell -r -d 'Force remote shell' -a 'auto sh bash zsh fish powershell pwsh cmd netscreen'
complete -c ssh-copy-id -n 'not __fish_seen_argument -s h -l help -l version' -a '(__ssh_copy_id_hosts)' -d 'Remote host'
