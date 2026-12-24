# Installe la nouvelle version, puis la met à jour depuis la précédente, et contrôle le résultat.
param([string]$Version, [string]$Dossier, [switch]$Reel)
$ErrorActionPreference = 'Stop'
$Dossier = (Resolve-Path $Dossier).Path
$donnees = "$env:APPDATA\cocbot"
$bureau = [Environment]::GetFolderPath('Desktop')
$menu = [Environment]::GetFolderPath('Programs')

function Verifie($quoi, $ok) { if ($ok) { "OK    $quoi" } else { throw "RATÉ  $quoi" } }
function Capture($nom) {
  Add-Type -AssemblyName System.Windows.Forms, System.Drawing
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $i = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  [System.Drawing.Graphics]::FromImage($i).CopyFromScreen(0, 0, 0, 0, $i.Size)
  $i.Save("$Dossier\$nom.png")
}
function Installer($exe, $options) {       # n'attend que l'installateur, pas l'appli qu'il ouvre à la fin
  $p = Start-Process $exe -ArgumentList $options -PassThru; $null = $p.Handle
  if (-not $p.WaitForExit(240000)) { Capture 'installateur-bloque'; throw "installateur bloqué" }
  Verifie "installateur terminé (code $($p.ExitCode))" ($p.ExitCode -eq 0)
}
function Attendre($nom, $secondes) {
  for ($i = 0; $i -lt $secondes; $i++) { if (Get-Process $nom -ErrorAction Ignore) { return $true }; Start-Sleep 1 }
  $false
}
function Fermer($nom) { Get-Process $nom -ErrorAction Ignore | Stop-Process -Force; Start-Sleep 2 }
function Journal($nom) {
  Copy-Item "$donnees\logs\app.log" "$Dossier\$nom.log"
  $e = Select-String -Path "$Dossier\$nom.log" -Pattern 'Traceback|CRITICAL|CERTIFICATE'
  if ($e) { Get-Content "$Dossier\$nom.log" -Tail 60 }
  Verifie "$nom : aucune erreur dans le journal" (-not $e)
}
function Ancienne {                         # 0.3.10 installée et ouverte, avec les réglages d'un client
  Installer "$Dossier\ancienne.exe" '/SILENT', '/SP-', '/NOCANCEL', '/TASKS=bureau'
  Verifie "0.3.10 ouverte" (Attendre 'COC Bot' 40); Start-Sleep 5; Fermer 'COC Bot'
  $script:dir = Split-Path (Get-ChildItem "$env:LOCALAPPDATA\Programs" -Recurse -Filter 'COC Bot.exe' | Select-Object -First 1).FullName
  New-Item -ItemType Directory -Force $donnees | Out-Null
  '{"license_key": "ABCD-EFGH-JKLM-NPQR", "langue": "fr", "repere_essai": 42}' | Set-Content "$donnees\app.json" -Encoding utf8NoBOM
  Start-Process "$dir\COC Bot.exe"
  Verifie "0.3.10 rouverte" (Attendre 'COC Bot' 30)
}
function ApresMaj($nom) {
  Verifie "AFKing rouvert tout seul" (Attendre 'AFKing' 60)
  Start-Sleep 12; Capture $nom
  Verifie "AFKing toujours ouvert" ([bool](Get-Process AFKing -ErrorAction Ignore))
  Verifie "installé au même endroit" (Test-Path "$dir\AFKing.exe")
  Verifie "ancien programme retiré" (-not (Test-Path "$dir\COC Bot.exe"))
  Verifie "anciens raccourcis retirés" (-not ((Test-Path "$bureau\COC Bot.lnk") -or (Test-Path "$menu\COC Bot\COC Bot.lnk")))
  Verifie "nouveau raccourci du menu" (Test-Path "$menu\AFKing\AFKing.lnk")
  "      raccourci du Bureau : $(Test-Path "$bureau\AFKing.lnk")"
  $r = Get-Content "$donnees\app.json" -Raw | ConvertFrom-Json
  Verifie "clé et réglages gardés" ($r.license_key -eq 'ABCD-EFGH-JKLM-NPQR' -and $r.repere_essai -eq 42)
  Fermer 'AFKing'
  Journal $nom
}

if ($Reel) {
  Ancienne
  "Attente de la mise à jour par internet…"
  $ok = Attendre 'AFKing' 300
  if (-not $ok) { Capture 'maj-reelle-ratee'; Copy-Item "$donnees\logs\app.log" "$Dossier\maj-reelle-ratee.log"; Get-Content "$donnees\logs\app.log" -Tail 40 }
  Verifie "la 0.3.10 a installé la nouvelle version toute seule" $ok
  ApresMaj 'maj-reelle'
  "MISE A JOUR REELLE OK"; exit 0
}

$nouveau = (Get-ChildItem "$Dossier\AFKing-Setup-$Version.exe").FullName
"--- installation neuve"
Installer $nouveau '/SILENT', '/SP-', '/NOCANCEL'
Verifie "AFKing ouvert" (Attendre 'AFKing' 60)
Start-Sleep 12; Capture 'neuve'
Verifie "AFKing toujours ouvert" ([bool](Get-Process AFKing -ErrorAction Ignore))
Fermer 'AFKing'; Journal 'neuve'
$exe = "$env:LOCALAPPDATA\Programs\AFKing\AFKing.exe"
$p = Start-Process $exe -ArgumentList '--verifier' -PassThru; $null = $p.Handle
Verifie "moteur, images et lecture de texte" ($p.WaitForExit(120000) -and $p.ExitCode -eq 0)
Installer "$env:LOCALAPPDATA\Programs\AFKing\unins000.exe" '/VERYSILENT', '/SUPPRESSMSGBOXES'
Start-Sleep 5
Verifie "désinstallé" (-not (Test-Path $exe))
Remove-Item $donnees -Recurse -Force

"--- mise à jour depuis la 0.3.10, avec les mêmes options que la mise à jour automatique"
Ancienne
Start-Sleep 6
$p = Start-Process $nouveau -ArgumentList '/SILENT', '/CLOSEAPPLICATIONS', '/RESTARTAPPLICATIONS', '/NOCANCEL', '/SP-' -PassThru; $null = $p.Handle
Start-Sleep 3; Fermer 'COC Bot'            # l'ancienne appli se ferme d'elle-même en 4 s au plus
Verifie "mise à jour terminée" ($p.WaitForExit(240000) -and $p.ExitCode -eq 0)
ApresMaj 'maj'
"ESSAI OK"
