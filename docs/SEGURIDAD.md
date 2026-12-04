# Modelo de seguridad y avisos

Esta herramienta aplica valores seguros por defecto y avisa de forma explícita cuando el usuario
elige una configuración más cómoda pero menos segura (por ejemplo, abrir el puerto a la red,
reutilizar contraseñas o desactivar su caducidad).

---

## Qué garantiza la herramienta

1. **Sin contraseñas en variables de entorno ni en disco**
   - Las contraseñas de `SYS`, `SYSTEM`, `PDBADMIN` y del usuario de trabajo nunca se pasan por
     `-e ORACLE_PWD=...` ni como argumentos de comando (que quedarían visibles en `ps` y
     `docker inspect`).
   - Las imágenes arrancan con una contraseña aleatoria temporal que se sustituye inmediatamente
     por entrada estándar (`stdin`) mediante `sqlplus / as sysdba`.
   - Los ficheros de configuración (`~/.config/oracle-db/` en Linux, `%LOCALAPPDATA%\oracle-db\config\`
     en Windows) y los registros nunca almacenan contraseñas ni Auth Tokens.

2. **Permisos estrictos sobre archivos locales**
   - En Linux: directorios en modo `700` y ficheros de configuración, perfiles remotos, wallets,
     copias de seguridad y registros en modo `600`.
   - En Windows: ACL NTFS aplicada con `icacls` sin herencia y acceso limitado a tu usuario y
     `SYSTEM`.

3. **Aislamiento de red por defecto (`127.0.0.1`)**
   - El puerto 1521 (y EM Express en 5500 si se activa) se publica solo en `127.0.0.1`, de modo
     que ningún otro equipo de tu LAN puede alcanzarlo.

4. **Endurecimiento del contenedor Docker**
   - Rotación de registros (`max-size=20m`, `max-file=3`) para evitar llenar el disco.
   - Límite de procesos (`--pids-limit 2048`).
   - Límites configurables de memoria (`--memory`) y CPU (`--cpus`).
   - Carpeta de scripts de inicialización montada siempre en solo lectura (`:ro`).
   - No se ejecuta con `--privileged`.

5. **Integridad en descargas y copias de seguridad**
   - Todas las descargas exigen HTTPS con TLS 1.2 o superior (`--proto '=https' --tlsv1.2` en
     Linux; `SecurityProtocol = Tls12/Tls13` en PowerShell).
   - En Linux se verifica la huella GPG oficial de Docker (`9DC858229FC7DD38854AE2D88D81803C0EBFCD88`)
     y la suma SHA-256 de Docker Desktop antes de instalarlo.
   - En Windows se comprueba la firma digital Authenticode del instalador de Docker Desktop.
   - Toda copia de seguridad (`oracle-db backup`) genera un archivo `.sha256` que `restaurar`
     comprueba antes de importar. Con `--cifrar` se cifra con AES-256-CBC PBKDF2 (200.000
     iteraciones; en Windows además autenticado con HMAC-SHA256).

---

## Riesgos que la herramienta NO elimina sola (y cuándo avisa)

Conviene conocer estos límites reales:

- **Tráfico TCP sin cifrar en el puerto 1521**: el listener estándar de Oracle sobre TCP no cifra
  credenciales ni consultas. En `127.0.0.1` no sale del equipo; si expones `0.0.0.0` o una IP LAN,
  los datos viajan en claro.
  **Solución recomendada**: mantén `127.0.0.1` en el servidor y conéctate desde otro equipo con un
  túnel SSH cifrado:
  ```bash
  oracle-db tunel usuario@ip-servidor 1521 1521
  ```
- **Grupo `docker` en Linux (Docker Engine)**: pertenecer al grupo `docker` permite montar `/` en
  un contenedor y equivale a acceso `root` local. La herramienta avisa al añadirte y en `seguridad`.
  Docker Desktop reduce esa superficie ejecutando el demonio dentro de una VM aislada.
- **Perfil `PERFIL_PRACTICAS` frente a `PERFIL_SEGURO`**: el modo sencillo crea `PERFIL_PRACTICAS`
  con `PASSWORD_LIFE_TIME UNLIMITED` para que la contraseña no caduque a mitad de curso. Para
  entornos profesionales usa el modo avanzado y elige `PERFIL_SEGURO` (caducidad a 90 días, bloqueo
  tras 5 intentos fallidos y tiempo máximo de inactividad de 60 minutos).
- **Copias de seguridad sin `--cifrar`**: un `.dmp` o `.tar.gz` sin cifrar contiene tus tablas en
  claro en disco (aunque con permisos `600` / ACL de usuario). Usa `--cifrar` si la copia va a salir
  de tu equipo o contiene datos sensibles.
- **ZIPs de Oracle sin SHA-256 oficial**: Oracle no ofrece un fichero de sumas SHA-256 fijo para
  `sqlcl-latest.zip` ni para `sqldeveloper`. La herramienta lo advierte antes de descargarlos y
  mantiene HTTPS TLS 1.2+ contra `download.oracle.com`.
- **Contenedor con `setuid` en el binario `oracle`**: el motor Oracle utiliza los bits `setuid`/`setgid`
  propios del binario `oracle` (`-rwsr-s--x`), por lo que no se aplica `no-new-privileges` al
  contenedor para no romper el arranque de la base de datos.

---

## Auditoría integrada

Ejecuta en cualquier momento (Linux o Windows):

```bash
oracle-db seguridad
```

Inspecciona cinco bloques reales y devuelve código `0` si no hay riesgos críticos o `2` si detecta
algún `[RIESGO]`:

1. Permisos locales (`700`/`600` o ACL NTFS) y copias sin cifrar.
2. Dirección de escucha y estado del cortafuegos (`ufw` en Linux, Windows Defender Firewall en Windows).
3. Fugas de contraseñas en `.Config.Env`, modo `--privileged`, límites de RAM/PIDs, rotación de logs
   y antigüedad de la imagen.
4. Seguridad interna de Oracle: `DBA_USERS_WITH_DEFPWD`, usuarios personalizados con rol `DBA`,
   perfil de caducidad de contraseñas, `AUDIT_TRAIL`, `REMOTE_OS_AUTHENT` y `OS_ROLES`.
5. Pertenencia al grupo `docker` (Linux).

Además, antes de ejecutar cualquier script `.sql` descargado o propio puedes pasarlo por el
analizador estático (no necesita servidor):

```bash
oracle-db validar-sql mi_script.sql --estricto
```
