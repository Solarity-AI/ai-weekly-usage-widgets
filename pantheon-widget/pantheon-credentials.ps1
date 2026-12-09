# SPDX-FileCopyrightText: 2026 Solarity AI LLC <https://solarityai.com>
# SPDX-License-Identifier: LicenseRef-Solarity-AI-Use

# Each service gets its own file, so the Olympus token never reaches the dashboard and the reverse.
function Get-PantheonTokenPath {
    param([ValidateSet('olympus','scores')][string]$Kind = 'olympus')
    $file = if ($Kind -eq 'scores') { 'day-scores-token.dpapi' } else { 'olympus-token.dpapi' }
    return (Join-Path (Join-Path $env:LOCALAPPDATA 'PantheonWidget') $file)
}

# Without an explicit key, ConvertFrom-SecureString uses current-user Windows DPAPI.
function Save-PantheonToken {
    param([Parameter(Mandatory)][Security.SecureString]$Token, [ValidateSet('olympus','scores')][string]$Kind = 'olympus')
    if ($Token.Length -eq 0) { throw 'Enter a read-only token.' }
    $path = Get-PantheonTokenPath $Kind
    $folder = [IO.Path]::GetDirectoryName($path)
    [void][IO.Directory]::CreateDirectory($folder)
    $temp = Join-Path $folder ([IO.Path]::GetRandomFileName())
    try {
        [IO.File]::WriteAllText($temp, (ConvertFrom-SecureString $Token))
        if ([IO.File]::Exists($path)) { [IO.File]::Replace($temp, $path, [NullString]::Value) }
        else { [IO.File]::Move($temp, $path) }
    } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
}

function Get-PantheonToken {
    param([ValidateSet('olympus','scores')][string]$Kind = 'olympus')
    $path = Get-PantheonTokenPath $Kind
    if ([IO.File]::Exists($path)) {
        try { return (ConvertTo-SecureString ([IO.File]::ReadAllText($path))) } catch { return $null }
    }
}
