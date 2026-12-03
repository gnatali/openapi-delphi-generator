# Genere le client de Tests\Runtime\Split\settings.json, le compile avec Dist\ et execute SplitRuntime.dpr, qui simule
# les requetes (aucun reseau) et verifie le decoupage d'URL (jalon M8c). Code de sortie 0 si tout passe.
# Prerequis : generateur compile en Release (Source\Win32\Release\OpenApiDelphiGen.exe) et Delphi 11 (rsvars.bat).
param([string]$Rsvars = 'C:\Program Files (x86)\Embarcadero\Studio\22.0\bin\rsvars.bat')

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$exe = Join-Path $repo 'Source\Win32\Release\OpenApiDelphiGen.exe'
$dist = Join-Path $repo 'Dist'
$work = Join-Path ([IO.Path]::GetTempPath()) ('oadg-split-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $work | Out-Null
try {
    Copy-Item (Join-Path $PSScriptRoot 'Split\spec.json') $work
    Copy-Item (Join-Path $PSScriptRoot 'Split\settings.json') $work
    Copy-Item (Join-Path $PSScriptRoot 'Split\SplitRuntime.dpr') $work
    Push-Location $work
    & $exe "-s:$work\settings.json"
    if ($LASTEXITCODE -ne 0) { throw "generation : code $LASTEXITCODE" }
    $out = Join-Path $work 'out'
    cmd /c "call `"$Rsvars`" && dcc32 -B -Q -U`"$dist;$out`" -I`"$dist`" -NSSystem;System.Win;Winapi SplitRuntime.dpr"
    if ($LASTEXITCODE -ne 0) { throw "compilation : code $LASTEXITCODE" }
    & (Join-Path $work 'SplitRuntime.exe')
    exit $LASTEXITCODE
}
finally {
    Pop-Location
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}