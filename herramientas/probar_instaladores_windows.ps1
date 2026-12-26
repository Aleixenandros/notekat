$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') { throw 'Esta prueba instala aplicaciones y solo debe ejecutarse en el runner del CI.' }
$version = (Select-String -Path pubspec.yaml -Pattern '^version: ([^+]+)').Matches.Groups[1].Value
$carpeta = Join-Path $env:ProgramFiles 'Notekat'
$msi = (Resolve-Path "distribucion/notekat-$version-windows-x64.msi").Path
$exe = (Resolve-Path "distribucion/notekat-$version-windows-x64-setup.exe").Path
$registros = Join-Path (Get-Location) 'build/instaladores/registros'
New-Item -ItemType Directory -Force $registros | Out-Null
$testigo = Join-Path $env:APPDATA 'Aleixenandros/Notekat/vault/prueba-instalador.txt'
New-Item -ItemType Directory -Force (Split-Path $testigo) | Out-Null
Set-Content $testigo 'Conservar las notas del usuario'
# La aplicación debe abrir la bóveda existente, además de dejar sus archivos intactos.
$bovedaAnterior = Join-Path (Split-Path $testigo) 'workspace.json'
@{version=1; preferencias=@{prueba_instalador='Conservar la bóveda'}} |
    ConvertTo-Json -Depth 5 | Set-Content $bovedaAnterior -Encoding utf8

function Ejecutar-Instalador($programa, $argumentos) {
    $proceso = Start-Process -FilePath $programa -ArgumentList $argumentos -Wait -PassThru
    if ($proceso.ExitCode -notin @(0, 3010)) {
        Get-ChildItem $registros -Filter '*.log' | ForEach-Object { Get-Content $_ -Tail 100 }
        throw "El instalador terminó con código $($proceso.ExitCode)"
    }
}

function Abrir-Aplicacion($ejecutable) {
    $aplicacion = Start-Process $ejecutable -PassThru
    try {
        Start-Sleep -Seconds 5
        $aplicacion.Refresh()
        if ($aplicacion.HasExited) { throw "La aplicación no arranca: $($aplicacion.ExitCode)" }
        $aplicacion.CloseMainWindow() | Out-Null
        if (-not $aplicacion.WaitForExit(10000)) { throw 'La aplicación instalada no se cierra correctamente' }
        Comprobar-Salida $aplicacion
    } finally {
        if (-not $aplicacion.HasExited) { Stop-Process -Id $aplicacion.Id -ErrorAction SilentlyContinue }
    }
}

function Comprobar-Salida($proceso) {
    if ($proceso.ExitCode -ne 0) {
        Get-WinEvent -FilterHashtable @{LogName='Application'; Id=1000; StartTime=(Get-Date).AddMinutes(-5)} -ErrorAction SilentlyContinue |
            Where-Object Message -Match 'notekat|flutter_windows' | Select-Object TimeCreated, Message | Format-List | Out-String | Write-Output
        throw "La aplicación termina con código $($proceso.ExitCode)"
    }
}

# Con la aplicación abierta, lo que se abre desde fuera lo recoge esa ventana:
# el segundo proceso termina y la nota acaba en la bóveda del primero.
function Comprobar-Entrada($ejecutable) {
    $nota = Join-Path $env:RUNNER_TEMP "Nota de fuera $([Guid]::NewGuid().ToString('N')).md"
    Set-Content $nota 'Texto de otro programa' -Encoding utf8
    $aplicacion = Start-Process $ejecutable -PassThru
    try {
        Start-Sleep -Seconds 5
        $segundo = Start-Process $ejecutable -ArgumentList "`"$nota`"" -PassThru
        $null = $segundo.Handle
        if (-not $segundo.WaitForExit(15000)) {
            Stop-Process -Id $segundo.Id
            throw 'El archivo abierto desde fuera ha arrancado una segunda aplicación'
        }
        Comprobar-Salida $segundo
        $carpetaNotas = Join-Path (Split-Path $testigo) 'notes'
        $encontrada = $null
        for ($intento = 0; $intento -lt 15 -and -not $encontrada; $intento++) {
            Start-Sleep -Seconds 1
            $encontrada = Get-ChildItem $carpetaNotas -Recurse -Filter (Split-Path $nota -Leaf) -ErrorAction SilentlyContinue
        }
        if (-not $encontrada) { throw 'La nota abierta desde fuera no ha llegado a la bóveda' }
        $aplicacion.CloseMainWindow() | Out-Null
        if (-not $aplicacion.WaitForExit(10000)) { throw 'La aplicación no se cierra tras recibir un archivo' }
    } finally {
        if (-not $aplicacion.HasExited) { Stop-Process -Id $aplicacion.Id -ErrorAction SilentlyContinue }
    }
}

function Comprobar-Registro {
    $orden = (Get-Item 'Registry::HKEY_LOCAL_MACHINE\Software\Classes\notekat\shell\open\command').GetValue('')
    if ($orden -ne "`"$carpeta\notekat.exe`" `"%1`"") { throw "Los enlaces notekat no están registrados: $orden" }
    $abrirCon = Get-Item 'Registry::HKEY_LOCAL_MACHINE\Software\Classes\.md\OpenWithProgids'
    if ('Notekat.markdown' -notin $abrirCon.GetValueNames()) { throw 'Notekat no se ofrece para abrir los .md' }
}

function Comprobar-Instalacion {
    foreach ($archivo in @('notekat.exe', 'flutter_windows.dll', 'vcruntime140.dll', 'data/flutter_assets/AssetManifest.bin')) {
        if (-not (Test-Path (Join-Path $carpeta $archivo))) { throw "Falta $archivo" }
    }
    $acceso = Join-Path ([Environment]::GetFolderPath('CommonPrograms')) 'Notekat/Notekat.lnk'
    if (-not (Test-Path $acceso)) { throw 'Falta el acceso del menú Inicio' }
    Comprobar-Registro
    Abrir-Aplicacion (Join-Path $carpeta 'notekat.exe')
    Comprobar-Entrada (Join-Path $carpeta 'notekat.exe')
    $datosAnteriores = Get-Content $bovedaAnterior -Raw | ConvertFrom-Json -AsHashtable
    if ($datosAnteriores.preferencias['prueba_instalador'] -ne 'Conservar la bóveda') {
        throw 'No se han conservado las preferencias'
    }
}

function Comprobar-Desinstalacion {
    if (Test-Path (Join-Path $carpeta 'notekat.exe')) { throw 'El ejecutable sigue instalado' }
    if (Test-Path 'Registry::HKEY_LOCAL_MACHINE\Software\Classes\notekat') { throw 'Los enlaces notekat siguen registrados' }
    if ((Get-Content $testigo) -ne 'Conservar las notas del usuario') { throw 'Se han modificado los datos del usuario' }
}

Ejecutar-Instalador 'msiexec.exe' "/i `"$msi`" /qn /norestart /l*v `"$registros/msi-instalar.log`""
Comprobar-Instalacion
Ejecutar-Instalador 'msiexec.exe' "/x `"$msi`" /qn /norestart /l*v `"$registros/msi-quitar.log`""
Comprobar-Desinstalacion
Ejecutar-Instalador $exe "/install /quiet /norestart /log `"$registros/exe-instalar.log`""
Comprobar-Instalacion
Ejecutar-Instalador $exe "/uninstall /quiet /norestart /log `"$registros/exe-quitar.log`""
Comprobar-Desinstalacion
Write-Output 'MSI y EXE: instalación, arranque y desinstalación correctos; datos conservados.'

$portable = Join-Path $env:RUNNER_TEMP 'Notekat portable'
New-Item -ItemType Directory $portable | Out-Null
$nombrePortable = "notekat-$version-windows-x64_portable.exe"
Copy-Item "distribucion/$nombrePortable" $portable

function Abrir-Portable($directorio) {
    $lanzador = Start-Process (Join-Path $directorio $nombrePortable) -PassThru
    $hijo = $null
    try {
        for ($intento = 0; $intento -lt 60; $intento++) {
            Start-Sleep -Seconds 1
            $lanzador.Refresh()
            if ($lanzador.HasExited) { throw "El portable ha terminado antes de abrirse: $($lanzador.ExitCode)" }
            $hijo = Get-CimInstance Win32_Process -Filter "ParentProcessId = $($lanzador.Id) AND Name = 'notekat.exe'" | Select-Object -First 1
            if ($hijo) { break }
        }
        if (-not $hijo) { throw 'El EXE portable no ha abierto Notekat' }
        $aplicacion = Get-Process -Id $hijo.ProcessId
        # Conservar el handle mientras vive: Get-Process no lo abre de antemano
        # y, si el hijo sale rápidamente, ExitCode quedaría sin valor.
        $null = $aplicacion.Handle
        Start-Sleep -Seconds 5
        $aplicacion.Refresh()
        if ($aplicacion.HasExited) { throw 'La aplicación portable se ha cerrado inesperadamente' }
        if (-not (Test-Path (Join-Path $directorio 'datos/boveda/workspace.json'))) {
            throw 'El portable no ha creado su bóveda junto al EXE original'
        }
        $aplicacion.CloseMainWindow() | Out-Null
        if (-not $aplicacion.WaitForExit(10000)) { throw 'La aplicación portable no se cierra correctamente' }
        if (-not $lanzador.WaitForExit(10000)) { throw 'El lanzador portable no termina al cerrar Notekat' }
        Comprobar-Salida $aplicacion
        Comprobar-Salida $lanzador
        if (Test-Path $hijo.ExecutablePath) { throw 'El portable no ha limpiado los binarios temporales' }
    } finally {
        if ($hijo) { Stop-Process -Id $hijo.ProcessId -ErrorAction SilentlyContinue }
        if (-not $lanzador.HasExited) { Stop-Process -Id $lanzador.Id -ErrorAction SilentlyContinue }
    }
}

Abrir-Portable $portable
$boveda = Join-Path $portable 'datos/boveda/workspace.json'
if (-not (Test-Path $boveda)) { throw 'El portable no ha creado su bóveda junto al ejecutable' }
$datos = Get-Content $boveda -Raw | ConvertFrom-Json -AsHashtable
$datos.preferencias['prueba_portable'] = 'Conservar al trasladar'
$datos | ConvertTo-Json -Depth 30 | Set-Content $boveda -Encoding utf8
$trasladado = Join-Path $env:RUNNER_TEMP 'Notekat trasladada'
Move-Item $portable $trasladado
Abrir-Portable $trasladado
$datos = Get-Content (Join-Path $trasladado 'datos/boveda/workspace.json') -Raw | ConvertFrom-Json -AsHashtable
if ($datos.preferencias['prueba_portable'] -ne 'Conservar al trasladar') { throw 'Se ha perdido la bóveda portable' }
Comprobar-Desinstalacion
Write-Output 'EXE portable: arranque autónomo, limpieza temporal y conservación de datos tras trasladar la carpeta correctos.'
