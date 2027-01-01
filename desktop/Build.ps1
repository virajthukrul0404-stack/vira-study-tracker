param([string]$Bundle = "$PSScriptRoot/../build/vira-web.zip",
      [string]$Destination = "$PSScriptRoot/../build/windows")
$ErrorActionPreference='Stop'
$compiler="$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.IO.Compression
if (!$PSBoundParameters.ContainsKey('Bundle')) {
    $web = (Resolve-Path "$PSScriptRoot/../build/web").Path
    foreach ($required in 'offline.js','main.dart.js','drift_worker.js','sqlite3.wasm') {
        if (!(Test-Path -LiteralPath (Join-Path $web $required))) { throw "Missing web asset $required. Follow the web build steps first." }
    }
    $stream = [IO.File]::Open($Bundle,[IO.FileMode]::Create)
    try {
        $archive = [IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($file in Get-ChildItem -LiteralPath $web -Recurse -File) {
                $relative = $file.FullName.Substring($web.Length+1).Replace('\','/')
                if ($relative -match '\.map$|\.symbols$|\.last_build_id$|skwasm|wimp') { continue }
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,$file.FullName,$relative)
            }
        } finally { $archive.Dispose() }
    } finally { $stream.Dispose() }
}
$zip=[IO.Compression.ZipFile]::OpenRead((Resolve-Path $Bundle).Path)
try {
    $png=$zip.GetEntry("icons/Icon-192.png")
    $stream=$png.Open()
    $file=[IO.File]::Create("$PSScriptRoot\Vira.ico")
    $writer=[IO.BinaryWriter]::new($file)
    $writer.Write([byte[]](0,0,1,0,1,0,192,192,0,0,1,0,32,0))
    $writer.Write([int]$png.Length)
    $writer.Write([int]22)
    $stream.CopyTo($file)
    $writer.Dispose()
    $stream.Dispose()
} finally { $zip.Dispose() }
New-Item -ItemType Directory -Path $Destination -Force | Out-Null
$options=@('/nologo','/platform:x64','/optimize+','/reference:System.Security.dll','/reference:System.Web.Extensions.dll','/reference:System.IO.Compression.dll','/reference:System.Windows.Forms.dll','/reference:System.Drawing.dll',"/resource:$Bundle,web.zip","/win32icon:$PSScriptRoot\Vira.ico","$PSScriptRoot\Vira.cs")
& $compiler /target:exe /define:TEST "/out:$PSScriptRoot\TestServer.exe" @options
if($LASTEXITCODE){throw 'Test server build failed'}
& $compiler /target:winexe "/out:$Destination\VIRA.exe" @options
if($LASTEXITCODE){throw 'Desktop build failed'}
