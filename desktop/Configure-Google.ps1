# Run once per Windows user if you want renewable Google Drive access.
param([Parameter(Mandatory=$true)][string]$ClientFile)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Security
$config = (Get-Content -Raw -LiteralPath $ClientFile | ConvertFrom-Json).web
if (!$config.client_id -or !$config.client_secret) { throw 'Select a Web application OAuth client JSON file.' }
$folder = Join-Path $env:LOCALAPPDATA 'VIRA-Study'
New-Item -ItemType Directory -Path $folder -Force | Out-Null
$path = Join-Path $folder 'google-v1.dpapi'
if (Test-Path -LiteralPath $path) { throw 'Configuration already exists. Move the previous encrypted file somewhere safe before changing clients.' }
$data = @{id=$config.client_id;secret=$config.client_secret} | ConvertTo-Json -Compress
$bytes = [Text.Encoding]::UTF8.GetBytes($data)
$salt = [Text.Encoding]::UTF8.GetBytes('VIRA.Google.Client.v1')
[IO.File]::WriteAllBytes($path,[Security.Cryptography.ProtectedData]::Protect($bytes,$salt,[Security.Cryptography.DataProtectionScope]::CurrentUser))
Write-Output 'Google client saved for this Windows account.'
