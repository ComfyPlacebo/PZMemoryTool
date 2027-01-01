# Builds the PZ Memory Tool mod's Java part and installs the mod into the Workshop upload folder:
#   %USERPROFILE%\Zomboid\Workshop\PZMemoryTool\Contents\mods\PZMemoryTool
# Usage (PowerShell):  powershell -ExecutionPolicy Bypass -File mod\build-mod.ps1
$ErrorActionPreference = 'Stop'
$here  = Split-Path -Parent $MyInvocation.MyCommand.Path
$game  = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
if ($env:PZ_GAME) { $game = $env:PZ_GAME }
$out   = Join-Path $here 'build'
$cls   = Join-Path $out 'classes'
$jar   = Join-Path $here 'PZMemoryTool\42\media\java\client\PZMemoryTool.jar'
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Force $cls | Out-Null
$src = Get-ChildItem (Join-Path $here 'java\src') -Recurse -Filter *.java | ForEach-Object FullName
# The game's jar is built for Java 25. With an older JDK, compile against a stand-in for the one
# game class the mod uses (java\stubs); the stand-in is not packed into the jar.
$stubCls = Join-Path $out 'stubs'
New-Item -ItemType Directory -Force $stubCls | Out-Null
$stub = Get-ChildItem (Join-Path $here 'java\stubs') -Recurse -Filter *.java | ForEach-Object FullName
& javac --release 17 -encoding UTF-8 -nowarn -proc:none -d $stubCls $stub
if ($LASTEXITCODE -ne 0) { throw 'javac (stubs) failed' }
& javac --release 17 -encoding UTF-8 -nowarn -proc:none -cp $stubCls -d $cls $src
if ($LASTEXITCODE -ne 0) { throw 'javac failed' }
New-Item -ItemType Directory -Force (Split-Path $jar) | Out-Null
if (Test-Path $jar) { Remove-Item $jar -Force }
& jar cf $jar -C $cls .
if ($LASTEXITCODE -ne 0) { throw 'jar failed' }
Write-Host "built $jar"

$dest = Join-Path $env:USERPROFILE 'Zomboid\Workshop\PZMemoryTool\Contents\mods\PZMemoryTool\42'
New-Item -ItemType Directory -Force $dest | Out-Null
Copy-Item (Join-Path $here 'PZMemoryTool\42\*') $dest -Recurse -Force
Write-Host "installed into $dest"
