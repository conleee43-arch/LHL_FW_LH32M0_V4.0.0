<# Keil UV4 command-line build: locate UV4.exe, log to $env:TEMP by default, summarize diagnostics and Program Size.
   Params: -ProjectPath <uvprojx> [-Rebuild] [-Target <name>] [-Uv4Path <path>] [-LogPath <path>]
   Exit: 0 ok (warnings allowed); 3 project file missing; 127 Keil not installed; otherwise UV4 exit code #>
[CmdletBinding()] param(
  [Parameter(Mandatory=$true,Position=0)][string]$ProjectPath,
  [switch]$Rebuild,[string]$Target,[string]$Uv4Path,[string]$LogPath)
$ErrorActionPreference='Stop'
if(-not (Test-Path $ProjectPath -PathType Leaf)){ Write-Error "Keil project file not found: $ProjectPath"; exit 3 }
$proj=(Resolve-Path $ProjectPath).Path
$name=[IO.Path]::GetFileNameWithoutExtension($proj)

# Locate UV4: explicit path > PATH > common install dirs
$uv4=$null
if(-not [string]::IsNullOrWhiteSpace($Uv4Path)){
  if(Test-Path $Uv4Path -PathType Leaf){ $uv4=(Resolve-Path $Uv4Path).Path }
  else{ throw "Specified UV4.exe not found: $Uv4Path" }
} else {
  $cmd=Get-Command 'UV4.exe' -ErrorAction SilentlyContinue
  if($cmd){ $uv4=$cmd.Source }
  else{ foreach($c in @('C:\Keil_v5\UV4\UV4.exe','D:\Keil_v5\UV4\UV4.exe','C:\Keil\UV4\UV4.exe','D:\Keil\UV4\UV4.exe',
        "${env:ProgramFiles(x86)}\Keil_v5\UV4\UV4.exe","${env:ProgramFiles}\Keil_v5\UV4\UV4.exe")){
          if($c -and (Test-Path $c -PathType Leaf)){ $uv4=$c; break } } }
}
if(-not $uv4){
  Write-Warning 'UV4.exe not found on this machine. Report project as UNCOMPILED and pass -Uv4Path on PC with Keil MDK.'
  exit 127 }

if([string]::IsNullOrWhiteSpace($LogPath)){ $LogPath=Join-Path $env:TEMP "lh32_keil_build_$name.log" }
else{ $d=Split-Path $LogPath -Parent
      if($d -and -not (Test-Path $d)){ New-Item -ItemType Directory -Path $d -Force | Out-Null } }
Remove-Item $LogPath -Force -ErrorAction SilentlyContinue

$uv4Args=@($(if($Rebuild){'-r'}else{'-b'}),$proj)
if(-not [string]::IsNullOrWhiteSpace($Target)){ $uv4Args+=@('-t',$Target) }
$uv4Args+=@('-j0','-o',$LogPath)
Write-Host "Running Keil build: `"$uv4`" $($uv4Args -join ' ')"
$code=(Start-Process -FilePath $uv4 -ArgumentList $uv4Args -Wait -PassThru -NoNewWindow).ExitCode
Write-Host "UV4 exit code: $code"; Write-Host "Build log: $LogPath"

if(Test-Path $LogPath -PathType Leaf){
  $lines=Get-Content $LogPath -Encoding Default
  $diag=@($lines | Where-Object { $_ -match '^\s*\.\.?\\|error:|warning:|Error\(s\)|Warning\(s\)|Program Size:|Target not created|FromELF' })
  if($diag){ Write-Host '=== Build Diagnostics ==='; $diag | ForEach-Object { Write-Host $_ } }
  else{ Write-Host '=== Build Log Tail ==='; $lines | Select-Object -Last 20 | ForEach-Object { Write-Host $_ } }
  if(($lines -join "`n") -match 'L9511E|CreateProcess failed.*ArmCC'){
    Write-Warning 'Detected Keil/ARMCLANG installation or licensing error (L9511E / ArmCC). Verify local ARMCLANG toolchain (sw/include/lib), MDK license, or <pCCUsed> version; treat this project as UNCOMPILED until built on a valid Keil PC.' }
} else { Write-Warning "Keil log file was not created at $LogPath" }

switch($code){
  0 { Write-Host '[PASS] Build succeeded with 0 errors and 0 warnings.'; exit 0 }
  1 { Write-Host '[PASS WITH WARNINGS] Build succeeded with warnings.'; exit 0 }
  default { Write-Host "[FAIL] Keil build failed (UV4 exit code: $code)."; exit $code }
}
