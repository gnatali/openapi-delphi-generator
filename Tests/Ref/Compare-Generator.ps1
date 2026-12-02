<#
.SYNOPSIS
  Test de non-regression du generateur : compare sa sortie aux references.

.DESCRIPTION
  Pour chaque scenario de scenarios.json, lance le generateur dans un dossier
  temporaire puis compare, fichier par fichier (SHA-256), avec le dossier
  <scenario>\expected. Les GUID d'interface sont fixes par les fichiers de
  configuration des scenarios : aucune normalisation n'est necessaire.

  Code de sortie : 0 si tout est identique, 1 au moindre ecart ou echec.

.PARAMETER Exe
  Chemin du generateur (defaut : Source\Win32\Release\OpenApiDelphiGen.exe).

.PARAMETER Update
  Regenere les references (dossiers expected). A utiliser seulement avec un
  executable sain, apres avoir decide qu'un changement de sortie est voulu.

.PARAMETER Keep
  Conserve le dossier temporaire de sortie (affiche son chemin).
#>
[CmdletBinding()]
param(
  [string]$Exe = '',
  [switch]$Update,
  [switch]$Keep
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
if ($Exe -eq '') { $Exe = Join-Path $root '..\..\Source\Win32\Release\OpenApiDelphiGen.exe' }

if (-not (Test-Path -LiteralPath $Exe)) {
  Write-Host "Generateur introuvable : $Exe"
  exit 1
}
$Exe = (Resolve-Path -LiteralPath $Exe).Path

$definition = Get-Content -LiteralPath (Join-Path $root 'scenarios.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$work = Join-Path ([System.IO.Path]::GetTempPath()) ('oadg-ref-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null

function Invoke-Generator($scenario, $outDir) {
  New-Item -ItemType Directory -Path $outDir -Force | Out-Null
  $out = $outDir
  if ($scenario.trailingBackslash) { $out = $outDir + '\' }
  $spec = Join-Path $root $scenario.spec
  $argLine = '-i:"{0}" -o:"{1}" -c:"{2}"' -f $spec, $out, (Join-Path $root $scenario.config)
  if ($scenario.mode) { $argLine += ' -m:' + $scenario.mode }
  if ($scenario.clientName) { $argLine += ' -n:' + $scenario.clientName }
  if ($scenario.url) { $argLine += ' -u:' + $scenario.url }
  $log = Join-Path $outDir '..\generator.log'
  $err = Join-Path $outDir '..\generator.err'
  $p = Start-Process -FilePath $Exe -ArgumentList $argLine -NoNewWindow -Wait -PassThru `
    -RedirectStandardOutput $log -RedirectStandardError $err
  return $p.ExitCode
}

$failed = 0
foreach ($scenario in $definition.scenarios) {
  $name = $scenario.name
  $outDir = Join-Path $work ($name + '\out')
  $code = Invoke-Generator $scenario $outDir
  if ($code -ne 0) {
    Write-Host ("[ECHEC] {0} : le generateur retourne {1}" -f $name, $code)
    $failed++
    continue
  }
  $expected = Join-Path $root ($name + '\expected')

  if ($Update) {
    if (Test-Path -LiteralPath $expected) { Remove-Item -LiteralPath $expected -Recurse -Force }
    New-Item -ItemType Directory -Path $expected | Out-Null
    Copy-Item -Path (Join-Path $outDir '*') -Destination $expected
    Write-Host ("[MAJ]   {0} : {1} fichier(s)" -f $name, (Get-ChildItem -LiteralPath $expected -File).Count)
    continue
  }

  if (-not (Test-Path -LiteralPath $expected)) {
    Write-Host ("[ECART] {0} : dossier de reference absent ({1})" -f $name, $expected)
    $failed++
    continue
  }
  $new = @{}
  Get-ChildItem -LiteralPath $outDir -File | ForEach-Object { $new[$_.Name] = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash }
  $ref = @{}
  Get-ChildItem -LiteralPath $expected -File | ForEach-Object { $ref[$_.Name] = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash }
  $problems = @()
  foreach ($f in $ref.Keys) {
    if (-not $new.ContainsKey($f)) { $problems += "fichier manquant : $f" }
    elseif ($new[$f] -ne $ref[$f]) { $problems += "contenu different : $f" }
  }
  foreach ($f in $new.Keys) {
    if (-not $ref.ContainsKey($f)) { $problems += "fichier en trop : $f" }
  }
  if ($ref.Count -eq 0) { $problems += 'reference vide' }
  if ($problems.Count -eq 0) {
    Write-Host ("[OK]    {0} : {1} fichier(s) identiques" -f $name, $ref.Count)
  } else {
    Write-Host ("[ECART] {0}" -f $name)
    $problems | Sort-Object | ForEach-Object { Write-Host ("          " + $_) }
    $failed++
  }
}

if ($Keep) { Write-Host "Sortie conservee dans : $work" }
else { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }

if ($Update) { exit 0 }
if ($failed -gt 0) {
  Write-Host ("{0} scenario(s) en ecart sur {1}" -f $failed, @($definition.scenarios).Count)
  exit 1
}
Write-Host 'Tous les scenarios sont identiques aux references.'
exit 0

