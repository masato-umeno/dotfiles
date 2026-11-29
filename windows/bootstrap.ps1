Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$DesktopSource = Join-Path $RepoRoot "windows\desktop"
$DesktopTarget = [Environment]::GetFolderPath("Desktop")
$RunShortcutDir = "C:\runshortcut"
$ProfileSource = Join-Path $RepoRoot "windows\powershell\Microsoft.PowerShell_profile.ps1"
$ProfileTarget = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "PowerShell\Microsoft.PowerShell_profile.ps1"
$TerminalSettings = Join-Path $env:LOCALAPPDATA "Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
# Windows Terminal generates this profile for the newest installed PowerShell 7.
$PwshProfileGuid = "{574e775e-4f2a-5b96-ac1e-a2962a402336}"
$GitBashRcSource = Join-Path $RepoRoot "windows\git-bash\.bashrc"
$GitBashRcTarget = Join-Path $HOME ".bashrc"
$GitBashProfileSource = Join-Path $RepoRoot "windows\git-bash\.bash_profile"
$GitBashProfileTarget = Join-Path $HOME ".bash_profile"
$GitBashInputRcSource = Join-Path $RepoRoot "windows\git-bash\.inputrc"
$GitBashInputRcTarget = Join-Path $HOME ".inputrc"
$WslConfigSource = Join-Path $RepoRoot "windows\wsl\.wslconfig"
$WslConfigTarget = Join-Path $HOME ".wslconfig"
$VscodeSource = Join-Path $RepoRoot "windows\vscode\settings.json"
$VscodeTarget = Join-Path $env:APPDATA "Code\User\settings.json"
$MiseConfigSource = Join-Path $RepoRoot "windows\mise\config.toml"
$MiseConfigTarget = Join-Path $HOME ".config\mise\config.toml"
$MiseShimsDir = Join-Path $env:LOCALAPPDATA "mise\shims"
$AgyPluginSource = Join-Path $RepoRoot "antigravity\.gemini\config\plugins\agent-workflow"
$AgyPluginTarget = Join-Path $HOME ".gemini\config\plugins\agent-workflow"

$AppsWinget = @(
  "Microsoft.PowerShell",
  "Microsoft.WindowsTerminal",
  "Git.Git",
  "jdx.mise",
  "astral-sh.uv",
  "direnv.direnv",
  "junegunn.fzf",
  "x-motemen.ghq",
  "jqlang.jq",
  "ajeetdsouza.zoxide",
  "Gitleaks.Gitleaks",
  "koalaman.shellcheck",
  "7zip.7zip",
  "WinMerge.WinMerge",
  "SlackTechnologies.Slack",
  "Zoom.Zoom",
  "Google.Chrome",
  "sakura-editor.sakura",
  "Microsoft.VisualStudioCode",
  "Google.Antigravity",
  "Google.AntigravityCLI"
)

function Ensure-Directory([string]$Path) {
  if (-not (Test-Path $Path)) {
    New-Item -ItemType Directory -Path $Path | Out-Null
  }
}

function Test-PathEntry([string]$PathValue, [string]$Entry) {
  if (-not $PathValue) { return $false }
  $normalized = $Entry.TrimEnd("\")
  foreach ($part in ($PathValue -split ";")) {
    if ($part.Trim().TrimEnd("\") -ieq $normalized) {
      return $true
    }
  }
  return $false
}

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
  throw "winget is required. Install or update App Installer, then run this script again."
}

Write-Host "[1/10] Install apps and CLI tools"
foreach ($app in $AppsWinget) {
  winget install --id $app --exact --accept-source-agreements --accept-package-agreements
}
winget install --id "9NSBB9XTJW86" --exact --source msstore --accept-source-agreements --accept-package-agreements

Write-Host "[2/10] Place .bat files on Desktop"
if (Test-Path $DesktopSource) {
  Ensure-Directory $DesktopTarget
  Copy-Item -Path (Join-Path $DesktopSource "*.bat") -Destination $DesktopTarget -Force
} else {
  Write-Host "skip: desktop source not found: $DesktopSource"
}

Write-Host "[3/10] Create C:\runshortcut and add to PATH"
Ensure-Directory $RunShortcutDir
$UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
if (-not $UserPath) { $UserPath = "" }
if (-not (Test-PathEntry $UserPath $RunShortcutDir)) {
  $NewUserPath = ($UserPath.TrimEnd(";") + ";" + $RunShortcutDir).TrimStart(";")
  [Environment]::SetEnvironmentVariable("Path", $NewUserPath, "User")
  $env:Path = $NewUserPath + ";" + [Environment]::GetEnvironmentVariable("Path", "Machine")
}

Write-Host "[4/10] Install PowerShell profile"
if (Test-Path $ProfileSource) {
  Ensure-Directory (Split-Path $ProfileTarget -Parent)
  Copy-Item -Path $ProfileSource -Destination $ProfileTarget -Force
} else {
  Write-Host "skip: profile source not found: $ProfileSource"
}

Write-Host "[5/10] Make PowerShell 7 the Windows Terminal default profile"
if (Test-Path $TerminalSettings) {
  # Replace only this value to keep the comments and formatting of the file.
  $Settings = [IO.File]::ReadAllText($TerminalSettings)
  $Pattern = '("defaultProfile"\s*:\s*)"[^"]*"'
  if ($Settings -match $Pattern) {
    $NewSettings = $Settings -replace $Pattern, ('$1"' + $PwshProfileGuid + '"')
    if ($NewSettings -ne $Settings) {
      [IO.File]::WriteAllText($TerminalSettings, $NewSettings)
    }
  } else {
    Write-Host "skip: defaultProfile not found in $TerminalSettings"
  }
} else {
  Write-Host "skip: open Windows Terminal once, then run this script again: $TerminalSettings"
}

Write-Host "[6/10] Install Git Bash settings"
if (
  (Test-Path $GitBashRcSource) -and
  (Test-Path $GitBashProfileSource) -and
  (Test-Path $GitBashInputRcSource)
) {
  Copy-Item -Path $GitBashRcSource -Destination $GitBashRcTarget -Force
  Copy-Item -Path $GitBashProfileSource -Destination $GitBashProfileTarget -Force
  Copy-Item -Path $GitBashInputRcSource -Destination $GitBashInputRcTarget -Force
} else {
  Write-Host "skip: Git Bash settings not found"
}

Write-Host "[7/10] Install .wslconfig"
if (Test-Path $WslConfigSource) {
  Copy-Item -Path $WslConfigSource -Destination $WslConfigTarget -Force
} else {
  Write-Host "skip: wsl config not found: $WslConfigSource"
}

Write-Host "[8/10] Install VS Code settings"
if (Test-Path $VscodeSource) {
  Ensure-Directory (Split-Path $VscodeTarget -Parent)
  Copy-Item -Path $VscodeSource -Destination $VscodeTarget -Force
} else {
  Write-Host "skip: vscode settings not found: $VscodeSource"
}

Write-Host "[9/10] Set up mise (Node / Python)"
if (Test-Path $MiseConfigSource) {
  Ensure-Directory (Split-Path $MiseConfigTarget -Parent)
  Copy-Item -Path $MiseConfigSource -Destination $MiseConfigTarget -Force
} else {
  Write-Host "skip: mise config not found: $MiseConfigSource"
}
# Prepend shims so they win over the Microsoft Store python stub in WindowsApps
$UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
if (-not $UserPath) { $UserPath = "" }
if (-not (Test-PathEntry $UserPath $MiseShimsDir)) {
  $NewUserPath = ($MiseShimsDir + ";" + $UserPath).TrimEnd(";")
  [Environment]::SetEnvironmentVariable("Path", $NewUserPath, "User")
}
$env:Path = [Environment]::GetEnvironmentVariable("Path", "User") + ";" + [Environment]::GetEnvironmentVariable("Path", "Machine")
mise install

Write-Host "[10/10] Link the Antigravity agent-workflow plugin"
# A junction keeps the plugin in sync with this repository, like Stow on macOS.
$AgyPluginItem = Get-Item $AgyPluginTarget -Force -ErrorAction SilentlyContinue
if (-not $AgyPluginItem) {
  Ensure-Directory (Split-Path $AgyPluginTarget -Parent)
  New-Item -ItemType Junction -Path $AgyPluginTarget -Target $AgyPluginSource | Out-Null
} elseif ($AgyPluginItem.LinkType -eq "Junction" -and "$($AgyPluginItem.Target)" -ieq "$AgyPluginSource") {
  Write-Host "skip: already linked: $AgyPluginTarget"
} else {
  Write-Host "skip: move it away and run this script again: $AgyPluginTarget"
}

Write-Host "Windows bootstrap complete."
Write-Host "Reopen PowerShell and Git Bash to load the updated environment."

Write-Host "Next steps (WSL2 + Ubuntu):"
Write-Host "  wsl --install -d Ubuntu"
Write-Host "  wsl --set-default-version 2"
Write-Host "  wsl --update"
Write-Host "Docker on Ubuntu:"
Write-Host "  sudo apt-get update"
Write-Host "  sudo apt-get install -y ca-certificates curl gnupg"
Write-Host "  sudo install -m 0755 -d /etc/apt/keyrings"
Write-Host "  curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg"
Write-Host '  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo $VERSION_CODENAME) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null'
Write-Host "  sudo apt-get update"
Write-Host "  sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin"
Write-Host '  sudo usermod -aG docker $USER'
Write-Host "  newgrp docker"
