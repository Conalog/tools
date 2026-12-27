# Run with pwsh -NoProfile -File tests/install-context-base.ps1
$ErrorActionPreference = 'Stop'
$testHome = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
$installer = (Get-Content -Raw -LiteralPath "$PSScriptRoot/../install-context-base.ps1").Replace('$HOME', '$testHome')
$binDir = Join-Path $testHome '.local/bin'
$target = Join-Path $binDir 'context-base.exe'
$assetName = 'context-base_windows_amd64.exe'
$baseUrl = 'https://github.com/Conalog/tools/releases/download/context-base-v0.2.0'
$env:OS = 'Windows_NT'
$env:PROCESSOR_ARCHITECTURE = 'AMD64'
$env:PROCESSOR_ARCHITEW6432 = ''

function curl.exe {
    if (($args[0..6] -join ' ') -cne '-q -fsSL --proto =https --proto-redir =https -o') {
        throw 'Unexpected curl options'
    }
    $global:LASTEXITCODE = 0
    if ($args[8] -ceq "$baseUrl/checksums.txt") {
        [IO.File]::WriteAllText($args[7], $manifest)
    } elseif ($args[8] -ceq 'https://github.com/Conalog/tools/releases/download/context-base-v0.1.0/checksums.txt') {
        [IO.File]::WriteAllText($args[7], $previous)
    } elseif ($args[8] -ceq "$baseUrl/$assetName") {
        [IO.File]::WriteAllText($args[7], $payload)
        if ($failDownload) { $global:LASTEXITCODE = 22 }
    } else {
        throw 'Unexpected release URL'
    }
}

try {
    [IO.Directory]::CreateDirectory($testHome) | Out-Null
    $fixture = Join-Path $testHome 'fixture'
    [IO.File]::WriteAllText($fixture, 'previous')
    $previous = (Get-FileHash -LiteralPath $fixture -Algorithm SHA256).Hash + "  $assetName"
    $payload = 'upgrade'
    foreach ($case in 'initial', 'upgrade', 'reinstall') {
        if ($case -eq 'upgrade') { [IO.File]::WriteAllText($target, 'previous') }
        [IO.File]::WriteAllText($fixture, $payload)
        $hash = (Get-FileHash -LiteralPath $fixture -Algorithm SHA256).Hash.ToLowerInvariant()
        $manifest = "$hash  $assetName"
        Invoke-Expression $installer
        if ([IO.File]::ReadAllText($target) -cne $payload) { throw 'Install failed' }
    }

    $valid = $manifest
    foreach ($case in 'wrong-name', 'duplicate', 'corrupt', 'download', 'wrapper', 'unsupported') {
        $manifest = $valid
        $preserved = 'upgrade'
        $failDownload = $false
        switch ($case) {
            'wrong-name' { $manifest += '.bak' }
            'duplicate' { $manifest += "`n$valid" }
            'corrupt' { $payload = 'corrupt' }
            'download' { $payload = 'upgrade'; $failDownload = $true }
            'wrapper' {
                $preserved = 'custom executable'
                [IO.File]::WriteAllText($target, $preserved)
            }
            'unsupported' {
                [IO.File]::WriteAllText($target, $preserved)
                $env:PROCESSOR_ARCHITECTURE = 'ARM64'
            }
        }
        $failed = $false
        try { Invoke-Expression $installer } catch { $failed = $true }
        if (!$failed -or [IO.File]::ReadAllText($target) -cne $preserved -or
            @(Get-ChildItem -Force -LiteralPath $binDir).Count -ne 1) {
            throw "Failed preservation check for $case"
        }
    }
} finally {
    Remove-Item -LiteralPath $testHome -Force -Recurse
}
