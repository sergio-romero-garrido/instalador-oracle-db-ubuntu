# Oracle Database con Docker y herramientas sin instalación (Linux y Windows)

Herramienta para instalar, configurar, administrar y practicar con **Oracle Database** tanto en
**Linux** (Ubuntu, Debian, Mint, Pop!_OS y cualquier distro con Docker) como en **Windows 10 y 11**.

Sirve para tres perfiles distintos:

- **Empezar rápido**: asistente gráfico (Zenity en Linux, ventana nativa en Windows) que deja
  Docker y Oracle funcionando en la versión que elijas (26ai, 23ai, 21c, 18c, 11g, 19c u otra)
  sin tocar configuraciones a mano.
- **Uso profesional / DBA**: modo avanzado con límites de RAM/CPU/SHM, gestión de varias instancias
  a la vez, copias de seguridad Data Pump (`expdp`/`impdp`) y de volumen con verificación SHA-256 y
  cifrado AES-256 opcional, gestión de usuarios, tablespaces, PDBs, exportación a `docker-compose.yml`
  y auditoría de seguridad.
- **Equipos con pocos recursos o sin permisos de administrador**: incluye un laboratorio SQL local
  compatible con sintaxis Oracle que consume menos de 15 MB de RAM y no necesita Docker, 20 ejercicios
  autocorregidos, analizador estático de ficheros `.sql`, gestor de conexiones remotas (incluyendo
  Wallet mTLS de Oracle Cloud), túnel SSH, chuleta offline y diccionario de errores `ORA-*`.

---

## Instalación rápida

### En Linux (Ubuntu 24.04 / Debian / Mint / Pop!_OS)

```bash
git clone https://github.com/sergio-romero-garrido/instalador-oracle-db-ubuntu.git
cd instalador-oracle-db-ubuntu
./oracle-db.sh instalar
```

Ejecútalo con tu usuario normal, **no** con `sudo` (pedirá la contraseña solo cuando haga falta).
Si prefieres probar sin cambiar nada antes: `./oracle-db.sh --simular instalar`.

### En Windows 10 y 11

Descarga o clona el repositorio y haz doble clic en **`oracle-db.cmd`**, o ábrelo desde PowerShell
o Windows Terminal:

```powershell
git clone https://github.com/sergio-romero-garrido/instalador-oracle-db-ubuntu.git
cd instalador-oracle-db-ubuntu
.\oracle-db.cmd instalar
```

`oracle-db.cmd` evita el bloqueo de `ExecutionPolicy` de PowerShell y funciona tanto en Windows
PowerShell 5.1 (incluido de serie) como en PowerShell 7. Al instalar añade el comando `oracle-db`
al `PATH` de tu usuario y crea el acceso **Oracle Database (Docker)** en el Menú Inicio.

---

## ¿Ordenador con poca RAM, poco disco o sin Docker?

No hace falta instalar Docker ni tener 8 GB de RAM para aprender o revisar Oracle SQL. Desde la
carpeta del proyecto (o tras instalar el comando) funcionan sin privilegios ni contenedores:

```bash
./oracle-db.sh laboratorio          # Consola SQL local (<15 MB RAM, esquemas SCOTT, HR y TIENDA)
./oracle-db.sh ejercicios           # 20 ejercicios progresivos con autocorrección y pistas
./oracle-db.sh validar-sql app.sql  # Detecta errores de sintaxis, DELETE sin WHERE, claves literales...
./oracle-db.sh chuleta funciones    # Referencia rápida offline (basico|funciones|joins|ddl|dml|plsql|dba|errores)
./oracle-db.sh error 12514          # Causa y solución de errores ORA-* frecuentes
./oracle-db.sh plantillas scott     # Genera scripts .sql de práctica listos para ejecutar
./oracle-db.sh remoto agregar       # Conecta a un Oracle de clase o a Oracle Cloud Autonomous DB (Wallet)
./oracle-db.sh tunel user@servidor  # Túnel SSH cifrado hacia un Oracle remoto sin exponer el puerto 1521
./oracle-db.sh nube                 # Resumen de opciones con 0 MB locales (Oracle Live SQL, Cloud Free...)
```

En Windows son exactamente los mismos comandos cambiando `./oracle-db.sh` por `.\oracle-db.cmd`
(o `oracle-db` una vez añadido al `PATH`).

> **Aclaración honesta sobre el laboratorio local**: corre sobre SQLite con funciones y sintaxis de
> Oracle (`DUAL`, `NVL`, `NVL2`, `DECODE`, `TO_CHAR`, `TO_DATE`, `TRUNC`, `SUBSTR`, `INSTR`, `MINUS`,
> `USER_TABLES`…). Sirve para practicar consultas, `JOIN`, subconsultas, vistas y DDL/DML básico sin
> gastar recursos. Para PL/SQL avanzado, paquetes, triggers complejos o administración DBA real, usa
> Docker, Oracle Live SQL o una base remota.

Si tu equipo tiene **2–4 GB de RAM o menos de 15 GB libres** pero sí admite Docker, elige el modo
**Bajo consumo** (`--modo bajo-consumo instalar`): propone Oracle 11g XE (~0,3 GB de descarga) o
23ai slim (~0,8 GB) con límite de memoria aplicado.

---

## Modos del asistente de instalación

Al lanzar `instalar` puedes elegir entre tres perfiles (también por línea de comandos con `--modo`):

1. **Sencillo**: pensado para empezar rápido o para clase. Escucha solo en `127.0.0.1`, aplica
   rotación de logs y límite de procesos, crea tu usuario de trabajo y valida las contraseñas.
2. **Profesional / Avanzado**: añade selección de límites de RAM (`--memory`), CPUs (`--cpus`),
   memoria compartida (`--shm-size`), dirección de escucha concreta (loopback, IP de VPN/LAN o
   `0.0.0.0`), almacenamiento en volumen Docker o carpeta local (*bind mount*), juego de caracteres
   (`AL32UTF8`, etc.), zona horaria (`TZ`), carpeta de scripts de inicio montada en solo lectura
   (`:ro`), puerto EM Express en versiones compatibles, perfil Oracle endurecido (`PERFIL_SEGURO`),
   rol (`desarrollador`, `lectura` o `dba`), cuota de tablespace y exportación a `docker-compose.yml`.
3. **Bajo consumo**: configuración ligera pensada para portátiles con poca RAM o disco justo.

También admite parámetros directos para automatización (`--oracle`, `--imagen`, `--nombre`,
`--puerto`, `--bind`, `--memoria`, `--cpus`, `--shm`, `--usuario`, `--rol`, `--perfil`, `--cuota`,
`--init-dir`, `--motor`). Consulta `oracle-db ayuda` para ver la lista completa.

---

## Versiones de Oracle compatibles

| Versión | Licencia / cuenta | Servicio | Imagen oficial de Oracle | Docker Hub (`gvenzl`) |
|---|---|---|---|---|
| **Oracle AI Database 26ai Free** (23.26.x) | Gratuita | `FREEPDB1` | `database/free:latest` (~3,5 GB) · `-lite` | `oracle-free:23` (~1,1 GB) · `-full` · `-slim` |
| **Oracle Database 23ai Free** (23.9) | Gratuita | `FREEPDB1` | `database/free:23.9.0.0` (~3,4 GB) · `-lite` | `oracle-free:23.9` (~1 GB) · `-full` · `-slim` |
| **Oracle Database 21c XE** | Gratuita | `XEPDB1` | `database/express:21.3.0-xe` (~3,5 GB) | `oracle-xe:21` (~1,4 GB) · `-full` · `-slim` |
| **Oracle Database 18c XE** | Gratuita | `XEPDB1` | `database/express:18.4.0-xe` (~2,9 GB) | `oracle-xe:18` (~1,4 GB) · `-full` · `-slim` |
| **Oracle Database 11g XE** (sin PDB, muy ligera) | Gratuita | `XE` | — | `oracle-xe:11` (~0,3 GB) · `-full` |
| **Oracle Database 19c / 21c Enterprise o SE2** | Cuenta Oracle + Auth Token | `ORCLPDB1` | `database/enterprise:19.3.0.0` / `21.3.0.0` | — |
| **Otra versión** | Según repositorio | Automático | Cualquier etiqueta disponible | Cualquier etiqueta disponible |

Si tu red bloquea *Oracle Cloud Object Storage* (algo frecuente en redes de institutos o empresas),
el asistente lo detecta antes de empezar y propone la imagen equivalente de Docker Hub (`gvenzl`).

---

## Gestión multi-instancia y uso diario

Puedes tener varias versiones instaladas a la vez (por ejemplo 26ai en el puerto 1521 y 11g XE en
el 1522). Cada una guarda su propia configuración y puedes cambiar de instancia activa o apuntar a
una concreta con `-i <nombre>`:

| Comando | Qué hace |
|---|---|
| `oracle-db` | Abre el panel gráfico (Zenity en Linux, ventana nativa en Windows) o el menú |
| `oracle-db listar` | Muestra todas las instancias registradas (y contenedores Oracle externos) |
| `oracle-db usar <nombre>` | Cambia la instancia activa por defecto |
| `oracle-db estado` | Estado del contenedor, consumo real de RAM/CPU, sesiones activas y badge de red |
| `oracle-db iniciar` / `parar` / `reiniciar` | Arranca, detiene (`--todo` cierra Docker Desktop) o reinicia limpiamente |
| `oracle-db sql [usuario]` | Abre SQL*Plus conectado a la base de trabajo |
| `oracle-db sysdba` | Abre SQL*Plus como SYSDBA |
| `oracle-db ejecutar <archivo.sql>` | Ejecuta un script `.sql` pidiendo clave oculta o con `--sysdba` |
| `oracle-db info` | Datos de conexión, JDBC, Python `oracledb`, `tnsnames.ora` y comando de túnel SSH |
| `oracle-db password` | Cambia o desbloquea contraseñas (también si las olvidaste) |
| `oracle-db crear-usuario` | Crea un usuario eligiendo rol, perfil de seguridad y cuota |
| `oracle-db usuarios [accion]` | `listar`, `bloquear <u>`, `desbloquear <u>` o `borrar <u>` |
| `oracle-db tablespaces [accion]` | `listar` (% de uso con aviso si supera el 85 %) o `crear <nombre> [mb]` |
| `oracle-db pdb [accion]` | `listar`, `crear`, `clonar`, `abrir`, `cerrar` o `borrar` PDBs |
| `oracle-db backup [logico\|volumen]` | Copia Data Pump (`expdp`) o de volumen en frío + `.sha256` (`--cifrar` AES-256) |
| `oracle-db restaurar <archivo>` | Comprueba `.sha256`, descifra si `.enc` y restaura `.dmp` o `.tar.gz` |
| `oracle-db compose [archivo]` | Exporta un `docker-compose.yml` endurecido sin contraseñas |
| `oracle-db seguridad` | Auditoría de seguridad (red, cortafuegos, fugas, contenedor, Oracle y permisos) |
| `oracle-db logs` | Sigue el registro del contenedor en tiempo real |
| `oracle-db comprobar` | Diagnóstico completo del equipo, WSL 2 / KVM, Docker y red |
| `oracle-db desinstalar` | Elimina de forma selectiva contenedor, datos, imagen, extras o la herramienta |

---

## Seguridad y avisos explícitos

El objetivo es que la configuración por defecto sea segura y que, si eliges una opción más cómoda
pero menos segura, la herramienta te avise con claridad:

- **Sin contraseñas en disco ni en Docker**: nunca se pasan por `-e ORACLE_PWD=...` ni por línea de
  comandos; se aplican mediante SQL por entrada estándar y `docker inspect` no las muestra. El
  instalador avisa si introduces contraseñas previsibles (p. ej. `Oracle123`) o si reutilizas la
  clave de administración para el usuario de trabajo.
- **Escucha local por defecto (`127.0.0.1`)**: el puerto 1521 de Oracle viaja sin cifrar por TCP.
  Si activas el acceso desde red (`0.0.0.0` o una IP LAN), se muestra un aviso explícito y se
  recomienda usar un túnel SSH (`oracle-db tunel`) o una VPN.
- **Contenedor endurecido**: rotación de logs (`20m` x 3), límite de procesos (`--pids-limit 2048`),
  `--shm-size` adecuado, montaje de scripts de inicialización en solo lectura (`:ro`) y límites de
  RAM/CPU configurables.
- **Permisos locales estrictos**: modo `700`/`600` en Linux y ACL NTFS restringida a tu usuario en
  Windows (`icacls`) sobre configuración, wallets, logs y copias de seguridad.
- **Verificación de descargas**: HTTPS TLS 1.2+ obligatorio, huella GPG oficial de Docker y SHA-256
  del `.deb` en Linux, firma digital Authenticode del instalador de Docker Desktop en Windows, y
  aviso honesto cuando Oracle no publica checksum fijo para los ZIP de SQLcl o SQL Developer.
- **Auditoría real (`oracle-db seguridad`)**: revisa permisos locales, cortafuegos (`ufw` / Windows
  Firewall), posibles fugas en `.Config.Env`, cuentas con contraseñas por defecto
  (`DBA_USERS_WITH_DEFPWD`), usuarios con rol `DBA`, caducidad de contraseñas, `AUDIT_TRAIL`,
  edad de la imagen y pertenencia al grupo `docker` en Linux.

Más detalles y modelo de amenazas en [docs/SEGURIDAD.md](docs/SEGURIDAD.md).

---

## Documentación y pruebas

- [Instalación manual paso a paso (Linux y Windows)](docs/PASOS_MANUALES.md)
- [Solución de problemas](docs/SOLUCION_DE_PROBLEMAS.md)
- [Modelo de seguridad y buenas prácticas](docs/SEGURIDAD.md)
- Pruebas automáticas (ejecutadas en GitHub Actions sobre Ubuntu 24.04 y Windows):
  - `tests/prueba-cli.sh`: comandos, migración multi-instancia, laboratorio SQL, linter y auditoría.
  - `tests/prueba-gui.sh`: flujo completo de ventanas Zenity en modo sencillo, avanzado y avisos.
  - `tests/prueba-windows.ps1`: análisis AST, UTF-8 BOM, validadores, perfiles, cifrado AES-256-HMAC y linter en PowerShell 5.1 y 7.

---

## Aviso legal

Oracle Database Free y Express Edition se distribuyen bajo sus licencias gratuitas de Oracle;
Enterprise y Standard requieren aceptar la licencia en `container-registry.oracle.com`. Docker
Desktop requiere aceptar el *Docker Subscription Service Agreement* (gratuito para uso personal y
educativo). Este proyecto no está afiliado a Oracle ni a Docker y se publica bajo licencia
[MIT](LICENSE).
