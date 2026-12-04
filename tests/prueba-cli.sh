#!/usr/bin/env bash
# =============================================================================
#  Pruebas CLI, seguridad, multi-instancia, laboratorio SQL y cifrado (Linux).
#  Uso: tests/prueba-cli.sh
# =============================================================================
set -uo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fallos=0

ok_test()  { echo "  ✔ $1"; }
bad_test() { echo "  ✘ $1"; fallos=$((fallos + 1)); }
assert_cmd() {
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then ok_test "$desc"; else bad_test "$desc"; fi
}

run_iso() {
  env -u XDG_CONFIG_HOME -u XDG_STATE_HOME -u XDG_DATA_HOME \
    HOME="$tmp/home" NO_COLOR=1 "$raiz/oracle-db.sh" "$@"
}

mkdir -p "$tmp/home"

echo "1) Comandos informativos y utilidades sin Docker"
assert_cmd "--version devuelve 3.0.0" bash -c "\"$raiz/oracle-db.sh\" --version | grep -q 'oracle-db 3.0.0'"
assert_cmd "ayuda se imprime correctamente" "$raiz/oracle-db.sh" ayuda
assert_cmd "versiones lista 26ai y 11g" bash -c "\"$raiz/oracle-db.sh\" versiones | grep -q '11g-xe'"
assert_cmd "chuleta basico funciona offline" bash -c "\"$raiz/oracle-db.sh\" chuleta basico | grep -q 'FROM dual'"
assert_cmd "error 12514 explica el fallo" bash -c "\"$raiz/oracle-db.sh\" error 12514 | grep -q 'ORA-12514'"
assert_cmd "nube muestra opciones sin Docker" bash -c "\"$raiz/oracle-db.sh\" nube | grep -q 'livesql.oracle.com'"

echo "2) Generador de contraseñas y plantillas SQL"
pwd_gen=$(run_iso generar-password 18)
if [[ ${#pwd_gen} -eq 18 && $pwd_gen =~ ^[A-Za-z][A-Za-z0-9_#]+$ && $pwd_gen =~ [A-Z] && $pwd_gen =~ [a-z] && $pwd_gen =~ [0-9] ]]; then
  ok_test "generar-password crea clave fuerte válida de 18 caracteres"
else
  bad_test "generar-password devolvió valor inesperado: $pwd_gen"
fi
run_iso plantillas scott "$tmp/scott.sql" >/dev/null
if [[ -s $tmp/scott.sql ]] && grep -q 'CREATE TABLE emp' "$tmp/scott.sql"; then
  ok_test "plantillas scott genera fichero .sql válido"
else
  bad_test "plantillas scott falló"
fi

echo "3) Laboratorio SQL local sin Docker y 20 ejercicios autocorregidos"
lab_out=$(run_iso laboratorio --db :memory: --exec "SELECT TO_CHAR(TO_DATE('25/12/2026','DD/MM/YYYY'),'YYYY-MM-DD') AS f, NVL(NULL,'OK') AS n FROM dual;")
if grep -q '2026-12-25' <<<"$lab_out" && grep -q 'OK' <<<"$lab_out"; then
  ok_test "laboratorio ejecuta funciones Oracle (TO_CHAR, TO_DATE, NVL, DUAL)"
else
  bad_test "laboratorio falló al ejecutar consulta Oracle"
fi
assert_cmd "ejercicio 17 (subconsulta correlacionada) autocorregido pasa" \
  python3 "$raiz/lib/oracle_lab.py" --db :memory: --comprobar 17 \
  "SELECT e.ename, e.deptno, e.sal FROM emp e WHERE e.sal = (SELECT MAX(e2.sal) FROM emp e2 WHERE e2.deptno = e.deptno) ORDER BY e.deptno, e.ename;"

echo "4) Validador estático y de seguridad para scripts .sql"
cat >"$tmp/inseguro.sql" <<'SQL'
CREATE TABLE demo (nombre VARCHAR(40));
SELECT * FROM demo WHERE nombre = NULL;
DELETE FROM demo;
GRANT DBA TO alumno;
ALTER USER alumno IDENTIFIED BY "ClaveEnTextoClaro1";
SQL
lint_out=$(run_iso validar-sql "$tmp/inseguro.sql" --estricto 2>&1)
lint_rc=$?
if (( lint_rc == 2 )) && grep -q 'DELETE sin clausula WHERE' <<<"$lint_out" && grep -q 'DBA/ALL/SYSDBA' <<<"$lint_out" && grep -q 'IDENTIFIED BY' <<<"$lint_out"; then
  ok_test "validar-sql --estricto detecta DELETE sin WHERE, GRANT DBA y clave literal (rc=2)"
else
  bad_test "validar-sql no detectó todos los riesgos (rc=$lint_rc)"
fi

echo "5) Migración automática desde config único (v2) a multi-instancia (v3) + compose"
mkdir -p "$tmp/home/.config/oracle-db"
chmod 700 "$tmp/home/.config/oracle-db"
cat >"$tmp/home/.config/oracle-db/config" <<'CONF'
ENGINE=engine
IMAGE_KEY=hub-26ai
IMAGE=docker.io/gvenzl/oracle-free:23
DB_EDITION=
CONTAINER_NAME=ora-mig-26
VOLUME_NAME=ora-mig-26-datos
HOST_PORT=1525
BIND_ADDR=127.0.0.1
APP_USER=ALUMNO
RESTART_POLICY=unless-stopped
DD_AUTOSTART=no
EXTRAS=
INSTALL_STAGE=completo
INSTALLED_AT=2026-10-01 10:00
CONF
chmod 600 "$tmp/home/.config/oracle-db/config"

list_out=$(run_iso listar)
if [[ -f "$tmp/home/.config/oracle-db/instancias/ora-mig-26.conf" ]] && grep -q 'ora-mig-26' <<<"$list_out"; then
  ok_test "config único de v2 se migra solo a instancias/ora-mig-26.conf"
else
  bad_test "migración a multi-instancia falló"
fi

run_iso compose "$tmp/docker-compose.yml" >/dev/null
if grep -q '127.0.0.1:1525:1521' "$tmp/docker-compose.yml" && grep -q 'pids_limit: 2048' "$tmp/docker-compose.yml" && grep -q 'max-size: "20m"' "$tmp/docker-compose.yml"; then
  ok_test "compose exporta puertos loopback, pids_limit y rotación de logs"
else
  bad_test "compose no contiene las opciones de endurecimiento esperadas"
fi

echo "6) Auditoría de seguridad detecta permisos inseguros"
chmod 755 "$tmp/home/.config/oracle-db"
sec_out=$(run_iso seguridad 2>&1)
sec_rc=$?
if (( sec_rc == 2 )) && grep -q '\[RIESGO\].*permisos 755' <<<"$sec_out"; then
  ok_test "seguridad marca [RIESGO] (rc=2) cuando el directorio config tiene permisos 755"
else
  bad_test "seguridad no detectó permisos 755 (rc=$sec_rc)"
fi
chmod 700 "$tmp/home/.config/oracle-db"

echo "7) Túnel SSH en modo simulación"
tun_out=$(run_iso --simular tunel alumno@192.168.1.10 1521 1521)
if grep -q 'ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:1521:127.0.0.1:1521 alumno@192.168.1.10' <<<"$tun_out"; then
  ok_test "tunel genera el reenvío SSH cifrado correcto en simulación"
else
  bad_test "tunel no generó la orden esperada"
fi

echo
if (( fallos == 0 )); then
  echo "TODAS LAS PRUEBAS CLI Y DE SEGURIDAD HAN PASADO"
else
  echo "$fallos pruebas han fallado"
  exit 1
fi
