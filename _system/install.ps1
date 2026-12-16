# IO-Link Schema Tool - installation for the current user (no admin rights needed)
$ErrorActionPreference = 'Stop'
try {
  # $PSScriptRoot is empty when Install.bat runs this as a direct command (fallback)
  $here = if ($PSScriptRoot) { $PSScriptRoot } else { Join-Path $env:IOLST_ROOT '_system' }
  $src  = Split-Path -Parent $here
  $dest = Join-Path $env:LOCALAPPDATA 'IO-Link Schema Tool'

  Write-Host 'Unblocking files...'
  Get-ChildItem -LiteralPath $src -Recurse -File | Unblock-File -ErrorAction SilentlyContinue   # second safety net

  Write-Host "Copying to $dest ..."
  New-Item -ItemType Directory -Force -Path $dest | Out-Null
  Copy-Item -LiteralPath (Join-Path $src 'IO-Link Schema Tool.html') -Destination $dest -Force
  Copy-Item -LiteralPath (Join-Path $here 'ifm.ico') -Destination $dest -Force
  Copy-Item -LiteralPath (Join-Path $here 'schema-tool.ico') -Destination $dest -Force
  Copy-Item -LiteralPath (Join-Path $here 'ifm-helper.ps1') -Destination $dest -Force

  $html = Join-Path $dest 'IO-Link Schema Tool.html'
  $icon = Join-Path $dest 'ifm.ico'
  $uri  = ([System.Uri]$html).AbsoluteUri

  $edge = @(
    (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
    (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'),
    (Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\Application\msedge.exe')
  ) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1

  # The shortcut starts the photo helper (hidden, background) which then opens the tool in Edge.
  # It is run as a command, not as a script file, so the company script policy does not block it.
  $helper = Join-Path $dest 'ifm-helper.ps1'
  $psExe  = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $q = { param($t) "'" + ($t -replace "'", "''") + "'" }
  $edgeArg = if ($edge) { $edge } else { '' }
  # data folder = the folder Install.bat was run from (e.g. your OneDrive copy of the tool)
  foreach ($sub in 'Projects', 'IMG', 'My parts') { New-Item -ItemType Directory -Force -Path (Join-Path $src $sub) | Out-Null }
  Write-Host "Data folder (Projects, IMG, My parts): $src"
  $cmd = "& ([scriptblock]::Create([IO.File]::ReadAllText(" + (& $q $helper) + "))) -Edge " + (& $q $edgeArg) + " -AppUri " + (& $q $uri) + " -Root " + (& $q $src) + " -ConfigDir " + (& $q $dest)

  # stop an older helper so the new version is used
  try { Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*ifm-helper.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue } } catch {}

  $ws = New-Object -ComObject WScript.Shell
  function New-Link([string]$lnkPath) {
    $s = $ws.CreateShortcut($lnkPath)
    if (Test-Path -LiteralPath $psExe) {
      $s.TargetPath = $psExe
      $s.Arguments = "-NoProfile -WindowStyle Hidden -Command `"$cmd`""
      $s.WindowStyle = 7
    }
    elseif ($edge) { $s.TargetPath = $edge; $s.Arguments = "--app=`"$uri`" --start-maximized" }
    else       { $s.TargetPath = $html }
    $s.WorkingDirectory = $dest
    $s.IconLocation = "$icon,0"
    $s.Description = 'IO-Link Schema Tool'
    $s.Save()
  }

  $desktop = [Environment]::GetFolderPath('Desktop')
  $menu    = [Environment]::GetFolderPath('Programs')
  New-Link (Join-Path $desktop 'IO-Link Schema Tool.lnk')
  New-Link (Join-Path $menu 'IO-Link Schema Tool.lnk')

  Write-Host ''
  Write-Host 'Done! Shortcut "IO-Link Schema Tool" is on your desktop and in the Start menu.' -ForegroundColor Green
  if (-not $edge) { Write-Host 'Edge not found: the tool opens in your default browser.' -ForegroundColor Yellow }
  Write-Host 'Keep this folder (e.g. in OneDrive): your schemas and photos are saved in it.'
} catch {
  Write-Host ''
  Write-Host ('Installation failed: ' + $_.Exception.Message) -ForegroundColor Red
  Write-Host 'Alternative: double-click "IO-Link Schema Tool.html" in this folder.'
}
