param([switch]$VerifyInstall)
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
$root = (Get-Location).Path
$plist = Get-Content src/macos/Info.plist -Raw
if ($plist -notmatch '<key>CFBundleShortVersionString</key>\s*<string>(\d+\.\d+\.\d+)</string>') { throw 'Missing application version' }
$version = $Matches[1]
$work = Join-Path $root '.build/windows'
$app = Join-Path $work 'app'
if (Test-Path $work) { Remove-Item -LiteralPath $work -Recurse -Force }
New-Item -Type Directory -Force -Path "$app/web", 'dist' | Out-Null
$sdk = '1.0.4022.49'
$source = "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/$sdk/microsoft.web.webview2.$sdk.nupkg"
Invoke-WebRequest $source -OutFile "$work/webview2.zip"
if ((Get-FileHash "$work/webview2.zip").Hash -ne 'ee9de67e5bb9ef3a96c5689b2efc8188e2df160a0e79234c0404243782fde5fb') { throw 'WebView2 SDK checksum mismatch' }
Expand-Archive "$work/webview2.zip" "$work/sdk"
Copy-Item "$work/sdk/lib/net462/Microsoft.Web.WebView2.Core.dll", "$work/sdk/lib/net462/Microsoft.Web.WebView2.WinForms.dll", "$work/sdk/build/native/x64/WebView2Loader.dll", 'src/assets/Interlude.ico', 'LICENSE' $app
Copy-Item "$work/sdk/LICENSE.txt" "$app/WebView2-LICENSE.txt"
Copy-Item "$work/sdk/NOTICE.txt" "$app/WebView2-NOTICE.txt"
Copy-Item src/web/index.html, src/web/app.js, src/web/backdrop.html "$app/web"
Copy-Item src/web/scenery "$app/web" -Recurse
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$compiler = & $vswhere -latest -products '*' -requires Microsoft.Component.MSBuild -find 'MSBuild\**\Bin\Roslyn\csc.exe' | Select-Object -First 1
if (!$compiler) { throw 'Install Visual Studio 2022 Build Tools with Roslyn' }
$framework = "${env:ProgramFiles(x86)}\Reference Assemblies\Microsoft\Framework\.NETFramework\v4.8"
if (!(Test-Path "$framework/mscorlib.dll")) { throw 'Missing .NET Framework 4.8 targeting pack' }
Set-Content "$work/Version.cs" "[assembly: System.Reflection.AssemblyVersion(`"$version.0`" )]" -Encoding utf8
$sources = (Get-ChildItem 'src/windows/*.cs').FullName
& $compiler /nologo /noconfig /nostdlib+ /codepage:65001 /langversion:7.3 /deterministic /optimize+ /platform:x64 /target:winexe `
    "/out:$app/Interlude.exe" '/win32manifest:src/windows/Manifest.xml' '/win32icon:src/assets/Interlude.ico' `
    "/lib:$framework" '/r:mscorlib.dll,System.dll,System.Core.dll,System.Drawing.dll,System.Windows.Forms.dll,System.Web.Extensions.dll,System.Net.Http.dll' `
    "/r:$app/Microsoft.Web.WebView2.Core.dll" "/r:$app/Microsoft.Web.WebView2.WinForms.dll" $sources tests/Windows.cs "$work/Version.cs"
if ($LASTEXITCODE) { throw 'Windows compilation failed' }
$nsis = "${env:ProgramFiles(x86)}\NSIS\makensis.exe"
if (!(Test-Path $nsis)) { $nsis = (Get-Command makensis.exe).Source }
& $nsis /NOCD /V2 /INPUTCHARSET UTF8 "/DVERSION=$version" src/windows/Installer.nsi
if ($LASTEXITCODE) { throw 'Packaging failed' }
$installer = Join-Path $root "dist/Interlude-$version-Windows-x64.exe"
if ($VerifyInstall) {
    if ($env:GITHUB_ACTIONS -ne 'true') { throw 'Install verification requires a clean CI runner' }
    $installed = "$env:LOCALAPPDATA\Programs\Interlude"
    if (Test-Path $installed) { throw 'Refusing to replace an existing installation' }
    $executable = Join-Path $installed 'Interlude.exe'
    $legacyMarker = [System.Threading.Mutex]::new($false, 'Local\Interlude.Desktop')
    try {
        $setup = Start-Process $installer -ArgumentList '/S' -PassThru -Wait
        if ($setup.ExitCode -or !(Test-Path $executable)) { throw "First install with unrelated marker failed: $($setup.ExitCode)" }
        $before = (Get-FileHash $executable).Hash
        $lock = [System.IO.File]::Open($executable, 'Open', 'Read', 'Read')
        try {
            $blocked = Start-Process $installer -ArgumentList '/S' -PassThru -Wait
            if ($blocked.ExitCode -ne 32) { throw "Expected locked setup to stop, got $($blocked.ExitCode)" }
            $blocked = Start-Process "$installed/Uninstall.exe" -ArgumentList "/S _?=$installed" -PassThru -Wait
            if ($blocked.ExitCode -ne 32) { throw "Expected locked uninstall to stop, got $($blocked.ExitCode)" }
        } finally { $lock.Dispose() }
        if ((Get-FileHash $executable).Hash -ne $before -or !(Test-Path "$installed/web/app.js")) { throw 'Blocked operation altered the installation' }
        $retry = Start-Process $installer -ArgumentList '/S' -PassThru -Wait
        if ($retry.ExitCode) { throw "Reinstall after unlock failed: $($retry.ExitCode)" }
        Write-Host 'PASS: first install with unrelated marker, locked upgrade and uninstall, retry after unlock'
    } finally { $legacyMarker.Dispose() }
    $data = "$env:LOCALAPPDATA\Interlude\Data"
    New-Item -Type Directory -Force -Path $data | Out-Null
    Set-Content "$data/updates.json" (@{ installed = $version; automatic = $false } | ConvertTo-Json) -Encoding utf8
    $hold = [System.IO.File]::Open($executable, 'Open', 'Read', 'Read')
    try {
        $upgrade = Start-Process $installer -ArgumentList '/S /UPDATE' -PassThru
        Start-Sleep -Seconds 2
        if ($upgrade.HasExited) { throw 'Automatic installer did not wait for the running application' }
    } finally { $hold.Dispose() }
    if (!$upgrade.WaitForExit(90000) -or $upgrade.ExitCode) { throw 'Automatic installation failed' }
    Start-Sleep -Seconds 3
    $relaunched = @(Get-Process Interlude -ErrorAction SilentlyContinue | Where-Object Path -eq $executable)
    if ($relaunched.Count -ne 1) { throw 'Automatic installer did not restart Interlude' }
    $relaunched[0].Kill()
    if (!$relaunched[0].WaitForExit(10000)) { throw 'Restarted process did not exit' }
    Write-Host 'PASS: silent upgrade waits for unlock and restarts Interlude'
    Get-ChildItem $app -File -Recurse | ForEach-Object {
        $copy = Join-Path $installed ($_.FullName.Substring($app.Length + 1))
        if ((Get-FileHash $copy).Hash -ne (Get-FileHash $_.FullName).Hash) { throw "Mismatch: $copy" }
    }
    $test = Start-Process "$installed/Interlude.exe" -ArgumentList '--verify' -PassThru
    $report = Join-Path $env:TEMP "Interlude-$($test.Id).log"
    if (!$test.WaitForExit(90000)) { $test.Kill(); throw 'WebView2 test timed out' }
    $result = Get-Content $report -Raw
    Write-Host $result
    if ($test.ExitCode -or !$result.StartsWith("PASS: Interlude $version ")) { throw 'Application verification failed' }
    $remove = Start-Process "$installed/Uninstall.exe" -ArgumentList '/S' -Wait -PassThru
    if ($remove.ExitCode -or (Test-Path "$installed/Interlude.exe")) { throw 'Uninstall verification failed' }
}
Get-FileHash $installer
