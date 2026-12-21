# Starts the emulator detached and headless; prints its process id.
# Usage: powershell -File start_emu.ps1 [-Avd atg_p4] [-Port 5560]
param([string]$Avd = "atg_p4", [int]$Port = 5560)
$work = if ($env:ATG_WORK) { $env:ATG_WORK } else { Join-Path $env:TEMP "atg_adb" }
New-Item -ItemType Directory -Force $work | Out-Null
$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { Join-Path $env:LOCALAPPDATA "Android\sdk" }
$p = Start-Process -FilePath (Join-Path $sdk "emulator\emulator.exe") `
  -ArgumentList "-avd", $Avd, "-port", $Port, "-no-snapshot", "-no-audio", "-no-window", "-no-boot-anim", "-gpu", "host" `
  -PassThru -RedirectStandardOutput (Join-Path $work "emu_$Port.log") -RedirectStandardError (Join-Path $work "emu_$Port.err") -WindowStyle Hidden
$p.Id
