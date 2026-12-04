#Requires -Version 5.1
<#
.SYNOPSIS
  oracle-db.ps1 - Instalador, gestor DBA y caja de herramientas de Oracle Database
  para Windows 10/11 (con Docker Desktop y modo ligero sin Docker).

.DESCRIPTION
  Compatible con Windows PowerShell 5.1 y PowerShell 7+.
  Incluye interfaz grafica nativa (Windows Forms) y CLI completa equivalente
  a oracle-db.sh en Linux.

  Licencia: MIT
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# En Windows PowerShell 5.1 el protocolo por defecto es TLS 1.0: forzar TLS 1.2+
try {
    $tls = [System.Net.SecurityProtocolType]::Tls12
    if ([Enum]::IsDefined([System.Net.SecurityProtocolType], 'Tls13')) {
        $tls = $tls -bor [System.Net.SecurityProtocolType]::Tls13
    }
    [System.Net.ServicePointManager]::SecurityProtocol = $tls
} catch { }

try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
} catch { }

# --- Constantes y rutas ------------------------------------------------------
$script:AppVersion = '3.0.0'
$script:AppCmd     = 'oracle-db'
$script:AppName    = 'Oracle Database (Docker)'
$script:ScriptDir  = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }

$script:BaseDir      = if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA $script:AppCmd } else { Join-Path ([Environment]::GetFolderPath('UserProfile')) ".local\share\$($script:AppCmd)" }
$script:ConfigDir    = Join-Path $script:BaseDir 'config'
$script:InstancesDir = Join-Path $script:ConfigDir 'instancias'
$script:RemotesDir   = Join-Path $script:ConfigDir 'remotos'
$script:ActiveFile   = Join-Path $script:ConfigDir 'actual.txt'
$script:LogsDir      = Join-Path $script:BaseDir 'logs'
$script:BackupsDir   = Join-Path $script:BaseDir 'backups'
$script:ToolsDir     = Join-Path $script:BaseDir 'tools'
$script:BinDir       = Join-Path $script:BaseDir 'bin'
$script:LibDir       = Join-Path $script:BaseDir 'lib'
$script:WalletsDir   = Join-Path $script:BaseDir 'wallets'

$script:DockerDesktopWinUrl = 'https://desktop.docker.com/win/main/amd64/Docker%20Desktop%20Installer.exe'
$script:SqlclUrl            = 'https://download.oracle.com/otn_software/java/sqldeveloper/sqlcl-latest.zip'
$script:SqlDevUrl           = 'https://download.oracle.com/otn_software/java/sqldeveloper/sqldeveloper-24.3.1.347.1826-no-jre.zip'
$script:OracleRegistry      = 'container-registry.oracle.com'
$script:OciStorageHost      = 'objectstorage.us-phoenix-1.oraclecloud.com'

$script:RamLowMb  = 1600
$script:RamMinMb  = 3500
$script:RamRecMb  = 7000
$script:DiskLowGb = 3
$script:DiskMinGb = 15
$script:DiskRecGb = 25

$script:ProfilePractice = 'PERFIL_PRACTICAS'
$script:ProfileSecure   = 'PERFIL_SEGURO'
$script:PwdRules        = '8 a 30 caracteres, empezar por letra, al menos una mayúscula, una minúscula y un número. Solo letras sin tildes, números, _ y #.'

# --- Catalogo de versiones e imagenes ----------------------------------------
$script:VersionList = @(
    @{ Key = '26ai';   Label = 'Oracle AI Database 26ai Free (23.26.x) - recomendada' }
    @{ Key = '23ai';   Label = 'Oracle Database 23ai Free (23.9)' }
    @{ Key = '21c-xe'; Label = 'Oracle Database 21c Express Edition (XE)' }
    @{ Key = '18c-xe'; Label = 'Oracle Database 18c Express Edition (XE)' }
    @{ Key = '11g-xe'; Label = 'Oracle Database 11g Express Edition (XE) - ligera, sin PDB (~0,3 GB)' }
    @{ Key = '19c-ee'; Label = 'Oracle Database 19c Enterprise / Standard - requiere cuenta Oracle' }
    @{ Key = '21c-ee'; Label = 'Oracle Database 21c Enterprise / Standard - requiere cuenta Oracle' }
    @{ Key = 'otra';   Label = 'Otra versión o etiqueta concreta (ver todas las disponibles)' }
)

$script:ImageCatalog = @(
    @{ Ver = '26ai';   Key = 'oficial-26ai';      Image = 'container-registry.oracle.com/database/free:latest';          Desc = 'Oracle oficial - completa';                  Size = '3,5 GB' }
    @{ Ver = '26ai';   Key = 'oficial-26ai-lite'; Image = 'container-registry.oracle.com/database/free:latest-lite';     Desc = 'Oracle oficial - lite';                      Size = '0,9 GB' }
    @{ Ver = '26ai';   Key = 'hub-26ai';          Image = 'docker.io/gvenzl/oracle-free:23';                             Desc = 'Docker Hub (gvenzl)';                        Size = '1,1 GB' }
    @{ Ver = '26ai';   Key = 'hub-26ai-full';     Image = 'docker.io/gvenzl/oracle-free:23-full';                        Desc = 'Docker Hub (gvenzl) - full';                 Size = '2,1 GB' }
    @{ Ver = '26ai';   Key = 'hub-26ai-slim';     Image = 'docker.io/gvenzl/oracle-free:23-slim';                        Desc = 'Docker Hub (gvenzl) - slim (bajo consumo)';  Size = '0,8 GB' }
    @{ Ver = '23ai';   Key = 'oficial-23ai';      Image = 'container-registry.oracle.com/database/free:23.9.0.0';        Desc = 'Oracle oficial - completa';                  Size = '3,4 GB' }
    @{ Ver = '23ai';   Key = 'oficial-23ai-lite'; Image = 'container-registry.oracle.com/database/free:23.9.0.0-lite';   Desc = 'Oracle oficial - lite';                      Size = '0,8 GB' }
    @{ Ver = '23ai';   Key = 'hub-23ai';          Image = 'docker.io/gvenzl/oracle-free:23.9';                           Desc = 'Docker Hub (gvenzl)';                        Size = '1 GB' }
    @{ Ver = '23ai';   Key = 'hub-23ai-full';     Image = 'docker.io/gvenzl/oracle-free:23.9-full';                      Desc = 'Docker Hub (gvenzl) - full';                 Size = '2 GB' }
    @{ Ver = '23ai';   Key = 'hub-23ai-slim';     Image = 'docker.io/gvenzl/oracle-free:23.9-slim';                      Desc = 'Docker Hub (gvenzl) - slim (bajo consumo)';  Size = '0,7 GB' }
    @{ Ver = '21c-xe'; Key = 'oficial-21c-xe';    Image = 'container-registry.oracle.com/database/express:21.3.0-xe';    Desc = 'Oracle oficial';                             Size = '3,5 GB' }
    @{ Ver = '21c-xe'; Key = 'hub-21c-xe';        Image = 'docker.io/gvenzl/oracle-xe:21';                               Desc = 'Docker Hub (gvenzl)';                        Size = '1,4 GB' }
    @{ Ver = '21c-xe'; Key = 'hub-21c-xe-full';   Image = 'docker.io/gvenzl/oracle-xe:21-full';                          Desc = 'Docker Hub (gvenzl) - full';                 Size = '3,1 GB' }
    @{ Ver = '21c-xe'; Key = 'hub-21c-xe-slim';   Image = 'docker.io/gvenzl/oracle-xe:21-slim';                          Desc = 'Docker Hub (gvenzl) - slim';                 Size = '0,7 GB' }
    @{ Ver = '18c-xe'; Key = 'oficial-18c-xe';    Image = 'container-registry.oracle.com/database/express:18.4.0-xe';    Desc = 'Oracle oficial';                             Size = '2,9 GB' }
    @{ Ver = '18c-xe'; Key = 'hub-18c-xe';        Image = 'docker.io/gvenzl/oracle-xe:18';                               Desc = 'Docker Hub (gvenzl)';                        Size = '1,4 GB' }
    @{ Ver = '18c-xe'; Key = 'hub-18c-xe-full';   Image = 'docker.io/gvenzl/oracle-xe:18-full';                          Desc = 'Docker Hub (gvenzl) - full';                 Size = '3,3 GB' }
    @{ Ver = '18c-xe'; Key = 'hub-18c-xe-slim';   Image = 'docker.io/gvenzl/oracle-xe:18-slim';                          Desc = 'Docker Hub (gvenzl) - slim';                 Size = '0,8 GB' }
    @{ Ver = '11g-xe'; Key = 'hub-11g-xe';        Image = 'docker.io/gvenzl/oracle-xe:11';                               Desc = 'Docker Hub (gvenzl) - ligera';               Size = '0,3 GB' }
    @{ Ver = '11g-xe'; Key = 'hub-11g-xe-full';   Image = 'docker.io/gvenzl/oracle-xe:11-full';                          Desc = 'Docker Hub (gvenzl) - full';                 Size = '0,4 GB' }
    @{ Ver = '19c-ee'; Key = 'oficial-19c-ee';    Image = 'container-registry.oracle.com/database/enterprise:19.3.0.0';  Desc = 'Oracle oficial - Enterprise Edition';        Size = 'unos 3 GB' }
    @{ Ver = '19c-ee'; Key = 'oficial-19c-se2';   Image = 'container-registry.oracle.com/database/enterprise:19.3.0.0';  Desc = 'Oracle oficial - Standard Edition 2';        Size = 'unos 3 GB' }
    @{ Ver = '21c-ee'; Key = 'oficial-21c-ee';    Image = 'container-registry.oracle.com/database/enterprise:21.3.0.0';  Desc = 'Oracle oficial - Enterprise Edition';        Size = 'unos 3,5 GB' }
    @{ Ver = '21c-ee'; Key = 'oficial-21c-se2';   Image = 'container-registry.oracle.com/database/enterprise:21.3.0.0';  Desc = 'Oracle oficial - Standard Edition 2';        Size = 'unos 3,5 GB' }
)

# --- Estado global de ejecucion ----------------------------------------------
$script:DryRun          = $false
$script:UiMode          = 'auto'      # auto | gui | texto
$script:InstallMode     = ''          # sencillo | avanzado | bajo-consumo
$script:TargetInstance  = ''
$script:OraclePref      = ''
$script:CliImage        = ''
$script:CliName         = ''
$script:CliPort         = ''
$script:CliBind         = ''
$script:CliMem          = ''
$script:CliCpus         = ''
$script:CliShm          = ''
$script:CliCharset      = ''
$script:CliTz           = ''
$script:CliUser         = ''
$script:CliRole         = ''
$script:CliProfile      = ''
$script:CliQuota        = ''
$script:CliInitDir      = ''
$script:EncryptBackup   = $false
$script:AutoYes         = $false
$script:StopAll         = $false
$script:LowResourceMode = $false
$script:LogFile         = ''
$script:IsWindowsHost   = ($env:OS -eq 'Windows_NT') -or ([System.Environment]::OSVersion.Platform -eq 'Win32NT')

# --- Salida y registro -------------------------------------------------------
function Write-LogLine {
    param([string]$Message)
    if ($script:LogFile) {
        $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        Add-Content -Path $script:LogFile -Value "[$ts] $Message" -Encoding UTF8 -ErrorAction SilentlyContinue
    }
}

function Initialize-LogFile {
    param([string]$Name, [switch]$Append)
    Ensure-PrivateDirectory $script:LogsDir
    if ($Append) {
        $script:LogFile = Join-Path $script:LogsDir "$Name.log"
    } else {
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $script:LogFile = Join-Path $script:LogsDir "$Name-$stamp.log"
    }
    if (-not (Test-Path $script:LogFile)) {
        New-Item -ItemType File -Path $script:LogFile -Force | Out-Null
        Protect-PrivateFile $script:LogFile
    }
    Write-LogLine "---- $($script:AppCmd) $($script:AppVersion) · PowerShell $($PSVersionTable.PSVersion) · simulacion=$($script:DryRun)"
}

function Write-Info { param([string]$Msg) Write-Host "-> $Msg" -ForegroundColor Cyan; Write-LogLine "INFO  $Msg" }
function Write-Ok   { param([string]$Msg) Write-Host "[OK] $Msg" -ForegroundColor Green; Write-LogLine "OK    $Msg" }
function Write-Warn { param([string]$Msg) Write-Host "[AVISO] $Msg" -ForegroundColor Yellow; Write-LogLine "AVISO $Msg" }
function Write-Err  { param([string]$Msg) Write-Host "[ERROR] $Msg" -ForegroundColor Red; Write-LogLine "ERROR $Msg" }

function Stop-Fatal {
    param([string]$Msg)
    Write-Err $Msg
    if ($script:LogFile) { Write-Host "   Registro: $($script:LogFile)" -ForegroundColor DarkGray }
    throw $Msg
}

# --- Permisos NTFS estrictos (solo usuario actual) ---------------------------
function Ensure-PrivateDirectory {
    param([string]$Path)
    if (-not (Test-Path $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
    if ($script:IsWindowsHost -and (Get-Command icacls.exe -ErrorAction SilentlyContinue)) {
        $user = "$env:USERDOMAIN\$env:USERNAME"
        if ([string]::IsNullOrWhiteSpace($env:USERDOMAIN)) { $user = $env:USERNAME }
        & icacls.exe $Path /inheritance:r /grant:r "${user}:(OI)(CI)F" /grant:r "SYSTEM:(OI)(CI)F" 2>$null | Out-Null
    } elseif (-not $script:IsWindowsHost) {
        & chmod 700 $Path 2>$null
    }
}

function Protect-PrivateFile {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return }
    if ($script:IsWindowsHost -and (Get-Command icacls.exe -ErrorAction SilentlyContinue)) {
        $user = "$env:USERDOMAIN\$env:USERNAME"
        if ([string]::IsNullOrWhiteSpace($env:USERDOMAIN)) { $user = $env:USERNAME }
        & icacls.exe $Path /inheritance:r /grant:r "${user}:F" /grant:r "SYSTEM:F" 2>$null | Out-Null
    } elseif (-not $script:IsWindowsHost) {
        & chmod 600 $Path 2>$null
    }
}

function Test-PrivateAcl {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return $true }
    if (-not $script:IsWindowsHost) { return $true }
    try {
        $acl = Get-Acl -Path $Path
        foreach ($ace in $acl.Access) {
            $id = $ace.IdentityReference.Value
            if ($id -match '(?i)(Everyone|Users|Authenticated Users|BUILTIN\\Users|Todos|Usuarios)') {
                return $false
            }
        }
        return $true
    } catch {
        return $true
    }
}

# --- Validaciones y generador criptografico de contraseñas -------------------
function Get-PasswordProblem {
    param([string]$Password)
    if ($null -eq $Password -or $Password.Length -lt 8 -or $Password.Length -gt 30) {
        return 'Debe tener entre 8 y 30 caracteres.'
    }
    if ($Password -cnotmatch '^[A-Za-z]') {
        return 'Debe empezar por una letra (A-Z / a-z).'
    }
    if ($Password -cnotmatch '^[A-Za-z0-9_#]+$') {
        return 'Solo se permiten letras sin tildes ni ñ, números, _ y #.'
    }
    if ($Password -cnotmatch '[A-Z]') {
        return 'Debe tener al menos una letra MAYÚSCULA.'
    }
    if ($Password -cnotmatch '[a-z]') {
        return 'Debe tener al menos una letra minúscula.'
    }
    if ($Password -notmatch '[0-9]') {
        return 'Debe tener al menos un número.'
    }
    return ''
}

function Get-PasswordWeakReason {
    param([string]$Password, [string]$Username = '')
    $low = $Password.ToLowerInvariant()
    $weakWords = @('oracle','password','passw0rd','admin','qwerty','alumno','prueba','test','root','system','sysdba','welcome','changeme','secret','database','1234','12345','abcd')
    foreach ($w in $weakWords) {
        if ($low.Contains($w)) {
            return "Contiene un patrón demasiado previsible («$w»)."
        }
    }
    if ($Username -and $Username.Length -ge 3 -and $low.Contains($Username.ToLowerInvariant())) {
        return "Contiene el nombre del usuario («$Username»)."
    }
    if ($Password -match '(.)\1\1\1') {
        return 'Repite el mismo carácter demasiadas veces seguidas.'
    }
    if ($script:InstallMode -eq 'avanzado' -and $Password.Length -lt 12) {
        return 'En modo profesional se recomiendan al menos 12 caracteres.'
    }
    return ''
}

function New-StrongPassword {
    param([int]$Length = 16)
    if ($Length -lt 12) { $Length = 12 }
    if ($Length -gt 30) { $Length = 30 }
    $letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'
    $chars   = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_#'
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        while ($true) {
            $bytes = New-Object byte[] ($Length * 2)
            $rng.GetBytes($bytes)
            $sb = New-Object System.Text.StringBuilder
            [void]$sb.Append($letters[$bytes[0] % $letters.Length])
            for ($i = 1; $i -lt $Length; $i++) {
                [void]$sb.Append($chars[$bytes[$i] % $chars.Length])
            }
            $cand = $sb.ToString()
            if (-not (Get-PasswordProblem $cand) -and -not (Get-PasswordWeakReason $cand)) {
                return $cand
            }
        }
    } finally {
        $rng.Dispose()
    }
}

function Test-ContainerName {
    param([string]$Name)
    return ($Name -cmatch '^[A-Za-z0-9][A-Za-z0-9_.-]{0,62}$')
}

function Test-ImageRef {
    param([string]$Ref)
    return ($Ref -cmatch '^[a-z0-9.-]+(/[a-z0-9._-]+)+:[A-Za-z0-9._-]+$')
}

function Test-OracleIdent {
    param([string]$Ident)
    if ([string]::IsNullOrEmpty($Ident)) { return $false }
    return ($Ident.ToUpperInvariant() -cmatch '^[A-Z][A-Z0-9_]{1,29}$')
}

function Get-UserProblem {
    param([string]$Name)
    if ([string]::IsNullOrEmpty($Name)) { return 'El nombre no puede estar vacío.' }
    $u = $Name.ToUpperInvariant()
    if ($u -cnotmatch '^[A-Z][A-Z0-9_]{1,29}$') {
        return 'Usa de 2 a 30 caracteres: letras sin tildes, números y _, empezando por letra.'
    }
    $reserved = @('SYS','SYSTEM','PDBADMIN','SYSBACKUP','SYSDG','SYSKM','SYSRAC','AUDSYS','DBSNMP','XDB','OUTLN','PUBLIC','ANONYMOUS','CTXSYS','MDSYS','ORDSYS','WMSYS','LBACSYS','DVSYS','OJVMSYS','GSMADMIN_INTERNAL','DBSFWUSER','USER','USERS','TABLE','SELECT','INSERT','UPDATE','DELETE','FROM','WHERE','ORDER','GROUP','INDEX','VIEW','GRANT','DATE','NUMBER','CHAR','LEVEL','SESSION','ACCESS')
    if ($reserved -contains $u) {
        return "«$u» es un nombre reservado de Oracle. Elige otro."
    }
    return ''
}

function Test-IPv4Address {
    param([string]$Ip)
    if ($Ip -notmatch '^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$') { return $false }
    return (([int]$Matches[1] -le 255) -and ([int]$Matches[2] -le 255) -and ([int]$Matches[3] -le 255) -and ([int]$Matches[4] -le 255))
}

function Test-MemLimit {
    param([string]$Val)
    return ([string]::IsNullOrEmpty($Val) -or ($Val -match '^[1-9][0-9]*[mMgG]$'))
}

function Test-CpuLimit {
    param([string]$Val)
    if ([string]::IsNullOrEmpty($Val)) { return $true }
    if ($Val -notmatch '^[0-9]+(\.[0-9]+)?$') { return $false }
    return ([double]$Val -gt 0)
}

function Test-Quota {
    param([string]$Val)
    if ([string]::IsNullOrEmpty($Val)) { return $false }
    $u = $Val.ToUpperInvariant()
    return ($u -eq 'UNLIMITED' -or $u -cmatch '^[1-9][0-9]*[KMG]$')
}

# --- Catalogo y perfiles de imagen -------------------------------------------
function Resolve-OracleVersionAlias {
    param([string]$Val)
    switch ($Val.ToLowerInvariant()) {
        { $_ -in '26ai','26' }           { return '26ai' }
        { $_ -in '23ai','23' }           { return '23ai' }
        { $_ -in '21c','21c-xe','21xe' } { return '21c-xe' }
        { $_ -in '18c','18c-xe','18xe' } { return '18c-xe' }
        { $_ -in '11g','11g-xe','11xe' } { return '11g-xe' }
        { $_ -in '19c','19c-ee','19ee' } { return '19c-ee' }
        { $_ -in '21c-ee','21ee' }       { return '21c-ee' }
        default                          { return '' }
    }
}

function Get-ImageProfile {
    param([string]$Image, [string]$Key = '', [string]$Edition = '')
    if ([string]::IsNullOrWhiteSpace($Image)) { return $null }
    $tag = if ($Image.Contains(':')) { $Image.Substring($Image.LastIndexOf(':') + 1) } else { 'latest' }
    $prof = [ordered]@{
        DbVersion    = ''
        DbLabel      = ''
        DbFamily     = ''
        CdbName      = ''
        PdbName      = ''
        DbService    = ''
        DataPath     = '/opt/oracle/oradata'
        InitDest     = '/opt/oracle/scripts/startup'
        PwdStyle     = 'oficial'
        HasDevRole   = $false
        HasEmExpress = $false
        NeedsLogin   = $false
        DbEdition    = ''
        FirstTimeout = 1800
        FirstHint    = 'entre 2 y 15 minutos'
        VmMemMinMb   = 2800
    }
    if ($Image -like '*gvenzl/oracle-free:*' -or $Image -like '*/database/free:*') {
        $prof.DbFamily   = 'free'
        $prof.CdbName    = 'FREE'
        $prof.PdbName    = 'FREEPDB1'
        $prof.HasDevRole = $true
        if ($tag -match '^23\.[2-9]([.-]|$)') {
            $prof.DbVersion = '23ai'
            $prof.DbLabel   = 'Oracle Database 23ai Free'
        } else {
            $prof.DbVersion = '26ai'
            $prof.DbLabel   = 'Oracle AI Database 26ai Free'
        }
    } elseif ($Image -like '*gvenzl/oracle-xe:*' -or $Image -like '*/database/express:*') {
        $prof.DbFamily = 'xe'
        $prof.CdbName  = 'XE'
        $prof.PdbName  = 'XEPDB1'
        if ($tag -like '11*') {
            $prof.DbVersion  = '11g-xe'
            $prof.DbLabel    = 'Oracle Database 11g Express Edition'
            $prof.PdbName    = ''
            $prof.DataPath   = '/u01/app/oracle/oradata'
            $prof.VmMemMinMb = 1400
        } elseif ($tag -like '18*') {
            $prof.DbVersion    = '18c-xe'
            $prof.DbLabel      = 'Oracle Database 18c Express Edition'
            $prof.HasEmExpress = $true
        } else {
            $prof.DbVersion    = '21c-xe'
            $prof.DbLabel      = 'Oracle Database 21c Express Edition'
            $prof.HasEmExpress = $true
        }
    } elseif ($Image -like '*/database/enterprise:*') {
        $prof.DbFamily     = 'ee'
        $prof.CdbName      = 'ORCLCDB'
        $prof.PdbName      = 'ORCLPDB1'
        $prof.NeedsLogin   = $true
        $prof.HasEmExpress = $true
        $prof.FirstTimeout = 3600
        $prof.FirstHint    = 'entre 15 y 45 minutos'
        $prof.VmMemMinMb   = 3800
        $ed = $Edition
        if ($Key -like '*-se2') { $ed = 'standard' }
        elseif ($Key -like '*-ee') { $ed = 'enterprise' }
        if ($ed -ne 'standard') { $ed = 'enterprise' }
        $prof.DbEdition = $ed
        $major = ($tag -split '\.')[0]
        $edText = if ($ed -eq 'standard') { 'Standard Edition 2' } else { 'Enterprise Edition' }
        if ($major -match '^\d+$') {
            $prof.DbVersion = "${major}c-ee"
            $prof.DbLabel   = "Oracle Database ${major}c $edText"
        } else {
            $prof.DbVersion = 'ee'
            $prof.DbLabel   = "Oracle Database $edText ($tag)"
        }
    } else {
        return $null
    }
    if ($Image -like '*gvenzl/*') {
        $prof.PwdStyle = 'gvenzl'
        $prof.InitDest = '/container-entrypoint-initdb.d'
    }
    $prof.DbService = if ($prof.PdbName) { $prof.PdbName } else { $prof.CdbName }
    return [PSCustomObject]$prof
}

function Get-HubEquivalentImage {
    param([string]$Image)
    $tag = if ($Image.Contains(':')) { $Image.Substring($Image.LastIndexOf(':') + 1) } else { 'latest' }
    if ($Image -like '*/database/free:*') {
        if ($tag -in 'latest','latest-lite') { return 'docker.io/gvenzl/oracle-free:23' }
        $t = $tag -replace '-lite$',''
        if ($t -match '^(23\.26\.\d+)\.0$') { $t = $Matches[1] }
        elseif ($t -match '^(23\.\d+)\.0\.0$') { $t = $Matches[1] }
        return "docker.io/gvenzl/oracle-free:$t"
    }
    if ($Image -like '*/database/express:*') {
        if ($tag -eq 'latest') { return 'docker.io/gvenzl/oracle-xe:21' }
        return "docker.io/gvenzl/oracle-xe:$($tag -replace '-xe$','')"
    }
    return ''
}

function Get-RemoteRepositoryTags {
    param([string]$Repo)
    $tags = @()
    try {
        if ($Repo -like 'container-registry.oracle.com/*') {
            $name = $Repo.Substring($Repo.IndexOf('/') + 1)
            $tokResp = Invoke-RestMethod -Uri "https://container-registry.oracle.com/auth?service=Oracle%20Registry&scope=repository:${name}:pull" -TimeoutSec 20
            $hdr = @{ Authorization = "Bearer $($tokResp.token)" }
            $resp = Invoke-RestMethod -Uri "https://container-registry.oracle.com/v2/$name/tags/list" -Headers $hdr -TimeoutSec 20
            $tags = @($resp.tags)
        } else {
            $name = if ($Repo -like 'docker.io/*') { $Repo.Substring(10) } else { $Repo }
            $url = "https://hub.docker.com/v2/repositories/$name/tags?page_size=100"
            while ($url) {
                $resp = Invoke-RestMethod -Uri $url -TimeoutSec 20
                foreach ($r in $resp.results) { $tags += $r.name }
                $url = $resp.next
            }
        }
    } catch {
        return @()
    }
    $clean = $tags | Where-Object { $_ -and ($_ -notmatch '(amd64|arm64)') -and (-not $_.StartsWith('RDBMS_')) } | Select-Object -Unique
    return @($clean | Sort-Object -Descending)
}

# --- Deteccion de sistema Windows, red y puertos -----------------------------
function Test-PrivateIPv4 {
    param([string]$Ip)
    if ($Ip -notmatch '^(\d+)\.(\d+)\.') { return $false }
    $a = [int]$Matches[1]; $b = [int]$Matches[2]
    if ($a -in 10,127,0) { return $true }
    if ($a -eq 172 -and $b -ge 16 -and $b -le 31) { return $true }
    if ($a -eq 192 -and $b -eq 168) { return $true }
    if ($a -eq 100 -and $b -ge 64 -and $b -le 127) { return $true }
    return $false
}

function Test-OracleStorageOk {
    try {
        $addrs = [System.Net.Dns]::GetHostAddresses($script:OciStorageHost) | Where-Object { $_.AddressFamily -eq 'InterNetwork' }
        if (-not $addrs) { return $false }
        if (Test-PrivateIPv4 $addrs[0].IPAddressToString) { return $false }
        $req = [System.Net.HttpWebRequest]::Create("https://$($script:OciStorageHost)/")
        $req.Timeout = 8000
        $req.Method = 'HEAD'
        try {
            $resp = $req.GetResponse()
            $resp.Close()
            return $true
        } catch [System.Net.WebException] {
            if ($_.Exception.Response) {
                $_.Exception.Response.Close()
                return $true
            }
            return $false
        }
    } catch {
        return $false
    }
}

function Test-DockerHubOk {
    try {
        $req = [System.Net.HttpWebRequest]::Create('https://registry-1.docker.io/v2/')
        $req.Timeout = 8000
        try {
            $resp = $req.GetResponse(); $resp.Close(); return $true
        } catch [System.Net.WebException] {
            if ($_.Exception.Response) { $_.Exception.Response.Close(); return $true }
            return $false
        }
    } catch { return $false }
}

function Get-SystemPreflight {
    $res = [ordered]@{
        Ok          = New-Object System.Collections.Generic.List[string]
        Warn        = New-Object System.Collections.Generic.List[string]
        Err         = New-Object System.Collections.Generic.List[string]
        RamMb       = 0
        DiskGb      = 0
        HasDocker   = $false
        DockerReady = $false
        HasWsl      = $false
        HasVirt     = $true
        LowResource = $false
    }

    if ($script:IsWindowsHost) {
        if ([Environment]::Is64BitOperatingSystem) {
            $osName = try { (Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).Caption } catch { 'Windows 64 bits' }
            $res.Ok.Add("Sistema: $osName (x64)")
        } else {
            $res.Err.Add('Se requiere Windows de 64 bits para Docker Desktop y Oracle.')
        }
        try {
            $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
            $res.RamMb = [int]([math]::Floor($cs.TotalPhysicalMemory / 1MB))
        } catch { $res.RamMb = 8192 }
        try {
            $drive = (Split-Path -Qualifier $script:BaseDir).TrimEnd(':')
            $drv = Get-PSDrive -Name $drive -ErrorAction Stop
            $res.DiskGb = [int]([math]::Floor($drv.Free / 1GB))
        } catch { $res.DiskGb = 30 }
        try {
            $cpu = Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1
            if ($null -ne $cpu.VirtualizationFirmwareEnabled -and -not $cpu.VirtualizationFirmwareEnabled) {
                $res.HasVirt = $false
                $res.Warn.Add('Virtualización de CPU desactivada en BIOS/UEFI (Intel VT-x / AMD-V). Docker Desktop la necesita.')
            } else {
                $res.Ok.Add('Virtualización de CPU disponible')
            }
        } catch { }
        if (Get-Command wsl.exe -ErrorAction SilentlyContinue) {
            $wslOut = (& wsl.exe --status 2>&1) | Out-String
            if ($LASTEXITCODE -eq 0 -or $wslOut -match 'WSL') {
                $res.HasWsl = $true
                $res.Ok.Add('WSL disponible para Docker Desktop')
            } else {
                $res.Warn.Add('WSL 2 no parece inicializado (ejecuta "wsl --install --no-distribution" en una consola como administrador si Docker Desktop lo pide).')
            }
        } else {
            $res.Warn.Add('No se detectó wsl.exe. Docker Desktop requiere WSL 2 o Hyper-V en Windows.')
        }
    } else {
        $res.Ok.Add("Ejecución en PowerShell multiplataforma ($($PSVersionTable.OS))")
        $res.RamMb = 8192; $res.DiskGb = 40
    }

    if ($res.RamMb -lt $script:RamLowMb) {
        $res.Err.Add("Memoria RAM muy justa ($([math]::Round($res.RamMb/1024,1)) GB). Usa '$($script:AppCmd) laboratorio' o '$($script:AppCmd) nube' sin Docker.")
    } elseif ($res.RamMb -lt $script:RamMinMb) {
        $res.LowResource = $true
        $res.Warn.Add("RAM justa ($([math]::Round($res.RamMb/1024,1)) GB): se recomienda modo bajo consumo (11g XE o 23ai slim) o modo sin Docker.")
    } elseif ($res.RamMb -lt $script:RamRecMb) {
        $res.Warn.Add("Memoria RAM: $([math]::Round($res.RamMb/1024,1)) GB (recomendado 8 GB).")
    } else {
        $res.Ok.Add("Memoria RAM: $([math]::Round($res.RamMb/1024,1)) GB")
    }

    if ($res.DiskGb -lt $script:DiskLowGb) {
        $res.Err.Add("Espacio libre insuficiente ($($res.DiskGb) GB). Usa '$($script:AppCmd) laboratorio' o '$($script:AppCmd) remoto'.")
    } elseif ($res.DiskGb -lt $script:DiskMinGb) {
        $res.LowResource = $true
        $res.Warn.Add("Espacio libre justo ($($res.DiskGb) GB): usa 11g XE (~0,3 GB) o imagen slim en modo bajo consumo.")
    } elseif ($res.DiskGb -lt $script:DiskRecGb) {
        $res.Warn.Add("Espacio libre en disco: $($res.DiskGb) GB (recomendado $($script:DiskRecGb) GB).")
    } else {
        $res.Ok.Add("Espacio libre en disco: $($res.DiskGb) GB")
    }

    if (Get-Command docker -ErrorAction SilentlyContinue) {
        $res.HasDocker = $true
        & docker info 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) {
            $res.DockerReady = $true
            $res.Ok.Add('Docker instalado y en marcha')
        } else {
            $res.Ok.Add('Docker instalado (actualmente detenido)')
        }
    } else {
        $res.Warn.Add('Docker Desktop no está instalado todavía (el asistente puede instalarlo).')
    }

    $script:LowResourceMode = $res.LowResource
    return [PSCustomObject]$res
}

# --- Multi-instancia (almacenamiento JSON con permisos estrictos) ------------
function Get-InstanceFilePath {
    param([string]$Name)
    return (Join-Path $script:InstancesDir "$Name.json")
}

function Get-InstanceNames {
    if (-not (Test-Path $script:InstancesDir)) { return @() }
    return @(Get-ChildItem -Path $script:InstancesDir -Filter '*.json' -File | ForEach-Object { $_.BaseName } | Sort-Object)
}

function Get-ActiveInstanceName {
    if ($script:TargetInstance) { return $script:TargetInstance }
    if (Test-Path $script:ActiveFile) {
        $act = (Get-Content -Path $script:ActiveFile -Raw -ErrorAction SilentlyContinue)
        if ($act) {
            $act = $act.Trim()
            if ($act -and (Test-Path (Get-InstanceFilePath $act))) { return $act }
        }
    }
    $all = Get-InstanceNames
    if ($all.Count -gt 0) { return $all[0] }
    return ''
}

function Set-ActiveInstanceName {
    param([string]$Name)
    if ($script:DryRun) { return }
    Ensure-PrivateDirectory $script:ConfigDir
    Ensure-PrivateDirectory $script:InstancesDir
    Set-Content -Path $script:ActiveFile -Value $Name -Encoding UTF8
    Protect-PrivateFile $script:ActiveFile
}

function Save-InstanceConfig {
    param([PSCustomObject]$Cfg)
    $path = Get-InstanceFilePath $Cfg.ContainerName
    if ($script:DryRun) {
        Write-Host "[simulacion] guardar configuracion (sin contraseñas) en $path" -ForegroundColor DarkGray
        return
    }
    Ensure-PrivateDirectory $script:ConfigDir
    Ensure-PrivateDirectory $script:InstancesDir
    $Cfg | ConvertTo-Json -Depth 4 | Set-Content -Path $path -Encoding UTF8
    Protect-PrivateFile $path
    Set-ActiveInstanceName $Cfg.ContainerName
}

function Load-InstanceConfig {
    param([string]$Name = '')
    $wanted = if ($Name) { $Name } else { Get-ActiveInstanceName }
    if (-not $wanted) { return $null }
    $path = Get-InstanceFilePath $wanted
    if (-not (Test-Path $path)) { return $null }
    try {
        $raw = Get-Content -Path $path -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        return $null
    }
    $prof = Get-ImageProfile -Image $raw.Image -Key $raw.ImageKey -Edition $raw.DbEdition
    if ($prof) {
        $raw | Add-Member -NotePropertyName Profile -NotePropertyValue $prof -Force
    }
    return $raw
}

function Require-InstanceConfig {
    $cfg = Load-InstanceConfig
    if (-not $cfg) {
        if ($script:TargetInstance) {
            Stop-Fatal "No existe la instancia '$($script:TargetInstance)'. Mira las disponibles con: $($script:AppCmd) listar"
        }
        Stop-Fatal "No hay ninguna instancia registrada. Instala una con '$($script:AppCmd) instalar' o practica sin Docker con '$($script:AppCmd) laboratorio'."
    }
    return $cfg
}

# --- Docker y SQL helpers (contraseñas siempre por stdin) --------------------
function Test-DockerReady {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { return $false }
    & docker info 2>$null | Out-Null
    return ($LASTEXITCODE -eq 0)
}

function Get-ContainerState {
    param([string]$Name)
    if (-not (Test-DockerReady)) { return '' }
    $out = (& docker inspect -f '{{.State.Status}}' $Name 2>$null)
    if ($LASTEXITCODE -ne 0 -or -not $out) { return '' }
    return ($out | Select-Object -First 1).Trim()
}

function Test-PortInUse {
    param([int]$Port, [string]$IgnoreContainer = '')
    if ($script:IsWindowsHost -and (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue)) {
        $hit = Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue
        if ($hit) { return $true }
    } else {
        try {
            $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $Port)
            $listener.Start()
            $listener.Stop()
        } catch {
            return $true
        }
    }
    if (Test-DockerReady) {
        $names = @(& docker ps -a --format '{{.Names}}' 2>$null)
        foreach ($c in $names) {
            if (-not $c -or $c -eq $IgnoreContainer) { continue }
            $pb = (& docker inspect -f '{{json .HostConfig.PortBindings}}' $c 2>$null) | Out-String
            if ($pb -match "`"HostPort`":`"$Port`"") { return $true }
        }
    }
    foreach ($n in (Get-InstanceNames)) {
        if ($n -eq $IgnoreContainer) { continue }
        $c = Load-InstanceConfig $n
        if ($c -and [int]$c.HostPort -eq $Port) { return $true }
    }
    return $false
}

function Get-FreePortFrom {
    param([int]$StartPort, [string]$IgnoreContainer = '')
    $p = $StartPort
    while ($p -lt 65535 -and (Test-PortInUse -Port $p -IgnoreContainer $IgnoreContainer)) { $p++ }
    return $p
}

function Invoke-ContainerSql {
    param(
        [string]$ContainerName,
        [string]$SqlText,
        [string]$PdbSid = '',
        [switch]$NoLogon
    )
    $dockerArgs = @('exec', '-i')
    if ($PdbSid) { $dockerArgs += @('-e', "ORACLE_PDB_SID=$PdbSid") }
    $dockerArgs += $ContainerName
    if ($NoLogon) {
        $dockerArgs += @('sqlplus', '-s', '-L', '/nolog')
    } else {
        $dockerArgs += @('sqlplus', '-s', '-L', '/', 'as', 'sysdba')
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'docker'
    $psi.Arguments = ($dockerArgs | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }) -join ' '
    $psi.RedirectStandardInput  = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError  = $true
    $psi.UseShellExecute        = $false
    $psi.CreateNoWindow         = $true

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()
    $proc.StandardInput.Write($SqlText)
    $proc.StandardInput.Close()
    $stdout = $proc.StandardOutput.ReadToEnd()
    $stderr = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()
    return [PSCustomObject]@{
        ExitCode = $proc.ExitCode
        Output   = ($stdout + "`n" + $stderr).Trim()
    }
}

function Test-OracleDbReady {
    param([PSCustomObject]$Cfg)
    $q = if ($Cfg.Profile.PdbName) {
        "SELECT open_mode FROM v`$pdbs WHERE name = '$($Cfg.Profile.PdbName)';"
    } else {
        'SELECT status FROM v$instance;'
    }
    $sql = "SET HEADING OFF FEEDBACK OFF PAGESIZE 0`n$q`nEXIT`n"
    $res = Invoke-ContainerSql -ContainerName $Cfg.ContainerName -SqlText $sql
    if ($res.ExitCode -ne 0) { return $false }
    if ($Cfg.Profile.PdbName) { return ($res.Output -match 'READ WRITE') }
    return ($res.Output -match 'OPEN')
}

function Test-OracleLogin {
    param([PSCustomObject]$Cfg, [string]$User, [string]$Password)
    $sql = "CONNECT $User/`"$Password`"@//localhost:1521/$($Cfg.Profile.DbService)`nSET HEADING OFF FEEDBACK OFF`nSELECT 'CONEXION_OK' FROM dual;`nEXIT`n"
    $res = Invoke-ContainerSql -ContainerName $Cfg.ContainerName -SqlText $sql -NoLogon
    return ($res.Output -match 'CONEXION_OK')
}

function Build-AdminPasswordSql {
    param([PSCustomObject]$Profile, [string]$Password)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('WHENEVER SQLERROR EXIT FAILURE')
    [void]$sb.AppendLine('SET DEFINE OFF')
    [void]$sb.AppendLine('SET FEEDBACK OFF')
    [void]$sb.AppendLine('BEGIN')
    [void]$sb.AppendLine("  EXECUTE IMMEDIATE 'ALTER USER SYS IDENTIFIED BY `"$Password`"';")
    [void]$sb.AppendLine("  EXECUTE IMMEDIATE 'ALTER USER SYSTEM IDENTIFIED BY `"$Password`" ACCOUNT UNLOCK';")
    [void]$sb.AppendLine('END;')
    [void]$sb.AppendLine('/')
    if ($Profile.PdbName) {
        [void]$sb.AppendLine("ALTER SESSION SET CONTAINER = $($Profile.PdbName);")
        [void]$sb.AppendLine('DECLARE n NUMBER; BEGIN')
        [void]$sb.AppendLine("  SELECT COUNT(*) INTO n FROM dba_users WHERE username = 'PDBADMIN';")
        [void]$sb.AppendLine("  IF n > 0 THEN EXECUTE IMMEDIATE 'ALTER USER PDBADMIN IDENTIFIED BY `"$Password`" ACCOUNT UNLOCK'; END IF;")
        [void]$sb.AppendLine('END;')
        [void]$sb.AppendLine('/')
    }
    [void]$sb.AppendLine('EXIT SUCCESS')
    return $sb.ToString()
}

function Build-AppUserSql {
    param(
        [PSCustomObject]$Profile,
        [string]$User,
        [string]$Password,
        [string]$Role = 'desarrollador',
        [string]$DbProfile = 'PERFIL_PRACTICAS',
        [string]$Quota = 'UNLIMITED',
        [string]$CustomTs = ''
    )
    $u = $User.ToUpperInvariant()
    $q = $Quota.ToUpperInvariant()
    $ts = $CustomTs.ToUpperInvariant()

    if ($DbProfile -eq $script:ProfileSecure) {
        $profSql = "CREATE PROFILE $($script:ProfileSecure) LIMIT FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LOCK_TIME 1/24 PASSWORD_LIFE_TIME 90 PASSWORD_GRACE_TIME 7 PASSWORD_REUSE_TIME 365 PASSWORD_REUSE_MAX 5 IDLE_TIME 60"
    } else {
        $DbProfile = $script:ProfilePractice
        $profSql = "CREATE PROFILE $($script:ProfilePractice) LIMIT PASSWORD_LIFE_TIME UNLIMITED FAILED_LOGIN_ATTEMPTS 10 PASSWORD_LOCK_TIME 1/144"
    }

    $grants = switch ($Role) {
        'lectura' { "  EXECUTE IMMEDIATE 'GRANT CREATE SESSION TO $u';" }
        'dba'     { "  EXECUTE IMMEDIATE 'GRANT CREATE SESSION, DBA TO $u';" }
        default {
            if ($Profile.HasDevRole) {
                "  EXECUTE IMMEDIATE 'GRANT CREATE SESSION TO $u';`n  EXECUTE IMMEDIATE 'GRANT DB_DEVELOPER_ROLE TO $u';"
            } else {
                "  EXECUTE IMMEDIATE 'GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE, CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE, CREATE SYNONYM, CREATE MATERIALIZED VIEW TO $u';"
            }
        }
    }

    $tsBlock = if ($ts) {
        "  SELECT COUNT(*) INTO n FROM dba_tablespaces WHERE tablespace_name = '$ts';`n  IF n = 0 THEN EXECUTE IMMEDIATE 'CREATE TABLESPACE $ts DATAFILE SIZE 100M AUTOEXTEND ON NEXT 50M MAXSIZE 2G'; END IF;`n  v_ts := '$ts';"
    } else {
        "  SELECT COUNT(*) INTO n FROM dba_tablespaces WHERE tablespace_name = 'USERS';`n  IF n > 0 THEN v_ts := 'USERS'; ELSE SELECT property_value INTO v_ts FROM database_properties WHERE property_name = 'DEFAULT_PERMANENT_TABLESPACE'; END IF;"
    }

    $pdbSwitch = if ($Profile.PdbName) { "ALTER SESSION SET CONTAINER = $($Profile.PdbName);`n" } else { '' }
    return @"
WHENEVER SQLERROR EXIT FAILURE
SET DEFINE OFF
SET FEEDBACK OFF
${pdbSwitch}DECLARE
  n    NUMBER;
  v_ts VARCHAR2(128);
BEGIN
  SELECT COUNT(*) INTO n FROM dba_profiles WHERE profile = '$DbProfile';
  IF n = 0 THEN
    EXECUTE IMMEDIATE '$profSql';
  END IF;
$tsBlock
  SELECT COUNT(*) INTO n FROM dba_users WHERE username = '$u';
  IF n = 0 THEN
    EXECUTE IMMEDIATE 'CREATE USER $u IDENTIFIED BY "$Password" DEFAULT TABLESPACE ' || v_ts || ' QUOTA $q ON ' || v_ts || ' PROFILE $DbProfile';
  ELSE
    EXECUTE IMMEDIATE 'ALTER USER $u IDENTIFIED BY "$Password" DEFAULT TABLESPACE ' || v_ts || ' QUOTA $q ON ' || v_ts || ' PROFILE $DbProfile ACCOUNT UNLOCK';
  END IF;
$grants
END;
/
EXIT SUCCESS
"@
}

# =============================================================================
#  Utilidades interactivas CLI y cifrado AES-256-CBC + HMAC-SHA256 (.NET)
# =============================================================================
function Convert-SecureStringToPlain {
    param([Security.SecureString]$Sec)
    if ($null -eq $Sec) { return '' }
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Sec)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

function Read-YesNo {
    param([string]$Prompt, [bool]$Default = $true)
    if ($script:AutoYes) { return $Default }
    $hint = if ($Default) { 'S/n' } else { 's/N' }
    $ans = Read-Host "$Prompt [$hint]"
    if ([string]::IsNullOrWhiteSpace($ans)) { return $Default }
    $c = $ans.Trim().ToLowerInvariant()
    return ($c.StartsWith('s') -or $c.StartsWith('y'))
}

function Read-MenuChoice {
    param([string]$Title, [array]$Items, [string]$DefaultKey = '')
    Write-Host "`n$Title" -ForegroundColor White
    $defIdx = 1
    for ($i = 0; $i -lt $Items.Count; $i++) {
        $n = $i + 1
        if ($Items[$i].Key -eq $DefaultKey) { $defIdx = $n }
        Write-Host ("  {0}) {1}" -f $n, $Items[$i].Label)
    }
    while ($true) {
        $raw = Read-Host "Elige una opción [$defIdx]"
        if ([string]::IsNullOrWhiteSpace($raw)) { return $Items[$defIdx - 1].Key }
        if ($raw -match '^\d+$') {
            $idx = [int]$raw
            if ($idx -ge 1 -and $idx -le $Items.Count) { return $Items[$idx - 1].Key }
        }
        Write-Host 'Opción no válida.' -ForegroundColor Yellow
    }
}

function Read-HiddenInput {
    param([string]$Prompt)
    $sec = Read-Host -Prompt $Prompt -AsSecureString
    return (Convert-SecureStringToPlain $sec)
}

function Read-ValidatedPassword {
    param([string]$Description, [string]$Username = '')
    Write-Host "`nContraseña para $Description" -ForegroundColor Cyan
    Write-Host "  $($script:PwdRules)" -ForegroundColor DarkGray
    Write-Host "  (Escribe GENERAR para crear una contraseña aleatoria fuerte.)" -ForegroundColor DarkGray
    while ($true) {
        $p1 = Read-HiddenInput "Contraseña"
        if ($p1.ToUpperInvariant() -eq 'GENERAR') {
            $gen = New-StrongPassword 16
            Write-Host "`nContraseña generada para ${Description}:" -ForegroundColor Green
            Write-Host "   $gen" -ForegroundColor White
            Write-Host "Apúntala ahora: no se guardará en ningún archivo ni registro.`n" -ForegroundColor Yellow
            return $gen
        }
        $prob = Get-PasswordProblem $p1
        if ($prob) {
            Write-Warn $prob
            continue
        }
        $weak = Get-PasswordWeakReason -Password $p1 -Username $Username
        if ($weak) {
            Write-Warn "AVISO DE SEGURIDAD: contraseña débil ($weak)"
            if (Read-YesNo '¿Quieres elegir una contraseña más segura?' $true) { continue }
        }
        $p2 = Read-HiddenInput 'Repite la contraseña'
        if ($p1 -cne $p2) {
            Write-Warn 'Las contraseñas no coinciden.'
            continue
        }
        return $p1
    }
}

# Cifrado autenticado AES-256-CBC + HMAC-SHA256 (PBKDF2 200.000 iteraciones, sin dependencias externas)
function Protect-BackupFile {
    param([string]$SourcePath, [string]$Passphrase)
    $destPath = "$SourcePath.enc"
    $magic = [System.Text.Encoding]::ASCII.GetBytes('ORADBENC1')
    $salt  = New-Object byte[] 16
    $iv    = New-Object byte[] 16
    $rng   = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $rng.GetBytes($salt)
        $rng.GetBytes($iv)
    } finally { $rng.Dispose() }

    $kdf = New-Object System.Security.Cryptography.Rfc2898DeriveBytes(
        $Passphrase, $salt, 200000, [System.Security.Cryptography.HashAlgorithmName]::SHA256
    )
    try {
        $encKey  = $kdf.GetBytes(32)
        $hmacKey = $kdf.GetBytes(32)
    } finally { $kdf.Dispose() }

    $plainBytes = [System.IO.File]::ReadAllBytes($SourcePath)
    $aes = [System.Security.Cryptography.Aes]::Create()
    $aes.KeySize = 256
    $aes.Mode    = [System.Security.Cryptography.CipherMode]::CBC
    $aes.Padding = [System.Security.Cryptography.PaddingMode]::PKCS7
    $aes.Key     = $encKey
    $aes.IV      = $iv

    $cipherBytes = $null
    try {
        $ms = New-Object System.IO.MemoryStream
        try {
            $cs = New-Object System.Security.Cryptography.CryptoStream($ms, $aes.CreateEncryptor(), [System.Security.Cryptography.CryptoStreamMode]::Write)
            $cs.Write($plainBytes, 0, $plainBytes.Length)
            $cs.FlushFinalBlock()
            $cs.Dispose()
            $cipherBytes = $ms.ToArray()
        } finally { $ms.Dispose() }
    } finally { $aes.Dispose() }

    # Header + Ciphertext autenticado con HMAC-SHA256
    $payload = New-Object byte[] ($magic.Length + $salt.Length + $iv.Length + $cipherBytes.Length)
    [Buffer]::BlockCopy($magic, 0, $payload, 0, $magic.Length)
    [Buffer]::BlockCopy($salt, 0, $payload, $magic.Length, $salt.Length)
    [Buffer]::BlockCopy($iv, 0, $payload, $magic.Length + $salt.Length, $iv.Length)
    [Buffer]::BlockCopy($cipherBytes, 0, $payload, $magic.Length + $salt.Length + $iv.Length, $cipherBytes.Length)

    $hmac = New-Object System.Security.Cryptography.HMACSHA256(,$hmacKey)
    try { $mac = $hmac.ComputeHash($payload) } finally { $hmac.Dispose() }

    $final = New-Object byte[] ($payload.Length + $mac.Length)
    [Buffer]::BlockCopy($payload, 0, $final, 0, $payload.Length)
    [Buffer]::BlockCopy($mac, 0, $final, $payload.Length, $mac.Length)

    [System.IO.File]::WriteAllBytes($destPath, $final)
    Protect-PrivateFile $destPath
    Remove-Item -Path $SourcePath -Force
    return $destPath
}

function Unprotect-BackupFile {
    param([string]$SourcePath, [string]$DestPath, [string]$Passphrase)
    $all = [System.IO.File]::ReadAllBytes($SourcePath)
    $magic = [System.Text.Encoding]::ASCII.GetBytes('ORADBENC1')
    $minLen = $magic.Length + 16 + 16 + 32 + 16
    if ($all.Length -lt $minLen) { Stop-Fatal 'Archivo cifrado no válido o truncado.' }
    for ($i = 0; $i -lt $magic.Length; $i++) {
        if ($all[$i] -ne $magic[$i]) { Stop-Fatal 'Formato de archivo cifrado no reconocido (esperado formato ORADBENC1).' }
    }

    $payloadLen = $all.Length - 32
    $payload = New-Object byte[] $payloadLen
    $macRead = New-Object byte[] 32
    [Buffer]::BlockCopy($all, 0, $payload, 0, $payloadLen)
    [Buffer]::BlockCopy($all, $payloadLen, $macRead, 0, 32)

    $salt = New-Object byte[] 16
    $iv   = New-Object byte[] 16
    [Buffer]::BlockCopy($payload, $magic.Length, $salt, 0, 16)
    [Buffer]::BlockCopy($payload, $magic.Length + 16, $iv, 0, 16)

    $kdf = New-Object System.Security.Cryptography.Rfc2898DeriveBytes(
        $Passphrase, $salt, 200000, [System.Security.Cryptography.HashAlgorithmName]::SHA256
    )
    try {
        $encKey  = $kdf.GetBytes(32)
        $hmacKey = $kdf.GetBytes(32)
    } finally { $kdf.Dispose() }

    $hmac = New-Object System.Security.Cryptography.HMACSHA256(,$hmacKey)
    try { $macCalc = $hmac.ComputeHash($payload) } finally { $hmac.Dispose() }

    # Comparacion en tiempo constante
    $diff = 0
    for ($i = 0; $i -lt 32; $i++) { $diff = $diff -bor ($macRead[$i] -bxor $macCalc[$i]) }
    if ($diff -ne 0) { Stop-Fatal 'Clave de descifrado incorrecta o archivo manipulado (HMAC no coincide).' }

    $cipherOffset = $magic.Length + 32
    $cipherLen    = $payloadLen - $cipherOffset
    $cipherBytes  = New-Object byte[] $cipherLen
    [Buffer]::BlockCopy($payload, $cipherOffset, $cipherBytes, 0, $cipherLen)

    $aes = [System.Security.Cryptography.Aes]::Create()
    $aes.KeySize = 256
    $aes.Mode    = [System.Security.Cryptography.CipherMode]::CBC
    $aes.Padding = [System.Security.Cryptography.PaddingMode]::PKCS7
    $aes.Key     = $encKey
    $aes.IV      = $iv
    try {
        $ms = New-Object System.IO.MemoryStream
        try {
            $cs = New-Object System.Security.Cryptography.CryptoStream($ms, $aes.CreateDecryptor(), [System.Security.Cryptography.CryptoStreamMode]::Write)
            $cs.Write($cipherBytes, 0, $cipherBytes.Length)
            $cs.FlushFinalBlock()
            $cs.Dispose()
            [System.IO.File]::WriteAllBytes($DestPath, $ms.ToArray())
            Protect-PrivateFile $DestPath
        } finally { $ms.Dispose() }
    } finally { $aes.Dispose() }
}

# =============================================================================
#  Docker Desktop en Windows (instalacion verificada, arranque y descarga)
# =============================================================================
function Install-DockerDesktopWindows {
    if (Get-Command docker -ErrorAction SilentlyContinue) {
        Write-Ok 'Docker Desktop ya está instalado.'
        return
    }
    if ($script:DryRun) {
        Write-Host '[simulacion] Instalar Docker Desktop para Windows (winget o instalador oficial firmado)' -ForegroundColor DarkGray
        return
    }
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        Write-Info 'Instalando Docker Desktop mediante winget (paquete oficial Docker.DockerDesktop)...'
        & winget install --id Docker.DockerDesktop --exact --source winget --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE -eq 0) {
            Write-Ok 'Docker Desktop instalado con winget.'
            return
        }
        Write-Warn 'winget no pudo completar la instalación; se descarga el instalador oficial directamente.'
    }
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) "DockerDesktopInstaller-$(Get-Random).exe"
    try {
        Write-Info 'Descargando Docker Desktop para Windows (HTTPS TLS 1.2+)...'
        Invoke-WebRequest -Uri $script:DockerDesktopWinUrl -OutFile $tmp -UseBasicParsing
        # Verificacion de firma digital Authenticode
        $sig = Get-AuthenticodeSignature -FilePath $tmp
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Docker') {
            Stop-Fatal "ALERTA DE SEGURIDAD: la firma Authenticode del instalador de Docker Desktop no es válida ($($sig.Status)). Se aborta."
        }
        Write-Ok "Firma digital verificada: $($sig.SignerCertificate.Subject)"
        Write-Info 'Ejecutando instalador de Docker Desktop (acepta el aviso UAC de Windows si aparece)...'
        $p = Start-Process -FilePath $tmp -ArgumentList 'install', '--accept-license' -Wait -PassThru
        if ($p.ExitCode -ne 0) {
            Stop-Fatal "El instalador de Docker Desktop terminó con código $($p.ExitCode). Si Windows pidió reiniciar tras activar WSL 2, reinicia y vuelve a ejecutar '$($script:AppCmd) instalar'."
        }
        Write-Ok 'Docker Desktop instalado correctamente.'
    } finally {
        if (Test-Path $tmp) { Remove-Item -Path $tmp -Force -ErrorAction SilentlyContinue }
    }
}

function Ensure-DockerRunning {
    if ($script:DryRun) { return }
    if (Test-DockerReady) { return }
    $exe = Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe'
    if (Test-Path $exe) {
        Write-Info 'Arrancando Docker Desktop...'
        Start-Process -FilePath $exe
    } elseif (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        Stop-Fatal "Docker no está instalado. Ejecuta '$($script:AppCmd) instalar' o usa '$($script:AppCmd) laboratorio' sin Docker."
    }
    Write-Info 'Esperando a que Docker Desktop esté listo (acepta el acuerdo si es la primera vez)...'
    $deadline = (Get-Date).AddMinutes(10)
    while ((Get-Date) -lt $deadline) {
        if (Test-DockerReady) {
            Write-Ok 'Docker Desktop en marcha.'
            return
        }
        Start-Sleep -Seconds 3
    }
    Stop-Fatal 'Docker Desktop no ha respondido en 10 minutos. Ábrelo manualmente y revisa si muestra algún error (p.ej. WSL 2).'
}

function Invoke-PullOracleImage {
    param([string]$Image, [PSCustomObject]$Profile, [string]$RegUser = '', [string]$RegToken = '')
    if ($script:DryRun) {
        Write-Host "[simulacion] docker pull $Image" -ForegroundColor DarkGray
        return $Image
    }
    & docker image inspect $Image 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) {
        Write-Ok "Imagen ya descargada: $Image"
        return $Image
    }
    if ($Profile.NeedsLogin) {
        $tmpCfg = Join-Path ([System.IO.Path]::GetTempPath()) "oradb-reg-$(Get-Random)"
        Ensure-PrivateDirectory $tmpCfg
        Set-Content -Path (Join-Path $tmpCfg 'config.json') -Value '{}' -Encoding ASCII
        $prevCfg = $env:DOCKER_CONFIG
        try {
            $env:DOCKER_CONFIG = $tmpCfg
            Write-Info "Iniciando sesión temporal en $($script:OracleRegistry)..."
            $RegToken | & docker login $script:OracleRegistry --username $RegUser --password-stdin 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { Stop-Fatal 'No se pudo iniciar sesión en el registro de Oracle. Revisa tu correo y tu Auth Token.' }
            Write-Info "Descargando $Image..."
            & docker pull $Image
            $rc = $LASTEXITCODE
            & docker logout $script:OracleRegistry 2>$null | Out-Null
            if ($rc -ne 0) { Stop-Fatal "No se pudo descargar $Image." }
            Write-Ok "Imagen descargada: $Image"
            return $Image
        } finally {
            $env:DOCKER_CONFIG = $prevCfg
            Remove-Item -Path $tmpCfg -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        Write-Info "Descargando $Image (intento $attempt de 3)..."
        & docker pull $Image
        if ($LASTEXITCODE -eq 0) {
            Write-Ok "Imagen descargada: $Image"
            return $Image
        }
        if ($Image -like "$($script:OracleRegistry)/*") { break }
        if ($attempt -lt 3) { Start-Sleep -Seconds 8 }
    }
    $alt = Get-HubEquivalentImage $Image
    if ($alt) {
        Write-Warn "Falló la descarga oficial de Oracle (suele ocurrir si tu red bloquea Oracle Cloud Storage)."
        if (Read-YesNo "¿Descargar la imagen equivalente de Docker Hub ($alt)?" $true) {
            & docker pull $alt
            if ($LASTEXITCODE -eq 0) {
                Write-Ok "Imagen descargada: $alt"
                return $alt
            }
        }
    }
    Stop-Fatal "No se pudo descargar la imagen $Image."
}

function Wait-OracleReady {
    param([PSCustomObject]$Cfg, [string]$Mode = 'nueva', [string]$SinceIso = '')
    if ($script:DryRun) {
        Write-Host '[simulacion] Esperar a que Oracle muestre DATABASE IS READY TO USE!' -ForegroundColor DarkGray
        return
    }
    if ($Mode -eq 'reinicio' -and (Test-OracleDbReady $Cfg)) {
        Write-Ok 'Base de datos abierta y lista.'
        return
    }
    $timeoutSec = if ($Mode -eq 'nueva') { $Cfg.Profile.FirstTimeout } else { 900 }
    if ($Mode -eq 'nueva') {
        Write-Info "Oracle está creando la base de datos ($($Cfg.Profile.FirstHint)). No cierres esta ventana..."
    } else {
        Write-Info 'Arrancando Oracle...'
    }
    $start = Get-Date
    while (((Get-Date) - $start).TotalSeconds -lt $timeoutSec) {
        $st = Get-ContainerState $Cfg.ContainerName
        if ($st -ne 'running') {
            Write-Err "El contenedor '$($Cfg.ContainerName)' se detuvo inesperadamente (estado: $st)."
            & docker logs --tail 40 $Cfg.ContainerName
            Stop-Fatal 'El contenedor falló al arrancar.'
        }
        $logArgs = @('logs', '--tail', '200')
        if ($SinceIso) { $logArgs += @('--since', $SinceIso) }
        $logArgs += $Cfg.ContainerName
        $logs = (& docker @logArgs 2>&1) | Out-String
        if ($logs -match 'DATABASE IS READY TO USE') {
            $elapsed = [int]((Get-Date) - $start).TotalSeconds
            Write-Ok ("Base de datos lista en {0}m {1:00}s." -f [math]::Floor($elapsed / 60), ($elapsed % 60))
            return
        }
        if ($logs -match 'DATABASE SETUP WAS NOT SUCCESSFUL') {
            & docker logs --tail 40 $Cfg.ContainerName
            Stop-Fatal 'La creación de la base de datos ha fallado.'
        }
        if ($Mode -eq 'reinicio' -and (Test-OracleDbReady $Cfg)) {
            Write-Ok 'Base de datos abierta y lista.'
            return
        }
        Start-Sleep -Seconds 4
    }
    Stop-Fatal "Oracle no ha respondido en $([math]::Floor($timeoutSec / 60)) minutos."
}

function Format-ConnectionSummary {
    param([PSCustomObject]$Cfg)
    $userHint = if ($Cfg.AppUser) { $Cfg.AppUser } else { 'SYSTEM' }
    $admins   = if ($Cfg.Profile.PdbName -and $Cfg.Profile.PwdStyle -eq 'oficial') { 'SYSTEM · SYS (SYSDBA) · PDBADMIN' } else { 'SYSTEM · SYS (SYSDBA)' }
    $hostNote = if ($Cfg.BindAddr -ne '127.0.0.1') { "  (escuchando en $($Cfg.BindAddr) - TCP sin cifrar)" } else { '' }
    $svcLines = if ($Cfg.Profile.PdbName) {
        "  Servicio (PDB) ... $($Cfg.Profile.PdbName)   <- usa este para trabajar`n  Servicio (CDB) ... $($Cfg.Profile.CdbName)"
    } else {
        "  Servicio ......... $($Cfg.Profile.CdbName)"
    }
    $emLine = if ($Cfg.EmPort) { "`n  EM Express ....... https://localhost:$($Cfg.EmPort)/em" } else { '' }
    return @"
Versión: $($Cfg.Profile.DbLabel) · instancia: $($Cfg.ContainerName)

Datos de conexión
  Host ............. localhost$hostNote
  Puerto ........... $($Cfg.HostPort)
$svcLines$emLine
  Tu usuario ....... $(if ($Cfg.AppUser) { "$($Cfg.AppUser) ($($Cfg.UserRole) · $($Cfg.DbProfile))" } else { '(no creado)' })
  Administración ... $admins

Cadenas de conexión
  SQL*Plus / SQLcl . $userHint@//localhost:$($Cfg.HostPort)/$($Cfg.Profile.DbService)
  JDBC ............. jdbc:oracle:thin:@//localhost:$($Cfg.HostPort)/$($Cfg.Profile.DbService)
  Python oracledb .. oracledb.connect(user="$userHint", password="...", dsn="localhost:$($Cfg.HostPort)/$($Cfg.Profile.DbService)")
  SQL Developer .... Tipo «Básico» · Host localhost · Puerto $($Cfg.HostPort) · Servicio $($Cfg.Profile.DbService)

Entrada tnsnames.ora
  $($Cfg.ContainerName.ToUpperInvariant()) = (DESCRIPTION=(ADDRESS=(PROTOCOL=TCP)(HOST=localhost)(PORT=$($Cfg.HostPort)))(CONNECT_DATA=(SERVICE_NAME=$($Cfg.Profile.DbService))))

Acceso remoto seguro (túnel SSH sin exponer el puerto $($Cfg.HostPort))
  ssh -N -L $($Cfg.HostPort):127.0.0.1:$($Cfg.HostPort) <usuario>@<ip-de-este-equipo>
"@
}

function Install-WindowsIntegration {
    if ($script:DryRun) {
        Write-Host "[simulacion] Instalar comando oracle-db en $($script:BinDir), añadir a PATH y crear acceso en el Menú Inicio" -ForegroundColor DarkGray
        return
    }
    Ensure-PrivateDirectory $script:BinDir
    Ensure-PrivateDirectory $script:LibDir
    $selfPs1 = $PSCommandPath
    if ($selfPs1 -and (Test-Path $selfPs1)) {
        $dstPs1 = Join-Path $script:BinDir 'oracle-db.ps1'
        if ($selfPs1 -ne $dstPs1) { Copy-Item -Path $selfPs1 -Destination $dstPs1 -Force }
    }
    $srcCmd = Join-Path $script:ScriptDir 'oracle-db.cmd'
    $dstCmd = Join-Path $script:BinDir 'oracle-db.cmd'
    if ((Test-Path $srcCmd) -and ($srcCmd -ne $dstCmd)) {
        Copy-Item -Path $srcCmd -Destination $dstCmd -Force
    } elseif (-not (Test-Path $dstCmd)) {
        Set-Content -Path $dstCmd -Value "@echo off`r`nchcp 65001 >nul 2>&1`r`npowershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File `"%~dp0oracle-db.ps1`" %*`r`n" -Encoding ASCII
    }
    $srcLab = Join-Path $script:ScriptDir 'lib\oracle_lab.py'
    if (Test-Path $srcLab) {
        Copy-Item -Path $srcLab -Destination (Join-Path $script:LibDir 'oracle_lab.py') -Force
    }

    if ($script:IsWindowsHost) {
        $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
        if ([string]::IsNullOrEmpty($userPath)) { $userPath = '' }
        $parts = @($userPath -split ';' | Where-Object { $_ })
        if ($parts -notcontains $script:BinDir) {
            $newPath = ($parts + $script:BinDir) -join ';'
            [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
            $env:Path = "$($script:BinDir);$($env:Path)"
            Write-Ok "Carpeta $($script:BinDir) añadida al PATH de tu usuario (comando 'oracle-db' listo)."
        }
        try {
            $startMenu = Join-Path ([Environment]::GetFolderPath('Programs')) 'Oracle Database (Docker).lnk'
            $wsh = New-Object -ComObject WScript.Shell
            $lnk = $wsh.CreateShortcut($startMenu)
            $lnk.TargetPath       = 'powershell.exe'
            $lnk.Arguments        = "-NoLogo -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$($script:BinDir)\oracle-db.ps1`" --gui"
            $lnk.WorkingDirectory = $script:BaseDir
            $lnk.Description      = 'Panel gráfico de Oracle Database (Docker)'
            $lnk.Save()
            Write-Ok 'Acceso «Oracle Database (Docker)» creado en el Menú Inicio.'
        } catch {
            Write-Warn "No se pudo crear el acceso directo en el Menú Inicio: $_"
        }
    }
}

function Install-WindowsExtras {
    param([string[]]$Extras)
    if (-not $Extras -or $Extras.Count -eq 0) { return }
    Ensure-PrivateDirectory $script:ToolsDir
    foreach ($ex in $Extras) {
        switch ($ex) {
            'sqlcl' {
                if ($script:DryRun) { Write-Host '[simulacion] Instalar SQLcl + Java 17' -ForegroundColor DarkGray; continue }
                if (-not (Get-Command java -ErrorAction SilentlyContinue) -and (Get-Command winget -ErrorAction SilentlyContinue)) {
                    Write-Info 'Instalando Temurin JRE 17 para SQLcl...'
                    & winget install --id EclipseAdoptium.Temurin.17.JRE --exact --source winget --accept-package-agreements --accept-source-agreements
                }
                Write-Warn 'Nota de integridad: Oracle no publica suma SHA-256 fija para sqlcl-latest.zip; se descarga por HTTPS TLS 1.2+ oficial.'
                $zip = Join-Path ([System.IO.Path]::GetTempPath()) "sqlcl-$(Get-Random).zip"
                try {
                    Invoke-WebRequest -Uri $script:SqlclUrl -OutFile $zip -UseBasicParsing
                    $dest = Join-Path $script:ToolsDir 'sqlcl'
                    if (Test-Path $dest) { Remove-Item -Path $dest -Recurse -Force }
                    Expand-Archive -Path $zip -DestinationPath $script:ToolsDir -Force
                    $sqlBat = Join-Path $script:BinDir 'sql.cmd'
                    Set-Content -Path $sqlBat -Value "@echo off`r`n`"$dest\bin\sql.exe`" %*`r`n" -Encoding ASCII
                    Write-Ok "SQLcl instalado: comando 'sql'."
                } catch { Write-Warn "No se pudo instalar SQLcl: $_" }
                finally { if (Test-Path $zip) { Remove-Item -Path $zip -Force -ErrorAction SilentlyContinue } }
            }
            'sqldeveloper' {
                if ($script:DryRun) { Write-Host '[simulacion] Instalar SQL Developer 24.3.1' -ForegroundColor DarkGray; continue }
                if (-not (Get-Command javac -ErrorAction SilentlyContinue) -and (Get-Command winget -ErrorAction SilentlyContinue)) {
                    Write-Info 'Instalando Temurin JDK 17 para SQL Developer...'
                    & winget install --id EclipseAdoptium.Temurin.17.JDK --exact --source winget --accept-package-agreements --accept-source-agreements
                }
                Write-Warn 'Nota de integridad: SQL Developer se descarga por HTTPS TLS 1.2+ oficial desde download.oracle.com.'
                $zip = Join-Path ([System.IO.Path]::GetTempPath()) "sqldev-$(Get-Random).zip"
                try {
                    Invoke-WebRequest -Uri $script:SqlDevUrl -OutFile $zip -UseBasicParsing
                    $dest = Join-Path $script:ToolsDir 'sqldeveloper'
                    if (Test-Path $dest) { Remove-Item -Path $dest -Recurse -Force }
                    Expand-Archive -Path $zip -DestinationPath $script:ToolsDir -Force
                    Write-Ok "SQL Developer instalado en $dest\sqldeveloper.exe"
                } catch { Write-Warn "No se pudo instalar SQL Developer: $_" }
                finally { if (Test-Path $zip) { Remove-Item -Path $zip -Force -ErrorAction SilentlyContinue } }
            }
            'dbeaver' {
                if ($script:DryRun) { Write-Host '[simulacion] Instalar DBeaver Community (winget)' -ForegroundColor DarkGray; continue }
                if (Get-Command winget -ErrorAction SilentlyContinue) {
                    Write-Info 'Instalando DBeaver Community mediante winget...'
                    & winget install --id DBeaver.DBeaver.Community --exact --source winget --accept-package-agreements --accept-source-agreements
                    if ($LASTEXITCODE -eq 0) { Write-Ok 'DBeaver Community instalado.' }
                } else {
                    Write-Warn 'Instala DBeaver desde https://dbeaver.io/download/'
                }
            }
        }
    }
}

# --- Ejecucion de instalacion (compartida por asistente CLI y GUI) -----------
function Invoke-InstallExecution {
    param(
        [PSCustomObject]$Plan,
        [string]$AdminPwd,
        [string]$AppPwd,
        [string]$RegUser = '',
        [string]$RegToken = '',
        [string[]]$Extras = @(),
        [switch]$ExportCompose
    )
    Initialize-LogFile 'instalacion'
    if ($script:IsWindowsHost) { Install-DockerDesktopWindows }
    Ensure-DockerRunning

    $actualImage = Invoke-PullOracleImage -Image $Plan.Image -Profile $Plan.Profile -RegUser $RegUser -RegToken $RegToken
    if ($actualImage -ne $Plan.Image) {
        $Plan.Image   = $actualImage
        $Plan.Profile = Get-ImageProfile -Image $actualImage -Edition $Plan.DbEdition
    }

    $fresh = $true
    $existing = Get-ContainerState $Plan.ContainerName
    if ($existing) {
        switch ($Plan.ExistingAction) {
            'keep' {
                if ($existing -ne 'running' -and -not $script:DryRun) {
                    & docker start $Plan.ContainerName | Out-Null
                }
                Wait-OracleReady -Cfg $Plan -Mode 'reinicio'
                $fresh = $false
            }
            'recreate' {
                if (-not $script:DryRun) { & docker rm -f $Plan.ContainerName | Out-Null }
                $fresh = $false
            }
            'wipe' {
                if (-not $script:DryRun) {
                    & docker rm -f $Plan.ContainerName | Out-Null
                    if (-not $Plan.DataIsBind) { & docker volume rm -f $Plan.VolumeName 2>$null | Out-Null }
                }
                $fresh = $true
            }
        }
    }

    if ($Plan.ExistingAction -ne 'keep') {
        if (-not $Plan.DataIsBind) {
            if (-not $script:DryRun) {
                & docker volume inspect $Plan.VolumeName 2>$null | Out-Null
                if ($LASTEXITCODE -eq 0) { $fresh = $false }
                else { & docker volume create $Plan.VolumeName | Out-Null }
            }
        } else {
            if (-not (Test-Path $Plan.VolumeName)) {
                if (-not $script:DryRun) { New-Item -ItemType Directory -Path $Plan.VolumeName -Force | Out-Null }
            } else {
                $fresh = ((Get-ChildItem -Path $Plan.VolumeName -Force | Measure-Object).Count -eq 0)
            }
        }

        $dargs = @(
            'run', '-d', '--name', $Plan.ContainerName,
            '-p', "$($Plan.BindAddr):$($Plan.HostPort):1521",
            '-v', "$($Plan.VolumeName):$($Plan.Profile.DataPath)",
            '--restart', $Plan.RestartPolicy,
            '--log-driver', 'json-file', '--log-opt', 'max-size=20m', '--log-opt', 'max-file=3',
            '--pids-limit', $Plan.PidsLimit,
            '--shm-size', $Plan.ShmSize,
            '--label', "$($script:AppCmd).gestionado-por=oracle-db.ps1",
            '--label', "$($script:AppCmd).version=$($Plan.Profile.DbVersion)",
            '--label', "$($script:AppCmd).servicio=$($Plan.Profile.DbService)"
        )
        if ($Plan.EmPort)   { $dargs += @('-p', "127.0.0.1:$($Plan.EmPort):5500") }
        if ($Plan.MemLimit) { $dargs += @('--memory', $Plan.MemLimit) }
        if ($Plan.CpuLimit) { $dargs += @('--cpus', $Plan.CpuLimit) }
        if ($Plan.TzName)   { $dargs += @('-e', "TZ=$($Plan.TzName)") }
        if ($Plan.InitDir -and (Test-Path $Plan.InitDir)) {
            $dargs += @('-v', "$($Plan.InitDir):$($Plan.Profile.InitDest):ro")
        }
        if ($Plan.Profile.PwdStyle -eq 'gvenzl' -and $Plan.Profile.DbVersion -ne '11g-xe') {
            $dargs += @('--health-cmd', '/opt/oracle/healthcheck.sh', '--health-interval', '30s', '--health-timeout', '10s', '--health-retries', '5', '--health-start-period', '180s')
        }
        if ($Plan.Profile.PwdStyle -eq 'gvenzl') {
            $dargs += @('-e', 'ORACLE_RANDOM_PASSWORD=yes')
        } else {
            $dargs += @('-e', "ORACLE_CHARACTERSET=$($Plan.Charset)")
            if ($Plan.Profile.DbFamily -eq 'ee') {
                $dargs += @('-e', "ORACLE_SID=$($Plan.Profile.CdbName)", '-e', "ORACLE_PDB=$($Plan.Profile.PdbName)", '-e', "ORACLE_EDITION=$($Plan.DbEdition)")
            }
        }
        $dargs += $Plan.Image

        $sinceIso = (Get-Date).AddSeconds(-5).ToUniversalTime().ToString('o')
        if ($script:DryRun) {
            Write-Host "[simulacion] docker $($dargs -join ' ')" -ForegroundColor DarkGray
        } else {
            Write-Info "Creando y arrancando el contenedor '$($Plan.ContainerName)'..."
            & docker @dargs | Out-Null
            if ($LASTEXITCODE -ne 0) { Stop-Fatal "No se pudo crear el contenedor '$($Plan.ContainerName)'." }
        }
        Wait-OracleReady -Cfg $Plan -Mode (if ($fresh) { 'nueva' } else { 'reinicio' }) -SinceIso $sinceIso
    }

    # Fijar contraseñas por SQL via stdin (nunca por variables de entorno)
    if ($script:DryRun) {
        Write-Host '[simulacion] Aplicar contraseñas de administración y usuario por SQL (stdin)' -ForegroundColor DarkGray
    } else {
        $admSql = Build-AdminPasswordSql -Profile $Plan.Profile -Password $AdminPwd
        $r1 = Invoke-ContainerSql -ContainerName $Plan.ContainerName -SqlText $admSql
        if ($r1.ExitCode -ne 0 -or $r1.Output -match 'ORA-|SP2-|PLS-') {
            Stop-Fatal "No se pudo configurar la contraseña de administración:`n$($r1.Output)"
        }
        Write-Ok 'Contraseña de administración configurada.'

        if ($Plan.AppUser) {
            $usrSql = Build-AppUserSql -Profile $Plan.Profile -User $Plan.AppUser -Password $AppPwd `
                -Role $Plan.UserRole -DbProfile $Plan.DbProfile -Quota $Plan.UserQuota -CustomTs $Plan.CustomTs
            $r2 = Invoke-ContainerSql -ContainerName $Plan.ContainerName -SqlText $usrSql
            if ($r2.ExitCode -ne 0 -or $r2.Output -match 'ORA-|SP2-|PLS-') {
                Stop-Fatal "No se pudo crear el usuario $($Plan.AppUser):`n$($r2.Output)"
            }
            Write-Ok "Usuario $($Plan.AppUser) listo en $($Plan.Profile.DbService)."
        }

        if (Test-OracleLogin -Cfg $Plan -User 'SYSTEM' -Password $AdminPwd) {
            Write-Ok "Conexión comprobada: SYSTEM@$($Plan.Profile.DbService)"
        } else {
            Write-Warn 'No se pudo comprobar la conexión de SYSTEM.'
        }
        if ($Plan.AppUser -and (Test-OracleLogin -Cfg $Plan -User $Plan.AppUser -Password $AppPwd)) {
            Write-Ok "Conexión comprobada: $($Plan.AppUser)@$($Plan.Profile.DbService)"
        }
    }

    Install-WindowsExtras -Extras $Extras
    Install-WindowsIntegration

    $Plan.InstalledAt  = Get-Date -Format 'yyyy-MM-dd HH:mm'
    $Plan.InstallStage = 'completo'
    Save-InstanceConfig $Plan

    $summary = Format-ConnectionSummary $Plan
    if (-not $script:DryRun) {
        $infoFile = Join-Path $script:ConfigDir "conexion-$($Plan.ContainerName).txt"
        Set-Content -Path $infoFile -Value $summary -Encoding UTF8
        Protect-PrivateFile $infoFile
    }
    if ($ExportCompose) {
        Invoke-Compose -OutputPath (Join-Path (Get-Location).Path "docker-compose-$($Plan.ContainerName).yml") -Cfg $Plan
    }
    Write-Host "`n$summary" -ForegroundColor White
    if ($script:DryRun) {
        Write-Host "`nSimulación terminada: no se ha cambiado nada." -ForegroundColor Yellow
    } else {
        Write-Ok "$($Plan.Profile.DbLabel) lista para usar. Las contraseñas no se han guardado en disco."
        Write-Info "Ejecuta '$($script:AppCmd) seguridad' cuando quieras auditar tu instalación."
    }
}

function Invoke-InstallCli {
    $pf = Get-SystemPreflight
    foreach ($m in $pf.Ok)   { Write-Ok $m }
    foreach ($m in $pf.Warn) { Write-Warn $m }
    if ($pf.Err.Count -gt 0) {
        foreach ($m in $pf.Err) { Write-Err $m }
        Write-Info "Sin Docker puedes practicar igualmente con: $($script:AppCmd) laboratorio  |  $($script:AppCmd) remoto  |  $($script:AppCmd) nube"
        Stop-Fatal 'El equipo no cumple los requisitos mínimos para Oracle en Docker.'
    }

    $mode = $script:InstallMode
    if (-not $mode) {
        $defMode = if ($pf.LowResource) { 'bajo-consumo' } else { 'sencillo' }
        $mode = Read-MenuChoice 'Modo de instalación' @(
            @{ Key = 'sencillo';     Label = 'Sencillo (recomendado): valores seguros por defecto' }
            @{ Key = 'avanzado';     Label = 'Profesional / Avanzado: RAM, CPU, red, perfil seguro, cuota, init scripts' }
            @{ Key = 'bajo-consumo'; Label = 'Bajo consumo (PCs modestos): 11g XE (~0,3 GB) o 23ai slim (~0,8 GB)' }
        ) $defMode
        $script:InstallMode = $mode
    }

    # Version e imagen
    $img = $script:CliImage; $imgKey = 'personalizada'; $ed = ''
    if (-not $img) {
        $defVer = if ($script:OraclePref) { $script:OraclePref } elseif ($mode -eq 'bajo-consumo') { '11g-xe' } else { '26ai' }
        $ver = Read-MenuChoice 'Versión de Oracle Database' $script:VersionList $defVer
        if ($ver -eq 'otra') {
            $repo = Read-MenuChoice 'Repositorio' @(
                @{ Key = 'container-registry.oracle.com/database/free';       Label = 'Oracle oficial - Free (23ai/26ai)' }
                @{ Key = 'container-registry.oracle.com/database/express';    Label = 'Oracle oficial - XE (18c/21c)' }
                @{ Key = 'docker.io/gvenzl/oracle-free';                      Label = 'Docker Hub (gvenzl) - Free' }
                @{ Key = 'docker.io/gvenzl/oracle-xe';                        Label = 'Docker Hub (gvenzl) - XE (11g/18c/21c)' }
                @{ Key = 'manual';                                            Label = 'Escribir referencia manual (repo:tag)' }
            ) 'docker.io/gvenzl/oracle-free'
            if ($repo -eq 'manual') {
                while ($true) {
                    $img = Read-Host 'Referencia completa (repo:tag)'
                    if ((Test-ImageRef $img) -and (Get-ImageProfile $img)) { break }
                    Write-Warn 'Imagen no reconocida.'
                }
            } else {
                Write-Info "Consultando etiquetas de $repo..."
                $tags = Get-RemoteRepositoryTags $repo
                if ($tags.Count -eq 0) { Stop-Fatal "No se pudieron consultar las etiquetas de $repo." }
                $tagItems = @($tags | Select-Object -First 25 | ForEach-Object { @{ Key = $_; Label = $_ } })
                $tag = Read-MenuChoice "Etiquetas de $repo" $tagItems $tagItems[0].Key
                $img = "${repo}:${tag}"
            }
        } else {
            Write-Info 'Comprobando acceso a Oracle Cloud Storage...'
            $blocked = -not (Test-OracleStorageOk)
            if ($blocked) { Write-Warn 'Tu red bloquea Oracle Cloud Storage; se recomienda Docker Hub (gvenzl).' }
            $cand = @($script:ImageCatalog | Where-Object { $_.Ver -eq $ver })
            $defKey = $cand[0].Key
            foreach ($c in $cand) {
                if ($mode -eq 'bajo-consumo' -and $c.Key -like '*-slim') { $defKey = $c.Key; break }
                if ($blocked -and $c.Key -like 'hub-*') { $defKey = $c.Key; break }
            }
            $imgItems = @($cand | ForEach-Object { @{ Key = $_.Key; Label = "$($_.Desc) · ~$($_.Size) ($($_.Image))" } })
            $imgKey = Read-MenuChoice "Imagen de Oracle ($ver)" $imgItems $defKey
            $chosen = $cand | Where-Object { $_.Key -eq $imgKey } | Select-Object -First 1
            $img = $chosen.Image
        }
    }
    $prof = Get-ImageProfile -Image $img -Key $imgKey -Edition $ed
    if (-not $prof) { Stop-Fatal "Imagen no reconocida: $img" }

    $regUser = ''; $regToken = ''
    if ($prof.NeedsLogin) {
        Write-Warn "$($prof.DbLabel) requiere cuenta gratuita de Oracle y Auth Token en https://container-registry.oracle.com."
        $regUser  = Read-Host 'Usuario de tu cuenta de Oracle (correo)'
        $regToken = Read-HiddenInput 'Auth Token'
    }

    $defName = if ($script:CliName) { $script:CliName } else { "oracle-$($prof.DbVersion)" }
    $cname = $defName
    if (-not $script:CliName) {
        while ($true) {
            $inp = Read-Host "Nombre del contenedor [$defName]"
            $cname = if ([string]::IsNullOrWhiteSpace($inp)) { $defName } else { $inp.Trim() }
            if (Test-ContainerName $cname) { break }
            Write-Warn 'Nombre no válido (usa letras, números, -, _ o .).'
        }
    }

    $existingAction = ''
    if (Get-ContainerState $cname) {
        $existingAction = Read-MenuChoice "Ya existe el contenedor '$cname'" @(
            @{ Key = 'keep';     Label = 'Conservarlo: arrancarlo y aplicar contraseñas/usuario' }
            @{ Key = 'recreate'; Label = 'Recrearlo conservando los datos' }
            @{ Key = 'wipe';     Label = 'Borrarlo TODO (contenedor y datos) y empezar de cero' }
        ) 'keep'
    }

    $port = if ($script:CliPort) { [int]$script:CliPort } else { Get-FreePortFrom 1521 $cname }
    if (-not $script:CliPort -and $existingAction -ne 'keep') {
        $pInp = Read-Host "Puerto en tu equipo [$port]"
        if (-not [string]::IsNullOrWhiteSpace($pInp) -and $pInp -match '^\d+$') { $port = [int]$pInp }
    }

    $bindAddr = if ($script:CliBind) { $script:CliBind } else { '127.0.0.1' }
    if (-not $script:CliBind -and $existingAction -ne 'keep') {
        if ($mode -eq 'avanzado') {
            $bm = Read-MenuChoice 'Dirección de escucha (red)' @(
                @{ Key = '127.0.0.1'; Label = '127.0.0.1 - Solo este equipo (recomendado, seguro)' }
                @{ Key = 'ip';        Label = 'IP concreta de una interfaz (LAN o VPN)' }
                @{ Key = '0.0.0.0';   Label = '0.0.0.0 - Todas las interfaces (AVISO: TCP 1521 sin cifrar)' }
            ) '127.0.0.1'
            if ($bm -eq 'ip') {
                $bindAddr = Read-Host 'IPv4 local de la interfaz'
                if (-not (Test-IPv4Address $bindAddr)) { $bindAddr = '127.0.0.1' }
            } else { $bindAddr = $bm }
        } else {
            if (Read-YesNo '¿Permitir conexiones desde otros equipos de la red? (No recomendado: TCP sin cifrar)' $false) {
                $bindAddr = '0.0.0.0'
            }
        }
    }
    if ($bindAddr -ne '127.0.0.1') {
        Write-Warn "AVISO DE SEGURIDAD: puerto $port expuesto en $bindAddr. El tráfico TCP de Oracle NO va cifrado; restringe el acceso en el Firewall de Windows o usa túnel SSH."
        if (-not (Read-YesNo "¿Confirmas escuchar en ${bindAddr}?" $false)) { $bindAddr = '127.0.0.1' }
    }

    $memLimit = $script:CliMem; $cpuLimit = $script:CliCpus
    $shmSize  = if ($script:CliShm) { $script:CliShm } elseif ($mode -eq 'bajo-consumo') { '512m' } elseif ($prof.DbFamily -eq 'ee') { '2g' } else { '1g' }
    if ($mode -eq 'bajo-consumo' -and -not $memLimit) { $memLimit = '1536m' }
    $charset = if ($script:CliCharset) { $script:CliCharset.ToUpperInvariant() } else { 'AL32UTF8' }
    $tzName  = if ($script:CliTz) { $script:CliTz } else { '' }
    $initDir = $script:CliInitDir; $emPort = ''
    $dbProf  = if ($script:CliProfile -eq 'seguro') { $script:ProfileSecure } else { $script:ProfilePractice }
    $exportCompose = $false

    if ($mode -eq 'avanzado' -and $existingAction -ne 'keep') {
        if (-not $memLimit) {
            $mIn = Read-Host 'Límite de RAM del contenedor (p.ej. 4g, 2048m; vacío = sin límite) [4g]'
            $memLimit = if ([string]::IsNullOrWhiteSpace($mIn)) { '4g' } else { $mIn.Trim() }
        }
        if (-not $cpuLimit) {
            $cIn = Read-Host 'Límite de CPUs (p.ej. 2; vacío = sin límite) [2]'
            $cpuLimit = if ([string]::IsNullOrWhiteSpace($cIn)) { '2' } else { $cIn.Trim() }
        }
        $dbProf = Read-MenuChoice 'Perfil de contraseñas en Oracle' @(
            @{ Key = $script:ProfileSecure;   Label = 'PERFIL_SEGURO: caduca 90 días, bloqueo 5 fallos (1h), timeout 60 min [pro]' }
            @{ Key = $script:ProfilePractice; Label = 'PERFIL_PRACTICAS: sin caducidad de clave (cómodo en local/clase)' }
        ) $script:ProfileSecure
        if ($prof.HasEmExpress -and (Read-YesNo '¿Publicar Oracle EM Express en 127.0.0.1:5500?' $false)) {
            $emPort = [string](Get-FreePortFrom 5500)
        }
        $exportCompose = Read-YesNo '¿Exportar también un fichero docker-compose.yml limpio?' $false
    }

    $adminPwd = Read-ValidatedPassword -Description 'administradores (SYS/SYSTEM)' -Username 'SYSTEM'

    $appUser = ''; $appPwd = ''; $userRole = 'desarrollador'; $userQuota = 'UNLIMITED'; $customTs = ''
    if ($script:CliUser -or (Read-YesNo "¿Crear un usuario propio de trabajo en $($prof.DbService)? (recomendado: no usar SYS/SYSTEM)" $true)) {
        $appUser = if ($script:CliUser) { $script:CliUser.ToUpperInvariant() } else {
            while ($true) {
                $uIn = Read-Host 'Nombre del usuario de trabajo [alumno]'
                if ([string]::IsNullOrWhiteSpace($uIn)) { $uIn = 'alumno' }
                $uProb = Get-UserProblem $uIn
                if (-not $uProb) { $uIn.ToUpperInvariant(); break }
                Write-Warn $uProb
            }
        }
        if ($mode -eq 'avanzado') {
            $userRole = if ($script:CliRole) { $script:CliRole } else {
                Read-MenuChoice "Rol para $appUser" @(
                    @{ Key = 'desarrollador'; Label = 'Desarrollador (recomendado: DDL/DML sin DBA)' }
                    @{ Key = 'lectura';       Label = 'Solo conexión / lectura (mínimo privilegio)' }
                    @{ Key = 'dba';           Label = 'DBA (control total; NO recomendado para uso diario)' }
                ) 'desarrollador'
            }
            if ($userRole -eq 'dba') {
                Write-Warn 'AVISO DE SEGURIDAD: el rol DBA otorga control administrativo completo sobre la BD.'
                if (-not (Read-YesNo '¿Confirmas conceder DBA?' $false)) { $userRole = 'desarrollador' }
            }
            $userQuota = if ($script:CliQuota) { $script:CliQuota.ToUpperInvariant() } else { 'UNLIMITED' }
        }
        if (Read-YesNo "¿Usar una contraseña DISTINTA para $appUser? (recomendado por seguridad)" $true) {
            $appPwd = Read-ValidatedPassword -Description "el usuario $appUser" -Username $appUser
        } else {
            Write-Warn "Seguridad: $appUser compartirá la misma contraseña que SYS/SYSTEM."
            $appPwd = $adminPwd
        }
    }

    $restartPol = if (Read-YesNo '¿Arrancar Oracle automáticamente cuando inicie Docker?' $true) { 'unless-stopped' } else { 'no' }
    $extras = @()
    if (Read-YesNo '¿Instalar SQLcl (línea de comandos moderna de Oracle, ~120 MB)?' $false) { $extras += 'sqlcl' }
    if (Read-YesNo '¿Instalar SQL Developer 24.3.1 (entorno gráfico, ~560 MB)?' $false) { $extras += 'sqldeveloper' }
    if (Read-YesNo '¿Instalar DBeaver Community (cliente gráfico ligero via winget)?' $false) { $extras += 'dbeaver' }

    $plan = [PSCustomObject]@{
        ContainerName  = $cname
        VolumeName     = "$cname-datos"
        DataIsBind     = $false
        Image          = $img
        ImageKey       = $imgKey
        DbEdition      = $prof.DbEdition
        HostPort       = $port
        BindAddr       = $bindAddr
        EmPort         = $emPort
        AppUser        = $appUser
        UserRole       = $userRole
        DbProfile      = $dbProf
        UserQuota      = $userQuota
        CustomTs       = $customTs
        Charset        = $charset
        TzName         = $tzName
        MemLimit       = $memLimit
        CpuLimit       = $cpuLimit
        ShmSize        = $shmSize
        PidsLimit      = '2048'
        InitDir        = $initDir
        RestartPolicy  = $restartPol
        InstallStage   = ''
        InstalledAt    = ''
        ExistingAction = $existingAction
        Profile        = $prof
    }

    Write-Host "`nResumen ($mode): $($prof.DbLabel) · contenedor $cname · $($bindAddr):$port · usuario $(if ($appUser) { $appUser } else { 'ninguno' })" -ForegroundColor Cyan
    if (-not (Read-YesNo '¿Iniciar la instalación?' $true)) {
        Write-Warn 'Instalación cancelada.'
        return
    }
    Invoke-InstallExecution -Plan $plan -AdminPwd $adminPwd -AppPwd $appPwd -RegUser $regUser -RegToken $regToken -Extras $extras -ExportCompose:$exportCompose
}

# =============================================================================
#  Comandos de uso diario, DBA, copias de seguridad y auditoria
# =============================================================================
function Ensure-ContainerRunning {
    param([PSCustomObject]$Cfg)
    Ensure-DockerRunning
    $st = Get-ContainerState $Cfg.ContainerName
    if (-not $st) { Stop-Fatal "No existe el contenedor '$($Cfg.ContainerName)'. Ejecuta '$($script:AppCmd) instalar'." }
    if ($st -ne 'running') {
        $sinceIso = (Get-Date).AddSeconds(-5).ToUniversalTime().ToString('o')
        Write-Info "Arrancando '$($Cfg.ContainerName)'..."
        & docker start $Cfg.ContainerName | Out-Null
        if ($LASTEXITCODE -ne 0) { Stop-Fatal 'No se pudo arrancar el contenedor.' }
        Wait-OracleReady -Cfg $Cfg -Mode 'reinicio' -SinceIso $sinceIso
    } else {
        Wait-OracleReady -Cfg $Cfg -Mode 'reinicio'
    }
}

function Invoke-Start {
    $cfg = Require-InstanceConfig
    Ensure-ContainerRunning $cfg
    Write-Host "`n$(Format-ConnectionSummary $cfg)"
}

function Invoke-Stop {
    $cfg = Require-InstanceConfig
    if (-not (Test-DockerReady)) { Write-Ok 'Docker está detenido: Oracle ya está parado.'; return }
    if ((Get-ContainerState $cfg.ContainerName) -eq 'running') {
        Write-Info "Deteniendo '$($cfg.ContainerName)' de forma ordenada..."
        & docker stop -t 120 $cfg.ContainerName | Out-Null
        if ($LASTEXITCODE -ne 0) { Stop-Fatal 'No se pudo detener el contenedor.' }
        Write-Ok 'Oracle detenido correctamente.'
    } else {
        Write-Ok 'Oracle ya estaba detenido.'
    }
    if ($script:StopAll -and $script:IsWindowsHost) {
        Write-Info 'Cerrando Docker Desktop...'
        Get-Process -Name 'Docker Desktop','com.docker.backend' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-Restart {
    $cfg = Require-InstanceConfig
    Ensure-DockerRunning
    if ((Get-ContainerState $cfg.ContainerName) -eq 'running') {
        Write-Info "Deteniendo '$($cfg.ContainerName)'..."
        & docker stop -t 120 $cfg.ContainerName | Out-Null
    }
    $sinceIso = (Get-Date).AddSeconds(-5).ToUniversalTime().ToString('o')
    Write-Info "Arrancando '$($cfg.ContainerName)'..."
    & docker start $cfg.ContainerName | Out-Null
    Wait-OracleReady -Cfg $cfg -Mode 'reinicio' -SinceIso $sinceIso
}

function Invoke-List {
    $active = Get-ActiveInstanceName
    $names  = Get-InstanceNames
    Write-Host "Instancias gestionadas por $($script:AppCmd)" -ForegroundColor White
    if ($names.Count -eq 0) {
        Write-Info "No hay instancias registradas. Instala una con '$($script:AppCmd) instalar' o usa '$($script:AppCmd) laboratorio'."
    } else {
        Write-Host ("  {0,-2} {1,-20} {2,-10} {3,-22} {4,-12} {5}" -f '', 'INSTANCIA', 'VERSION', 'PUERTO', 'ESTADO', 'SERVICIO')
        Write-Host ('  ' + ('-' * 82))
        foreach ($n in $names) {
            $c = Load-InstanceConfig $n
            if (-not $c) { continue }
            $mark  = if ($n -eq $active) { '*' } else { ' ' }
            $st    = if (Test-DockerReady) { $s = Get-ContainerState $c.ContainerName; if ($s) { $s } else { 'no existe' } } else { 'docker off' }
            $badge = if ($c.BindAddr -ne '127.0.0.1') { ' [RED]' } else { '' }
            Write-Host ("  {0,-2} {1,-20} {2,-10} {3,-22} {4,-12} {5}" -f $mark, $c.ContainerName, $c.Profile.DbVersion, "$($c.BindAddr):$($c.HostPort)$badge", $st, $c.Profile.DbService)
        }
        Write-Host "`n* = instancia activa. Cambia con: $($script:AppCmd) usar <nombre> (o -i <nombre>)." -ForegroundColor DarkGray
    }
}

function Invoke-Use {
    param([string]$Wanted = '')
    $names = Get-InstanceNames
    if ($names.Count -eq 0) { Stop-Fatal "No hay instancias registradas. Ejecuta: $($script:AppCmd) instalar" }
    if (-not $Wanted) {
        $items = @($names | ForEach-Object {
            $c = Load-InstanceConfig $_
            @{ Key = $_; Label = "$_ · $($c.Profile.DbLabel) · $($c.BindAddr):$($c.HostPort)" }
        })
        $Wanted = Read-MenuChoice 'Cambiar instancia activa' $items (Get-ActiveInstanceName)
    }
    if (-not (Test-Path (Get-InstanceFilePath $Wanted))) { Stop-Fatal "No existe la instancia '$Wanted'." }
    Set-ActiveInstanceName $Wanted
    Write-Ok "Instancia activa cambiada a '$Wanted'."
}

function Invoke-Status {
    $cfg = Require-InstanceConfig
    Write-Host "$($cfg.Profile.DbLabel) · instancia $($cfg.ContainerName)" -ForegroundColor White
    if (-not (Test-DockerReady)) {
        Write-Host '  Docker:      Docker Desktop (detenido)'
        Write-Info "Arráncalo con: $($script:AppCmd) iniciar"
        return
    }
    Write-Host '  Docker:      En marcha'
    $st = Get-ContainerState $cfg.ContainerName
    if (-not $st) { Write-Warn "No existe el contenedor '$($cfg.ContainerName)'."; return }
    $badge = if ($cfg.BindAddr -eq '127.0.0.1') { '[solo local]' } else { '[EXPUESTO EN RED: TCP sin cifrar]' }
    Write-Host "  Contenedor:  $($cfg.ContainerName) ($st)"
    Write-Host "  Imagen:      $($cfg.Image)"
    Write-Host "  Puerto:      $($cfg.BindAddr):$($cfg.HostPort) $badge"
    Write-Host "  Servicio:    $($cfg.Profile.DbService)"
    Write-Host "  Datos:       $($cfg.VolumeName)"
    if ($st -eq 'running') {
        $stats = (& docker stats --no-stream --format 'CPU {{.CPUPerc}} · RAM {{.MemUsage}} ({{.MemPerc}})' $cfg.ContainerName 2>$null)
        if ($stats) { Write-Host "  Consumo:     $stats" }
        if (Test-OracleDbReady $cfg) {
            $sess = Invoke-ContainerSql -ContainerName $cfg.ContainerName -PdbSid $cfg.Profile.PdbName `
                -SqlText "SET HEADING OFF FEEDBACK OFF PAGESIZE 0`nSELECT COUNT(*) FROM v`$session WHERE type = 'USER';`nEXIT`n"
            $n = ($sess.Output -replace '[^0-9]','')
            if ($n) { Write-Host "  Sesiones:    $n usuario(s) conectado(s)" }
            Write-Ok "Base de datos $($cfg.Profile.DbService) abierta y lista."
        } else {
            Write-Warn 'El contenedor corre pero Oracle aún no está abierto.'
        }
    } else {
        Write-Info "Arráncalo con: $($script:AppCmd) iniciar"
    }
}

function Invoke-Sql {
    param([string]$User = '')
    $cfg = Require-InstanceConfig
    Ensure-ContainerRunning $cfg
    $u = if ($User) { $User } elseif ($cfg.AppUser) { $cfg.AppUser } else { 'SYSTEM' }
    if ($u -cnotmatch '^[A-Za-z][A-Za-z0-9_]{0,127}$') { Stop-Fatal "Usuario no válido: $u" }
    Write-Info "Conectando como $($u.ToUpperInvariant()) a $($cfg.Profile.DbService) (escribe 'exit' para salir)..."
    & docker exec -it $cfg.ContainerName sqlplus -L "$u@//localhost:1521/$($cfg.Profile.DbService)"
}

function Invoke-Sysdba {
    $cfg = Require-InstanceConfig
    Ensure-ContainerRunning $cfg
    Write-Info "Conectando como SYSDBA a $($cfg.ContainerName)..."
    & docker exec -it $cfg.ContainerName sqlplus / as sysdba
}

function Invoke-ExecSql {
    param([string]$FilePath, [string]$UserOrFlag = '')
    $cfg = Require-InstanceConfig
    if (-not $FilePath) { $FilePath = Read-Host 'Ruta del fichero .sql' }
    if (-not (Test-Path $FilePath)) { Stop-Fatal "No existe el fichero: $FilePath" }
    Ensure-ContainerRunning $cfg
    $content = Get-Content -Path $FilePath -Raw -Encoding UTF8
    if ($UserOrFlag -eq '--sysdba' -or $UserOrFlag.ToUpperInvariant() -eq 'SYSDBA') {
        $sql = "WHENEVER SQLERROR CONTINUE`nSET ECHO ON`n$content`nEXIT`n"
        $res = Invoke-ContainerSql -ContainerName $cfg.ContainerName -PdbSid $cfg.Profile.PdbName -SqlText $sql
    } else {
        $u = if ($UserOrFlag) { $UserOrFlag } elseif ($cfg.AppUser) { $cfg.AppUser } else { 'SYSTEM' }
        $pwd = Read-HiddenInput "Contraseña de $($u.ToUpperInvariant())@$($cfg.Profile.DbService)"
        $sql = "CONNECT $u/`"$pwd`"@//localhost:1521/$($cfg.Profile.DbService)`nSET ECHO ON`n$content`nEXIT`n"
        $res = Invoke-ContainerSql -ContainerName $cfg.ContainerName -SqlText $sql -NoLogon
    }
    Write-Host $res.Output
    if ($res.ExitCode -ne 0 -or $res.Output -match 'ORA-|SP2-') {
        Write-Warn 'El script terminó con errores o avisos de Oracle.'
    } else {
        Write-Ok 'Script ejecutado correctamente.'
    }
}

function Invoke-Info {
    $cfg = Require-InstanceConfig
    Write-Host (Format-ConnectionSummary $cfg)
}

function Invoke-Logs {
    $cfg = Require-InstanceConfig
    Ensure-DockerRunning
    Write-Info "Registro de '$($cfg.ContainerName)' (Ctrl+C para salir)..."
    & docker logs -f --tail 100 $cfg.ContainerName
}

function Invoke-Password {
    $cfg = Require-InstanceConfig
    Ensure-ContainerRunning $cfg
    $opts = @(@{ Key = 'admin'; Label = 'Administración (SYS / SYSTEM / PDBADMIN)' })
    if ($cfg.AppUser) { $opts += @{ Key = 'app'; Label = "Tu usuario de trabajo ($($cfg.AppUser))" } }
    $opts += @{ Key = 'otro'; Label = "Otro usuario de $($cfg.Profile.DbService)" }
    $target = Read-MenuChoice 'Cambiar o desbloquear contraseña' $opts (if ($cfg.AppUser) { 'app' } else { 'admin' })
    if ($target -eq 'admin') {
        $pwd = Read-ValidatedPassword -Description 'administradores' -Username 'SYSTEM'
        $r = Invoke-ContainerSql -ContainerName $cfg.ContainerName -SqlText (Build-AdminPasswordSql -Profile $cfg.Profile -Password $pwd)
        if ($r.ExitCode -ne 0 -or $r.Output -match 'ORA-|SP2-') { Stop-Fatal $r.Output }
        Write-Ok 'Contraseña de administración cambiada.'
    } else {
        $u = if ($target -eq 'app') { $cfg.AppUser } else {
            $inp = Read-Host 'Usuario'; $prob = Get-UserProblem $inp
            if ($prob) { Stop-Fatal $prob }; $inp.ToUpperInvariant()
        }
        $pwd = Read-ValidatedPassword -Description "el usuario $u" -Username $u
        $pdbSw = if ($cfg.Profile.PdbName) { "ALTER SESSION SET CONTAINER = $($cfg.Profile.PdbName);`n" } else { '' }
        $sql = "WHENEVER SQLERROR EXIT FAILURE`nSET DEFINE OFF`n${pdbSw}ALTER USER $u IDENTIFIED BY `"$pwd`" ACCOUNT UNLOCK;`nEXIT SUCCESS`n"
        $r = Invoke-ContainerSql -ContainerName $cfg.ContainerName -SqlText $sql
        if ($r.ExitCode -ne 0 -or $r.Output -match 'ORA-|SP2-') { Stop-Fatal $r.Output }
        Write-Ok "Contraseña de $u cambiada y cuenta desbloqueada."
    }
}

function Invoke-CreateUser {
    $cfg = Require-InstanceConfig
    Ensure-ContainerRunning $cfg
    $uIn = Read-Host "Nombre del nuevo usuario en $($cfg.Profile.DbService)"
    $prob = Get-UserProblem $uIn
    if ($prob) { Stop-Fatal $prob }
    $u = $uIn.ToUpperInvariant()
    $role = Read-MenuChoice "Permisos para $u" @(
        @{ Key = 'desarrollador'; Label = 'Desarrollador (recomendado)' }
        @{ Key = 'lectura';       Label = 'Solo conexión / lectura' }
        @{ Key = 'dba';           Label = 'DBA (control total)' }
    ) 'desarrollador'
    if ($role -eq 'dba' -and -not (Read-YesNo 'AVISO DE SEGURIDAD: ¿confirmas rol DBA?' $false)) { $role = 'desarrollador' }
    $prof = Read-MenuChoice 'Perfil de contraseña' @(
        @{ Key = $script:ProfileSecure;   Label = 'PERFIL_SEGURO (90 días, bloqueo 5 fallos)' }
        @{ Key = $script:ProfilePractice; Label = 'PERFIL_PRACTICAS (sin caducidad)' }
    ) $cfg.DbProfile
    $pwd = Read-ValidatedPassword -Description "el usuario $u" -Username $u
    $sql = Build-AppUserSql -Profile $cfg.Profile -User $u -Password $pwd -Role $role -DbProfile $prof
    $r = Invoke-ContainerSql -ContainerName $cfg.ContainerName -SqlText $sql
    if ($r.ExitCode -ne 0 -or $r.Output -match 'ORA-|SP2-') { Stop-Fatal $r.Output }
    Write-Ok "Usuario $u creado en $($cfg.Profile.DbService)."
}

function Invoke-Users {
    param([string]$Sub = 'listar', [string]$Target = '')
    $cfg = Require-InstanceConfig
    Ensure-ContainerRunning $cfg
    switch ($Sub.ToLowerInvariant()) {
        { $_ -in 'listar','list' } {
            $where = if ($cfg.Profile.PdbName) { "WHERE oracle_maintained = 'N'" } else { "WHERE username NOT IN ('SYS','SYSTEM','OUTLN','DBSNMP','XDB','ANONYMOUS','MDSYS','CTXSYS')" }
            $sql = "SET HEADING OFF FEEDBACK OFF PAGESIZE 0 LINESIZE 200 TRIMSPOOL ON`nSELECT username || '|' || account_status || '|' || profile || '|' || default_tablespace || '|' || TO_CHAR(created,'YYYY-MM-DD') FROM dba_users $where ORDER BY username;`nEXIT`n"
            $r = Invoke-ContainerSql -ContainerName $cfg.ContainerName -PdbSid $cfg.Profile.PdbName -SqlText $sql
            Write-Host "Usuarios en $($cfg.Profile.DbService) ($($cfg.ContainerName))" -ForegroundColor White
            Write-Host ("  {0,-20} {1,-22} {2,-18} {3,-14} {4}" -f 'USUARIO','ESTADO','PERFIL','TABLESPACE','CREADO')
            Write-Host ('  ' + ('-' * 84))
            foreach ($line in ($r.Output -split "`r?`n")) {
                if ($line -match '\|') {
                    $p = $line -split '\|'
                    Write-Host ("  {0,-20} {1,-22} {2,-18} {3,-14} {4}" -f $p[0],$p[1],$p[2],$p[3],$p[4])
                }
            }
        }
        { $_ -in 'bloquear','lock','desbloquear','unlock','borrar','drop' } {
            if (-not $Target) { $Target = Read-Host 'Usuario' }
            $prob = Get-UserProblem $Target
            if ($prob) { Stop-Fatal $prob }
            $u = $Target.ToUpperInvariant()
            $stmt = switch ($Sub.ToLowerInvariant()) {
                { $_ -in 'bloquear','lock' }       { "ALTER USER $u ACCOUNT LOCK;" }
                { $_ -in 'desbloquear','unlock' }  { "ALTER USER $u ACCOUNT UNLOCK;" }
                default {
                    $conf = Read-Host "Se borrará $u y TODOS sus objetos (CASCADE). Escribe $u para confirmar"
                    if ($conf.ToUpperInvariant() -ne $u) { Stop-Fatal 'Confirmación incorrecta.' }
                    "DROP USER $u CASCADE;"
                }
            }
            $r = Invoke-ContainerSql -ContainerName $cfg.ContainerName -PdbSid $cfg.Profile.PdbName -SqlText "WHENEVER SQLERROR EXIT FAILURE`n$stmt`nEXIT SUCCESS`n"
            if ($r.ExitCode -ne 0 -or $r.Output -match 'ORA-') { Stop-Fatal $r.Output }
            Write-Ok "Operación '$Sub' completada sobre $u."
        }
        default { Stop-Fatal "Uso: $($script:AppCmd) usuarios [listar | bloquear <u> | desbloquear <u> | borrar <u>]" }
    }
}

function Invoke-Tablespaces {
    param([string]$Sub = 'listar', [string]$Name = '', [string]$SizeMb = '100')
    $cfg = Require-InstanceConfig
    Ensure-ContainerRunning $cfg
    if ($Sub -in 'crear','create') {
        if (-not $Name) { $Name = Read-Host 'Nombre del tablespace (p.ej. TS_PROYECTO)' }
        if (-not (Test-OracleIdent $Name)) { Stop-Fatal "Nombre no válido: $Name" }
        if ($SizeMb -notmatch '^[1-9]\d{1,4}$') { Stop-Fatal "Tamaño inválido (MB): $SizeMb" }
        $ts = $Name.ToUpperInvariant()
        $r = Invoke-ContainerSql -ContainerName $cfg.ContainerName -PdbSid $cfg.Profile.PdbName `
            -SqlText "WHENEVER SQLERROR EXIT FAILURE`nCREATE TABLESPACE $ts DATAFILE SIZE ${SizeMb}M AUTOEXTEND ON NEXT 50M MAXSIZE 2G;`nEXIT SUCCESS`n"
        if ($r.ExitCode -ne 0 -or $r.Output -match 'ORA-') { Stop-Fatal $r.Output }
        Write-Ok "Tablespace $ts creado."
        return
    }
    $sql = @"
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 LINESIZE 200 TRIMSPOOL ON
SELECT t.tablespace_name || '|' || ROUND(NVL(u.used_mb,0),1) || '|' || ROUND(d.alloc_mb,1) || '|' || ROUND(d.max_mb,1) || '|' ||
       ROUND(CASE WHEN d.max_mb > 0 THEN (NVL(u.used_mb,0)/d.max_mb)*100 ELSE 0 END, 1)
FROM dba_tablespaces t
JOIN (SELECT tablespace_name, SUM(bytes)/1048576 alloc_mb, SUM(CASE WHEN autoextensible='YES' AND maxbytes>bytes THEN maxbytes ELSE bytes END)/1048576 max_mb FROM dba_data_files GROUP BY tablespace_name) d ON t.tablespace_name = d.tablespace_name
LEFT JOIN (SELECT tablespace_name, SUM(bytes)/1048576 used_mb FROM dba_segments GROUP BY tablespace_name) u ON t.tablespace_name = u.tablespace_name
ORDER BY t.tablespace_name;
EXIT
"@
    $r = Invoke-ContainerSql -ContainerName $cfg.ContainerName -PdbSid $cfg.Profile.PdbName -SqlText $sql
    Write-Host "Tablespaces en $($cfg.Profile.DbService)" -ForegroundColor White
    Write-Host ("  {0,-20} {1,10} {2,12} {3,12} {4,8}" -f 'TABLESPACE','USADO MB','ASIGNADO MB','MAXIMO MB','% USO')
    Write-Host ('  ' + ('-' * 66))
    foreach ($line in ($r.Output -split "`r?`n")) {
        if ($line -match '\|') {
            $p = $line -split '\|'
            $flag = if ([double]$p[4] -ge 85) { ' [ALTO]' } else { '' }
            Write-Host ("  {0,-20} {1,10} {2,12} {3,12} {4,7}%{5}" -f $p[0],$p[1],$p[2],$p[3],$p[4],$flag)
        }
    }
}

function Invoke-Pdb {
    param([string]$Sub = 'listar', [string]$P1 = '', [string]$P2 = '')
    $cfg = Require-InstanceConfig
    if (-not $cfg.Profile.PdbName) { Stop-Fatal "$($cfg.Profile.DbLabel) no usa PDBs." }
    Ensure-ContainerRunning $cfg
    switch ($Sub.ToLowerInvariant()) {
        { $_ -in 'listar','list' } {
            $r = Invoke-ContainerSql -ContainerName $cfg.ContainerName `
                -SqlText "SET HEADING OFF FEEDBACK OFF PAGESIZE 0`nSELECT name || '|' || open_mode || '|' || ROUND(total_size/1048576,1) FROM v`$pdbs ORDER BY con_id;`nEXIT`n"
            Write-Host "PDBs en $($cfg.ContainerName)" -ForegroundColor White
            foreach ($line in ($r.Output -split "`r?`n")) {
                if ($line -match '\|') {
                    $p = $line -split '\|'
                    Write-Host ("  {0,-22} {1,-14} {2} MB" -f $p[0], $p[1], $p[2])
                }
            }
        }
        { $_ -in 'crear','create' } {
            if (-not $P1) { $P1 = Read-Host 'Nombre de la nueva PDB' }
            if (-not (Test-OracleIdent $P1)) { Stop-Fatal "Nombre de PDB no válido: $P1" }
            $pdb = $P1.ToUpperInvariant()
            $pwd = Read-ValidatedPassword -Description "PDBADMIN de $pdb" -Username 'PDBADMIN'
            $sql = "WHENEVER SQLERROR EXIT FAILURE`nCREATE PLUGGABLE DATABASE $pdb ADMIN USER pdbadmin IDENTIFIED BY `"$pwd`" FILE_NAME_CONVERT=('pdbseed','$($pdb.ToLowerInvariant())');`nALTER PLUGGABLE DATABASE $pdb OPEN;`nALTER PLUGGABLE DATABASE $pdb SAVE STATE;`nEXIT SUCCESS`n"
            $r = Invoke-ContainerSql -ContainerName $cfg.ContainerName -SqlText $sql
            if ($r.ExitCode -ne 0 -or $r.Output -match 'ORA-') { Stop-Fatal $r.Output }
            Write-Ok "PDB $pdb creada y abierta."
        }
        { $_ -in 'abrir','open' } {
            if (-not (Test-OracleIdent $P1)) { Stop-Fatal "Indica el nombre de la PDB." }
            $pdb = $P1.ToUpperInvariant()
            $r = Invoke-ContainerSql -ContainerName $cfg.ContainerName -SqlText "WHENEVER SQLERROR EXIT FAILURE`nALTER PLUGGABLE DATABASE $pdb OPEN;`nALTER PLUGGABLE DATABASE $pdb SAVE STATE;`nEXIT SUCCESS`n"
            if ($r.ExitCode -ne 0 -or $r.Output -match 'ORA-') { Stop-Fatal $r.Output }
            Write-Ok "PDB $pdb abierta."
        }
        { $_ -in 'cerrar','close' } {
            if (-not (Test-OracleIdent $P1)) { Stop-Fatal "Indica el nombre de la PDB." }
            $pdb = $P1.ToUpperInvariant()
            $r = Invoke-ContainerSql -ContainerName $cfg.ContainerName -SqlText "WHENEVER SQLERROR EXIT FAILURE`nALTER PLUGGABLE DATABASE $pdb CLOSE IMMEDIATE;`nEXIT SUCCESS`n"
            if ($r.ExitCode -ne 0 -or $r.Output -match 'ORA-') { Stop-Fatal $r.Output }
            Write-Ok "PDB $pdb cerrada."
        }
        { $_ -in 'borrar','drop' } {
            if (-not (Test-OracleIdent $P1)) { Stop-Fatal "Indica el nombre de la PDB." }
            $pdb = $P1.ToUpperInvariant()
            if ((Read-Host "Se borrará definitivamente la PDB $pdb. Escribe BORRAR") -cne 'BORRAR') { Stop-Fatal 'Cancelado.' }
            $r = Invoke-ContainerSql -ContainerName $cfg.ContainerName -SqlText "WHENEVER SQLERROR EXIT FAILURE`nALTER PLUGGABLE DATABASE $pdb CLOSE IMMEDIATE;`nDROP PLUGGABLE DATABASE $pdb INCLUDING DATAFILES;`nEXIT SUCCESS`n"
            if ($r.ExitCode -ne 0 -or $r.Output -match 'ORA-') { Stop-Fatal $r.Output }
            Write-Ok "PDB $pdb eliminada."
        }
        default { Stop-Fatal "Uso: $($script:AppCmd) pdb [listar | crear <pdb> | abrir <pdb> | cerrar <pdb> | borrar <pdb>]" }
    }
}

function Invoke-Backup {
    param([string]$Type = '', [string]$Scope = '')
    $cfg = Require-InstanceConfig
    Ensure-PrivateDirectory $script:BackupsDir
    if (-not $Type) {
        $Type = Read-MenuChoice "Tipo de copia para $($cfg.ContainerName)" @(
            @{ Key = 'logico';  Label = 'Lógica (Data Pump expdp): esquema o BD completa en caliente' }
            @{ Key = 'volumen'; Label = 'Física (volumen Docker .tar.gz): para Oracle brevemente y guarda todo' }
        ) 'logico'
    }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $outFile = ''
    if ($Type -in 'logico','expdp','esquema') {
        Ensure-ContainerRunning $cfg
        if (-not $Scope) {
            $defS = if ($cfg.AppUser) { $cfg.AppUser } else { 'TODO' }
            $inp = Read-Host "Esquema a exportar (o TODO) [$defS]"
            $Scope = if ([string]::IsNullOrWhiteSpace($inp)) { $defS } else { $inp.Trim() }
        }
        $Scope = $Scope.ToUpperInvariant()
        if ($Scope -notin 'TODO','FULL' -and -not (Test-OracleIdent $Scope)) { Stop-Fatal "Esquema no válido: $Scope" }
        $cdir = "/tmp/orabkp_$PID"
        $dmp  = "bkp_$($cfg.ContainerName)_$($Scope.ToLowerInvariant())_$stamp.dmp"
        $dlog = "bkp_$($cfg.ContainerName)_$($Scope.ToLowerInvariant())_$stamp.log"
        $outFile = Join-Path $script:BackupsDir $dmp
        if ($script:DryRun) { Write-Host "[simulacion] expdp $Scope -> $outFile" -ForegroundColor DarkGray; return }

        & docker exec $cfg.ContainerName mkdir -p $cdir | Out-Null
        $rDir = Invoke-ContainerSql -ContainerName $cfg.ContainerName -PdbSid $cfg.Profile.PdbName `
            -SqlText "WHENEVER SQLERROR EXIT FAILURE`nCREATE OR REPLACE DIRECTORY ORADB_TMP_BKP AS '$cdir';`nEXIT SUCCESS`n"
        if ($rDir.ExitCode -ne 0) { Stop-Fatal $rDir.Output }

        $expArgs = @('exec')
        if ($cfg.Profile.PdbName) { $expArgs += @('-e', "ORACLE_PDB_SID=$($cfg.Profile.PdbName)") }
        $expArgs += @($cfg.ContainerName, 'expdp', "'/ as sysdba'", 'directory=ORADB_TMP_BKP', "dumpfile=$dmp", "logfile=$dlog")
        if ($Scope -in 'TODO','FULL') { $expArgs += 'full=y' } else { $expArgs += "schemas=$Scope" }
        Write-Info "Ejecutando Data Pump expdp ($Scope)..."
        & docker @expArgs
        $rc = $LASTEXITCODE
        & docker cp "$($cfg.ContainerName):$cdir/$dmp" $outFile 2>$null
        & docker cp "$($cfg.ContainerName):$cdir/$dlog" (Join-Path $script:BackupsDir $dlog) 2>$null
        & docker exec $cfg.ContainerName rm -rf $cdir 2>$null
        Invoke-ContainerSql -ContainerName $cfg.ContainerName -PdbSid $cfg.Profile.PdbName -SqlText "DROP DIRECTORY ORADB_TMP_BKP;`nEXIT`n" | Out-Null
        if ($rc -ne 0 -or -not (Test-Path $outFile)) { Stop-Fatal 'Data Pump (expdp) ha fallado.' }
        Protect-PrivateFile $outFile
        Write-Ok "Copia Data Pump creada: $outFile"
    } elseif ($Type -in 'volumen','fisico') {
        if ($cfg.DataIsBind) { Stop-Fatal 'Esta instancia usa carpeta local; copia esa carpeta con Oracle detenido.' }
        Ensure-DockerRunning
        $outFile = Join-Path $script:BackupsDir "vol_$($cfg.ContainerName)_$stamp.tar.gz"
        if ($script:DryRun) { Write-Host "[simulacion] copia de volumen -> $outFile" -ForegroundColor DarkGray; return }
        $wasRunning = ((Get-ContainerState $cfg.ContainerName) -eq 'running')
        if ($wasRunning) {
            Write-Info 'Deteniendo Oracle para copia consistente en frío...'
            & docker stop -t 120 $cfg.ContainerName | Out-Null
        }
        $fname = Split-Path -Leaf $outFile
        & docker run --rm -v "$($cfg.VolumeName):/origen:ro" -v "$($script:BackupsDir):/destino" --entrypoint sh $cfg.Image -c "tar -czf '/destino/$fname' -C /origen ."
        $rc = $LASTEXITCODE
        if ($wasRunning) {
            & docker start $cfg.ContainerName | Out-Null
            Wait-OracleReady -Cfg $cfg -Mode 'reinicio'
        }
        if ($rc -ne 0 -or -not (Test-Path $outFile)) { Stop-Fatal 'Falló la copia del volumen.' }
        Protect-PrivateFile $outFile
        Write-Ok "Copia de volumen creada: $outFile"
    } else {
        Stop-Fatal "Uso: $($script:AppCmd) backup [logico [esquema|TODO] | volumen] [--cifrar]"
    }

    if ($script:EncryptBackup -or (Read-YesNo '¿Cifrar la copia con AES-256 + HMAC-SHA256?' $false)) {
        while ($true) {
            $k1 = Read-HiddenInput 'Clave de cifrado (mínimo 10 caracteres)'
            if ($k1.Length -lt 10) { Write-Warn 'Usa al menos 10 caracteres.'; continue }
            $k2 = Read-HiddenInput 'Repite la clave de cifrado'
            if ($k1 -ceq $k2) { break }
            Write-Warn 'No coinciden.'
        }
        $outFile = Protect-BackupFile -SourcePath $outFile -Passphrase $k1
        Write-Ok "Copia cifrada (AES-256 + HMAC-SHA256): $outFile"
    } else {
        Write-Warn "AVISO DE SEGURIDAD: la copia $(Split-Path -Leaf $outFile) NO está cifrada (ACL restringida a tu usuario). Usa --cifrar para protegerla."
    }

    $hash = (Get-FileHash -Path $outFile -Algorithm SHA256).Hash.ToLowerInvariant()
    $shaFile = "$outFile.sha256"
    Set-Content -Path $shaFile -Value "$hash  $(Split-Path -Leaf $outFile)" -Encoding ASCII
    Protect-PrivateFile $shaFile
    Write-Ok "Integridad SHA-256 guardada en: $shaFile"
}

function Invoke-Restore {
    param([string]$SourcePath = '', [string]$RemapFrom = '', [string]$RemapTo = '')
    $cfg = Require-InstanceConfig
    if (-not $SourcePath) { $SourcePath = Read-Host 'Ruta del archivo (.dmp, .tar.gz o .enc)' }
    if (-not (Test-Path $SourcePath)) { Stop-Fatal "No existe: $SourcePath" }

    $shaFile = "$SourcePath.sha256"
    if (Test-Path $shaFile) {
        $expected = ((Get-Content $shaFile -Raw).Trim() -split '\s+')[0].ToLowerInvariant()
        $actual   = (Get-FileHash -Path $SourcePath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($expected -ne $actual) {
            Stop-Fatal "ALERTA DE INTEGRIDAD: la suma SHA-256 de '$SourcePath' NO coincide. Se aborta."
        }
        Write-Ok 'Integridad SHA-256 verificada.'
    } else {
        Write-Warn 'AVISO DE SEGURIDAD: no existe archivo .sha256; no se puede verificar integridad previa.'
    }

    $work = $SourcePath
    $tmpPlain = ''
    try {
        if ($SourcePath -like '*.enc') {
            $pass = Read-HiddenInput 'Clave de descifrado AES-256'
            $tmpPlain = Join-Path ([System.IO.Path]::GetTempPath()) (Split-Path -Leaf ($SourcePath -replace '\.enc$',''))
            Unprotect-BackupFile -SourcePath $SourcePath -DestPath $tmpPlain -Passphrase $pass
            $work = $tmpPlain
            Write-Ok 'Copia descifrada y autenticada (HMAC válido).'
        }
        if ($work -like '*.dmp') {
            Ensure-ContainerRunning $cfg
            $cdir = "/tmp/orarest_$PID"
            $dmp  = Split-Path -Leaf $work
            & docker exec $cfg.ContainerName mkdir -p $cdir | Out-Null
            & docker cp $work "$($cfg.ContainerName):$cdir/$dmp" | Out-Null
            Invoke-ContainerSql -ContainerName $cfg.ContainerName -PdbSid $cfg.Profile.PdbName `
                -SqlText "WHENEVER SQLERROR EXIT FAILURE`nCREATE OR REPLACE DIRECTORY ORADB_TMP_BKP AS '$cdir';`nEXIT SUCCESS`n" | Out-Null
            $impArgs = @('exec')
            if ($cfg.Profile.PdbName) { $impArgs += @('-e', "ORACLE_PDB_SID=$($cfg.Profile.PdbName)") }
            $impArgs += @($cfg.ContainerName, 'impdp', "'/ as sysdba'", 'directory=ORADB_TMP_BKP', "dumpfile=$dmp", "logfile=imp_$dmp.log", 'table_exists_action=replace')
            if ($RemapFrom -and $RemapTo) {
                $impArgs += "remap_schema=$($RemapFrom.ToUpperInvariant()):$($RemapTo.ToUpperInvariant())"
            }
            & docker @impArgs
            & docker exec $cfg.ContainerName rm -rf $cdir 2>$null
            Invoke-ContainerSql -ContainerName $cfg.ContainerName -PdbSid $cfg.Profile.PdbName -SqlText "DROP DIRECTORY ORADB_TMP_BKP;`nEXIT`n" | Out-Null
            Write-Ok 'Restauración Data Pump completada.'
        } elseif ($work -like '*.tar.gz') {
            if ((Read-Host "Esto reemplazará TODOS los datos del volumen '$($cfg.VolumeName)'. Escribe RESTAURAR") -cne 'RESTAURAR') {
                Stop-Fatal 'Cancelado.'
            }
            Ensure-DockerRunning
            if ((Get-ContainerState $cfg.ContainerName) -eq 'running') { & docker stop -t 120 $cfg.ContainerName | Out-Null }
            $srcDir = Split-Path -Parent (Resolve-Path $work).Path
            $srcFn  = Split-Path -Leaf $work
            & docker run --rm -v "$($cfg.VolumeName):/destino" -v "${srcDir}:/origen:ro" --entrypoint sh $cfg.Image -c "rm -rf /destino/* && tar -xzf '/origen/$srcFn' -C /destino"
            & docker start $cfg.ContainerName | Out-Null
            Wait-OracleReady -Cfg $cfg -Mode 'reinicio'
            Write-Ok 'Volumen restaurado y base abierta.'
        } else {
            Stop-Fatal "Formato no soportado: $work"
        }
    } finally {
        if ($tmpPlain -and (Test-Path $tmpPlain)) { Remove-Item -Path $tmpPlain -Force -ErrorAction SilentlyContinue }
    }
}

function Invoke-Compose {
    param([string]$OutputPath = '', [PSCustomObject]$Cfg = $null)
    if (-not $Cfg) { $Cfg = Require-InstanceConfig }
    if (-not $OutputPath) { $OutputPath = Join-Path (Get-Location).Path "docker-compose-$($Cfg.ContainerName).yml" }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine("# Generado por $($script:AppCmd) v$($script:AppVersion) ($($Cfg.ContainerName))")
    [void]$sb.AppendLine('# Seguridad: no escribas contraseñas reales en este fichero.')
    [void]$sb.AppendLine('services:')
    [void]$sb.AppendLine('  oracle:')
    [void]$sb.AppendLine("    image: $($Cfg.Image)")
    [void]$sb.AppendLine("    container_name: $($Cfg.ContainerName)")
    [void]$sb.AppendLine("    restart: $($Cfg.RestartPolicy)")
    [void]$sb.AppendLine('    ports:')
    [void]$sb.AppendLine("      - `"$($Cfg.BindAddr):$($Cfg.HostPort):1521`"")
    if ($Cfg.EmPort) { [void]$sb.AppendLine("      - `"127.0.0.1:$($Cfg.EmPort):5500`"") }
    [void]$sb.AppendLine("    shm_size: `"$($Cfg.ShmSize)`"")
    [void]$sb.AppendLine("    pids_limit: $($Cfg.PidsLimit)")
    if ($Cfg.MemLimit -or $Cfg.CpuLimit) {
        [void]$sb.AppendLine('    deploy:')
        [void]$sb.AppendLine('      resources:')
        [void]$sb.AppendLine('        limits:')
        if ($Cfg.CpuLimit) { [void]$sb.AppendLine("          cpus: `"$($Cfg.CpuLimit)`"") }
        if ($Cfg.MemLimit) { [void]$sb.AppendLine("          memory: $($Cfg.MemLimit)") }
    }
    [void]$sb.AppendLine('    logging:')
    [void]$sb.AppendLine('      driver: "json-file"')
    [void]$sb.AppendLine('      options:')
    [void]$sb.AppendLine('        max-size: "20m"')
    [void]$sb.AppendLine('        max-file: "3"')
    [void]$sb.AppendLine('    environment:')
    if ($Cfg.Profile.PwdStyle -eq 'gvenzl') {
        [void]$sb.AppendLine('      ORACLE_RANDOM_PASSWORD: "yes"')
    } else {
        [void]$sb.AppendLine("      ORACLE_CHARACTERSET: `"$($Cfg.Charset)`"")
        if ($Cfg.Profile.DbFamily -eq 'ee') {
            [void]$sb.AppendLine("      ORACLE_SID: `"$($Cfg.Profile.CdbName)`"")
            [void]$sb.AppendLine("      ORACLE_PDB: `"$($Cfg.Profile.PdbName)`"")
            [void]$sb.AppendLine("      ORACLE_EDITION: `"$($Cfg.DbEdition)`"")
        }
    }
    if ($Cfg.TzName) { [void]$sb.AppendLine("      TZ: `"$($Cfg.TzName)`"") }
    [void]$sb.AppendLine('    volumes:')
    [void]$sb.AppendLine("      - $($Cfg.VolumeName):$($Cfg.Profile.DataPath)")
    if ($Cfg.InitDir) { [void]$sb.AppendLine("      - $($Cfg.InitDir):$($Cfg.Profile.InitDest):ro") }
    if (-not $Cfg.DataIsBind) {
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine('volumes:')
        [void]$sb.AppendLine("  $($Cfg.VolumeName):")
        [void]$sb.AppendLine('    external: true')
    }
    if ($script:DryRun) { Write-Host "[simulacion] generar $OutputPath" -ForegroundColor DarkGray; return }
    Set-Content -Path $OutputPath -Value $sb.ToString() -Encoding UTF8
    Protect-PrivateFile $OutputPath
    Write-Ok "Docker Compose exportado en: $OutputPath"
}

function Invoke-SecurityAudit {
    $okN = 0; $warnN = 0; $riskN = 0
    function sOk($m)   { $script:okN++;   Write-Host "  [OK]     $m" -ForegroundColor Green }
    function sWarn($m) { $script:warnN++; Write-Host "  [AVISO]  $m" -ForegroundColor Yellow }
    function sRisk($m) { $script:riskN++; Write-Host "  [RIESGO] $m" -ForegroundColor Red }
    $script:okN = 0; $script:warnN = 0; $script:riskN = 0

    Write-Host "Auditoría de seguridad · $($script:AppCmd) v$($script:AppVersion)" -ForegroundColor White
    $cfg = Load-InstanceConfig

    Write-Host "`n1. Permisos NTFS locales y copias de seguridad" -ForegroundColor White
    foreach ($d in @($script:ConfigDir, $script:InstancesDir, $script:RemotesDir, $script:BackupsDir, $script:LogsDir)) {
        if (-not (Test-Path $d)) { continue }
        if (Test-PrivateAcl $d) { sOk "ACL restringida al usuario en $d" }
        else { sRisk "ACL demasiado amplia en $d (otros usuarios podrían leerlo)." }
    }
    if (Test-Path $script:BackupsDir) {
        $unenc = @(Get-ChildItem -Path $script:BackupsDir -File | Where-Object { $_.Extension -in '.dmp','.gz' })
        if ($unenc.Count -gt 0) { sWarn "$($unenc.Count) copia(s) de seguridad sin cifrar en $($script:BackupsDir) (usa --cifrar)." }
        else { sOk 'Sin copias de seguridad sin cifrar expuestas.' }
    }

    if ($cfg) {
        Write-Host "`n2. Red y Firewall de Windows" -ForegroundColor White
        if ($cfg.BindAddr -eq '127.0.0.1') {
            sOk "Oracle escucha solo en 127.0.0.1:$($cfg.HostPort) (no accesible desde red)."
        } elseif ($cfg.BindAddr -eq '0.0.0.0') {
            sRisk "Oracle escucha en 0.0.0.0:$($cfg.HostPort): el tráfico TCP 1521 viaja SIN CIFRAR."
        } else {
            sWarn "Oracle escucha en $($cfg.BindAddr):$($cfg.HostPort) (TCP sin cifrar; asegúrate de usar VPN o red aislada)."
        }
        if ($script:IsWindowsHost -and (Get-Command Get-NetFirewallProfile -ErrorAction SilentlyContinue)) {
            try {
                $disabled = @(Get-NetFirewallProfile -ErrorAction Stop | Where-Object { -not $_.Enabled })
                if ($disabled.Count -gt 0 -and $cfg.BindAddr -ne '127.0.0.1') {
                    sRisk "Firewall de Windows desactivado en perfil(es): $(($disabled.Name) -join ', ') con puerto expuesto."
                } elseif ($disabled.Count -eq 0) {
                    sOk 'Firewall de Windows activo en todos los perfiles.'
                }
            } catch { }
        }

        Write-Host "`n3. Contenedor Docker y fugas de credenciales" -ForegroundColor White
        if (Test-DockerReady -and (Get-ContainerState $cfg.ContainerName)) {
            $envDump = (& docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' $cfg.ContainerName 2>$null) | Out-String
            if ($envDump -match '(?m)^(ORACLE_PWD|ORACLE_PASSWORD|APP_USER_PASSWORD)=') {
                sRisk "El contenedor expone contraseñas en variables de entorno (.Config.Env)."
            } else {
                sOk "Sin contraseñas en variables de entorno ('docker inspect' limpio)."
            }
            $priv = (& docker inspect -f '{{.HostConfig.Privileged}}' $cfg.ContainerName 2>$null)
            if ($priv -eq 'true') { sRisk 'Contenedor en modo --privileged.' } else { sOk 'Contenedor sin modo --privileged.' }
            $mem = [int64](& docker inspect -f '{{.HostConfig.Memory}}' $cfg.ContainerName 2>$null)
            if ($mem -gt 0) { sOk "Límite de memoria activo ($([math]::Round($mem/1GB,1)) GB)." } else { sWarn 'Sin límite de RAM (--memory).' }
            $logMax = (& docker inspect -f '{{index .HostConfig.LogConfig.Config "max-size"}}' $cfg.ContainerName 2>$null)
            if ($logMax) { sOk "Rotación de logs activa (max-size=$logMax)." } else { sWarn 'Sin rotación de logs en Docker.' }

            Write-Host "`n4. Seguridad interna de Oracle Database" -ForegroundColor White
            if ((Get-ContainerState $cfg.ContainerName) -eq 'running' -and (Test-OracleDbReady $cfg)) {
                $defp = Invoke-ContainerSql -ContainerName $cfg.ContainerName -PdbSid $cfg.Profile.PdbName `
                    -SqlText "SET HEADING OFF FEEDBACK OFF PAGESIZE 0`nSELECT COUNT(*) FROM dba_users_with_defpwd;`nEXIT`n"
                $cnt = ($defp.Output -replace '[^0-9]','')
                if ($cnt -eq '0') { sOk 'Ninguna cuenta usa contraseñas por defecto conocidas.' }
                elseif ($cnt) { sRisk "$cnt cuenta(s) con contraseña por defecto en DBA_USERS_WITH_DEFPWD." }

                $params = Invoke-ContainerSql -ContainerName $cfg.ContainerName -PdbSid $cfg.Profile.PdbName `
                    -SqlText "SET HEADING OFF FEEDBACK OFF PAGESIZE 0`nSELECT name || '=' || value FROM v`$parameter WHERE name IN ('audit_trail','remote_os_authent','os_roles');`nEXIT`n"
                if ($params.Output -match 'audit_trail=NONE') { sWarn 'AUDIT_TRAIL=NONE (auditoría clásica desactivada).' } else { sOk 'Auditoría interna activa.' }
                if ($params.Output -match 'remote_os_authent=TRUE') { sRisk 'REMOTE_OS_AUTHENT=TRUE activo.' }
                if ($params.Output -match 'os_roles=TRUE') { sRisk 'OS_ROLES=TRUE activo.' } else { sOk 'OS_ROLES=FALSE.' }
            } else {
                sWarn 'Contenedor detenido: arráncalo para auditar parámetros internos de Oracle.'
            }
        } else {
            sWarn 'Docker detenido o contenedor no encontrado.'
        }
    }

    Write-Host "`nResumen de seguridad: $($script:okN) OK · $($script:warnN) aviso(s) · $($script:riskN) riesgo(s)" -ForegroundColor White
    return $script:riskN
}

# =============================================================================
#  Herramientas sin Docker / pocos recursos (funcionan en cualquier Windows)
# =============================================================================
function Find-OracleLabScript {
    $candidates = New-Object System.Collections.Generic.List[string]
    if ($script:ScriptDir) {
        $candidates.Add((Join-Path (Join-Path $script:ScriptDir 'lib') 'oracle_lab.py'))
        $parent = Split-Path -Parent $script:ScriptDir
        if (-not [string]::IsNullOrEmpty($parent)) {
            $candidates.Add((Join-Path (Join-Path $parent 'lib') 'oracle_lab.py'))
        }
    }
    if ($script:LibDir) {
        $candidates.Add((Join-Path $script:LibDir 'oracle_lab.py'))
    }
    foreach ($p in $candidates) {
        if ($p -and (Test-Path $p)) { return $p }
    }
    return ''
}

function Find-PythonCommand {
    foreach ($cmd in @('python','python3','py')) {
        $found = Get-Command $cmd -ErrorAction SilentlyContinue
        if (-not $found) { continue }
        # En Windows 10/11 el stub de Microsoft Store en WindowsApps no es Python real
        if ($found.Source -like '*\Microsoft\WindowsApps\*') { continue }
        return $found.Source
    }
    return ''
}

function Invoke-Lab {
    param([string[]]$ExtraArgs = @())
    $py  = Find-PythonCommand
    $lab = Find-OracleLabScript
    if ($py -and $lab) {
        & $py $lab @ExtraArgs
        return
    }
    Write-Warn 'Para ejecutar el laboratorio SQL local en consola hace falta Python 3 (y lib\oracle_lab.py).'
    Write-Host ''
    Write-Host 'Opciones inmediatas sin Docker:' -ForegroundColor White
    Write-Host '  1) Instalar Python ligero (25 MB) con winget:  winget install Python.Python.3.12'
    Write-Host '  2) Practicar Oracle 23ai/26ai real en el navegador (0 MB): https://livesql.oracle.com'
    Write-Host "  3) Usar las herramientas offline integradas: $($script:AppCmd) chuleta | error | validar-sql | plantillas"
    if ($script:IsWindowsHost -and (Read-YesNo '¿Abrir Oracle Live SQL en tu navegador ahora?' $false)) {
        Start-Process 'https://livesql.oracle.com'
    }
}

function Invoke-LintSql {
    param([string]$FilePath = '', [switch]$Strict)
    if (-not $FilePath) { $FilePath = Read-Host 'Ruta del fichero .sql a analizar' }
    if (-not (Test-Path $FilePath)) { Stop-Fatal "No existe el fichero: $FilePath" }
    $py  = Find-PythonCommand
    $lab = Find-OracleLabScript
    if ($py -and $lab) {
        $largs = @($lab, '--validar', $FilePath)
        if ($Strict) { $largs += '--estricto' }
        & $py @largs | Out-Host
        return [int]$LASTEXITCODE
    }
    # Analizador nativo en PowerShell (0 dependencias)
    $lines = Get-Content -Path $FilePath -Encoding UTF8
    $errs = 0; $secs = 0; $warns = 0
    $paren = 0; $inBlk = $false
    Write-Host "Análisis estático (PowerShell): $FilePath" -ForegroundColor White
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $ln = $i + 1
        $txt = $lines[$i]
        if ($inBlk) {
            if ($txt -match '\*/') { $inBlk = $false }
            continue
        }
        $clean = $txt -replace '--.*$',''
        if ($clean -match '/\*' -and $clean -notmatch '\*/') { $inBlk = $true; continue }
        $clean = $clean -replace '/\*.*?\*/',''
        $clean = $clean -replace "'([^']|'')*'", "''"
        foreach ($ch in $clean.ToCharArray()) {
            if ($ch -eq '(') { $paren++ }
            elseif ($ch -eq ')') { $paren--; if ($paren -lt 0) { Write-Host "  [ERROR] línea ${ln}: Paréntesis ')' sin apertura." -ForegroundColor Red; $errs++; $paren = 0 } }
        }
        if ($clean -match '(?i)(=|!=|<>)\s*NULL\b') { Write-Host "  [AVISO] línea ${ln}: Usa 'IS NULL' o 'IS NOT NULL' en lugar de '= NULL'." -ForegroundColor Cyan; $warns++ }
        if ($clean -match '(?i)\bVARCHAR\s*\(')     { Write-Host "  [AVISO] línea ${ln}: En Oracle conviene usar VARCHAR2(...)." -ForegroundColor Cyan; $warns++ }
        if ($clean -match '(?i)\bIDENTIFIED\s+BY\s+(?!&|:\w)\S+') { Write-Host "  [SEGURIDAD] línea ${ln}: Contraseña literal en IDENTIFIED BY." -ForegroundColor Yellow; $secs++ }
        if ($clean -match '(?i)\bCONNECT\s+[A-Za-z0-9_]+\s*/\s*[^\s@]+') { Write-Host "  [SEGURIDAD] línea ${ln}: Credenciales en texto claro en CONNECT." -ForegroundColor Yellow; $secs++ }
        if ($clean -match '(?i)\bGRANT\s+(DBA|ALL\s+PRIVILEGES|SYSDBA)\b') { Write-Host "  [SEGURIDAD] línea ${ln}: Concesión de privilegios excesivos (DBA/ALL)." -ForegroundColor Yellow; $secs++ }
        if ($clean -match '(?i)\bGRANT\b.*\bTO\s+PUBLIC\b') { Write-Host "  [SEGURIDAD] línea ${ln}: Permiso concedido a PUBLIC." -ForegroundColor Yellow; $secs++ }
        if ($clean -match '(?i)^\s*DELETE\s+FROM\b[^;]+;\s*$' -and $clean -notmatch '(?i)\bWHERE\b') { Write-Host "  [SEGURIDAD] línea ${ln}: DELETE sin cláusula WHERE." -ForegroundColor Yellow; $secs++ }
        if ($clean -match '(?i)^\s*UPDATE\s+\S+\s+SET\b[^;]+;\s*$' -and $clean -notmatch '(?i)\bWHERE\b') { Write-Host "  [SEGURIDAD] línea ${ln}: UPDATE sin cláusula WHERE." -ForegroundColor Yellow; $secs++ }
    }
    if ($paren -gt 0) { Write-Host "  [ERROR] Hay $paren paréntesis '(' sin cerrar." -ForegroundColor Red; $errs++ }
    if ($inBlk)       { Write-Host '  [ERROR] Comentario de bloque /* sin cerrar.' -ForegroundColor Red; $errs++ }
    if ($errs -eq 0 -and $secs -eq 0 -and $warns -eq 0) {
        Write-Host '  [OK] Sin errores de sintaxis ni alertas de seguridad.' -ForegroundColor Green
        return 0
    }
    Write-Host "`nResumen: $errs error(es), $secs aviso(s) de seguridad, $warns advertencia(s)."
    if ($errs -gt 0) { return 1 }
    if ($Strict -and $secs -gt 0) { return 2 }
    return 0
}

function Invoke-Remote {
    param([string]$Sub = 'listar', [string]$Name = '')
    Ensure-PrivateDirectory $script:RemotesDir
    switch ($Sub.ToLowerInvariant()) {
        { $_ -in 'listar','list' } {
            Write-Host 'Conexiones remotas guardadas (sin contraseñas)' -ForegroundColor White
            $files = @(Get-ChildItem -Path $script:RemotesDir -Filter '*.json' -File -ErrorAction SilentlyContinue)
            if ($files.Count -eq 0) {
                Write-Info "No hay perfiles remotos. Añade uno con: $($script:AppCmd) remoto agregar"
                return
            }
            Write-Host ("  {0,-16} {1,-26} {2,-14} {3,-14} {4}" -f 'PERFIL','DESTINO','SERVICIO','USUARIO','SEGURIDAD')
            Write-Host ('  ' + ('-' * 86))
            foreach ($f in $files) {
                $r = Get-Content -Path $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                $dest = if ($r.Wallet) { 'Autonomous/TNS' } else { "$($r.Host):$($r.Port)" }
                $sec  = if ($r.Wallet) { '[Wallet mTLS]' } elseif ($r.Host -in '127.0.0.1','localhost') { '[Local/Túnel]' } else { '[TCP sin cifrar]' }
                Write-Host ("  {0,-16} {1,-26} {2,-14} {3,-14} {4}" -f $f.BaseName, $dest, $r.Service, $r.User, $sec)
            }
        }
        { $_ -in 'agregar','add' } {
            $nm = Read-Host 'Nombre corto del perfil (p.ej. clase, nube-oci)'
            if (-not (Test-ContainerName $nm)) { Stop-Fatal 'Nombre de perfil no válido.' }
            $rtype = Read-MenuChoice 'Tipo de conexión remota' @(
                @{ Key = 'tcp';    Label = 'Servidor Oracle estándar (host, puerto, servicio o túnel SSH)' }
                @{ Key = 'wallet'; Label = 'Oracle Cloud Autonomous Database (Wallet mTLS .zip o carpeta)' }
            ) 'tcp'
            $rhost = ''; $rport = 1521; $rsvc = ''; $rwal = ''
            if ($rtype -eq 'wallet') {
                $rwal = Read-Host 'Ruta del .zip o carpeta del Wallet'
                if (-not (Test-Path $rwal)) { Stop-Fatal "No existe: $rwal" }
                if ($rwal -like '*.zip') {
                    $wdest = Join-Path $script:WalletsDir $nm
                    Ensure-PrivateDirectory $script:WalletsDir
                    Ensure-PrivateDirectory $wdest
                    Expand-Archive -Path $rwal -DestinationPath $wdest -Force
                    Get-ChildItem -Path $wdest -File | ForEach-Object { Protect-PrivateFile $_.FullName }
                    $rwal = $wdest
                    Write-Ok "Wallet descomprimido con permisos NTFS estrictos en $wdest"
                }
                $rsvc = Read-Host 'Alias de servicio en tnsnames.ora'
            } else {
                $rhost = Read-Host 'Host o IP [127.0.0.1]'; if (-not $rhost) { $rhost = '127.0.0.1' }
                $pIn   = Read-Host 'Puerto [1521]'; if ($pIn -match '^\d+$') { $rport = [int]$pIn }
                $rsvc  = Read-Host 'Servicio [FREEPDB1]'; if (-not $rsvc) { $rsvc = 'FREEPDB1' }
                if ($rhost -notin '127.0.0.1','localhost') {
                    Write-Warn "AVISO DE SEGURIDAD: $rhost`:$rport usará TCP sin cifrar salvo TCPS/VPN/túnel SSH."
                }
            }
            $rusr = Read-Host 'Usuario [ADMIN]'; if (-not $rusr) { $rusr = 'ADMIN' }
            $obj = [PSCustomObject]@{ Host = $rhost; Port = $rport; Service = $rsvc; User = $rusr.ToUpperInvariant(); Wallet = $rwal }
            $dst = Join-Path $script:RemotesDir "$nm.json"
            $obj | ConvertTo-Json | Set-Content -Path $dst -Encoding UTF8
            Protect-PrivateFile $dst
            Write-Ok "Perfil remoto '$nm' guardado (sin contraseña)."
        }
        { $_ -in 'probar','test' } {
            if (-not $Name) { Stop-Fatal "Uso: $($script:AppCmd) remoto probar <perfil>" }
            $p = Join-Path $script:RemotesDir "$Name.json"
            if (-not (Test-Path $p)) { Stop-Fatal "No existe el perfil '$Name'." }
            $r = Get-Content -Path $p -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($r.Wallet) {
                $ok = (Test-Path (Join-Path $r.Wallet 'tnsnames.ora')) -and (Test-Path (Join-Path $r.Wallet 'cwallet.sso'))
                if ($ok) { Write-Ok "Wallet íntegro en $($r.Wallet)." } else { Write-Warn "Revisa los ficheros del Wallet en $($r.Wallet)." }
                return
            }
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            $tcp = New-Object System.Net.Sockets.TcpClient
            try {
                $ar = $tcp.BeginConnect($r.Host, [int]$r.Port, $null, $null)
                if (-not $ar.AsyncWaitHandle.WaitOne(5000, $false)) { throw 'Tiempo de espera agotado' }
                $tcp.EndConnect($ar)
                $sw.Stop()
                Write-Ok "Puerto $($r.Host):$($r.Port) alcanzable ($($sw.ElapsedMilliseconds) ms)."
            } catch {
                Write-Err "No se pudo conectar a $($r.Host):$($r.Port): $_"
            } finally { $tcp.Dispose() }
        }
        { $_ -in 'conectar','connect' } {
            if (-not $Name) { Stop-Fatal "Uso: $($script:AppCmd) remoto conectar <perfil>" }
            $p = Join-Path $script:RemotesDir "$Name.json"
            if (-not (Test-Path $p)) { Stop-Fatal "No existe el perfil '$Name'." }
            $r = Get-Content -Path $p -Raw -Encoding UTF8 | ConvertFrom-Json
            $dsn = if ($r.Wallet) { $env:TNS_ADMIN = $r.Wallet; "$($r.User)@$($r.Service)" } else { "$($r.User)@//$($r.Host):$($r.Port)/$($r.Service)" }
            $sqlCmd = Join-Path $script:BinDir 'sql.cmd'
            if (Test-Path $sqlCmd) { & $sqlCmd $dsn }
            elseif (Get-Command sql -ErrorAction SilentlyContinue) { & sql $dsn }
            elseif (Get-Command sqlplus -ErrorAction SilentlyContinue) { & sqlplus $dsn }
            else {
                Write-Warn 'No tienes SQLcl ni SQL*Plus instalado.'
                Write-Host "  Easy Connect / TNS : $dsn"
                if ($r.Wallet) { Write-Host "  TNS_ADMIN          : $($r.Wallet)" }
                else { Write-Host "  JDBC               : jdbc:oracle:thin:@//$($r.Host):$($r.Port)/$($r.Service)" }
            }
        }
        { $_ -in 'borrar','rm','delete' } {
            if (-not $Name) { Stop-Fatal "Uso: $($script:AppCmd) remoto borrar <perfil>" }
            $p = Join-Path $script:RemotesDir "$Name.json"
            if (-not (Test-Path $p)) { Stop-Fatal "No existe el perfil '$Name'." }
            Remove-Item -Path $p -Force
            Write-Ok "Perfil remoto '$Name' eliminado."
        }
        default { Stop-Fatal "Uso: $($script:AppCmd) remoto [listar | agregar | probar <p> | conectar <p> | borrar <p>]" }
    }
}

function Invoke-Tunnel {
    param([string]$Target = '', [string]$LocalPort = '1521', [string]$RemotePort = '1521')
    if (-not (Get-Command ssh -ErrorAction SilentlyContinue)) { Stop-Fatal 'No se encontró ssh.exe (actívalo en Características opcionales de Windows: Cliente OpenSSH).' }
    if (-not $Target) {
        $Target     = Read-Host 'Destino SSH (usuario@servidor)'
        $lpIn       = Read-Host "Puerto local [$LocalPort]"; if ($lpIn) { $LocalPort = $lpIn }
        $rpIn       = Read-Host "Puerto Oracle remoto [$RemotePort]"; if ($rpIn) { $RemotePort = $rpIn }
    }
    Write-Info "Abriendo túnel SSH cifrado: localhost:$LocalPort -> $Target (127.0.0.1:$RemotePort) [Ctrl+C para cerrar]"
    if ($script:DryRun) { Write-Host "[simulacion] ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:${LocalPort}:127.0.0.1:${RemotePort} $Target" -ForegroundColor DarkGray; return }
    & ssh -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=60 -L "127.0.0.1:${LocalPort}:127.0.0.1:${RemotePort}" $Target
}

function Invoke-Cloud {
    Write-Host @"
Usar y aprender Oracle con pocos recursos (sin instalar Docker)

1. Laboratorio SQL local incluido (0 Docker, <15 MB RAM, sin Internet)
   $($script:AppCmd) laboratorio
   $($script:AppCmd) ejercicios
   Esquemas SCOTT (EMP/DEPT), HR y TIENDA + 20 ejercicios autocorregidos.

2. Oracle Live SQL en el navegador (Oracle 23ai/26ai real, 0 MB local)
   https://livesql.oracle.com

3. Oracle Cloud Free Tier - Autonomous Database (2 BD de 20 GB Always Free)
   https://www.oracle.com/cloud/free/
   Registra tu Wallet (.zip) con permisos NTFS estrictos:
   $($script:AppCmd) remoto agregar

4. Túnel SSH hacia un servidor o PC potente de clase/empresa
   $($script:AppCmd) tunel usuario@ip-servidor 1521 1521

5. Modo bajo consumo en Docker (si tienes 2-4 GB RAM y 3-6 GB libres)
   $($script:AppCmd) --modo bajo-consumo instalar

6. Utilidades offline integradas (0 MB extra, sin Python ni Docker)
   $($script:AppCmd) chuleta [tema]  |  error 12514  |  validar-sql fichero.sql  |  plantillas scott
"@
}

function Invoke-Cheatsheet {
    param([string]$Topic = 'indice')
    switch ($Topic.ToLowerInvariant()) {
        { $_ -in 'basico','select' } {
            Write-Host "SELECT ename, sal, sal*12 AS anual FROM emp WHERE deptno IN (10,20) AND comm IS NULL ORDER BY sal DESC FETCH FIRST 5 ROWS ONLY;`nSELECT SYSDATE, USER FROM dual;"
        }
        { $_ -in 'funciones','func' } {
            Write-Host "NVL(comm,0) | NVL2(comm,'Sí','No') | COALESCE(a,b,0) | DECODE(deptno,10,'Contab','Otro')`nTO_CHAR(hiredate,'DD/MM/YYYY') | TO_DATE('25/12/2026','DD/MM/YYYY') | TRUNC(SYSDATE,'MM') | ADD_MONTHS(SYSDATE,3)`nSUBSTR('ORACLE',2,3) | INSTR('BANANA','A',1,2) | INITCAP(s) | LPAD(s,4,'0')"
        }
        { $_ -in 'joins','join' } {
            Write-Host "SELECT e.ename, d.dname FROM emp e INNER JOIN dept d ON e.deptno = d.deptno;`nSELECT d.dname, COUNT(e.empno) FROM dept d LEFT JOIN emp e ON d.deptno = e.deptno GROUP BY d.dname;`nSELECT e.ename, j.ename AS jefe FROM emp e LEFT JOIN emp j ON e.mgr = j.empno;"
        }
        'ddl' {
            Write-Host "CREATE TABLE clientes (id NUMBER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, nombre VARCHAR2(100) NOT NULL, alta DATE DEFAULT SYSDATE);`nALTER TABLE clientes ADD (email VARCHAR2(120) UNIQUE);`nCREATE INDEX idx_cli_nom ON clientes(nombre);"
        }
        'dml' {
            Write-Host "INSERT INTO dept VALUES (50,'IT','MADRID');`nUPDATE emp SET sal = sal * 1.05 WHERE deptno = 20;`nDELETE FROM emp WHERE empno = 7900;`nSAVEPOINT sp1; ROLLBACK TO sp1; COMMIT;"
        }
        { $_ -in 'plsql','pl/sql' } {
            Write-Host "SET SERVEROUTPUT ON;`nDECLARE v_nom emp.ename%TYPE; BEGIN SELECT ename INTO v_nom FROM emp WHERE empno=7839; DBMS_OUTPUT.PUT_LINE(v_nom); EXCEPTION WHEN NO_DATA_FOUND THEN DBMS_OUTPUT.PUT_LINE('No existe'); END;`n/"
        }
        'dba' {
            Write-Host "SHOW CON_NAME; SHOW PDBS; ALTER SESSION SET CONTAINER = FREEPDB1;`nCREATE PROFILE perfil_seguro LIMIT FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LIFE_TIME 90;`nCREATE USER app1 IDENTIFIED BY `"Clave#9`" DEFAULT TABLESPACE users QUOTA 1G ON users PROFILE perfil_seguro;`nGRANT CREATE SESSION, DB_DEVELOPER_ROLE TO app1;"
        }
        { $_ -in 'errores','ora' } {
            Write-Host "ORA-00001 clave duplicada | ORA-00904 columna inválida | ORA-00942 tabla no existe | ORA-01017 clave incorrecta`nORA-01031 sin privilegios | ORA-01950 sin cuota tablespace | ORA-02291/02292 FK violada | ORA-12514 servicio no registrado`nORA-12541 sin listener | ORA-28000 cuenta bloqueada | ORA-65096 creando usuario en CDB (cambia a PDB).`nDetalle: $($script:AppCmd) error <numero>"
        }
        default {
            Write-Host "Chuleta offline de Oracle - Uso: $($script:AppCmd) chuleta <tema>`nTemas: basico | funciones | joins | ddl | dml | plsql | dba | errores"
        }
    }
}

function Invoke-OraError {
    param([string]$Raw = '')
    if (-not $Raw) { Invoke-Cheatsheet 'errores'; return }
    $num = ($Raw -replace '[^0-9]','')
    if (-not $num) { Stop-Fatal "Ejemplo: $($script:AppCmd) error 12514" }
    $code = ([int]$num).ToString('00000')
    $map = @{
        '00001' = 'ORA-00001: Violación de PRIMARY KEY o UNIQUE. El valor ya existe.'
        '00845' = 'ORA-00845: MEMORY_TARGET no soportado. Arranca el contenedor con --shm-size=1g.'
        '00904' = 'ORA-00904: Identificador/columna no válido. Revisa nombres con DESC <tabla>.'
        '00933' = 'ORA-00933: Orden SQL mal terminada (en Oracle no se usa AS en alias de tabla).'
        '00942' = 'ORA-00942: Tabla o vista no existe (o estás en la CDB en lugar de la PDB).'
        '01017' = "ORA-01017: Usuario o contraseña incorrectos (distingue mayúsculas). Usa '$($script:AppCmd) password'."
        '01031' = 'ORA-01031: Privilegios insuficientes para esa operación.'
        '01400' = 'ORA-01400: Intento de insertar NULL en columna NOT NULL.'
        '01422' = 'ORA-01422: SELECT INTO devolvió más de una fila (usa filtro por PK o cursor).'
        '01722' = 'ORA-01722: Número no válido (revisa texto no numérico o separador decimal).'
        '01843' = "ORA-01843: Mes no válido. Usa siempre TO_DATE('25/12/2026','DD/MM/YYYY')."
        '01950' = 'ORA-01950: Sin cuota en tablespace USERS (ALTER USER u QUOTA UNLIMITED ON USERS).'
        '02291' = 'ORA-02291: Clave foránea violada: falta el registro padre.'
        '02292' = 'ORA-02292: Clave foránea violada: existen registros hijos.'
        '04091' = 'ORA-04091: Tabla mutante en trigger FOR EACH ROW.'
        '04092' = 'ORA-04092: No se permite COMMIT/ROLLBACK dentro de un trigger sin AUTONOMOUS_TRANSACTION.'
        '12154' = 'ORA-12154: TNS no resolvió el servicio. Usa Easy Connect //localhost:1521/FREEPDB1.'
        '12514' = "ORA-12514: El listener no conoce el servicio (usa Service Name, no SID). Revisa '$($script:AppCmd) info'."
        '12541' = "ORA-12541: Sin listener activo. Arranca con '$($script:AppCmd) iniciar'."
        '28000' = "ORA-28000: Cuenta bloqueada. Desbloquéala con '$($script:AppCmd) password'."
        '28001' = "ORA-28001: Contraseña caducada. Cámbiala con '$($script:AppCmd) password'."
        '65096' = "ORA-65096: Creando usuario en CDB raíz sin C##. Cambia a la PDB o usa '$($script:AppCmd) crear-usuario'."
    }
    if ($map.ContainsKey($code)) { Write-Host $map[$code] }
    else { Write-Host "ORA-$code no está en la guía rápida local. Consulta: https://docs.oracle.com/en/error-help/db/ora-$code/" }
}

function Invoke-Templates {
    param([string]$Kind = '', [string]$OutPath = '')
    if (-not $Kind) {
        Write-Host "Plantillas SQL - Uso: $($script:AppCmd) plantillas <scott|tienda|plsql|seguridad-usuario> [fichero.sql]"
        return
    }
    $txt = switch ($Kind.ToLowerInvariant()) {
        'scott' {
            "CREATE TABLE dept (deptno NUMBER(2) PRIMARY KEY, dname VARCHAR2(14) NOT NULL, loc VARCHAR2(13));`nCREATE TABLE emp (empno NUMBER(4) PRIMARY KEY, ename VARCHAR2(10) NOT NULL, job VARCHAR2(9), mgr NUMBER(4), hiredate DATE, sal NUMBER(7,2), comm NUMBER(7,2), deptno NUMBER(2) REFERENCES dept(deptno));`nINSERT INTO dept VALUES (10,'ACCOUNTING','NEW YORK');`nINSERT INTO dept VALUES (20,'RESEARCH','DALLAS');`nINSERT INTO emp VALUES (7839,'KING','PRESIDENT',NULL,DATE '1981-11-17',5000,NULL,10);`nCOMMIT;"
        }
        'tienda' {
            "CREATE TABLE clientes (id_cliente NUMBER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, nombre VARCHAR2(80) NOT NULL, ciudad VARCHAR2(50) NOT NULL, email VARCHAR2(120) UNIQUE);`nCREATE TABLE productos (id_producto NUMBER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, nombre VARCHAR2(100) NOT NULL, precio NUMBER(10,2) NOT NULL CHECK (precio >= 0), stock NUMBER(6) DEFAULT 0 CHECK (stock >= 0));`nCOMMIT;"
        }
        'plsql' {
            "SET SERVEROUTPUT ON;`nCREATE OR REPLACE FUNCTION calcular_iva(p_base NUMBER, p_tipo NUMBER DEFAULT 21) RETURN NUMBER IS BEGIN RETURN ROUND(p_base * (1 + p_tipo/100), 2); END;`n/`nBEGIN DBMS_OUTPUT.PUT_LINE(calcular_iva(100)); END;`n/"
        }
        'seguridad-usuario' {
            "-- Ejecutar como SYSDBA dentro de la PDB`nCREATE PROFILE perfil_app_seguro LIMIT FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LOCK_TIME 1/24 PASSWORD_LIFE_TIME 90 IDLE_TIME 60;`nCREATE USER app_proyecto IDENTIFIED BY `"&CLAVE_SEGURA`" DEFAULT TABLESPACE users QUOTA 1G ON users PROFILE perfil_app_seguro;`nGRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE, CREATE PROCEDURE TO app_proyecto;"
        }
        default { Stop-Fatal "Plantilla desconocida: $Kind" }
    }
    if ($OutPath) {
        Set-Content -Path $OutPath -Value $txt -Encoding UTF8
        Write-Ok "Plantilla '$Kind' guardada en $OutPath"
    } else {
        Write-Host $txt
    }
}

function Invoke-ConnBuilder {
    $h = Read-Host 'Host [localhost]'; if (-not $h) { $h = 'localhost' }
    $p = Read-Host 'Puerto [1521]'; if (-not $p) { $p = '1521' }
    $s = Read-Host 'Servicio [FREEPDB1]'; if (-not $s) { $s = 'FREEPDB1' }
    $u = Read-Host 'Usuario [ALUMNO]'; if (-not $u) { $u = 'ALUMNO' }
    $u = $u.ToUpperInvariant()
    Write-Host @"

Cadenas de conexión para ${u}@${h}:${p}/${s}
  Easy Connect : ${u}@//${h}:${p}/${s}
  JDBC Thin    : jdbc:oracle:thin:@//${h}:${p}/${s}
  Python       : oracledb.connect(user="$u", password="<clave>", dsn="${h}:${p}/${s}")
  Node.js      : { user: "$u", password: "<clave>", connectString: "${h}:${p}/${s}" }
  C# ODP.NET   : User Id=$u;Password=<clave>;Data Source=${h}:${p}/${s};
  tnsnames.ora : MI_ORACLE = (DESCRIPTION=(ADDRESS=(PROTOCOL=TCP)(HOST=$h)(PORT=$p))(CONNECT_DATA=(SERVICE_NAME=$s)))
"@
    if ($h -notin 'localhost','127.0.0.1') {
        Write-Warn "TCP plano hacia ${h}:${p}. En redes no confiables usa Wallet mTLS o túnel SSH."
    }
}

function Invoke-Versions {
    Write-Host "Versiones de Oracle Database compatibles con $($script:AppCmd)" -ForegroundColor White
    foreach ($v in $script:VersionList) {
        if ($v.Key -eq 'otra') { continue }
        Write-Host "`n$($v.Label)   (--oracle $($v.Key))" -ForegroundColor Cyan
        foreach ($row in ($script:ImageCatalog | Where-Object { $_.Ver -eq $v.Key })) {
            Write-Host ("   {0,-60} {1,-42} ~{2}" -f $row.Image, $row.Desc, $row.Size)
        }
    }
    Write-Host "`nSin Docker (0 GB imagen, <15 MB RAM): '$($script:AppCmd) laboratorio' o '$($script:AppCmd) nube'"
}

function Invoke-Check {
    Write-Host 'Sistema' -ForegroundColor White
    $pf = Get-SystemPreflight
    foreach ($m in $pf.Ok)   { Write-Ok $m }
    foreach ($m in $pf.Warn) { Write-Warn $m }
    foreach ($m in $pf.Err)  { Write-Err $m }
    Write-Host "`nRed" -ForegroundColor White
    if (Test-OracleStorageOk) { Write-Ok 'Registro oficial de Oracle: accesible' }
    else { Write-Warn 'Oracle Cloud Storage bloqueado o inaccesible: usa Docker Hub (gvenzl).' }
    if (Test-DockerHubOk) { Write-Ok 'Docker Hub: accesible' } else { Write-Warn 'Docker Hub no accesible.' }
    Write-Host "`nModo sin Docker" -ForegroundColor White
    if ((Find-PythonCommand) -and (Find-OracleLabScript)) { Write-Ok "Laboratorio SQL local listo ('$($script:AppCmd) laboratorio')" }
    else { Write-Info "Chuleta, errores ORA, validador SQL, plantillas y conexiones remotas disponibles (sin Python ni Docker)." }
    Write-Host "`nInstancias" -ForegroundColor White
    Invoke-List
}

function Invoke-Uninstall {
    $cfg = Load-InstanceConfig
    $cname = if ($cfg) { $cfg.ContainerName } else { 'oracle-26ai' }
    $vname = if ($cfg) { $cfg.VolumeName } else { "$cname-datos" }
    Write-Host "Desinstalación ($cname)" -ForegroundColor White
    $rmCont  = Read-YesNo "¿Eliminar el contenedor '$cname' y su registro?" $true
    $rmData  = Read-YesNo "¿Eliminar el volumen de datos '$vname' (BORRA TUS TABLAS)?" $false
    $rmImage = if ($cfg) { Read-YesNo "¿Eliminar la imagen $($cfg.Image)?" $false } else { $false }
    $rmTool  = Read-YesNo "¿Eliminar completamente '$($script:AppCmd)', su acceso del Menú Inicio y configuración?" $false

    if ($rmData) {
        if ((Read-Host 'Vas a borrar datos definitivamente. Escribe BORRAR para confirmar') -cne 'BORRAR') {
            Stop-Fatal 'Confirmación incorrecta: no se borró nada.'
        }
    }
    if (($rmCont -or $rmData -or $rmImage) -and (Test-DockerReady)) {
        if ($rmCont -and (Get-ContainerState $cname)) { & docker rm -f $cname | Out-Null; Write-Ok "Contenedor $cname eliminado." }
        if ($rmData -and (-not $cfg -or -not $cfg.DataIsBind)) { & docker volume rm -f $vname 2>$null | Out-Null; Write-Ok "Volumen $vname eliminado." }
        if ($rmImage -and $cfg) { & docker image rm $cfg.Image 2>$null | Out-Null; Write-Ok "Imagen eliminada." }
    }
    if ($rmCont -and -not $rmTool) {
        $fp = Get-InstanceFilePath $cname
        if (Test-Path $fp) { Remove-Item -Path $fp -Force }
        $rem = Get-InstanceNames
        if ($rem.Count -gt 0) { Set-ActiveInstanceName $rem[0] }
        elseif (Test-Path $script:ActiveFile) { Remove-Item -Path $script:ActiveFile -Force }
    }
    if ($rmTool) {
        $lnk = Join-Path ([Environment]::GetFolderPath('Programs')) 'Oracle Database (Docker).lnk'
        if (Test-Path $lnk) { Remove-Item -Path $lnk -Force -ErrorAction SilentlyContinue }
        if (Test-Path $script:BaseDir) { Remove-Item -Path $script:BaseDir -Recurse -Force -ErrorAction SilentlyContinue }
        Write-Ok 'Herramienta y configuración eliminadas.'
    }
    Write-Ok 'Desinstalación terminada.'
}

function Show-Help {
    Write-Host @"
$($script:AppName) · v$($script:AppVersion) (Windows)

Uso: $($script:AppCmd) [opciones] [comando] [args]   (sin comando abre la interfaz gráfica)

Instalación y multi-instancia (Docker Desktop)
  instalar                  Asistente (sencillo, avanzado/profesional o bajo consumo)
  listar                    Lista todas las instancias gestionadas
  usar [nombre]             Cambia la instancia activa por defecto
  versiones                 Catálogo de versiones e imágenes
  comprobar                 Diagnóstico de Windows, WSL 2, Docker, red y modo sin Docker
  desinstalar               Elimina contenedor, volumen, imagen o herramienta

Uso diario y administración DBA
  estado                    Estado, consumo RAM/CPU, sesiones y badge de seguridad
  iniciar / parar / reiniciar   Control de Oracle (parar --todo cierra Docker Desktop)
  sql [usuario]             SQL*Plus interactivo
  sysdba                    SQL*Plus como SYSDBA
  ejecutar <fichero.sql>    Ejecuta un script .sql de forma segura
  info                      Datos de conexión, JDBC, Python, tnsnames.ora y túnel SSH
  password                  Cambiar o desbloquear contraseñas
  crear-usuario             Crear usuario (rol, perfil seguro/prácticas y cuota)
  usuarios [accion]         listar | bloquear <u> | desbloquear <u> | borrar <u>
  tablespaces [accion]      listar (% de uso) | crear <nombre> [mb]
  pdb [accion]              listar | crear | abrir | cerrar | borrar
  backup [logico|volumen]   Copia Data Pump o volumen + SHA-256 (--cifrar AES-256-HMAC)
  restaurar <archivo>       Verifica SHA-256, descifra si .enc y restaura
  compose [archivo]         Exporta docker-compose.yml endurecido
  seguridad                 Auditoría de seguridad (NTFS ACL, Firewall, Docker y Oracle)
  logs                      Registro del contenedor en vivo

Sin Docker / equipos con pocos recursos
  laboratorio / ejercicios  Laboratorio SQL Oracle local (<15 MB RAM) y 20 ejercicios
  validar-sql <archivo.sql> Analizador estático de sintaxis y seguridad (--estricto)
  remoto [accion]           listar | agregar | probar | conectar | borrar (Wallet OCI)
  tunel [u@host] [lp] [rp]  Túnel SSH cifrado (usa ssh.exe nativo de Windows)
  nube                      Guía para trabajar con 0 RAM/disco (Live SQL, Cloud Free)
  chuleta [tema]            Referencia rápida offline (basico|funciones|joins|ddl|dml|plsql|dba|errores)
  error <codigo>            Explica un código ORA-* (p.ej. $($script:AppCmd) error 12514)
  plantillas [tipo] [ruta]  Genera scripts .sql (scott|tienda|plsql|seguridad-usuario)
  generar-password [len]    Genera contraseña fuerte válida para Oracle
  generador-conexion        Genera cadenas Easy Connect, JDBC, Python, Node y ODP.NET

Opciones: -i/--instancia, --modo sencillo|avanzado|bajo-consumo, --oracle, --puerto,
          --bind, --memoria, --cpus, --shm, --cifrar, --todo, --gui, --texto, --simular, -V
"@
}

# =============================================================================
#  Interfaz grafica nativa de Windows (System.Windows.Forms)
# =============================================================================
function Test-WindowsGuiAvailable {
    if (-not $script:IsWindowsHost) { return $false }
    if (-not [Environment]::UserInteractive) { return $false }
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
        return $true
    } catch { return $false }
}

function Start-ActionInConsole {
    param([string]$CliArgs)
    $self = $PSCommandPath
    $cmd  = "& `"$self`" --texto $CliArgs; Write-Host ''; Read-Host 'Pulsa Enter para cerrar esta ventana'"
    Start-Process -FilePath 'powershell.exe' -ArgumentList '-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', $cmd
}

function Show-TextModal {
    param([string]$Title, [string]$Body)
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = $Title
    $dlg.Size = New-Object System.Drawing.Size(780, 520)
    $dlg.StartPosition = 'CenterParent'
    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Multiline = $true; $tb.ReadOnly = $true; $tb.ScrollBars = 'Both'; $tb.WordWrap = $false
    $tb.Font = New-Object System.Drawing.Font('Consolas', 10)
    $tb.Dock = 'Fill'; $tb.Text = $Body
    $btn = New-Object System.Windows.Forms.Button
    $btn.Text = 'Cerrar'; $btn.Dock = 'Bottom'; $btn.Height = 34
    $btn.Add_Click({ $dlg.Close() })
    $dlg.Controls.Add($tb); $dlg.Controls.Add($btn)
    [void]$dlg.ShowDialog()
}

function Show-GuiPanel {
    if (-not (Test-WindowsGuiAvailable)) {
        Show-Help
        return
    }
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Oracle Database (Docker) · v$($script:AppVersion)"
    $form.Size = New-Object System.Drawing.Size(760, 620)
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)

    # Cabecera: selector de instancia y estado
    $lblInst = New-Object System.Windows.Forms.Label
    $lblInst.Text = 'Instancia activa:'; $lblInst.Location = New-Object System.Drawing.Point(16, 18); $lblInst.AutoSize = $true
    $cmbInst = New-Object System.Windows.Forms.ComboBox
    $cmbInst.Location = New-Object System.Drawing.Point(130, 14); $cmbInst.Size = New-Object System.Drawing.Size(260, 26)
    $cmbInst.DropDownStyle = 'DropDownList'

    $btnRefresh = New-Object System.Windows.Forms.Button
    $btnRefresh.Text = 'Actualizar'; $btnRefresh.Location = New-Object System.Drawing.Point(400, 13); $btnRefresh.Size = New-Object System.Drawing.Size(90, 28)

    $lblStatus = New-Object System.Windows.Forms.Label
    $lblStatus.Location = New-Object System.Drawing.Point(16, 48); $lblStatus.Size = New-Object System.Drawing.Size(710, 42)
    $lblStatus.BorderStyle = 'FixedSingle'; $lblStatus.TextAlign = 'MiddleLeft'
    $lblStatus.BackColor = [System.Drawing.Color]::FromArgb(245, 247, 250)

    $refreshState = {
        $cmbInst.Items.Clear()
        $names = Get-InstanceNames
        foreach ($n in $names) { [void]$cmbInst.Items.Add($n) }
        $act = Get-ActiveInstanceName
        if ($act -and $cmbInst.Items.Contains($act)) { $cmbInst.SelectedItem = $act }
        $cfg = Load-InstanceConfig
        if (-not $cfg) {
            $lblStatus.Text = '  Sin instancia Docker instalada todavía. Puedes instalar Oracle o abrir el Laboratorio SQL sin Docker.'
            $lblStatus.ForeColor = [System.Drawing.Color]::DimGray
        } elseif (-not (Test-DockerReady)) {
            $lblStatus.Text = "  $($cfg.Profile.DbLabel) ($($cfg.ContainerName)) · Docker Desktop detenido"
            $lblStatus.ForeColor = [System.Drawing.Color]::DarkGoldenrod
        } else {
            $st = Get-ContainerState $cfg.ContainerName
            $sec = if ($cfg.BindAddr -ne '127.0.0.1') { " · AVISO: expuesto en $($cfg.BindAddr)" } else { ' · Solo local (seguro)' }
            if ($st -eq 'running') {
                $lblStatus.Text = "  [ACTIVA] $($cfg.Profile.DbLabel) · $($cfg.BindAddr):$($cfg.HostPort) · $($cfg.Profile.DbService)$sec"
                $lblStatus.ForeColor = if ($cfg.BindAddr -ne '127.0.0.1') { [System.Drawing.Color]::DarkRed } else { [System.Drawing.Color]::DarkGreen }
            } else {
                $lblStatus.Text = "  [DETENIDA] $($cfg.Profile.DbLabel) ($($cfg.ContainerName))$sec"
                $lblStatus.ForeColor = [System.Drawing.Color]::DarkSlateGray
            }
        }
    }

    $cmbInst.Add_SelectedIndexChanged({
        if ($cmbInst.SelectedItem) {
            Set-ActiveInstanceName $cmbInst.SelectedItem.ToString()
            & $refreshState
        }
    })
    $btnRefresh.Add_Click($refreshState)

    function Add-SectionGroup {
        param([string]$Title, [int]$X, [int]$Y, [int]$W, [int]$H)
        $gb = New-Object System.Windows.Forms.GroupBox
        $gb.Text = $Title; $gb.Location = New-Object System.Drawing.Point($X, $Y); $gb.Size = New-Object System.Drawing.Size($W, $H)
        $form.Controls.Add($gb)
        return $gb
    }
    function Add-ActionBtn {
        param($Parent, [string]$Text, [int]$X, [int]$Y, [int]$W, [scriptblock]$OnClick)
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $Text; $b.Location = New-Object System.Drawing.Point($X, $Y); $b.Size = New-Object System.Drawing.Size($W, 32)
        $b.Add_Click($OnClick)
        $Parent.Controls.Add($b)
        return $b
    }

    # Grupo 1: Control y Conexion
    $gCtrl = Add-SectionGroup 'Control de instancia' 16 102 350 165
    [void](Add-ActionBtn $gCtrl 'Arrancar Oracle'    12 24 156 { Start-ActionInConsole 'iniciar' })
    [void](Add-ActionBtn $gCtrl 'Detener Oracle'     180 24 156 { Start-ActionInConsole 'parar' })
    [void](Add-ActionBtn $gCtrl 'Reiniciar'          12 66 156 { Start-ActionInConsole 'reiniciar' })
    [void](Add-ActionBtn $gCtrl 'Estado y consumo'   180 66 156 { Start-ActionInConsole 'estado' })
    [void](Add-ActionBtn $gCtrl 'Datos de conexión'  12 108 156 {
        $c = Load-InstanceConfig
        if ($c) { Show-TextModal "Conexión · $($c.ContainerName)" (Format-ConnectionSummary $c) }
        else { [System.Windows.Forms.MessageBox]::Show('No hay ninguna instancia configurada.', $script:AppName) }
    })
    [void](Add-ActionBtn $gCtrl 'Logs en vivo'       180 108 156 { Start-ActionInConsole 'logs' })

    # Grupo 2: SQL y DBA
    $gDba = Add-SectionGroup 'SQL y administración DBA' 378 102 350 165
    [void](Add-ActionBtn $gDba 'SQL*Plus (usuario)'  12 24 156 { Start-ActionInConsole 'sql' })
    [void](Add-ActionBtn $gDba 'SQL*Plus SYSDBA'     180 24 156 { Start-ActionInConsole 'sysdba' })
    [void](Add-ActionBtn $gDba 'Ejecutar .sql...'    12 66 156 {
        $ofd = New-Object System.Windows.Forms.OpenFileDialog
        $ofd.Filter = 'Scripts SQL (*.sql)|*.sql|Todos (*.*)|*.*'
        if ($ofd.ShowDialog() -eq 'OK') { Start-ActionInConsole "ejecutar `"$($ofd.FileName)`"" }
    })
    [void](Add-ActionBtn $gDba 'Cambiar contraseña'  180 66 156 { Start-ActionInConsole 'password' })
    [void](Add-ActionBtn $gDba 'Usuarios / Crear'    12 108 156 { Start-ActionInConsole 'crear-usuario' })
    [void](Add-ActionBtn $gDba 'Tablespaces y PDBs'  180 108 156 { Start-ActionInConsole 'tablespaces' })

    # Grupo 3: Seguridad y Copias
    $gSec = Add-SectionGroup 'Seguridad y copias de seguridad' 16 280 350 140
    [void](Add-ActionBtn $gSec 'Auditoría seguridad' 12 24 156 { Start-ActionInConsole 'seguridad' })
    [void](Add-ActionBtn $gSec 'Hacer copia (Backup)' 180 24 156 { Start-ActionInConsole 'backup' })
    [void](Add-ActionBtn $gSec 'Restaurar copia...'  12 66 156 {
        $ofd = New-Object System.Windows.Forms.OpenFileDialog
        $ofd.Filter = 'Copias Oracle (*.dmp;*.tar.gz;*.enc)|*.dmp;*.tar.gz;*.enc|Todos (*.*)|*.*'
        if ($ofd.ShowDialog() -eq 'OK') { Start-ActionInConsole "restaurar `"$($ofd.FileName)`"" }
    })
    [void](Add-ActionBtn $gSec 'Exportar Compose'    180 66 156 { Start-ActionInConsole 'compose' })

    # Grupo 4: Sin Docker / Pocos Recursos
    $gNoD = Add-SectionGroup 'Modo ligero y aprendizaje (0 Docker)' 378 280 350 140
    [void](Add-ActionBtn $gNoD 'Laboratorio SQL'     12 24 156 { Start-ActionInConsole 'laboratorio' })
    [void](Add-ActionBtn $gNoD '20 Ejercicios SQL'   180 24 156 { Start-ActionInConsole 'ejercicios' })
    [void](Add-ActionBtn $gNoD 'Validar script .sql' 12 66 156 {
        $ofd = New-Object System.Windows.Forms.OpenFileDialog
        $ofd.Filter = 'Scripts SQL (*.sql)|*.sql|Todos (*.*)|*.*'
        if ($ofd.ShowDialog() -eq 'OK') { Start-ActionInConsole "validar-sql `"$($ofd.FileName)`"" }
    })
    [void](Add-ActionBtn $gNoD 'Remotos / Nube / SSH' 180 66 156 { Start-ActionInConsole 'nube' })

    # Grupo 5: Instalacion y utilidades
    $gInst = Add-SectionGroup 'Instalación y utilidades' 16 432 712 128
    [void](Add-ActionBtn $gInst 'Asistente de instalación (Sencillo / Pro / Bajo consumo)' 12 24 340 { Start-ActionInConsole 'instalar' })
    [void](Add-ActionBtn $gInst 'Diagnóstico del equipo y WSL 2' 364 24 334 { Start-ActionInConsole 'comprobar' })
    [void](Add-ActionBtn $gInst 'Generar contraseña fuerte' 12 68 220 {
        $gp = New-StrongPassword 16
        [System.Windows.Forms.Clipboard]::SetText($gp)
        [System.Windows.Forms.MessageBox]::Show("Contraseña generada (copiada al portapapeles; no se guarda en disco):`n`n   $gp", $script:AppName)
    })
    [void](Add-ActionBtn $gInst 'Chuleta y errores ORA' 244 68 220 { Start-ActionInConsole 'chuleta errores' })
    [void](Add-ActionBtn $gInst 'Desinstalar' 476 68 222 { Start-ActionInConsole 'desinstalar' })

    $form.Controls.AddRange(@($lblInst, $cmbInst, $btnRefresh, $lblStatus))
    & $refreshState
    [void]$form.ShowDialog()
}

# =============================================================================
#  Despachador y analisis de argumentos (soporta --flags estilo Linux y -Flags)
# =============================================================================
function Invoke-Main {
    param([string[]]$RawArgs)
    $cmd = ''
    $pos = New-Object System.Collections.Generic.List[string]
    $i = 0
    while ($i -lt $RawArgs.Count) {
        $a = $RawArgs[$i]
        switch -Regex ($a) {
            '^(--simular|-Simular|--dry-run)$'       { $script:DryRun = $true }
            '^(--gui|-Gui)$'                         { $script:UiMode = 'gui' }
            '^(--texto|-Texto|--sin-tui|--no-tui)$'  { $script:UiMode = 'texto' }
            '^(--todo|-Todo|--all)$'                 { $script:StopAll = $true }
            '^(--cifrar|-Cifrar|--encrypt)$'         { $script:EncryptBackup = $true }
            '^(-y|--si|--yes)$'                      { $script:AutoYes = $true }
            '^(-i|--instancia|-Instancia)$'          { $i++; $script:TargetInstance = $RawArgs[$i] }
            '^--instancia=(.+)$'                     { $script:TargetInstance = $Matches[1] }
            '^(--modo|-Modo)$'                       { $i++; $script:InstallMode = $RawArgs[$i] }
            '^--modo=(.+)$'                          { $script:InstallMode = $Matches[1] }
            '^(--oracle|-Oracle)$'                   { $i++; $script:OraclePref = Resolve-OracleVersionAlias $RawArgs[$i] }
            '^--oracle=(.+)$'                        { $script:OraclePref = Resolve-OracleVersionAlias $Matches[1] }
            '^(--imagen|-Imagen)$'                   { $i++; $script:CliImage = $RawArgs[$i] }
            '^(--nombre|-Nombre)$'                   { $i++; $script:CliName = $RawArgs[$i] }
            '^(--puerto|-Puerto)$'                   { $i++; $script:CliPort = $RawArgs[$i] }
            '^(--bind|-Bind)$'                       { $i++; $script:CliBind = $RawArgs[$i] }
            '^(--memoria|-Memoria)$'                 { $i++; $script:CliMem = $RawArgs[$i] }
            '^(--cpus|-Cpus)$'                       { $i++; $script:CliCpus = $RawArgs[$i] }
            '^(--shm|-Shm)$'                         { $i++; $script:CliShm = $RawArgs[$i] }
            '^(--charset|-Charset)$'                 { $i++; $script:CliCharset = $RawArgs[$i] }
            '^(--tz|-Tz)$'                           { $i++; $script:CliTz = $RawArgs[$i] }
            '^(--usuario|-Usuario)$'                 { $i++; $script:CliUser = $RawArgs[$i] }
            '^(--rol|-Rol)$'                         { $i++; $script:CliRole = $RawArgs[$i] }
            '^(--perfil|-Perfil)$'                   { $i++; $script:CliProfile = $RawArgs[$i] }
            '^(--cuota|-Cuota)$'                     { $i++; $script:CliQuota = $RawArgs[$i] }
            '^(--init-dir|-InitDir)$'                { $i++; $script:CliInitDir = $RawArgs[$i] }
            '^(-h|--help|--ayuda|-Help)$'            { $cmd = 'ayuda' }
            '^(-V|--version|-Version)$'              { Write-Host "$($script:AppCmd) $($script:AppVersion)"; return 0 }
            default {
                if (-not $cmd -and -not $a.StartsWith('-')) { $cmd = $a }
                else { $pos.Add($a) }
            }
        }
        $i++
    }

    if (-not $cmd) {
        if ($script:UiMode -ne 'texto' -and (Test-WindowsGuiAvailable)) {
            Show-GuiPanel
        } else {
            Show-Help
        }
        return 0
    }

    $p0 = if ($pos.Count -ge 1) { $pos[0] } else { '' }
    $p1 = if ($pos.Count -ge 2) { $pos[1] } else { '' }
    $p2 = if ($pos.Count -ge 3) { $pos[2] } else { '' }

    switch ($cmd.ToLowerInvariant()) {
        { $_ -in 'instalar','install' }            { Invoke-InstallCli }
        { $_ -in 'estado','status' }               { Invoke-Status }
        { $_ -in 'iniciar','arrancar','start' }    { Invoke-Start }
        { $_ -in 'parar','detener','stop' }        { Invoke-Stop }
        { $_ -in 'reiniciar','restart' }           { Invoke-Restart }
        { $_ -in 'listar','ls','instancias' }      { Invoke-List }
        { $_ -in 'usar','use','seleccionar' }      { Invoke-Use $p0 }
        { $_ -in 'sql','sqlplus','conectar' }      { Invoke-Sql $p0 }
        'sysdba'                                   { Invoke-Sysdba }
        { $_ -in 'ejecutar','run-sql' }            { Invoke-ExecSql $p0 $p1 }
        { $_ -in 'logs','log' }                    { Invoke-Logs }
        { $_ -in 'info','conexion' }               { Invoke-Info }
        { $_ -in 'password','contrasena','contraseña' } { Invoke-Password }
        { $_ -in 'crear-usuario','usuario' }       { Invoke-CreateUser }
        { $_ -in 'usuarios','users' }              { Invoke-Users (if ($p0) { $p0 } else { 'listar' }) $p1 }
        { $_ -in 'tablespaces','ts' }              { Invoke-Tablespaces (if ($p0) { $p0 } else { 'listar' }) $p1 (if ($p2) { $p2 } else { '100' }) }
        { $_ -in 'pdb','pdbs' }                    { Invoke-Pdb (if ($p0) { $p0 } else { 'listar' }) $p1 $p2 }
        { $_ -in 'backup','copia' }                { Invoke-Backup $p0 $p1 }
        { $_ -in 'restaurar','restore' }           { Invoke-Restore $p0 $p1 $p2 }
        { $_ -in 'compose','exportar-compose' }    { Invoke-Compose $p0 }
        { $_ -in 'seguridad','audit','auditoria' } {
            $risks = Invoke-SecurityAudit
            if ($risks -gt 0) { return 2 }
        }
        { $_ -in 'laboratorio','lab','sandbox' }   { Invoke-Lab @($pos) }
        { $_ -in 'ejercicios','practica' }         { Invoke-Lab (@('--ejercicios') + @($pos)) }
        { $_ -in 'validar-sql','lint-sql','lint' } {
            $strict = ($pos -contains '--estricto')
            $rc = Invoke-LintSql -FilePath $p0 -Strict:$strict
            return $rc
        }
        { $_ -in 'remoto','remote' }               { Invoke-Remote (if ($p0) { $p0 } else { 'listar' }) $p1 }
        { $_ -in 'tunel','tunnel' }                { Invoke-Tunnel $p0 (if ($p1) { $p1 } else { '1521' }) (if ($p2) { $p2 } else { '1521' }) }
        { $_ -in 'nube','cloud','sin-instalar' }   { Invoke-Cloud }
        { $_ -in 'chuleta','cheatsheet','referencia' } { Invoke-Cheatsheet $p0 }
        { $_ -in 'error','ora' }                   { Invoke-OraError $p0 }
        { $_ -in 'plantillas','templates','esquemas' } { Invoke-Templates $p0 $p1 }
        { $_ -in 'generar-password','gen-pass' }   {
            $len = if ($p0 -match '^\d+$') { [int]$p0 } else { 16 }
            Write-Host (New-StrongPassword $len)
        }
        { $_ -in 'generador-conexion','dsn' }      { Invoke-ConnBuilder }
        { $_ -in 'versiones','versions' }          { Invoke-Versions }
        { $_ -in 'comprobar','check','diagnostico' } { Invoke-Check }
        { $_ -in 'desinstalar','uninstall' }       { Invoke-Uninstall }
        { $_ -in 'ayuda','help' }                  { Show-Help }
        default {
            Write-Err "Comando desconocido: $cmd"
            Show-Help
            return 1
        }
    }
    return 0
}

# Solo arranca el despachador si el script se ejecuta directamente (permite dot-source en pruebas)
if ($MyInvocation.InvocationName -ne '.') {
    try {
        $res = Invoke-Main -RawArgs $args
        if ($res -is [array]) { $res = $res[-1] }
        if ($res -is [int]) { exit $res }
        exit 0
    } catch {
        Write-Err $_.Exception.Message
        exit 1
    }
}
