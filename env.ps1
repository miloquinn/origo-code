param([string]$DevEcoHome = $env:DEVECO_HOME)

# Dot-source to configure only this PowerShell session: . .\env.ps1
if (-not $DevEcoHome) {
    $candidates = @(
        (Join-Path $env:ProgramFiles 'Huawei\DevEco Studio'),
        (Join-Path $env:ProgramFiles 'DevEco Studio')
    )
    $registryPaths = @(
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $candidates += Get-ItemProperty $registryPaths -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -eq 'DevEco Studio' } |
        Select-Object -ExpandProperty InstallLocation
    $DevEcoHome = $candidates | Where-Object {
        $_ -and (Test-Path (Join-Path $_ 'tools\hvigor\bin'))
    } | Select-Object -First 1
}
if (-not $DevEcoHome) {
    throw 'DevEco Studio was not found. Pass -DevEcoHome with its installation directory.'
}
foreach ($relativePath in @('sdk', 'jbr', 'tools\hvigor\bin', 'tools\ohpm\bin', 'tools\node')) {
    if (-not (Test-Path (Join-Path $DevEcoHome $relativePath))) {
        throw "DevEco Studio is missing $relativePath in $DevEcoHome."
    }
}
$env:DEVECO_HOME = (Resolve-Path $DevEcoHome).Path
$env:DEVECO_SDK_HOME = Join-Path $env:DEVECO_HOME 'sdk'
$env:JAVA_HOME = Join-Path $env:DEVECO_HOME 'jbr'
$toolPaths = @(
    (Join-Path $env:DEVECO_HOME 'tools\hvigor\bin'),
    (Join-Path $env:DEVECO_HOME 'tools\ohpm\bin'),
    (Join-Path $env:DEVECO_HOME 'tools\node'),
    (Join-Path $env:JAVA_HOME 'bin'),
    (Join-Path $env:DEVECO_SDK_HOME 'default\openharmony\toolchains')
)
$env:Path = ($toolPaths + ($env:Path -split ';') | Select-Object -Unique) -join ';'
Write-Host "DevEco environment ready: $env:DEVECO_HOME"
