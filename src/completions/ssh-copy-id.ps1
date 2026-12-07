# PowerShell completion for ssh-copy-id

Register-ArgumentCompleter -Native -CommandName @('ssh-copy-id', 'ssh-copy-id.exe') -ScriptBlock {
    param($wordToComplete, $commandAst, $cursorPosition)

    $elements = $commandAst.CommandElements
    $bin = if ($elements.Count -gt 0) { $elements[0].Extent.Text } else { 'ssh-copy-id' }
    if (-not (Get-Command $bin -ErrorAction SilentlyContinue)) {
        $bin = 'ssh-copy-id'
    }

    $tokens = @()
    foreach ($el in $elements) {
        $tokens += $el.Extent.Text
    }

    $prev = ''
    $prior = @()
    if ($tokens.Count -ge 2) {
        if ($wordToComplete -eq '') {
            $prev = $tokens[$tokens.Count - 1]
            $prior = $tokens[1..($tokens.Count - 1)]
        } elseif ($tokens.Count -ge 3) {
            $prev = $tokens[$tokens.Count - 2]
            $prior = $tokens[1..($tokens.Count - 2)]
        }
    }

    $hasEndOfOpts = $prior -contains '--'
    $results = @()

    if (-not $hasEndOfOpts) {
        switch ($prev) {
            '-i' {
                $seen = @{}
                $keys = @(& $bin _complete --keys $wordToComplete 2>$null)
                foreach ($k in $keys) {
                    if ($k -and -not $seen.ContainsKey($k)) {
                        $seen[$k] = $true
                        $results += [System.Management.Automation.CompletionResult]::new($k, $k, 'ParameterValue', 'SSH public key')
                    }
                }
                $files = Get-ChildItem -Path ($wordToComplete + '*') -ErrorAction SilentlyContinue
                foreach ($f in $files) {
                    $p = $f.FullName
                    if ($f.PSIsContainer) { $p += [System.IO.Path]::DirectorySeparatorChar }
                    if (-not $seen.ContainsKey($p)) {
                        $seen[$p] = $true
                        $results += [System.Management.Automation.CompletionResult]::new($p, $f.Name, 'ProviderItem', $p)
                    }
                }
                return $results
            }
            '-F' {
                $files = Get-ChildItem -Path ($wordToComplete + '*') -ErrorAction SilentlyContinue
                foreach ($f in $files) {
                    $p = $f.FullName
                    if ($f.PSIsContainer) { $p += [System.IO.Path]::DirectorySeparatorChar }
                    $results += [System.Management.Automation.CompletionResult]::new($p, $f.Name, 'ProviderItem', $p)
                }
                return $results
            }
            '-o' {
                $sshOpts = @(
                    @{ Name = 'StrictHostKeyChecking='; Desc = 'Host key checking mode' },
                    @{ Name = 'UserKnownHostsFile='; Desc = 'Known hosts file path' },
                    @{ Name = 'IdentityFile='; Desc = 'Identity file path' },
                    @{ Name = 'IdentitiesOnly='; Desc = 'Use only configured identities' },
                    @{ Name = 'Port='; Desc = 'Port number' },
                    @{ Name = 'User='; Desc = 'Remote login user' },
                    @{ Name = 'ProxyJump='; Desc = 'Jump host' },
                    @{ Name = 'ForwardAgent='; Desc = 'Forward ssh-agent' },
                    @{ Name = 'ConnectTimeout='; Desc = 'Connection timeout in seconds' },
                    @{ Name = 'ServerAliveInterval='; Desc = 'Keepalive interval in seconds' },
                    @{ Name = 'PubkeyAuthentication='; Desc = 'Enable public key auth' },
                    @{ Name = 'PreferredAuthentications='; Desc = 'Auth method order' },
                    @{ Name = 'BatchMode='; Desc = 'Disable interactive prompts' }
                )
                foreach ($o in $sshOpts) {
                    if ($o.Name.StartsWith($wordToComplete, [System.StringComparison]::OrdinalIgnoreCase)) {
                        $results += [System.Management.Automation.CompletionResult]::new($o.Name, $o.Name, 'ParameterValue', $o.Desc)
                    }
                }
                return $results
            }
            '--remote-shell' {
                $shells = @('auto', 'sh', 'bash', 'zsh', 'fish', 'powershell', 'pwsh', 'cmd', 'netscreen')
                foreach ($s in $shells) {
                    if ($s.StartsWith($wordToComplete, [System.StringComparison]::OrdinalIgnoreCase)) {
                        $results += [System.Management.Automation.CompletionResult]::new($s, $s, 'ParameterValue', "Remote shell: $s")
                    }
                }
                return $results
            }
            '-t' { return $results }
            '-p' { return $results }
        }

        if ($wordToComplete.StartsWith('--remote-shell=')) {
            $val = $wordToComplete.Substring('--remote-shell='.Length)
            $shells = @('auto', 'sh', 'bash', 'zsh', 'fish', 'powershell', 'pwsh', 'cmd', 'netscreen')
            foreach ($s in $shells) {
                if ($s.StartsWith($val, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $full = "--remote-shell=$s"
                    $results += [System.Management.Automation.CompletionResult]::new($full, $s, 'ParameterValue', "Remote shell: $s")
                }
            }
            return $results
        }

        if ($wordToComplete.StartsWith('-')) {
            $flags = @(
                @{ Name = '-f'; Desc = 'Forced mode: skip checking installed keys' },
                @{ Name = '-n'; Desc = 'Dry-run: print keys without installing' },
                @{ Name = '-s'; Desc = 'SFTP mode: install keys using sftp' },
                @{ Name = '-x'; Desc = 'Debug mode: trace ssh/sftp/ssh-add commands' },
                @{ Name = '-i'; Desc = 'Identity file (or default_ID_file if omitted)' },
                @{ Name = '-t'; Desc = 'Remote authorized_keys path' },
                @{ Name = '-F'; Desc = 'Pass SSH configuration file' },
                @{ Name = '-o'; Desc = 'Pass SSH option (repeatable)' },
                @{ Name = '-p'; Desc = 'Remote SSH/SFTP port' },
                @{ Name = '-h'; Desc = 'Print help summary' },
                @{ Name = '-?'; Desc = 'Print help summary' },
                @{ Name = '--help'; Desc = 'Print help summary' },
                @{ Name = '--version'; Desc = 'Print version information' },
                @{ Name = '--remote-shell'; Desc = 'Force remote shell' }
            )
            foreach ($fl in $flags) {
                if ($fl.Name.StartsWith($wordToComplete, [System.StringComparison]::Ordinal)) {
                    $results += [System.Management.Automation.CompletionResult]::new($fl.Name, $fl.Name, 'ParameterName', $fl.Desc)
                }
            }
            return $results
        }
    }

    $hosts = @(& $bin _complete --hosts $wordToComplete 2>$null)
    foreach ($h in $hosts) {
        if ($h) {
            $results += [System.Management.Automation.CompletionResult]::new($h, $h, 'ParameterValue', 'SSH target host')
        }
    }
    return $results
}
