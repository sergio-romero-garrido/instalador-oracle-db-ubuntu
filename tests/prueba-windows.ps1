#Requires -Version 5.1
<#
  Pruebas automaticas para oracle-db.ps1 (sintaxis AST, validadores, perfiles,
  cifrado AES-256-HMAC, multi-instancia, linter SQL nativo y comandos CLI).
  Se ejecuta en Windows (CI) y en Linux con PowerShell (pwsh).
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$root   = Split-Path -Parent $PSScriptRoot
$script = Join-Path $root 'oracle-db.ps1'
$fails  = 0

function Assert-True {
    param([string]$Desc, [bool]$Cond)
    if ($Cond) { Write-Host "  [OK] $Desc" -ForegroundColor Green }
    else       { Write-Host "  [FALLO] $Desc" -ForegroundColor Red; $script:fails++ }
}

Write-Host '1) Analisis sintactico AST de oracle-db.ps1'
$tokens = $null; $parseErrors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile($script, [ref]$tokens, [ref]$parseErrors)
Assert-True 'Cero errores de sintaxis en oracle-db.ps1' ($parseErrors.Count -eq 0)
if ($parseErrors.Count -gt 0) {
    foreach ($e in $parseErrors) { Write-Host "     Linea $($e.Extent.StartLineNumber): $($e.Message)" -ForegroundColor Red }
}

# Comprobar UTF-8 BOM (critico para acentos en Windows PowerShell 5.1)
$rawBytes = [System.IO.File]::ReadAllBytes($script)
Assert-True 'Archivo guardado con UTF-8 BOM para PowerShell 5.1' ($rawBytes.Length -ge 3 -and $rawBytes[0] -eq 0xEF -and $rawBytes[1] -eq 0xBB -and $rawBytes[2] -eq 0xBF)

# Dot-source para pruebas unitarias aisladas
. $script

$tmpBase = Join-Path ([System.IO.Path]::GetTempPath()) "oradb-test-$(Get-Random)"
New-Item -ItemType Directory -Path $tmpBase -Force | Out-Null
try {
    $script:BaseDir      = $tmpBase
    $script:ConfigDir    = Join-Path $tmpBase 'config'
    $script:InstancesDir = Join-Path $script:ConfigDir 'instancias'
    $script:RemotesDir   = Join-Path $script:ConfigDir 'remotos'
    $script:ActiveFile   = Join-Path $script:ConfigDir 'actual.txt'
    $script:LogsDir      = Join-Path $tmpBase 'logs'
    $script:BackupsDir   = Join-Path $tmpBase 'backups'
    $script:WalletsDir   = Join-Path $tmpBase 'wallets'

    Write-Host '2) Validadores de contraseñas y generador CSPRNG'
    Assert-True 'Rechaza contraseña corta' ([bool](Get-PasswordProblem 'Ab1c'))
    Assert-True 'Rechaza contraseña sin mayúscula' ([bool](Get-PasswordProblem 'clave1234x'))
    Assert-True 'Rechaza contraseña con carácter prohibido @' ([bool](Get-PasswordProblem 'Clave@1234'))
    Assert-True 'Acepta contraseña fuerte válida' (-not (Get-PasswordProblem 'K9mP#vR4xT2q'))
    Assert-True 'Detecta contraseña previsible (Oracle123x)' ([bool](Get-PasswordWeakReason 'Oracle123x'))
    Assert-True 'Detecta contraseña que contiene al usuario' ([bool](Get-PasswordWeakReason 'MiAlumno99x' 'ALUMNO'))
    $gen = New-StrongPassword 18
    Assert-True 'Generador crea contraseña válida de 18 chars' ($gen.Length -eq 18 -and -not (Get-PasswordProblem $gen) -and -not (Get-PasswordWeakReason $gen))

    Write-Host '3) Validadores de usuarios, IPs y límites'
    Assert-True 'Rechaza usuario reservado SYSTEM' ([bool](Get-UserProblem 'system'))
    Assert-True 'Acepta usuario ALUMNO_1' (-not (Get-UserProblem 'alumno_1'))
    Assert-True 'IPv4 válida 192.168.1.50' (Test-IPv4Address '192.168.1.50')
    Assert-True 'Rechaza IPv4 inválida 999.1.1.1' (-not (Test-IPv4Address '999.1.1.1'))
    Assert-True 'Límite RAM 4g válido' (Test-MemLimit '4g')
    Assert-True 'Límite cuota 1G válido' (Test-Quota '1G')

    Write-Host '4) Perfiles de imágenes Oracle (26ai, 23ai, 21c, 11g, 19c EE/SE2)'
    $p26 = Get-ImageProfile 'docker.io/gvenzl/oracle-free:23'
    Assert-True '26ai -> FREEPDB1 y DB_DEVELOPER_ROLE' ($p26.DbVersion -eq '26ai' -and $p26.DbService -eq 'FREEPDB1' -and $p26.HasDevRole)
    $p11 = Get-ImageProfile 'docker.io/gvenzl/oracle-xe:11'
    Assert-True '11g -> XE sin PDB y /u01/app/oracle/oradata' ($p11.DbVersion -eq '11g-xe' -and $p11.PdbName -eq '' -and $p11.DataPath -eq '/u01/app/oracle/oradata')
    $p19 = Get-ImageProfile 'container-registry.oracle.com/database/enterprise:19.3.0.0' 'oficial-19c-se2'
    Assert-True '19c SE2 -> ORCLPDB1, NeedsLogin y edition=standard' ($p19.DbService -eq 'ORCLPDB1' -and $p19.NeedsLogin -and $p19.DbEdition -eq 'standard')
    Assert-True 'Equivalente Docker Hub de oficial free:latest' ((Get-HubEquivalentImage 'container-registry.oracle.com/database/free:latest') -eq 'docker.io/gvenzl/oracle-free:23')

    Write-Host '5) Multi-instancia (guardar, cargar y cambiar activa)'
    $c1 = [PSCustomObject]@{ ContainerName='ora-test-26'; VolumeName='ora-test-26-datos'; DataIsBind=$false; Image='docker.io/gvenzl/oracle-free:23'; ImageKey='hub-26ai'; DbEdition=''; HostPort=1521; BindAddr='127.0.0.1'; EmPort=''; AppUser='ALUMNO'; UserRole='desarrollador'; DbProfile='PERFIL_PRACTICAS'; UserQuota='UNLIMITED'; CustomTs=''; Charset='AL32UTF8'; TzName=''; MemLimit='4g'; CpuLimit='2'; ShmSize='1g'; PidsLimit='2048'; InitDir=''; RestartPolicy='unless-stopped'; InstallStage='completo'; InstalledAt='2026-12-04' }
    $c2 = [PSCustomObject]@{ ContainerName='ora-test-11'; VolumeName='ora-test-11-datos'; DataIsBind=$false; Image='docker.io/gvenzl/oracle-xe:11'; ImageKey='hub-11g-xe'; DbEdition=''; HostPort=1522; BindAddr='127.0.0.1'; EmPort=''; AppUser='PRACTICA'; UserRole='desarrollador'; DbProfile='PERFIL_SEGURO'; UserQuota='1G'; CustomTs=''; Charset='AL32UTF8'; TzName=''; MemLimit='1536m'; CpuLimit='1'; ShmSize='512m'; PidsLimit='2048'; InitDir=''; RestartPolicy='no'; InstallStage='completo'; InstalledAt='2026-12-04' }
    Save-InstanceConfig $c1
    Save-InstanceConfig $c2
    Assert-True 'Se guardaron 2 instancias distintas' ((Get-InstanceNames).Count -eq 2)
    Assert-True 'Instancia activa es la última guardada' ((Get-ActiveInstanceName) -eq 'ora-test-11')
    Set-ActiveInstanceName 'ora-test-26'
    $loaded = Load-InstanceConfig
    Assert-True 'Cambio de instancia activa funciona' ($loaded.ContainerName -eq 'ora-test-26' -and $loaded.Profile.DbService -eq 'FREEPDB1')

    Write-Host '6) Cifrado AES-256-CBC + HMAC-SHA256 de copias de seguridad'
    $plainFile = Join-Path $tmpBase 'demo.dmp'
    $decFile   = Join-Path $tmpBase 'demo-dec.dmp'
    $payload   = 'CONTENIDO_SECRETO_DE_PRUEBA_ORACLE_26AI_' + ('X' * 500)
    Set-Content -Path $plainFile -Value $payload -NoNewline -Encoding UTF8
    $encFile = Protect-BackupFile -SourcePath $plainFile -Passphrase 'ClaveDePruebaMuyLarga#2026'
    Assert-True 'Archivo cifrado .enc creado y original borrado' ((Test-Path $encFile) -and -not (Test-Path $plainFile))
    Unprotect-BackupFile -SourcePath $encFile -DestPath $decFile -Passphrase 'ClaveDePruebaMuyLarga#2026'
    Assert-True 'Descifrado recupera el contenido exacto' ((Get-Content -Path $decFile -Raw -Encoding UTF8) -eq $payload)
    # Prueba de manipulacion (tampering)
    $tampered = [System.IO.File]::ReadAllBytes($encFile)
    $tampered[45] = $tampered[45] -bxor 0xFF
    $badEnc = Join-Path $tmpBase 'tampered.dmp.enc'
    [System.IO.File]::WriteAllBytes($badEnc, $tampered)
    $caughtTamper = $false
    try { Unprotect-BackupFile -SourcePath $badEnc -DestPath $decFile -Passphrase 'ClaveDePruebaMuyLarga#2026' }
    catch { $caughtTamper = $true }
    Assert-True 'HMAC rechaza copias manipuladas' $caughtTamper

    Write-Host '7) Exportación docker-compose.yml y SQL builders'
    $compOut = Join-Path $tmpBase 'docker-compose.yml'
    Invoke-Compose -OutputPath $compOut -Cfg $loaded
    $compTxt = Get-Content -Path $compOut -Raw -Encoding UTF8
    Assert-True 'Compose incluye puerto loopback, pids_limit y rotación de logs' ($compTxt -match '127\.0\.0\.1:1521:1521' -and $compTxt -match 'pids_limit: 2048' -and $compTxt -match 'max-size: "20m"')
    $uSql = Build-AppUserSql -Profile $p26 -User 'DEV1' -Password 'K9mP#vR4xT2q' -Role 'desarrollador' -DbProfile 'PERFIL_SEGURO' -Quota '1G'
    Assert-True 'SQL de usuario aplica PERFIL_SEGURO y cuota 1G' ($uSql -match 'PERFIL_SEGURO' -and $uSql -match 'QUOTA 1G')

    Write-Host '8) Linter estático SQL nativo y comandos offline'
    $badSql = Join-Path $tmpBase 'malo.sql'
    Set-Content -Path $badSql -Value "SELECT * FROM emp WHERE comm = NULL;`nDELETE FROM emp;`nGRANT DBA TO alumno;" -Encoding UTF8
    $rcLint = Invoke-LintSql -FilePath $badSql -Strict
    Assert-True 'Linter detecta riesgos en modo estricto (rc=2)' ($rcLint -eq 2)
    Assert-True 'Invoke-Main --version devuelve 0' ((Invoke-Main @('--version')) -eq 0)
    Assert-True 'Invoke-Main error 12514 devuelve 0' ((Invoke-Main @('error', '12514')) -eq 0)
    Assert-True 'Invoke-Main chuleta basico devuelve 0' ((Invoke-Main @('chuleta', 'basico')) -eq 0)
    Assert-True 'Invoke-Main nube devuelve 0' ((Invoke-Main @('nube')) -eq 0)
} finally {
    Remove-Item -Path $tmpBase -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
if ($fails -eq 0) {
    Write-Host 'TODAS LAS PRUEBAS DE WINDOWS (POWERSHELL) HAN PASADO' -ForegroundColor Green
    exit 0
} else {
    Write-Host "$fails comprobación(es) han fallado" -ForegroundColor Red
    exit 1
}
