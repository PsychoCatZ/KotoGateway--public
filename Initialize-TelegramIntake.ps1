$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$docker = (Get-Command docker.exe -ErrorAction SilentlyContinue).Source
if (-not $docker) {
    $docker = @(
        "$env:LOCALAPPDATA/Programs/DockerDesktop/resources/bin/docker.exe",
        "$env:ProgramFiles/Docker/Docker/resources/bin/docker.exe"
    ) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}
if (-not $docker) { throw 'Docker CLI is unavailable.' }

function Invoke-Compose {
    if ($MyInvocation.ExpectingInput) {
        $input | & $docker --context desktop-linux compose @args
    } else {
        & $docker --context desktop-linux compose @args
    }
    if ($LASTEXITCODE -ne 0) { throw "Docker Compose command failed: $($args[0])" }
}

$secretPath = Join-Path $PSScriptRoot 'local/telegram-webhook-secret'
if (-not (Test-Path -LiteralPath $secretPath)) {
    $secret = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    [IO.File]::WriteAllText($secretPath, $secret)
}
$secret = [IO.File]::ReadAllText($secretPath).Trim()
$passwordEntry = Select-String -LiteralPath '.env' -Pattern '^KOTOGATEWAY_DB_PASSWORD='
if (-not $passwordEntry) { throw 'Missing KOTOGATEWAY_DB_PASSWORD in .env.' }
$password = $passwordEntry.Line.Split('=', 2)[1]
$credentials = @(
    @{
        id = 'KotoTelegramAuth'
        name = 'KotoGateway Telegram Webhook'
        type = 'httpHeaderAuth'
        data = @{ name = 'X-Telegram-Bot-Api-Secret-Token'; value = $secret }
    },
    @{
        id = 'KotoPostgresCred'
        name = 'KotoGateway PostgreSQL'
        type = 'postgres'
        data = @{
            host = 'postgres'
            port = 5432
            database = 'kotogateway'
            user = 'kotogateway'
            password = $password
            ssl = 'disable'
        }
    }
) | ConvertTo-Json -Depth 5 -Compress

Get-Content -Raw 'db/001-telegram-intake.sql' |
    Invoke-Compose exec -T postgres sh -ec 'PGPASSWORD="$KOTOGATEWAY_DB_PASSWORD" exec psql -h 127.0.0.1 -U kotogateway -d kotogateway -v ON_ERROR_STOP=1'

$credentials | Invoke-Compose exec -T n8n sh -ec 'umask 077; credentials=$(mktemp); trap ''rm -f "$credentials"'' EXIT; cat > "$credentials"; n8n import:credentials --input="$credentials"'
Invoke-Compose cp workflows/telegram-intake.json n8n:/tmp/kotogateway-telegram-intake.json
Invoke-Compose exec -T n8n n8n import:workflow --input=/tmp/kotogateway-telegram-intake.json
Invoke-Compose exec -T n8n n8n publish:workflow --id=KotoTelegramMVP2
Invoke-Compose restart n8n
Invoke-Compose up -d --wait --wait-timeout 180
