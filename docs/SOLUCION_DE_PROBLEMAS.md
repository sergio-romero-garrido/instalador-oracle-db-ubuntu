# Solución de problemas (Linux y Windows)

Antes de probar cambios a ciegas, lanza el diagnóstico y la auditoría:

```bash
oracle-db comprobar
oracle-db seguridad
```

En Windows: `oracle-db.cmd comprobar` (o `oracle-db comprobar` una vez instalado en el `PATH`).

Los registros están en:
- Linux: `~/.local/state/oracle-db/`
- Windows: `%LOCALAPPDATA%\oracle-db\logs\`

---

## Equipos con poca RAM, poco disco o sin permisos de administrador

### «Memoria RAM o espacio libre insuficiente» al intentar instalar Docker

Oracle 26ai completo necesita alrededor de 4 GB de RAM y 15 GB de disco. Tienes tres alternativas
sin cambiar de equipo:

1. **Sin Docker (<15 MB de RAM)**: usa el laboratorio SQL local incluido:
   ```bash
   oracle-db laboratorio
   oracle-db ejercicios
   ```
2. **Oracle real en la nube (0 MB locales)**: abre Oracle Live SQL (`https://livesql.oracle.com`) o
   crea una Autonomous Database Always Free y conecta su Wallet con `oracle-db remoto agregar`.
3. **Modo bajo consumo con Docker**: si tienes entre 2 y 4 GB de RAM y 3–6 GB de disco, ejecuta
   `oracle-db --modo bajo-consumo instalar` y elige Oracle 11g XE (~0,3 GB) o `gvenzl/oracle-free:23-slim`.

---

## Problemas en Windows 10 y 11

### PowerShell bloquea `oracle-db.ps1` («la ejecución de scripts está deshabilitada»)

Ejecuta siempre a través de **`oracle-db.cmd`** (hace bypass únicamente para ese proceso sin
relajar la política global de Windows). Si prefieres invocar `.ps1` directo en tu sesión:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\oracle-db.ps1
```

### Docker Desktop pide activar WSL 2 o falla al iniciar

Abre PowerShell **como Administrador** y ejecuta:

```powershell
wsl --install --no-distribution
wsl --set-default-version 2
```

Reinicia Windows y comprueba que la virtualización (Intel VT-x / AMD-V) esté activada en la
BIOS/UEFI. Luego vuelve a ejecutar `oracle-db.cmd instalar`.

### En Windows, el laboratorio local dice que falta Python

El laboratorio interactivo (`laboratorio` / `ejercicios`) usa Python 3 (incluido de serie en Linux,
opcional en Windows). Si quieres instalarlo en Windows (~25 MB):

```powershell
winget install Python.Python.3.12
```

Sin Python siguen funcionando de forma nativa en PowerShell: `chuleta`, `error`, `validar-sql`,
`plantillas`, `remoto`, `tunel`, `nube`, `generar-password` y toda la parte de Docker.

### Rendimiento lento usando carpeta local (*bind mount*) en Windows

Montar una carpeta de `C:\Users\...` dentro del contenedor Linux de Docker Desktop atraviesa el
puente de archivos de WSL 2 y ralentiza mucho los ficheros `.dbf` de Oracle. Usa siempre un
**volumen gestionado por Docker** (`oracle-26ai-datos`, la opción por defecto).

### Acentos o eñes mal mostrados en la consola antigua (`cmd.exe`)

Usa **Windows Terminal** o ejecuta a través de `oracle-db.cmd`, que cambia la página de códigos a
UTF-8 (`chcp 65001`). El script `oracle-db.ps1` se guarda con UTF-8 BOM para ser compatible con
Windows PowerShell 5.1.

---

## Problemas en Linux (Ubuntu / Debian / derivadas)

### No aparece la ventana gráfica (Zenity)

- Si estás por SSH o sin sesión gráfica, usa `--tui` (ventanas de terminal) o `--texto`.
- Si falta Zenity: `sudo apt install zenity`.

### «La CPU no ofrece virtualización» / «No existe /dev/kvm»

Activa Intel VT-x o AMD-V/SVM en la BIOS/UEFI. Si Linux corre dentro de una máquina virtual
(VirtualBox/VMware), activa la virtualización anidada o elige **Docker Engine** (no necesita KVM).

### «Hace falta cerrar sesión para continuar»

Tu usuario se añadió al grupo `kvm`. Cierra sesión, vuelve a entrar y ejecuta de nuevo
`./oracle-db.sh instalar`: continuará desde donde quedó.

### «error getting credentials» al descargar en Docker Desktop para Linux

Ocurre cuando `pass` no está inicializado en el escritorio. La herramienta reintenta de forma
anónima automáticamente para imágenes públicas Free y XE.

---

## Red e imágenes

### La descarga oficial falla (`i/o timeout`, `objectstorage...oraclecloud.com`)

Algunas redes (p. ej. institutos o redes corporativas) bloquean *Oracle Cloud Object Storage*.
El asistente lo detecta y propone Docker Hub (`gvenzl/oracle-free` o `gvenzl/oracle-xe`). Las
ediciones Enterprise/Standard solo existen en el registro oficial de Oracle y requieren cuenta y
Auth Token.

### El puerto 1521 ya está ocupado

Comprueba qué lo usa:
- Linux: `ss -ltnp | grep 1521` y `docker ps -a`
- Windows: `Get-NetTCPConnection -LocalPort 1521` y `docker ps -a`

El instalador comprueba tanto puertos activos como contenedores detenidos y propone el siguiente
libre (1522, 1523…).

---

## Errores frecuentes de Oracle (`ORA-*`)

Puedes consultarlos sin Internet en cualquier momento con `oracle-db error <numero>` (por ejemplo
`oracle-db error 12514`). Resumen de los más habituales:

| Error | Causa habitual | Solución |
|---|---|---|
| `ORA-00845` | `/dev/shm` insuficiente (frecuente en 11g XE) | Arrancar con `--shm-size=1g` (ya aplicado por defecto) |
| `ORA-00942` | Tabla no existe o estás en la CDB raíz | Verifica `SHOW CON_NAME;` y `SELECT table_name FROM user_tables;` |
| `ORA-01017` | Usuario o clave erróneos (distingue mayúsculas) | Restablece con `oracle-db password` |
| `ORA-01950` | Usuario sin cuota en el tablespace | `ALTER USER x QUOTA UNLIMITED ON USERS;` |
| `ORA-12514` | Servicio erróneo o BD todavía arrancando | Usa **Nombre del servicio** (`FREEPDB1`/`XEPDB1`/`XE`), no SID; mira `oracle-db info` |
| `ORA-12541` | Sin listener (Oracle o Docker detenidos) | `oracle-db iniciar` |
| `ORA-28000` | Cuenta bloqueada tras varios fallos | `oracle-db password` o `oracle-db usuarios desbloquear <usuario>` |
| `ORA-65096` | Creando usuario en CDB sin prefijo `C##` | Cambia a la PDB (`ALTER SESSION SET CONTAINER = FREEPDB1;`) o usa `oracle-db crear-usuario` |

---

## Empezar de cero

```bash
oracle-db desinstalar      # marca «Datos» solo si quieres borrar también tus tablas (pide BORRAR)
```
