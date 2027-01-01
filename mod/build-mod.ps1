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
$pzJar = Join-Path $game 'projectzomboid.jar'
# Prefer a JDK 25 (the game's jar is built for Java 25): compile against the game's real classes.
$jdk25 = Get-ChildItem 'C:\Program Files\Eclipse Adoptium','C:\Program Files\Java','C:\Program Files\Microsoft' -Directory -Filter 'jdk-25*' -ErrorAction SilentlyContinue | Select-Object -First 1
if ($jdk25 -and (Test-Path $pzJar)) {
    $javac = Join-Path $jdk25.FullName 'bin\javac.exe'
    $jarExe = Join-Path $jdk25.FullName 'bin\jar.exe'
    Write-Host "compiling with $javac against $pzJar"
    & $javac --release 25 -encoding UTF-8 -nowarn -proc:none -cp $pzJar -d $cls $src
    if ($LASTEXITCODE -ne 0) { throw 'javac failed' }
} else {
    # Fallback for older JDKs: compile against a stand-in for the one game class the mod uses
    # (java\stubs); the stand-in is not packed into the jar.
    $javac = 'javac'; $jarExe = 'jar'
    Write-Host 'no JDK 25 found: compiling with the stand-in (java\stubs)'
    $stubCls = Join-Path $out 'stubs'
    New-Item -ItemType Directory -Force $stubCls | Out-Null
    $stub = Get-ChildItem (Join-Path $here 'java\stubs') -Recurse -Filter *.java | ForEach-Object FullName
    & javac --release 17 -encoding UTF-8 -nowarn -proc:none -d $stubCls $stub
    if ($LASTEXITCODE -ne 0) { throw 'javac (stubs) failed' }
    & javac --release 17 -encoding UTF-8 -nowarn -proc:none -cp $stubCls -d $cls $src
    if ($LASTEXITCODE -ne 0) { throw 'javac failed' }
}
New-Item -ItemType Directory -Force (Split-Path $jar) | Out-Null
if (Test-Path $jar) { Remove-Item $jar -Force }
& $jarExe cf $jar -C $cls .
if ($LASTEXITCODE -ne 0) { throw 'jar failed' }
Write-Host "built $jar"

$dest = Join-Path $env:USERPROFILE 'Zomboid\Workshop\PZMemoryTool\Contents\mods\PZMemoryTool\42'
New-Item -ItemType Directory -Force $dest | Out-Null
Copy-Item (Join-Path $here 'PZMemoryTool\42\*') $dest -Recurse -Force
Write-Host "installed into $dest"
