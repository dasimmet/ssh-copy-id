# bash completion for ssh-copy-id

_ssh_copy_id() {
    local cur prev prev2
    cur="${COMP_WORDS[COMP_CWORD]}"
    prev=""
    prev2=""
    if [ "$COMP_CWORD" -gt 0 ]; then
        prev="${COMP_WORDS[COMP_CWORD-1]}"
    fi
    if [ "$COMP_CWORD" -gt 1 ]; then
        prev2="${COMP_WORDS[COMP_CWORD-2]}"
    fi

    local bin="${COMP_WORDS[0]}"
    if ! command -v "$bin" >/dev/null 2>&1; then
        bin="ssh-copy-id"
    fi

    local end_of_opts=0
    local idx=1
    while [ "$idx" -lt "$COMP_CWORD" ]; do
        if [ "${COMP_WORDS[$idx]}" = "--" ]; then
            end_of_opts=1
            break
        fi
        idx=$((idx + 1))
    done

    if [ "$end_of_opts" -eq 0 ]; then
        if [ "$prev" = "=" ] && [ "$prev2" = "--remote-shell" ]; then
            COMPREPLY=($(compgen -W "auto sh bash zsh fish powershell pwsh cmd netscreen" -- "$cur"))
            return 0
        fi

        case "$prev" in
            -i)
                local keys files line
                keys="$("$bin" _complete --keys "$cur" 2>/dev/null)"
                files="$(compgen -f -- "$cur")"
                COMPREPLY=()
                if [ -n "$keys" ]; then
                    while IFS= read -r line; do
                        [ -n "$line" ] && COMPREPLY+=("$line")
                    done <<< "$keys"
                fi
                if [ -n "$files" ]; then
                    while IFS= read -r line; do
                        [ -n "$line" ] && COMPREPLY+=("$line")
                    done <<< "$files"
                fi
                return 0
                ;;
            -F)
                local files line
                files="$(compgen -f -- "$cur")"
                COMPREPLY=()
                if [ -n "$files" ]; then
                    while IFS= read -r line; do
                        [ -n "$line" ] && COMPREPLY+=("$line")
                    done <<< "$files"
                fi
                return 0
                ;;
            -t|-p)
                COMPREPLY=()
                return 0
                ;;
            -o)
                local ssh_opts="StrictHostKeyChecking= UserKnownHostsFile= IdentityFile= IdentitiesOnly= Port= User= ProxyJump= ForwardAgent= ConnectTimeout= ServerAliveInterval= PubkeyAuthentication= PreferredAuthentications= BatchMode="
                COMPREPLY=($(compgen -W "$ssh_opts" -- "$cur"))
                if type compopt >/dev/null 2>&1 && [ "${#COMPREPLY[@]}" -gt 0 ]; then
                    compopt -o nospace 2>/dev/null || true
                fi
                return 0
                ;;
            --remote-shell)
                COMPREPLY=($(compgen -W "auto sh bash zsh fish powershell pwsh cmd netscreen" -- "$cur"))
                return 0
                ;;
        esac

        case "$cur" in
            --remote-shell=*)
                local val="${cur#--remote-shell=}"
                local matches m
                matches="$(compgen -W "auto sh bash zsh fish powershell pwsh cmd netscreen" -- "$val")"
                COMPREPLY=()
                if [ -n "$matches" ]; then
                    while IFS= read -r m; do
                        [ -n "$m" ] && COMPREPLY+=("--remote-shell=$m")
                    done <<< "$matches"
                fi
                return 0
                ;;
            -*)
                COMPREPLY=($(compgen -W "-f -n -s -x -i -t -F -o -p -h -? --help --version --remote-shell" -- "$cur"))
                return 0
                ;;
        esac
    fi

    local hosts line
    hosts="$("$bin" _complete --hosts "$cur" 2>/dev/null)"
    COMPREPLY=()
    if [ -n "$hosts" ]; then
        while IFS= read -r line; do
            [ -n "$line" ] && COMPREPLY+=("$line")
        done <<< "$hosts"
    fi
    return 0
}

complete -F _ssh_copy_id ssh-copy-id ssh-copy-id.exe
