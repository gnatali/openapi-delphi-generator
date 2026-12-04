<#
.SYNOPSIS
  Test du mode parametrage (-s, -check) : sorties identiques aux references et codes de retour.

.DESCRIPTION
  1. Pour chaque scenario de scenarios.json, <scenario>\settings.json decrit la meme generation que le mode
     historique (swagger, options, dossier de sortie = expected). "-s:... -check" doit sortir 0 : la sortie du
     mode parametrage est identique, octet pour octet, a celle du mode historique (M0).
  2. Codes de retour de la ligne de commande : 0 identique, 1 ecart, 2 erreur (mode -s) ; le mode historique garde 0 et 1.

  Code de sortie du script : 0 si tout passe, 1 sinon.

.PARAMETER Exe
  Chemin du generateur (defaut : Source\Win32\Release\OpenApiDelphiGen.exe).
#>
[CmdletBinding()]
param([string]$Exe = '')

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
if ($Exe -eq '') { $Exe = Join-Path $root '..\..\Source\Win32\Release\OpenApiDelphiGen.exe' }
if (-not (Test-Path -LiteralPath $Exe)) { Write-Host "Generateur introuvable : $Exe"; exit 1 }
$Exe = (Resolve-Path -LiteralPath $Exe).Path

$failed = 0
function Invoke-Gen([string]$argLine) {
  $log = [System.IO.Path]::GetTempFileName()
  $err = [System.IO.Path]::GetTempFileName()
  $p = Start-Process -FilePath $Exe -ArgumentList $argLine -NoNewWindow -Wait -PassThru `
    -RedirectStandardOutput $log -RedirectStandardError $err
  $result = [pscustomobject]@{
    Code = $p.ExitCode
    Out  = (Get-Content -LiteralPath $log -Raw)
    Err  = (Get-Content -LiteralPath $err -Raw)
  }
  Remove-Item -LiteralPath $log, $err -Force
  return $result
}
function Assert-Code([string]$what, $result, [int]$expected) {
  if ($result.Code -eq $expected) { Write-Host "[OK]    $what (code $expected)" }
  else {
    Write-Host "[ECHEC] $what : code $($result.Code), attendu $expected"
    if ($result.Out) { Write-Host $result.Out }
    if ($result.Err) { Write-Host $result.Err }
    $script:failed++
  }
}

# 1. Chaque scenario en mode parametrage
$definition = Get-Content -LiteralPath (Join-Path $root 'scenarios.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($s in $definition.scenarios) {
  $settings = Join-Path $root "$($s.name)\settings.json"
  $r = Invoke-Gen ('-s:"{0}" -check' -f $settings)
  Assert-Code "$($s.name) : -s -check identique au mode historique" $r 0
}

# 2. Codes de retour, sur une copie de travail
$work = Join-Path ([System.IO.Path]::GetTempPath()) ('oadg-cli-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
try {
  Copy-Item -LiteralPath (Join-Path $root 'specs') -Destination (Join-Path $work 'specs') -Recurse
  Copy-Item -LiteralPath (Join-Path $root 's3-multi') -Destination (Join-Path $work 's3-multi') -Recurse
  $settings = Join-Path $work 's3-multi\settings.json'
  $expected = Join-Path $work 's3-multi\expected'

  Assert-Code '-s -check sur la copie' (Invoke-Gen ('-s:"{0}" -check' -f $settings)) 0

  # Generation : ne reecrit pas un fichier identique, ecrit un fichier different
  $file = Join-Path $expected 'DemoStore3Dtos.pas'
  $stamp = (Get-Item $file).LastWriteTimeUtc
  Start-Sleep -Milliseconds 50
  $r = Invoke-Gen ('-s:"{0}"' -f $settings)
  Assert-Code '-s sans -check, fichiers identiques' $r 0
  if ((Get-Item $file).LastWriteTimeUtc -ne $stamp) { Write-Host '[ECHEC] un fichier identique a ete reecrit'; $failed++ } else { Write-Host '[OK]    un fichier identique n''est pas reecrit' }

  # Ecart : un octet change
  $bytes = [System.IO.File]::ReadAllBytes($file)
  $bytes[$bytes.Length - 5] = $bytes[$bytes.Length - 5] -bxor 1
  [System.IO.File]::WriteAllBytes($file, $bytes)
  $r = Invoke-Gen ('-s:"{0}" -check' -f $settings)
  Assert-Code '-s -check avec un octet different' $r 1
  if ($r.Out -notmatch 'differs') { Write-Host '[ECHEC] le rapport ne signale pas le fichier different'; $failed++ } else { Write-Host '[OK]    le rapport signale le fichier different' }
  Assert-Code '-s regenere le fichier' (Invoke-Gen ('-s:"{0}"' -f $settings)) 0
  Assert-Code '-s -check apres regeneration' (Invoke-Gen ('-s:"{0}" -check' -f $settings)) 0

  # Erreurs : code 2, message code E-xxx sur la sortie d'erreur
  $r = Invoke-Gen ('-s:"{0}"' -f (Join-Path $work 'absent.json'))
  Assert-Code '-s avec un parametrage absent' $r 2
  if ($r.Err -notmatch 'E-PARAM-ILLISIBLE') { Write-Host '[ECHEC] E-PARAM-ILLISIBLE absent de la sortie d''erreur'; $failed++ } else { Write-Host '[OK]    E-PARAM-ILLISIBLE sur la sortie d''erreur' }
  Assert-Code '-s avec -i (incompatibles)' (Invoke-Gen ('-s:"{0}" -i:x.json' -f $settings)) 2
  Assert-Code '-s avec -o (incompatibles)' (Invoke-Gen ('-s:"{0}" -o:out' -f $settings)) 2

  $bad = Join-Path $work 'bad.json'
  (Get-Content -LiteralPath $settings -Raw).Replace('"swagger":  "../specs', '"swagger":  "../absent') | Set-Content -LiteralPath $bad -Encoding UTF8
  $r = Invoke-Gen ('-s:"{0}" -check' -f $bad)
  Assert-Code '-s avec un swagger absent' $r 2

  # -init : cree un parametrage valide, refuse d'ecraser, codes 0/2
  $created = Join-Path $work 'created\settings.json'
  Assert-Code '-init depuis un swagger' (Invoke-Gen ('-i:"{0}" -init:"{1}"' -f (Join-Path $work 'specs\petstore3.json'), $created)) 0
  Assert-Code '-init : le parametrage cree se genere' (Invoke-Gen ('-s:"{0}"' -f $created)) 0
  Assert-Code '-init : le parametrage cree se verifie' (Invoke-Gen ('-s:"{0}" -check' -f $created)) 0
  $r = Invoke-Gen ('-i:"{0}" -init:"{1}"' -f (Join-Path $work 'specs\petstore3.json'), $created)
  Assert-Code '-init sur un fichier existant' $r 2
  if ($r.Err -notmatch 'E-ECRITURE') { Write-Host '[ECHEC] E-ECRITURE absent de la sortie d''erreur'; $failed++ } else { Write-Host '[OK]    E-ECRITURE sur la sortie d''erreur' }
  Assert-Code '-init sans -i' (Invoke-Gen ('-init:"{0}"' -f (Join-Path $work 'x.json'))) 2
  Assert-Code '-init avec -s (incompatibles)' (Invoke-Gen ('-i:"{0}" -init:"{1}" -s:"{2}"' -f (Join-Path $work 'specs\petstore3.json'), (Join-Path $work 'y.json'), $settings)) 2

  # Mode historique : codes 0 et 1 seulement
  Assert-Code '-check sans -s' (Invoke-Gen '-check') 1
  Assert-Code 'mode historique sans -i' (Invoke-Gen '-o:x') 1
  Assert-Code 'aide' (Invoke-Gen '-h') 0
  Assert-Code 'mode historique : fichier absent' (Invoke-Gen ('-i:"{0}" -o:"{1}"' -f (Join-Path $work 'absent.json'), (Join-Path $work 'o'))) 1
}
finally {
  Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failed -eq 0) { Write-Host 'Tous les controles du mode parametrage passent.'; exit 0 }
Write-Host "$failed echec(s)."
exit 1
