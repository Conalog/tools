# Run in a child scope when piped to Invoke-Expression.
& {
    $ErrorActionPreference = 'Stop'
    $arch = $env:PROCESSOR_ARCHITECTURE
    if ($env:PROCESSOR_ARCHITEW6432) { $arch = $env:PROCESSOR_ARCHITEW6432 }
    if ($env:OS -ne 'Windows_NT' -or $arch -ne 'AMD64') {
        throw 'Windows amd64 is required.'
    }

    $release = 'https://github.com/Conalog/tools/releases/download/context-base-v0.1.0'
    $asset = 'context-base_windows_amd64.exe'
    $binDir = Join-Path $HOME '.local/bin'
    $target = Join-Path $binDir 'context-base.exe'
    $tmp = Join-Path $binDir ([IO.Path]::GetRandomFileName())
    [IO.Directory]::CreateDirectory($tmp) | Out-Null
    try {
        foreach ($name in 'checksums.txt', $asset) {
            curl.exe -q -fsSL --proto '=https' --proto-redir '=https' -o (Join-Path $tmp $name) "$release/$name"
            if ($LASTEXITCODE -ne 0) { throw "Download failed for $name" }
        }

        $file = Join-Path $tmp $asset
        $entries = @(Get-Content -LiteralPath (Join-Path $tmp 'checksums.txt') |
            Where-Object { ($_ -split '\s+')[1] -ceq $asset })
        $pattern = '^([0-9a-fA-F]{64})  ' + [regex]::Escape($asset) + '$'
        if ($entries.Count -ne 1 -or $entries[0] -cnotmatch $pattern) {
            throw "Invalid checksum entry for $asset"
        }
        $expected = $Matches[1]
        if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $expected) {
            throw "SHA-256 mismatch for $asset"
        }

        if ([IO.File]::Exists($target)) {
            [IO.File]::Replace($file, $target, [System.Management.Automation.Language.NullString]::Value)
        } else {
            [IO.File]::Move($file, $target)
        }
        Write-Host "Installed $target"
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force
    }
}
