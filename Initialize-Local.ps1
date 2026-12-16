$ErrorActionPreference = 'Stop'
$envPath = Join-Path $PSScriptRoot '.env'
$exportPath = Join-Path $PSScriptRoot 'local/export'

if (-not (Test-Path -LiteralPath $envPath)) {
    $settings = foreach ($name in @(
        'POSTGRES_PASSWORD',
        'N8N_DB_PASSWORD',
        'KOTOGATEWAY_DB_PASSWORD',
        'N8N_ENCRYPTION_KEY'
    )) {
        $value = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
        "$name=$value"
    }
    $settings += 'N8N_LOCAL_PORT=5678'

    $stream = [IO.File]::Open($envPath, [IO.FileMode]::CreateNew)
    try {
        $writer = [IO.StreamWriter]::new($stream)
        try {
            $writer.WriteLine(($settings -join "`n"))
        } finally {
            $writer.Dispose()
        }
    } finally {
        $stream.Dispose()
    }
}

[IO.Directory]::CreateDirectory($exportPath) | Out-Null
Write-Output 'Local settings and export directory are ready.'
