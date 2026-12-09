# SPDX-FileCopyrightText: 2026 Solarity AI LLC <https://solarityai.com>
# SPDX-License-Identifier: LicenseRef-Solarity-AI-Use

# Without an explicit key, ConvertFrom-SecureString uses current-user Windows DPAPI.
function Save-PantheonToken {
    param([Parameter(Mandatory)][Security.SecureString]$Token)
    if ($Token.Length -eq 0) { throw 'Enter an Olympus read-only token.' }
    $folder = Join-Path $env:LOCALAPPDATA 'PantheonWidget'
    [void][IO.Directory]::CreateDirectory($folder)
    $path = Join-Path $folder 'olympus-token.dpapi'
    $temp = Join-Path $folder ([IO.Path]::GetRandomFileName())
    try {
        [IO.File]::WriteAllText($temp, (ConvertFrom-SecureString $Token))
        if ([IO.File]::Exists($path)) { [IO.File]::Replace($temp, $path, [NullString]::Value) }
        else { [IO.File]::Move($temp, $path) }
    } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
}

function Get-PantheonToken {
    $path = Join-Path $env:LOCALAPPDATA 'PantheonWidget\olympus-token.dpapi'
    if ([IO.File]::Exists($path)) {
        try { return (ConvertTo-SecureString ([IO.File]::ReadAllText($path))) } catch { return $null }
    }
}
