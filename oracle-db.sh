#!/usr/bin/env bash
# =============================================================================
#  oracle-db.sh — Instalador, gestor DBA y caja de herramientas de Oracle DB
#  para Linux (Ubuntu, Debian, Mint, Pop!_OS y cualquier distro con Docker).
#
#  Versiones en Docker: 26ai y 23ai Free; 21c, 18c y 11g XE; 19c y 21c
#  Enterprise/Standard; o cualquier otra etiqueta disponible.
#
#  Modo sin instalacion / pocos recursos: laboratorio SQL local (<15 MB RAM),
#  20 ejercicios autocorregidos, validador de scripts .sql, conexiones remotas
#  (Oracle Cloud Wallet / servidores de clase), tunel SSH, chuleta y errores ORA.
#
#  Uso:
#     ./oracle-db.sh                         Panel (GUI si hay escritorio)
#     ./oracle-db.sh instalar                Asistente (modo sencillo o avanzado)
#     ./oracle-db.sh laboratorio             Practicar SQL Oracle sin Docker
#     ./oracle-db.sh seguridad               Auditoria de seguridad
#     ./oracle-db.sh ayuda                   Lista completa de comandos
#
#  Licencia: MIT
# =============================================================================
set -Eeuo pipefail

readonly APP_VERSION="3.0.0"
readonly APP_CMD="oracle-db"
readonly APP_NAME="Oracle Database (Docker)"
readonly LEGACY_CMD="oracle23ai"

# --- Rutas (estandar XDG) ----------------------------------------------------
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/$APP_CMD"
INSTANCES_DIR="$CONFIG_DIR/instancias"
REMOTES_DIR="$CONFIG_DIR/remotos"
ACTIVE_FILE="$CONFIG_DIR/actual"
LEGACY_CONFIG_FILE="$CONFIG_DIR/config"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/$APP_CMD"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/$APP_CMD"
BACKUPS_DIR="$DATA_DIR/backups"
APPS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
BIN_DIR="$HOME/.local/bin"
CONFIG_FILE=""
INFO_FILE="$CONFIG_DIR/conexion.txt"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd || pwd)"

# --- Descargas oficiales -----------------------------------------------------
readonly DOCKER_GPG_FPR="9DC858229FC7DD38854AE2D88D81803C0EBFCD88"
readonly DD_DEB_URL="https://desktop.docker.com/linux/main/amd64/docker-desktop-amd64.deb"
readonly DD_SUMS_URL="https://desktop.docker.com/linux/main/amd64/checksums.txt"
readonly SQLCL_URL="https://download.oracle.com/otn_software/java/sqldeveloper/sqlcl-latest.zip"
readonly SQLDEV_URL="https://download.oracle.com/otn_software/java/sqldeveloper/sqldeveloper-24.3.1.347.1826-no-jre.zip"
readonly DBEAVER_DEB_URL="https://dbeaver.io/files/dbeaver-ce_latest_amd64.deb"
readonly ORACLE_REGISTRY="container-registry.oracle.com"
readonly OCI_STORAGE_HOST="objectstorage.us-phoenix-1.oraclecloud.com"

# --- Requisitos --------------------------------------------------------------
readonly RAM_LOW_MB=1600 RAM_MIN_MB=3500 RAM_REC_MB=7000
readonly DISK_LOW_GB=3 DISK_MIN_GB=15 DISK_REC_GB=25
readonly PROFILE_PRACTICE="PERFIL_PRACTICAS"
readonly PROFILE_SECURE="PERFIL_SEGURO"

# --- Versiones ofrecidas: clave|descripcion ----------------------------------
readonly VERSION_LIST=(
  "26ai|Oracle AI Database 26ai Free (23.26.x) - recomendada"
  "23ai|Oracle Database 23ai Free (23.9)"
  "21c-xe|Oracle Database 21c Express Edition (XE)"
  "18c-xe|Oracle Database 18c Express Edition (XE)"
  "11g-xe|Oracle Database 11g Express Edition (XE) - ligera, sin PDB (~0,3 GB)"
  "19c-ee|Oracle Database 19c Enterprise / Standard - requiere cuenta Oracle"
  "21c-ee|Oracle Database 21c Enterprise / Standard - requiere cuenta Oracle"
  "otra|Otra version o etiqueta concreta (ver todas las disponibles)"
)

# --- Imagenes por version: version|clave|imagen|descripcion|descarga ---------
readonly IMAGE_CATALOG=(
  "26ai|oficial-26ai|container-registry.oracle.com/database/free:latest|Oracle oficial - completa|3,5 GB"
  "26ai|oficial-26ai-lite|container-registry.oracle.com/database/free:latest-lite|Oracle oficial - lite|0,9 GB"
  "26ai|hub-26ai|docker.io/gvenzl/oracle-free:23|Docker Hub (gvenzl)|1,1 GB"
  "26ai|hub-26ai-full|docker.io/gvenzl/oracle-free:23-full|Docker Hub (gvenzl) - full|2,1 GB"
  "26ai|hub-26ai-slim|docker.io/gvenzl/oracle-free:23-slim|Docker Hub (gvenzl) - slim (bajo consumo)|0,8 GB"
  "23ai|oficial-23ai|container-registry.oracle.com/database/free:23.9.0.0|Oracle oficial - completa|3,4 GB"
  "23ai|oficial-23ai-lite|container-registry.oracle.com/database/free:23.9.0.0-lite|Oracle oficial - lite|0,8 GB"
  "23ai|hub-23ai|docker.io/gvenzl/oracle-free:23.9|Docker Hub (gvenzl)|1 GB"
  "23ai|hub-23ai-full|docker.io/gvenzl/oracle-free:23.9-full|Docker Hub (gvenzl) - full|2 GB"
  "23ai|hub-23ai-slim|docker.io/gvenzl/oracle-free:23.9-slim|Docker Hub (gvenzl) - slim (bajo consumo)|0,7 GB"
  "21c-xe|oficial-21c-xe|container-registry.oracle.com/database/express:21.3.0-xe|Oracle oficial|3,5 GB"
  "21c-xe|hub-21c-xe|docker.io/gvenzl/oracle-xe:21|Docker Hub (gvenzl)|1,4 GB"
  "21c-xe|hub-21c-xe-full|docker.io/gvenzl/oracle-xe:21-full|Docker Hub (gvenzl) - full|3,1 GB"
  "21c-xe|hub-21c-xe-slim|docker.io/gvenzl/oracle-xe:21-slim|Docker Hub (gvenzl) - slim|0,7 GB"
  "18c-xe|oficial-18c-xe|container-registry.oracle.com/database/express:18.4.0-xe|Oracle oficial|2,9 GB"
  "18c-xe|hub-18c-xe|docker.io/gvenzl/oracle-xe:18|Docker Hub (gvenzl)|1,4 GB"
  "18c-xe|hub-18c-xe-full|docker.io/gvenzl/oracle-xe:18-full|Docker Hub (gvenzl) - full|3,3 GB"
  "18c-xe|hub-18c-xe-slim|docker.io/gvenzl/oracle-xe:18-slim|Docker Hub (gvenzl) - slim|0,8 GB"
  "11g-xe|hub-11g-xe|docker.io/gvenzl/oracle-xe:11|Docker Hub (gvenzl) - ligera|0,3 GB"
  "11g-xe|hub-11g-xe-full|docker.io/gvenzl/oracle-xe:11-full|Docker Hub (gvenzl) - full|0,4 GB"
  "19c-ee|oficial-19c-ee|container-registry.oracle.com/database/enterprise:19.3.0.0|Oracle oficial - Enterprise Edition|unos 3 GB"
  "19c-ee|oficial-19c-se2|container-registry.oracle.com/database/enterprise:19.3.0.0|Oracle oficial - Standard Edition 2|unos 3 GB"
  "21c-ee|oficial-21c-ee|container-registry.oracle.com/database/enterprise:21.3.0.0|Oracle oficial - Enterprise Edition|unos 3,5 GB"
  "21c-ee|oficial-21c-se2|container-registry.oracle.com/database/enterprise:21.3.0.0|Oracle oficial - Standard Edition 2|unos 3,5 GB"
)

readonly REPO_LIST=(
  "free-oficial|container-registry.oracle.com/database/free|Oracle oficial - Free: 23ai y 26ai"
  "xe-oficial|container-registry.oracle.com/database/express|Oracle oficial - Express Edition: 18c y 21c"
  "free-hub|docker.io/gvenzl/oracle-free|Docker Hub (gvenzl) - Free: 23ai y 26ai"
  "xe-hub|docker.io/gvenzl/oracle-xe|Docker Hub (gvenzl) - Express Edition: 11g, 18c y 21c"
  "ee-oficial|container-registry.oracle.com/database/enterprise|Oracle oficial - Enterprise y Standard (requiere cuenta)"
  "manual|-|Escribir la referencia de imagen a mano"
)

readonly CONFLICTS_DESKTOP=(docker.io docker-cli podman-docker)
readonly CONFLICTS_ENGINE=(docker.io docker-cli docker-compose docker-compose-v2 docker-doc docker-buildx podman-docker containerd runc)

readonly PWD_RULES="8 a 30 caracteres, empezar por letra, al menos una mayuscula, una minuscula y un numero. Solo letras sin tildes, numeros, _ y #."

# --- Perfil de la imagen elegida (lo rellena image_profile) ------------------
DB_VERSION=""
DB_LABEL=""
DB_FAMILY=""
CDB_NAME=""
PDB_NAME=""
DB_SERVICE=""
DATA_PATH="/opt/oracle/oradata"
INIT_DEST="/container-entrypoint-initdb.d"
PWD_STYLE="oficial"
HAS_DEV_ROLE=0
HAS_EM_EXPRESS=0
NEEDS_LOGIN=0
DB_EDITION=""
FIRST_TIMEOUT=1800
FIRST_HINT="entre 2 y 15 minutos"
VM_MEM_MIN_MB=2800

# --- Estado de ejecucion -----------------------------------------------------
DRY_RUN=0
UI_MODE="auto"          # auto | gui | tui | texto
INSTALL_MODE=""         # sencillo | avanzado | bajo-consumo
TARGET_INSTANCE=""      # --instancia / -i
GUI_READY=0
GUI_FD=""
GUI_FIFO=""
GUI_PROGRESS_PID=""
GUI_BUSY=0
GUI_STEP_TEXT=""
GUI_INFO_PID=""
SUDO=(sudo)
ORACLE_PREF=""
CLI_IMAGE=""
CLI_NAME=""
CLI_PORT=""
CLI_BIND=""
CLI_MEM=""
CLI_CPUS=""
CLI_SHM=""
CLI_CHARSET=""
CLI_TZ=""
CLI_USER=""
CLI_ROLE=""
CLI_PROFILE=""
CLI_QUOTA=""
CLI_INIT_DIR=""
CLI_ENGINE=""
ENCRYPT_BACKUP=0
AUTO_YES=0
STOP_ALL=0
EXPORT_COMPOSE_AFTER=0
LOW_RESOURCE_MODE=0
SUDO_READY=0
SUDO_KEEPALIVE_PID=""
APT_UPDATED=0
TMP_DIR=""
APT_TMP_DIR=""
LOG_FILE=""
NEEDS_RELOGIN=0
DOCKER_GROUP_ADDED=0
STEP_N=0
STEP_TOTAL=0
DOCKER=(docker)
UI_W=76
UI_H=20
MIGRATED=0

# --- Configuracion de la instancia activa (nunca contraseñas) ----------------
ENGINE=""
IMAGE_KEY=""
IMAGE=""
CONTAINER_NAME=""
VOLUME_NAME=""
DATA_IS_BIND=0
HOST_PORT="1521"
BIND_ADDR="127.0.0.1"
EM_PORT=""
APP_USER=""
USER_ROLE="desarrollador"      # desarrollador | lectura | dba
DB_PROFILE="$PROFILE_PRACTICE" # PERFIL_PRACTICAS | PERFIL_SEGURO
USER_QUOTA="UNLIMITED"
CUSTOM_TS=""
CHARSET="AL32UTF8"
TZ_NAME=""
MEM_LIMIT=""
CPU_LIMIT=""
SHM_SIZE="1g"
PIDS_LIMIT="2048"
INIT_DIR=""
RESTART_POLICY="unless-stopped"
DD_AUTOSTART="no"
EXTRAS=""
INSTALL_STAGE=""
INSTALLED_AT=""
EXISTING_ACTION=""
EXISTING_IMAGE=""
REMOVE_CONFLICTS=()
PREV_VERSION=""
ADMIN_PWD=""
APP_PWD=""
REG_USER=""
REG_TOKEN=""
CONTAINER_SINCE=0

readonly CONFIG_KEYS=(
  ENGINE IMAGE_KEY IMAGE DB_EDITION CONTAINER_NAME VOLUME_NAME DATA_IS_BIND
  HOST_PORT BIND_ADDR EM_PORT APP_USER USER_ROLE DB_PROFILE USER_QUOTA CUSTOM_TS
  CHARSET TZ_NAME MEM_LIMIT CPU_LIMIT SHM_SIZE PIDS_LIMIT INIT_DIR
  RESTART_POLICY DD_AUTOSTART EXTRAS INSTALL_STAGE INSTALLED_AT
)

# =============================================================================
#  Salida por pantalla y registro
# =============================================================================
setup_output() {
  if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
    C_RESET=$'\e[0m'; C_BOLD=$'\e[1m'; C_DIM=$'\e[2m'
    C_RED=$'\e[31m'; C_GREEN=$'\e[32m'; C_YELLOW=$'\e[33m'; C_BLUE=$'\e[34m'; C_CYAN=$'\e[36m'
  else
    C_RESET=""; C_BOLD=""; C_DIM=""; C_RED=""; C_GREEN=""; C_YELLOW=""; C_BLUE=""; C_CYAN=""
  fi
  if [[ $(locale charmap 2>/dev/null) == "UTF-8" ]]; then
    S_OK="✔"; S_ERR="✘"; S_WARN="⚠"; S_INFO="➜"; S_RULE="════════════════════════════════════════════════════════════"
  else
    S_OK="[OK]"; S_ERR="[X]"; S_WARN="[!]"; S_INFO="->"; S_RULE="============================================================"
  fi
}

log() {
  if [[ -n $LOG_FILE ]]; then printf '[%(%F %T)T] %s\n' -1 "$*" >>"$LOG_FILE"; fi
  return 0
}
info() { printf '%s %s\n' "${C_BLUE}${S_INFO}${C_RESET}" "$*"; log "INFO  $*"; gui_note "$*"; }
ok()   { printf '%s %s\n' "${C_GREEN}${S_OK}${C_RESET}" "$*"; log "OK    $*"; gui_note "$S_OK $*"; }
warn() { printf '%s %s\n' "${C_YELLOW}${S_WARN}${C_RESET}" "$*" >&2; log "AVISO $*"; gui_note "$S_WARN $*"; }
err()  { printf '%s %s\n' "${C_RED}${S_ERR}${C_RESET}" "$*" >&2; log "ERROR $*"; gui_note "$S_ERR $*"; }

die() {
  err "$*"
  if [[ -n $LOG_FILE ]]; then printf '  %s\n' "Registro completo: $LOG_FILE" >&2; fi
  gui_error "$*"
  exit 1
}

step() {
  STEP_N=$((STEP_N + 1))
  printf '\n%s\n' "${C_BOLD}${C_CYAN}[$STEP_N/$STEP_TOTAL] $*${C_RESET}"
  log "==== [$STEP_N/$STEP_TOTAL] $*"
  GUI_STEP_TEXT="[$STEP_N/$STEP_TOTAL] $*"
  gui_progress_send "$(( (STEP_N - 1) * 100 / STEP_TOTAL ))" "# $GUI_STEP_TEXT"
}

init_log() {
  mkdir -p "$STATE_DIR"
  chmod 700 "$STATE_DIR" 2>/dev/null || true
  if [[ ${2:-} == anexar ]]; then
    LOG_FILE="$STATE_DIR/$1.log"
    [[ -e $LOG_FILE ]] || install -m 600 /dev/null "$LOG_FILE"
  else
    LOG_FILE="$STATE_DIR/$1-$(date +%Y%m%d-%H%M%S).log"
    install -m 600 /dev/null "$LOG_FILE"
  fi
  log "---- $APP_CMD $APP_VERSION · $(uname -srm) · simulacion=$DRY_RUN"
}

show_log_tail() {
  [[ -n $LOG_FILE && -s $LOG_FILE ]] || return 0
  printf '%s\n' "${C_DIM}   --- ultimas lineas del registro ($LOG_FILE) ---" >&2
  tail -n 15 "$LOG_FILE" | sed 's/^/   /' >&2
  printf '%s\n' "   ---${C_RESET}" >&2
}

on_error() {
  local rc=$? line="${1:-?}"
  (( BASH_SUBSHELL == 0 )) || return 0
  log "ERR codigo=$rc linea=$line orden=${BASH_COMMAND}"
  err "Se ha producido un error inesperado (codigo $rc, linea $line)."
  if [[ -n $LOG_FILE ]]; then err "Revisa el registro: $LOG_FILE"; fi
  gui_error "Se ha producido un error inesperado (codigo $rc, linea $line)."
  return 0
}

on_interrupt() {
  printf '\n' >&2
  err "Interrumpido por el usuario."
  exit 130
}

cleanup() {
  gui_progress_close
  if [[ -n $GUI_INFO_PID ]]; then kill "$GUI_INFO_PID" 2>/dev/null || true; fi
  if [[ -n $SUDO_KEEPALIVE_PID ]]; then kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true; fi
  if [[ -n $TMP_DIR && -d $TMP_DIR ]]; then rm -rf -- "$TMP_DIR"; fi
  if [[ -n $APT_TMP_DIR && -d $APT_TMP_DIR ]]; then rm -rf -- "$APT_TMP_DIR"; fi
  if [[ -t 1 ]]; then tput cnorm 2>/dev/null || true; fi
  ADMIN_PWD=""; APP_PWD=""; REG_TOKEN=""
  return 0
}

make_tmp() {
  if [[ -z $TMP_DIR ]]; then
    TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/$APP_CMD.XXXXXX")
    chmod 700 "$TMP_DIR"
  fi
  return 0
}

fmt_time() { printf '%dm %02ds' $(($1 / 60)) $(($1 % 60)); }

quote_cmd() {
  local a out=""
  for a in "$@"; do out+="$(printf '%q' "$a") "; done
  printf '%s' "${out% }"
}

run() {
  local desc="$1"; shift
  if (( DRY_RUN )); then
    printf '%s %s\n      %s\n' "${C_DIM}[simulacion]${C_RESET}" "$desc" "${C_DIM}\$ $(quote_cmd "$@")${C_RESET}"
    log "SIMULA $desc: $(quote_cmd "$@")"
    return 0
  fi
  log "EJECUTA $desc: $(quote_cmd "$@")"
  gui_note "$desc..."
  local rc=0 out="${LOG_FILE:-/dev/null}"
  if [[ -t 1 ]]; then
    "$@" >>"$out" 2>&1 </dev/null &
    local pid=$! i=0 frames='|/-\'
    tput civis 2>/dev/null || true
    while kill -0 "$pid" 2>/dev/null; do
      printf '\r %s %s ' "${C_CYAN}${frames:i++%4:1}${C_RESET}" "$desc"
      sleep 0.2
    done
    wait "$pid" || rc=$?
    tput cnorm 2>/dev/null || true
    printf '\r\e[K'
  else
    "$@" >>"$out" 2>&1 </dev/null || rc=$?
  fi
  if (( rc == 0 )); then
    ok "$desc"
  else
    err "$desc: ha fallado (codigo $rc)"
    show_log_tail
  fi
  return "$rc"
}

wait_for() {
  local desc="$1" timeout="$2"; shift 2
  if (( DRY_RUN )); then printf '%s %s\n' "${C_DIM}[simulacion]${C_RESET}" "$desc"; return 0; fi
  local start=$SECONDS i=0 frames='|/-\'
  while ! "$@"; do
    if (( SECONDS - start >= timeout )); then
      [[ -t 1 ]] && printf '\r\e[K'
      return 1
    fi
    if [[ -t 1 ]]; then
      printf '\r\e[K %s %s (%s)' "${C_CYAN}${frames:i++%4:1}${C_RESET}" "$desc" "$(fmt_time $((SECONDS - start)))"
    fi
    gui_note "$desc ($(fmt_time $((SECONDS - start))))"
    sleep 3
  done
  [[ -t 1 ]] && printf '\r\e[K'
  ok "$desc"
}

# Descarga por HTTPS (TLS 1.2+ obligatorio, sin degradacion a HTTP)
download() {
  if (( DRY_RUN )); then
    printf '%s descargar %s\n' "${C_DIM}[simulacion]${C_RESET}" "$1"
    return 0
  fi
  log "DESCARGA $1 -> $2"
  if [[ -t 2 ]]; then
    curl -fL --proto '=https' --tlsv1.2 --retry 3 --retry-delay 3 --connect-timeout 20 --progress-bar -o "$2" "$1"
  else
    curl -fsSL --proto '=https' --tlsv1.2 --retry 3 --retry-delay 3 --connect-timeout 20 -o "$2" "$1"
  fi
}

# =============================================================================
#  Interfaz: zenity (GUI), whiptail (TUI) o texto
# =============================================================================
gui_available() { command -v zenity >/dev/null 2>&1 && [[ -n ${WAYLAND_DISPLAY:-}${DISPLAY:-} ]]; }

ui_init() {
  if [[ $UI_MODE == auto ]]; then
    if gui_available; then UI_MODE="gui"; else UI_MODE="tui"; fi
  fi
  if [[ $UI_MODE == gui ]]; then
    if gui_available; then
      gui_setup
      return 0
    fi
    warn "No hay escritorio grafico o falta zenity: se usan ventanas de terminal."
    UI_MODE="tui"
  fi
  if [[ $UI_MODE == tui ]]; then
    local lines=0 cols=0
    if command -v whiptail >/dev/null 2>&1 && [[ -t 0 && -t 2 ]]; then
      lines=$(tput lines 2>/dev/null || echo 0)
      cols=$(tput cols 2>/dev/null || echo 0)
    fi
    if (( lines >= 20 && cols >= 70 )); then return 0; fi
    UI_MODE="texto"
  fi
  return 0
}

strip_ansi() { sed 's/\x1b\[[0-9;]*[A-Za-z]//g'; }

zen() { zenity "$@" 2>/dev/null; }

gui_setup() {
  (( GUI_READY )) && return 0
  GUI_READY=1
  make_tmp
  cat >"$TMP_DIR/pedir-contrasena.sh" <<'EOF'
#!/bin/sh
exec zenity --entry --hide-text --title="Contraseña de administrador" --width=480 \
  --text="El instalador de Oracle Database necesita la contraseña de tu usuario del sistema (sudo) para instalar paquetes." \
  --ok-label="Aceptar" --cancel-label="Cancelar" 2>/dev/null
EOF
  chmod 700 "$TMP_DIR/pedir-contrasena.sh"
  export SUDO_ASKPASS="$TMP_DIR/pedir-contrasena.sh"
  SUDO=(sudo -A)
  return 0
}

gui_list_height() {
  local lines=0 line h
  while IFS= read -r line; do lines=$((lines + 1 + ${#line} / 80)); done <<<"$1"
  h=$((170 + lines * 22 + $2 * 38))
  if (( h > 720 )); then h=720; fi
  if (( h < 280 )); then h=280; fi
  printf '%s' "$h"
}

gui_progress_open() {
  [[ $UI_MODE == gui ]] || return 0
  if [[ -n $GUI_FD ]]; then gui_progress_send "# $1"; return 0; fi
  make_tmp
  GUI_FIFO="$TMP_DIR/progreso-$RANDOM"
  mkfifo -m 600 "$GUI_FIFO"
  local opts=(--progress --title="$APP_NAME" --text="$1" --width=640 --no-cancel --auto-close)
  [[ ${2:-} == pulsate ]] && opts+=(--pulsate)
  zen "${opts[@]}" <"$GUI_FIFO" >/dev/null &
  GUI_PROGRESS_PID=$!
  exec {GUI_FD}>"$GUI_FIFO"
  return 0
}

gui_progress_send() {
  [[ -n $GUI_FD ]] || return 0
  kill -0 "$GUI_PROGRESS_PID" 2>/dev/null || return 0
  ( printf '%s\n' "$@" >&"$GUI_FD" ) 2>/dev/null || true
  return 0
}

gui_progress_close() {
  [[ -n $GUI_FD ]] || return 0
  gui_progress_send 100
  exec {GUI_FD}>&-
  GUI_FD=""
  sleep 0.2
  kill "$GUI_PROGRESS_PID" 2>/dev/null || true
  wait "$GUI_PROGRESS_PID" 2>/dev/null || true
  rm -f "$GUI_FIFO"
  return 0
}

gui_note() {
  [[ -n $GUI_FD ]] || return 0
  local msg="${1//$'\n'/ }"
  if [[ -n $GUI_STEP_TEXT ]]; then
    gui_progress_send "# $GUI_STEP_TEXT\\n$msg"
  else
    gui_progress_send "# $msg"
  fi
}

gui_show_text() {
  printf '%s\n' "$2" | zen --text-info --title="$1" --width=880 --height=580 --font="Monospace 10" \
    --ok-label="Aceptar" --cancel-label="Cerrar" >/dev/null || true
}

gui_show_file() {
  zen --text-info --title="$1" --filename="$2" --width=920 --height=600 --font="Monospace 9" \
    --ok-label="Aceptar" --cancel-label="Cerrar" >/dev/null || true
}

gui_error() {
  [[ $UI_MODE == gui && -z ${GUI_QUIET_ERRORS:-} ]] || return 0
  gui_progress_close
  local msg="$1" btn="" args=(--error --title="$APP_NAME" --no-markup --width=580 --ok-label="Cerrar")
  if [[ -n $LOG_FILE && -f $LOG_FILE ]]; then
    msg+=$'\n\n'"Registro: $LOG_FILE"
    args+=(--extra-button="Ver registro")
  fi
  btn=$(zen "${args[@]}" --text="$msg") || true
  if [[ $btn == "Ver registro" ]]; then gui_show_file "Registro" "$LOG_FILE"; fi
  return 0
}

open_in_terminal() {
  local title="$1" self script
  shift
  self=$(readlink -f "${BASH_SOURCE[0]}")
  # shellcheck disable=SC2016
  script='"$0" --tui "$@"; echo; read -r -p "Pulsa Enter para cerrar esta ventana... " _'
  if command -v gnome-terminal >/dev/null 2>&1; then
    gnome-terminal --title="$title" -- bash -c "$script" "$self" "$@" >/dev/null 2>&1 &
  elif command -v ptyxis >/dev/null 2>&1; then
    ptyxis --title="$title" -- bash -c "$script" "$self" "$@" >/dev/null 2>&1 &
  elif command -v konsole >/dev/null 2>&1; then
    konsole -p tabtitle="$title" -e bash -c "$script" "$self" "$@" >/dev/null 2>&1 &
  elif command -v xfce4-terminal >/dev/null 2>&1; then
    xfce4-terminal --title="$title" -e "bash -c $(printf '%q' "$script") $(printf '%q' "$self") $(quote_cmd "$@")" >/dev/null 2>&1 &
  elif command -v x-terminal-emulator >/dev/null 2>&1; then
    x-terminal-emulator -e bash -c "$script" "$self" "$@" >/dev/null 2>&1 &
  elif command -v xterm >/dev/null 2>&1; then
    xterm -T "$title" -e bash -c "$script" "$self" "$@" >/dev/null 2>&1 &
  else
    ui_msg "No hay terminal" "No se encontro un emulador de terminal. Abre uno y ejecuta: $APP_CMD $*"
  fi
  return 0
}

ui_done() {
  if [[ $UI_MODE == gui ]]; then ui_msg "Hecho" "$1"; fi
  return 0
}

ui_backtitle() {
  local t="$APP_NAME · v$APP_VERSION"
  (( DRY_RUN )) && t+=" · MODO SIMULACION"
  printf '%s' "$t"
}

ui_dims() {
  local text="$1" extra="${2:-7}" cols lines line len wrap
  cols=$(tput cols 2>/dev/null || echo 80)
  lines=$(tput lines 2>/dev/null || echo 24)
  UI_W=$((cols - 4))
  if (( UI_W > 78 )); then UI_W=78; fi
  wrap=$((UI_W - 6))
  UI_TEXT=0
  while IFS= read -r line; do
    len=${#line}
    UI_TEXT=$((UI_TEXT + (len == 0 ? 1 : (len + wrap - 1) / wrap)))
  done <<<"$text"
  UI_MAXH=$((lines - 1))
  UI_H=$((UI_TEXT + extra))
  if (( UI_H > UI_MAXH )); then UI_H=$UI_MAXH; fi
  return 0
}

wt() { whiptail --backtitle "$(ui_backtitle)" "$@" 3>&1 1>&2 2>&3; }

ui_msg() {
  case $UI_MODE in
    gui)
      zen --info --title="$1" --text="$2" --no-markup --width=600 --ok-label="Aceptar" || true ;;
    tui)
      ui_dims "$2" 7
      whiptail --backtitle "$(ui_backtitle)" --title "$1" --ok-button "Aceptar" \
        --msgbox "$2" "$UI_H" "$UI_W" >&2 || true ;;
    *)
      printf '\n%s\n%s\n' "${C_BOLD}-- $1 --${C_RESET}" "$2" >&2 ;;
  esac
  return 0
}

ui_warn() {
  case $UI_MODE in
    gui)
      zen --warning --title="$1" --text="$2" --no-markup --width=600 --ok-label="Entendido" || true ;;
    tui)
      ui_dims "$2" 7
      whiptail --backtitle "$(ui_backtitle)" --title "AVISO: $1" --ok-button "Entendido" \
        --msgbox "$2" "$UI_H" "$UI_W" >&2 || true ;;
    *)
      printf '\n%s\n%s\n' "${C_YELLOW}${C_BOLD}AVISO: $1${C_RESET}" "$2" >&2 ;;
  esac
  return 0
}

ui_busy_start() {
  case $UI_MODE in
    gui)
      if [[ -z $GUI_FD ]]; then GUI_BUSY=1; gui_progress_open "$1" pulsate; else gui_note "$1"; fi ;;
    tui)
      ui_dims "$1" 5
      whiptail --backtitle "$(ui_backtitle)" --title "Un momento" --infobox "$1" "$UI_H" "$UI_W" >&2 || true ;;
    *)
      printf '%s\n' "$1" >&2 ;;
  esac
  return 0
}

ui_busy_stop() {
  if (( GUI_BUSY )); then GUI_BUSY=0; gui_progress_close; fi
  return 0
}

ui_yesno() {
  local def="${3:-si}" extra=()
  if (( AUTO_YES )); then
    [[ $def == si ]]
    return $?
  fi
  case $UI_MODE in
    gui)
      [[ $def == no ]] && extra=(--default-cancel)
      zen --question --title="$1" --text="$2" --no-markup --width=600 \
        --ok-label="${UI_YES:-Sí}" --cancel-label="${UI_NO:-No}" "${extra[@]}"
      return $? ;;
    tui)
      [[ $def == no ]] && extra=(--defaultno)
      ui_dims "$2" 7
      whiptail --backtitle "$(ui_backtitle)" --title "$1" --yes-button "${UI_YES:-Sí}" --no-button "${UI_NO:-No}" \
        "${extra[@]}" --yesno "$2" "$UI_H" "$UI_W" >&2
      return $? ;;
  esac
  local hint ans
  if [[ $def == no ]]; then hint="s/N"; else hint="S/n"; fi
  printf '\n%s\n%s\n%s ' "${C_BOLD}$1${C_RESET}" "$2" "¿Sí o no? [$hint]:" >&2
  IFS= read -r ans || ans=""
  ans="${ans,,}"
  ans="${ans:-${def:0:1}}"
  [[ $ans == s* || $ans == y* ]]
}

ui_input() {
  case $UI_MODE in
    gui)
      zen --entry --title="$1" --text="$2" --entry-text="$3" --width=560 \
        --ok-label="Aceptar" --cancel-label="Cancelar"
      return ;;
    tui)
      ui_dims "$2" 8
      wt --title "$1" --ok-button "Aceptar" --cancel-button "Cancelar" --inputbox "$2" "$UI_H" "$UI_W" "$3"
      return ;;
  esac
  local ans
  printf '\n%s\n%s\n%s ' "${C_BOLD}$1${C_RESET}" "$2" "Respuesta${3:+ [$3]}:" >&2
  IFS= read -r ans || return 1
  printf '%s' "${ans:-$3}"
}

ui_password() {
  case $UI_MODE in
    gui)
      zen --entry --hide-text --title="$1" --text="$2" --width=560 \
        --ok-label="Aceptar" --cancel-label="Cancelar"
      return ;;
    tui)
      ui_dims "$2" 8
      wt --title "$1" --ok-button "Aceptar" --cancel-button "Cancelar" --passwordbox "$2" "$UI_H" "$UI_W"
      return ;;
  esac
  local ans
  printf '\n%s\n%s\n%s ' "${C_BOLD}$1${C_RESET}" "$2" "Contraseña (oculta):" >&2
  if [[ -t 0 ]]; then
    IFS= read -r -s ans || return 1
    printf '\n' >&2
  else
    IFS= read -r ans || return 1
  fi
  printf '%s' "$ans"
}

ui_menu() {
  local title="$1" text="$2" def="$3"; shift 3
  local n=$(($# / 2)) list
  case $UI_MODE in
    gui)
      local rows=() found=0
      while (( $# )); do
        if [[ $1 == "$def" ]]; then rows+=(TRUE); found=1; else rows+=(FALSE); fi
        rows+=("$1" "$2")
        shift 2
      done
      (( found )) || rows[0]=TRUE
      zen --list --radiolist --title="$title" --text="$text" --width=720 --height="$(gui_list_height "$text" "$n")" \
        --column="✓" --column="clave" --column="Opción" --hide-column=2 --print-column=2 --hide-header \
        --ok-label="Aceptar" --cancel-label="Cancelar" "${rows[@]}"
      return ;;
    tui)
      ui_dims "$text" $((n + 7))
      list=$((UI_H - UI_TEXT - 7))
      if (( list > n )); then list=$n; fi
      if (( list < 3 )); then list=3; fi
      wt --title "$title" --ok-button "Aceptar" --cancel-button "Cancelar" --notags \
        --default-item "$def" --menu "$text" "$UI_H" "$UI_W" "$list" "$@"
      return ;;
  esac
  local keys=() i=0 defn=1 ans
  printf '\n%s\n%s\n' "${C_BOLD}$title${C_RESET}" "$text" >&2
  while (( $# )); do
    keys+=("$1")
    i=$((i + 1))
    if [[ $1 == "$def" ]]; then defn=$i; fi
    printf '  %d) %s\n' "$i" "$2" >&2
    shift 2
  done
  while true; do
    printf 'Elige una opción [%d]: ' "$defn" >&2
    IFS= read -r ans || return 1
    ans="${ans:-$defn}"
    if [[ $ans =~ ^[0-9]+$ ]] && (( 10#$ans >= 1 && 10#$ans <= ${#keys[@]} )); then
      printf '%s' "${keys[10#$ans - 1]}"
      return 0
    fi
    printf 'Opción no válida.\n' >&2
  done
}

ui_checklist() {
  local title="$1" text="$2"; shift 2
  local n=$(($# / 3)) out list
  case $UI_MODE in
    gui)
      local rows=()
      while (( $# )); do
        if [[ $3 == ON ]]; then rows+=(TRUE); else rows+=(FALSE); fi
        rows+=("$1" "$2")
        shift 3
      done
      out=$(zen --list --checklist --title="$title" --text="$text" --width=720 --height="$(gui_list_height "$text" "$n")" \
        --column="✓" --column="clave" --column="Opción" --hide-column=2 --print-column=2 --hide-header \
        --separator=" " --ok-label="Aceptar" --cancel-label="Cancelar" "${rows[@]}") || return 1
      printf '%s' "$out"
      return 0 ;;
    tui)
      ui_dims "$text" $((n + 7))
      list=$((UI_H - UI_TEXT - 7))
      if (( list > n )); then list=$n; fi
      if (( list < 2 )); then list=2; fi
      out=$(wt --title "$title" --ok-button "Aceptar" --cancel-button "Cancelar" --notags --separate-output \
        --checklist "$text" "$UI_H" "$UI_W" "$list" "$@") || return 1
      printf '%s' "$(printf '%s' "$out" | tr '\n' ' ' | sed 's/ *$//')"
      return 0 ;;
  esac
  local sel=() def
  printf '\n%s\n%s\n' "${C_BOLD}$title${C_RESET}" "$text" >&2
  while (( $# )); do
    def="no"
    [[ $3 == ON ]] && def="si"
    if ui_yesno "$2" "¿Incluir esta opción?" "$def"; then sel+=("$1"); fi
    shift 3
  done
  printf '%s' "${sel[*]}"
}

cancelled() {
  gui_progress_close
  printf '\n' >&2
  warn "Asistente cancelado. No se ha realizado ningún cambio."
  exit 1
}

# =============================================================================
#  Validaciones y generador criptografico de contraseñas
# =============================================================================
password_problem() (
  export LC_ALL=C
  p="$1"
  if (( ${#p} < 8 || ${#p} > 30 )); then echo "Debe tener entre 8 y 30 caracteres."; exit 0; fi
  if [[ ! $p =~ ^[A-Za-z] ]]; then echo "Debe empezar por una letra."; exit 0; fi
  if [[ ! $p =~ ^[A-Za-z0-9_#]+$ ]]; then echo "Solo se permiten letras sin tildes ni ñ, números, _ y #."; exit 0; fi
  if [[ ! $p =~ [A-Z] ]]; then echo "Debe tener al menos una letra MAYÚSCULA."; exit 0; fi
  if [[ ! $p =~ [a-z] ]]; then echo "Debe tener al menos una letra minúscula."; exit 0; fi
  if [[ ! $p =~ [0-9] ]]; then echo "Debe tener al menos un número."; exit 0; fi
  exit 1
)

# Detecta contraseñas tecnicamente validas pero previsibles o debiles (devuelve 0 e imprime motivo)
password_weak_reason() (
  export LC_ALL=C
  local p="$1" u="${2:-}" low="${1,,}" ulow="${2,,}" w
  local weak_words=(oracle password passw0rd admin qwerty alumno prueba test root system sysdba welcome changeme secret database 1234 12345 abcd)
  for w in "${weak_words[@]}"; do
    if [[ $low == *"$w"* ]]; then
      echo "Contiene un patrón demasiado previsible («$w»)."
      exit 0
    fi
  done
  if [[ -n $ulow && ${#ulow} -ge 3 && $low == *"$ulow"* ]]; then
    echo "Contiene el nombre del usuario («$u»)."
    exit 0
  fi
  if [[ $p =~ (.)\1\1\1 ]]; then
    echo "Repite el mismo carácter demasiadas veces seguidas."
    exit 0
  fi
  if [[ $INSTALL_MODE == avanzado ]] && (( ${#p} < 12 )); then
    echo "En modo profesional se recomiendan al menos 12 caracteres."
    exit 0
  fi
  exit 1
)

generate_strong_password() {
  local len="${1:-16}"
  (( len < 12 )) && len=12
  (( len > 30 )) && len=30
  local pwd first rest
  while true; do
    first=$(LC_ALL=C tr -dc 'A-Za-z' </dev/urandom | head -c 1)
    rest=$(LC_ALL=C tr -dc 'A-Za-z0-9_#' </dev/urandom | head -c $((len - 1)))
    pwd="${first}${rest}"
    if ! password_problem "$pwd" >/dev/null 2>&1 && ! password_weak_reason "$pwd" >/dev/null 2>&1; then
      printf '%s' "$pwd"
      return 0
    fi
  done
}

valid_container_name() ( export LC_ALL=C; [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9_.-]{0,62}$ ]] )
valid_image_ref() ( export LC_ALL=C; [[ $1 =~ ^[a-z0-9.-]+(/[a-z0-9._-]+)+:[A-Za-z0-9._-]+$ ]] )
valid_oracle_ident() ( export LC_ALL=C; [[ ${1^^} =~ ^[A-Z][A-Z0-9_]{1,29}$ ]] )
valid_mem_limit() ( export LC_ALL=C; [[ -z $1 || $1 =~ ^[1-9][0-9]*[mMgG]$ ]] )
valid_cpu_limit() ( export LC_ALL=C; [[ -z $1 || $1 =~ ^[0-9]+(\.[0-9]+)?$ ]] && [[ $1 != "0" && $1 != "0.0" ]] )
valid_quota() ( export LC_ALL=C; [[ ${1^^} == UNLIMITED || ${1^^} =~ ^[1-9][0-9]*[KMG]$ ]] )
valid_charset() ( export LC_ALL=C; [[ $1 =~ ^[A-Z0-9_]{3,32}$ ]] )
valid_tz() ( export LC_ALL=C; [[ -z $1 || $1 =~ ^[A-Za-z0-9_/+.-]{1,64}$ ]] )

valid_ipv4() {
  local ip="$1" a b c d
  [[ $ip =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
  a="${BASH_REMATCH[1]}"; b="${BASH_REMATCH[2]}"; c="${BASH_REMATCH[3]}"; d="${BASH_REMATCH[4]}"
  (( 10#$a <= 255 && 10#$b <= 255 && 10#$c <= 255 && 10#$d <= 255 ))
}

user_problem() (
  export LC_ALL=C
  u="${1^^}"
  if [[ ! $u =~ ^[A-Z][A-Z0-9_]{1,29}$ ]]; then
    echo "Usa de 2 a 30 caracteres: letras sin tildes, números y _, empezando por letra."; exit 0
  fi
  reserved="SYS SYSTEM PDBADMIN SYSBACKUP SYSDG SYSKM SYSRAC AUDSYS DBSNMP XDB OUTLN PUBLIC ANONYMOUS CTXSYS MDSYS ORDSYS WMSYS LBACSYS DVSYS OJVMSYS GSMADMIN_INTERNAL DBSFWUSER USER USERS TABLE SELECT INSERT UPDATE DELETE FROM WHERE ORDER GROUP INDEX VIEW GRANT DATE NUMBER CHAR LEVEL SESSION ACCESS"
  if [[ " $reserved " == *" $u "* ]]; then echo "«$u» es un nombre reservado de Oracle. Elige otro."; exit 0; fi
  exit 1
)

# =============================================================================
#  Versiones e imagenes de Oracle Database
# =============================================================================
normalize_version() {
  case ${1,,} in
    26ai | 26) printf '26ai' ;;
    23ai | 23) printf '23ai' ;;
    21c | 21c-xe | 21xe) printf '21c-xe' ;;
    18c | 18c-xe | 18xe) printf '18c-xe' ;;
    11g | 11g-xe | 11xe) printf '11g-xe' ;;
    19c | 19c-ee | 19ee) printf '19c-ee' ;;
    21c-ee | 21ee) printf '21c-ee' ;;
    *) return 1 ;;
  esac
}

version_label() {
  local entry
  for entry in "${VERSION_LIST[@]}"; do
    if [[ ${entry%%|*} == "$1" ]]; then
      entry="${entry#*|}"
      printf '%s' "${entry%% - *}"
      return 0
    fi
  done
  printf 'Oracle Database'
}

catalog_get() {
  local entry
  for entry in "${IMAGE_CATALOG[@]}"; do
    if [[ $(cut -d'|' -f2 <<<"$entry") == "$1" ]]; then cut -d'|' -f"$2" <<<"$entry"; return 0; fi
  done
  return 1
}
catalog_image() { catalog_get "$1" 3; }
catalog_version() { catalog_get "$1" 1 || true; }

catalog_key_for_image() {
  local entry
  for entry in "${IMAGE_CATALOG[@]}"; do
    if [[ $(cut -d'|' -f3 <<<"$entry") == "$1" ]]; then cut -d'|' -f2 <<<"$entry"; return 0; fi
  done
  return 1
}

repo_of() {
  local entry
  for entry in "${REPO_LIST[@]}"; do
    if [[ ${entry%%|*} == "$1" ]]; then cut -d'|' -f2 <<<"$entry"; return 0; fi
  done
  return 1
}

image_profile() {
  local img="$1" key="${2:-}" tag major ed
  tag="${img##*:}"
  [[ $img == *:* ]] || tag="latest"
  DATA_PATH="/opt/oracle/oradata"; INIT_DEST="/opt/oracle/scripts/startup"
  PWD_STYLE="oficial"; HAS_DEV_ROLE=0; HAS_EM_EXPRESS=0; NEEDS_LOGIN=0
  FIRST_TIMEOUT=1800; FIRST_HINT="entre 2 y 15 minutos"; VM_MEM_MIN_MB=2800
  case $img in
    *gvenzl/oracle-free:* | */database/free:*)
      DB_FAMILY="free"; CDB_NAME="FREE"; PDB_NAME="FREEPDB1"; HAS_DEV_ROLE=1; DB_EDITION=""
      if [[ $tag =~ ^23\.[2-9]([.-]|$) ]]; then
        DB_VERSION="23ai"; DB_LABEL="Oracle Database 23ai Free"
      else
        DB_VERSION="26ai"; DB_LABEL="Oracle AI Database 26ai Free"
      fi ;;
    *gvenzl/oracle-xe:* | */database/express:*)
      DB_FAMILY="xe"; CDB_NAME="XE"; PDB_NAME="XEPDB1"; DB_EDITION=""
      case $tag in
        11*)
          DB_VERSION="11g-xe"; DB_LABEL="Oracle Database 11g Express Edition"
          PDB_NAME=""; DATA_PATH="/u01/app/oracle/oradata"; VM_MEM_MIN_MB=1400 ;;
        18*) DB_VERSION="18c-xe"; DB_LABEL="Oracle Database 18c Express Edition"; HAS_EM_EXPRESS=1 ;;
        *) DB_VERSION="21c-xe"; DB_LABEL="Oracle Database 21c Express Edition"; HAS_EM_EXPRESS=1 ;;
      esac ;;
    */database/enterprise:*)
      DB_FAMILY="ee"; CDB_NAME="ORCLCDB"; PDB_NAME="ORCLPDB1"; NEEDS_LOGIN=1; HAS_EM_EXPRESS=1
      FIRST_TIMEOUT=3600; FIRST_HINT="entre 15 y 45 minutos"; VM_MEM_MIN_MB=3800
      case $key in
        *-se2) DB_EDITION="standard" ;;
        *-ee) DB_EDITION="enterprise" ;;
      esac
      [[ $DB_EDITION == standard ]] || DB_EDITION="enterprise"
      major="${tag%%.*}"
      if [[ $major =~ ^[0-9]+$ ]]; then DB_VERSION="${major}c-ee"; else DB_VERSION="ee"; fi
      ed="Enterprise Edition"
      [[ $DB_EDITION == standard ]] && ed="Standard Edition 2"
      if [[ $major =~ ^[0-9]+$ ]]; then DB_LABEL="Oracle Database ${major}c $ed"; else DB_LABEL="Oracle Database $ed ($tag)"; fi ;;
    *) return 1 ;;
  esac
  if [[ $img == *gvenzl/* ]]; then
    PWD_STYLE="gvenzl"
    INIT_DEST="/container-entrypoint-initdb.d"
  fi
  DB_SERVICE="${PDB_NAME:-$CDB_NAME}"
  return 0
}

default_container_name() {
  local v="$DB_VERSION"
  [[ $DB_EDITION == standard ]] && v="${v%-ee}-se2"
  printf 'oracle-%s' "$v"
}

admin_names() {
  if [[ -n $PDB_NAME && $PWD_STYLE == oficial ]]; then printf 'SYS, SYSTEM y PDBADMIN'; else printf 'SYS y SYSTEM'; fi
}

role_text() {
  case ${USER_ROLE:-desarrollador} in
    lectura) printf 'solo conexión (CREATE SESSION; podrás conceder SELECT sobre las tablas que quieras)' ;;
    dba)     printf 'rol DBA (administración completa; uso avanzado)' ;;
    *)
      if (( HAS_DEV_ROLE )); then
        printf 'el rol DB_DEVELOPER_ROLE (crear tablas, vistas, procedimientos, etc.)'
      else
        printf 'permisos para crear tablas, vistas, secuencias, procedimientos, disparadores y tipos'
      fi ;;
  esac
}

hub_equivalent_image() {
  local tag="${1##*:}"
  case $1 in
    */database/free:*)
      case $tag in
        latest | latest-lite) printf 'docker.io/gvenzl/oracle-free:23' ;;
        *)
          tag="${tag%-lite}"
          if [[ $tag =~ ^(23\.26\.[0-9]+)\.0$ ]]; then tag="${BASH_REMATCH[1]}"
          elif [[ $tag =~ ^(23\.[0-9]+)\.0\.0$ ]]; then tag="${BASH_REMATCH[1]}"; fi
          printf 'docker.io/gvenzl/oracle-free:%s' "$tag" ;;
      esac ;;
    */database/express:*)
      if [[ $tag == latest ]]; then printf 'docker.io/gvenzl/oracle-xe:21'; else printf 'docker.io/gvenzl/oracle-xe:%s' "${tag%-xe}"; fi ;;
    *) return 1 ;;
  esac
}

is_oracle_registry_image() { [[ $1 == "$ORACLE_REGISTRY"/* ]]; }

list_tags() {
  python3 - "$1" <<'PY'
import json, re, sys, urllib.request
repo = sys.argv[1]
def get(url, headers=None):
    req = urllib.request.Request(url, headers=headers or {})
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.load(r)
tags = []
if repo.startswith("container-registry.oracle.com/"):
    name = repo.split("/", 1)[1]
    tok = get("https://container-registry.oracle.com/auth?service=Oracle%20Registry&scope=repository:" + name + ":pull").get("token", "")
    tags = get("https://container-registry.oracle.com/v2/" + name + "/tags/list", {"Authorization": "Bearer " + tok}).get("tags") or []
else:
    name = repo.split("/", 1)[1] if repo.startswith("docker.io/") else repo
    url = "https://hub.docker.com/v2/repositories/" + name + "/tags?page_size=100"
    while url:
        j = get(url)
        tags += [t["name"] for t in j.get("results", [])]
        url = j.get("next")
tags = [t for t in tags if not re.search(r"(amd64|arm64)", t) and not t.startswith("RDBMS_")]
def clave(t):
    return ([int(x) for x in re.findall(r"\d+", t)], t)
for t in sorted(set(tags), key=clave, reverse=True):
    print(t)
PY
}

# =============================================================================
#  Deteccion del sistema (Ubuntu, Debian, derivadas y otras distros con Docker)
# =============================================================================
pkg_installed() { command -v dpkg-query >/dev/null 2>&1 && [[ $(dpkg-query -W -f='${db:Status-Abbrev}' "$1" 2>/dev/null) == ii* ]]; }
pkg_version() { dpkg-query -W -f='${Version}' "$1" 2>/dev/null || true; }
in_group_db() { [[ " $(id -nG "$USER" 2>/dev/null) " == *" $1 "* ]]; }

read_os_release() {
  OS_ID=$(. /etc/os-release 2>/dev/null && printf '%s' "${ID:-}") || OS_ID=""
  OS_LIKE=$(. /etc/os-release 2>/dev/null && printf '%s' "${ID_LIKE:-}") || OS_LIKE=""
  OS_VERSION=$(. /etc/os-release 2>/dev/null && printf '%s' "${VERSION_ID:-}") || OS_VERSION=""
  OS_NAME=$(. /etc/os-release 2>/dev/null && printf '%s' "${PRETTY_NAME:-Linux}") || OS_NAME="Linux"
  OS_CODENAME=$(. /etc/os-release 2>/dev/null && printf '%s' "${UBUNTU_CODENAME:-${DEBIAN_CODENAME:-${VERSION_CODENAME:-}}}") || OS_CODENAME=""
  DOCKER_DISTRO=""
  if [[ $OS_ID == ubuntu || " $OS_LIKE " == *" ubuntu "* ]]; then
    DOCKER_DISTRO="ubuntu"
  elif [[ $OS_ID == debian || " $OS_LIKE " == *" debian "* ]]; then
    DOCKER_DISTRO="debian"
  fi
  return 0
}

detect_system() {
  read_os_release
  if command -v dpkg >/dev/null 2>&1; then
    ARCH=$(dpkg --print-architecture 2>/dev/null || uname -m)
  else
    case $(uname -m) in
      x86_64) ARCH="amd64" ;;
      aarch64) ARCH="arm64" ;;
      *) ARCH=$(uname -m) ;;
    esac
  fi
  MEM_MB=$(awk '/^MemTotal:/ {printf "%d", $2 / 1024}' /proc/meminfo)
  DISK_ROOT_GB=$(df -Pk / | awk 'NR == 2 {printf "%d", $4 / 1048576}')
  DISK_HOME_GB=$(df -Pk "$HOME" | awk 'NR == 2 {printf "%d", $4 / 1048576}')
  CPU_VIRT=0
  if grep -Eqw 'vmx|svm' /proc/cpuinfo; then CPU_VIRT=1; fi
  HAS_SYSTEMD=0
  if [[ -d /run/systemd/system ]]; then HAS_SYSTEMD=1; fi
  IS_WSL=0
  if grep -qiE 'microsoft|wsl' /proc/version 2>/dev/null; then IS_WSL=1; fi
  VIRT_ENV=$(systemd-detect-virt 2>/dev/null) || VIRT_ENV="none"
  HAS_DESKTOP=0
  if [[ -n ${XDG_CURRENT_DESKTOP:-}${WAYLAND_DISPLAY:-}${DISPLAY:-} ]]; then HAS_DESKTOP=1; fi
  DD_INSTALLED=0
  if pkg_installed docker-desktop; then DD_INSTALLED=1; fi
  ENGINE_INSTALLED=0
  if pkg_installed docker-ce || command -v dockerd >/dev/null 2>&1; then ENGINE_INSTALLED=1; fi
  DOCKER_CLI_PRESENT=0
  if command -v docker >/dev/null 2>&1; then DOCKER_CLI_PRESENT=1; fi
  return 0
}

virt_hint() {
  if [[ $VIRT_ENV != none && -n $VIRT_ENV ]]; then
    printf ' (Linux dentro de maquina virtual «%s»: activa virtualizacion anidada o usa Docker Engine)' "$VIRT_ENV"
  else
    printf ' (activala en BIOS/UEFI: Intel VT-x o AMD-V/SVM)'
  fi
}

mb_to_gb() { awk -v m="$1" 'BEGIN {printf "%.1f", m / 1024}' | tr '.' ','; }

preflight_collect() {
  PF_OK=(); PF_WARN=(); PF_ERR=()
  LOW_RESOURCE_MODE=0
  detect_system
  if [[ $OS_ID == ubuntu && $OS_VERSION == 24.04 ]]; then
    PF_OK+=("Sistema: $OS_NAME")
  elif [[ -n $DOCKER_DISTRO ]]; then
    PF_OK+=("Sistema: $OS_NAME (compatible con repositorio oficial de Docker para $DOCKER_DISTRO)")
  elif (( DOCKER_CLI_PRESENT )); then
    PF_WARN+=("Sistema: $OS_NAME. Se usara el Docker ya instalado en el equipo.")
  else
    PF_ERR+=("Sistema $OS_NAME sin Docker instalado. Instala Docker con tu gestor de paquetes (o usa el modo sin Docker: '$APP_CMD laboratorio' / '$APP_CMD remoto').")
  fi
  case $ARCH in
    amd64) PF_OK+=("Arquitectura: amd64 (x86-64)") ;;
    arm64) PF_WARN+=("Procesador ARM (arm64): Docker Desktop para Linux no existe para ARM; se usara Docker Engine (comprueba compatibilidad de imagen).") ;;
    *) PF_ERR+=("Arquitectura no compatible con imagenes de Oracle: $ARCH.") ;;
  esac
  if (( HAS_SYSTEMD )); then
    PF_OK+=("systemd activo")
  elif (( IS_WSL && DOCKER_CLI_PRESENT )); then
    PF_OK+=("WSL detectado con integracion de Docker")
  else
    PF_ERR+=("systemd no esta activo. Para usar sin Docker ejecuta '$APP_CMD laboratorio' o '$APP_CMD nube'.")
  fi
  if (( MEM_MB < RAM_LOW_MB )); then
    PF_ERR+=("Memoria RAM muy justa: $(mb_to_gb "$MEM_MB") GB. Con menos de 1,6 GB no cabe Oracle en Docker; usa '$APP_CMD laboratorio' (<15 MB RAM) o '$APP_CMD nube'.")
  elif (( MEM_MB < RAM_MIN_MB )); then
    LOW_RESOURCE_MODE=1
    PF_WARN+=("Memoria RAM justa ($(mb_to_gb "$MEM_MB") GB). Se recomienda modo bajo consumo (11g XE o 23ai slim con limite de memoria) o el laboratorio sin Docker.")
  elif (( MEM_MB < RAM_REC_MB )); then
    PF_WARN+=("Memoria RAM: $(mb_to_gb "$MEM_MB") GB (se recomiendan 8 GB). Conviene cerrar otros programas o fijar un limite de RAM.")
  else
    PF_OK+=("Memoria RAM: $(mb_to_gb "$MEM_MB") GB")
  fi
  local disk=$DISK_ROOT_GB
  if (( DISK_HOME_GB < disk )); then disk=$DISK_HOME_GB; fi
  if (( disk < DISK_LOW_GB )); then
    PF_ERR+=("Espacio libre insuficiente: $disk GB. Se necesitan al menos $DISK_LOW_GB GB para una imagen ligera; usa '$APP_CMD laboratorio' (<5 MB) o '$APP_CMD remoto'.")
  elif (( disk < DISK_MIN_GB )); then
    LOW_RESOURCE_MODE=1
    PF_WARN+=("Espacio libre justo ($disk GB). Se recomienda 11g XE (~0,3 GB) o imagen slim (~0,8 GB) en modo bajo consumo.")
  elif (( disk < DISK_REC_GB )); then
    PF_WARN+=("Espacio libre en disco: $disk GB (se recomiendan $DISK_REC_GB GB).")
  else
    PF_OK+=("Espacio libre en disco: $disk GB")
  fi
  if (( CPU_VIRT )); then
    PF_OK+=("Virtualizacion de CPU disponible (KVM)")
  else
    PF_WARN+=("La CPU no ofrece virtualizacion$(virt_hint). Docker Desktop no funcionara; se usara Docker Engine.")
  fi
  if (( HAS_DESKTOP )); then
    PF_OK+=("Escritorio grafico: ${XDG_CURRENT_DESKTOP:-detectado}")
  else
    PF_WARN+=("No se detecta escritorio grafico. Docker Desktop lo necesita; se usara Docker Engine.")
  fi
  if curl -sS --proto '=https' --tlsv1.2 --retry 3 --retry-delay 1 -o /dev/null -m 10 -I https://download.docker.com/ 2>/dev/null; then
    PF_OK+=("Conexion HTTPS con download.docker.com")
  else
    PF_ERR+=("No hay conexion con download.docker.com. Revisa tu red o proxy (si quieres trabajar sin red, usa '$APP_CMD laboratorio').")
  fi
  return 0
}

is_private_ipv4() {
  local a b rest
  IFS=. read -r a b rest <<<"$1"
  [[ $a =~ ^[0-9]+$ && $b =~ ^[0-9]+$ ]] || return 1
  if (( a == 10 || a == 127 || a == 0 )); then return 0; fi
  if (( a == 172 && b >= 16 && b <= 31 )); then return 0; fi
  if (( a == 192 && b == 168 )); then return 0; fi
  if (( a == 100 && b >= 64 && b <= 127 )); then return 0; fi
  return 1
}

oracle_storage_ok() {
  local ip
  ip=$(getent ahostsv4 "$OCI_STORAGE_HOST" 2>/dev/null | awk 'NR == 1 {print $1}') || ip=""
  [[ -n $ip ]] || return 1
  if is_private_ipv4 "$ip"; then return 1; fi
  curl -s --proto '=https' --tlsv1.2 -o /dev/null -m 8 "https://$OCI_STORAGE_HOST/" 2>/dev/null
}

dockerhub_ok() { curl -s --proto '=https' --tlsv1.2 -o /dev/null -m 8 https://registry-1.docker.io/v2/ 2>/dev/null; }

# =============================================================================
#  Docker, puertos y SQL (las contraseñas viajan siempre por stdin)
# =============================================================================
set_docker_cmd() {
  if [[ $ENGINE == desktop ]]; then
    DOCKER=(docker --context desktop-linux)
  elif docker --context default info >/dev/null 2>&1 || (( DRY_RUN )) || [[ ${1:-} == nosudo ]]; then
    if docker context inspect default >/dev/null 2>&1; then
      DOCKER=(docker --context default)
    else
      DOCKER=(docker)
    fi
  else
    ensure_sudo
    if "${SUDO[@]}" docker context inspect default >/dev/null 2>&1; then
      DOCKER=("${SUDO[@]}" docker --context default)
    else
      DOCKER=("${SUDO[@]}" docker)
    fi
  fi
  return 0
}

docker_ready() { command -v docker >/dev/null 2>&1 && "${DOCKER[@]}" info >/dev/null 2>&1; }
docker_desktop_ready() { command -v docker >/dev/null 2>&1 && docker --context desktop-linux info >/dev/null 2>&1; }
container_state() { "${DOCKER[@]}" inspect -f '{{.State.Status}}' "$CONTAINER_NAME" 2>/dev/null || true; }
volume_exists() { "${DOCKER[@]}" volume inspect "$VOLUME_NAME" >/dev/null 2>&1; }
image_exists() { "${DOCKER[@]}" image inspect "$1" >/dev/null 2>&1; }

print_container_logs() {
  printf '%s\n' "${C_DIM}   --- ultimas lineas de 'docker logs $CONTAINER_NAME' ---" >&2
  "${DOCKER[@]}" logs --tail "${1:-30}" "$CONTAINER_NAME" 2>&1 | sed 's/^/   /' >&2 || true
  printf '%s\n' "   ---${C_RESET}" >&2
}

# Comprueba puertos ocupados en el host, en contenedores Docker (incluso parados) y en instancias registradas
port_in_use() {
  local p="$1" f hp
  if command -v ss >/dev/null 2>&1 && [[ -n $(ss -Hltn "sport = :$p" 2>/dev/null) ]]; then
    return 0
  fi
  if docker_ready; then
    local used
    used=$("${DOCKER[@]}" ps -a --format '{{.Names}}|{{.Ports}}' 2>/dev/null) || used=""
    if grep -qE ":$p->" <<<"$used"; then
      return 0
    fi
    # Contenedores detenidos: inspeccionar HostConfig.PortBindings
    local cname pb_json
    while IFS= read -r cname; do
      [[ -n $cname && $cname != "$CONTAINER_NAME" ]] || continue
      pb_json=$("${DOCKER[@]}" inspect -f '{{json .HostConfig.PortBindings}}' "$cname" 2>/dev/null) || pb_json=""
      if grep -q "\"HostPort\":\"$p\"" <<<"$pb_json"; then
        return 0
      fi
    done < <("${DOCKER[@]}" ps -a --filter status=exited --filter status=created --format '{{.Names}}' 2>/dev/null)
  fi
  if [[ -d $INSTANCES_DIR ]]; then
    for f in "$INSTANCES_DIR"/*.conf; do
      [[ -r $f ]] || continue
      [[ $(basename "$f" .conf) == "$CONTAINER_NAME" ]] && continue
      hp=$(awk -F= '/^HOST_PORT=/{print $2; exit}' "$f" 2>/dev/null) || hp=""
      [[ $hp == "$p" ]] && return 0
    done
  fi
  return 1
}

free_port_from() {
  local p="$1"
  while port_in_use "$p" && (( p < 65535 )); do p=$((p + 1)); done
  printf '%s' "$p"
}

sql_sysdba() { "${DOCKER[@]}" exec -i "$CONTAINER_NAME" sqlplus -s -L / as sysdba; }

sql_pdb_sysdba() {
  if [[ -n $PDB_NAME ]]; then
    "${DOCKER[@]}" exec -i -e "ORACLE_PDB_SID=$PDB_NAME" "$CONTAINER_NAME" sqlplus -s -L / as sysdba
  else
    "${DOCKER[@]}" exec -i "$CONTAINER_NAME" sqlplus -s -L / as sysdba
  fi
}

db_sql_ready() {
  local out q
  if [[ -n $PDB_NAME ]]; then
    q="SELECT open_mode FROM v\$pdbs WHERE name = '$PDB_NAME';"
  else
    q="SELECT status FROM v\$instance;"
  fi
  out=$(printf '%s\n' "SET HEADING OFF FEEDBACK OFF PAGESIZE 0" "$q" "EXIT" | sql_sysdba 2>/dev/null) || return 1
  if [[ -n $PDB_NAME ]]; then [[ $out == *"READ WRITE"* ]]; else [[ $out == *OPEN* ]]; fi
}

verify_login() {
  local out
  out=$(printf 'CONNECT %s/"%s"@//localhost:1521/%s\nSET HEADING OFF FEEDBACK OFF\nSELECT %s FROM dual;\nEXIT\n' \
    "$1" "$2" "$DB_SERVICE" "'CONEXION_OK'" \
    | "${DOCKER[@]}" exec -i "$CONTAINER_NAME" sqlplus -s -L /nolog 2>&1) || true
  [[ $out == *CONEXION_OK* ]]
}

pdb_switch_sql() {
  if [[ -n $PDB_NAME ]]; then printf 'ALTER SESSION SET CONTAINER = %s;\n' "$PDB_NAME"; fi
  return 0
}

admin_sql() {
  cat <<SQL
WHENEVER SQLERROR EXIT FAILURE
SET DEFINE OFF
SET FEEDBACK OFF
SET HEADING OFF
BEGIN
  EXECUTE IMMEDIATE 'ALTER USER SYS IDENTIFIED BY "$1"';
  EXECUTE IMMEDIATE 'ALTER USER SYSTEM IDENTIFIED BY "$1" ACCOUNT UNLOCK';
END;
/
SQL
  [[ -n $PDB_NAME ]] || return 0
  cat <<SQL
ALTER SESSION SET CONTAINER = $PDB_NAME;
DECLARE
  n NUMBER;
BEGIN
  SELECT COUNT(*) INTO n FROM dba_users WHERE username = 'PDBADMIN';
  IF n > 0 THEN
    EXECUTE IMMEDIATE 'ALTER USER PDBADMIN IDENTIFIED BY "$1" ACCOUNT UNLOCK';
  END IF;
END;
/
SQL
}

# Crea o actualiza el perfil de contraseñas y el usuario con rol, cuota y tablespace elegidos
user_sql() {
  local u="$1" p="$2" role="${3:-${USER_ROLE:-desarrollador}}" prof="${4:-${DB_PROFILE:-$PROFILE_PRACTICE}}" quota="${5:-${USER_QUOTA:-UNLIMITED}}" cts="${6:-${CUSTOM_TS:-}}"
  local grants prof_sql ts_sql=""
  quota="${quota^^}"
  cts="${cts^^}"

  if [[ $prof == "$PROFILE_SECURE" ]]; then
    prof_sql="CREATE PROFILE $PROFILE_SECURE LIMIT FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LOCK_TIME 1/24 PASSWORD_LIFE_TIME 90 PASSWORD_GRACE_TIME 7 PASSWORD_REUSE_TIME 365 PASSWORD_REUSE_MAX 5 IDLE_TIME 60"
  else
    prof="$PROFILE_PRACTICE"
    prof_sql="CREATE PROFILE $PROFILE_PRACTICE LIMIT PASSWORD_LIFE_TIME UNLIMITED FAILED_LOGIN_ATTEMPTS 10 PASSWORD_LOCK_TIME 1/144"
  fi

  case $role in
    lectura)
      grants="  EXECUTE IMMEDIATE 'GRANT CREATE SESSION TO $u';" ;;
    dba)
      grants="  EXECUTE IMMEDIATE 'GRANT CREATE SESSION, DBA TO $u';" ;;
    *)
      if (( HAS_DEV_ROLE )); then
        grants="  EXECUTE IMMEDIATE 'GRANT CREATE SESSION TO $u';
  EXECUTE IMMEDIATE 'GRANT DB_DEVELOPER_ROLE TO $u';"
      else
        grants="  EXECUTE IMMEDIATE 'GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE, CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE, CREATE SYNONYM, CREATE MATERIALIZED VIEW TO $u';"
      fi ;;
  esac

  if [[ -n $cts ]]; then
    ts_sql="  SELECT COUNT(*) INTO n FROM dba_tablespaces WHERE tablespace_name = '$cts';
  IF n = 0 THEN
    EXECUTE IMMEDIATE 'CREATE TABLESPACE $cts DATAFILE SIZE 100M AUTOEXTEND ON NEXT 50M MAXSIZE 2G';
  END IF;
  ts := '$cts';"
  else
    ts_sql="  SELECT COUNT(*) INTO n FROM dba_tablespaces WHERE tablespace_name = 'USERS';
  IF n > 0 THEN
    ts := 'USERS';
  ELSE
    SELECT property_value INTO ts FROM database_properties
     WHERE property_name = 'DEFAULT_PERMANENT_TABLESPACE';
  END IF;"
  fi

  cat <<SQL
WHENEVER SQLERROR EXIT FAILURE
SET DEFINE OFF
SET FEEDBACK OFF
DECLARE
  n  NUMBER;
  ts VARCHAR2(128);
BEGIN
  SELECT COUNT(*) INTO n FROM dba_profiles WHERE profile = '$prof';
  IF n = 0 THEN
    EXECUTE IMMEDIATE '$prof_sql';
  END IF;
$ts_sql
  SELECT COUNT(*) INTO n FROM dba_users WHERE username = '$u';
  IF n = 0 THEN
    EXECUTE IMMEDIATE 'CREATE USER $u IDENTIFIED BY "$p" DEFAULT TABLESPACE ' || ts
      || ' QUOTA $quota ON ' || ts || ' PROFILE $prof';
  ELSE
    EXECUTE IMMEDIATE 'ALTER USER $u IDENTIFIED BY "$p" DEFAULT TABLESPACE ' || ts
      || ' QUOTA $quota ON ' || ts || ' PROFILE $prof ACCOUNT UNLOCK';
  END IF;
$grants
END;
/
SQL
}

alter_user_sql() {
  printf 'WHENEVER SQLERROR EXIT FAILURE\nSET DEFINE OFF\nSET FEEDBACK OFF\n'
  pdb_switch_sql
  cat <<SQL
DECLARE
  n NUMBER;
BEGIN
  SELECT COUNT(*) INTO n FROM dba_users WHERE username = '$1';
  IF n = 0 THEN
    RAISE_APPLICATION_ERROR(-20001, 'El usuario $1 no existe en $DB_SERVICE');
  END IF;
  EXECUTE IMMEDIATE 'ALTER USER $1 IDENTIFIED BY "$2" ACCOUNT UNLOCK';
END;
/
SQL
}

run_sql_script() {
  local desc="$1" out rc=0
  if (( DRY_RUN )); then
    cat >/dev/null
    printf '%s %s %s\n' "${C_DIM}[simulacion]${C_RESET}" "$desc" "${C_DIM}(SQL por stdin)${C_RESET}"
    return 0
  fi
  out=$(sql_sysdba 2>&1) || rc=$?
  log "sqlplus ($desc) codigo=$rc salida: $out"
  if (( rc != 0 )) || [[ $out == *ORA-* || $out == *SP2-* || $out == *PLS-* ]]; then
    err "$desc: ha fallado."
    printf '%s\n' "$out" | sed 's/^/   /' >&2
    return 1
  fi
  ok "$desc"
}

# =============================================================================
#  Multi-instancia: guardar, cargar, listar y migrar configuracion
# =============================================================================
reset_instance_vars() {
  ENGINE=""; IMAGE_KEY=""; IMAGE=""; DB_EDITION=""; CONTAINER_NAME=""; VOLUME_NAME=""
  DATA_IS_BIND=0; HOST_PORT="1521"; BIND_ADDR="127.0.0.1"; EM_PORT=""
  APP_USER=""; USER_ROLE="desarrollador"; DB_PROFILE="$PROFILE_PRACTICE"; USER_QUOTA="UNLIMITED"
  CUSTOM_TS=""; CHARSET="AL32UTF8"; TZ_NAME=""; MEM_LIMIT=""; CPU_LIMIT=""
  SHM_SIZE="1g"; PIDS_LIMIT="2048"; INIT_DIR=""; RESTART_POLICY="unless-stopped"
  DD_AUTOSTART="no"; EXTRAS=""; INSTALL_STAGE=""; INSTALLED_AT=""
  DB_VERSION=""; DB_LABEL=""; DB_FAMILY=""; CDB_NAME=""; PDB_NAME=""; DB_SERVICE=""
}

instance_file_for() { printf '%s/%s.conf' "$INSTANCES_DIR" "$1"; }

list_instance_names() {
  [[ -d $INSTANCES_DIR ]] || return 0
  local f
  for f in "$INSTANCES_DIR"/*.conf; do
    [[ -r $f ]] || continue
    basename "$f" .conf
  done
}

get_active_instance() {
  if [[ -n $TARGET_INSTANCE ]]; then
    printf '%s' "$TARGET_INSTANCE"
    return 0
  fi
  if [[ -r $ACTIVE_FILE ]]; then
    local act
    act=$(head -n 1 "$ACTIVE_FILE" 2>/dev/null | tr -d '[:space:]') || act=""
    if [[ -n $act && -r $(instance_file_for "$act") ]]; then
      printf '%s' "$act"
      return 0
    fi
  fi
  local first
  first=$(list_instance_names | head -n 1) || first=""
  [[ -n $first ]] && printf '%s' "$first"
  return 0
}

set_active_instance() {
  local name="$1"
  (( DRY_RUN )) && return 0
  mkdir -p "$CONFIG_DIR" "$INSTANCES_DIR"
  chmod 700 "$CONFIG_DIR" "$INSTANCES_DIR"
  printf '%s\n' "$name" >"$ACTIVE_FILE"
  chmod 600 "$ACTIVE_FILE"
}

migrate_single_config() {
  [[ -r $LEGACY_CONFIG_FILE ]] || return 0
  local cname
  cname=$(awk -F= '/^CONTAINER_NAME=/{print $2; exit}' "$LEGACY_CONFIG_FILE" 2>/dev/null) || cname=""
  valid_container_name "$cname" || return 0
  local dst
  dst=$(instance_file_for "$cname")
  [[ -e $dst ]] && return 0
  if (( DRY_RUN )); then
    return 0
  fi
  mkdir -p "$INSTANCES_DIR"
  chmod 700 "$CONFIG_DIR" "$INSTANCES_DIR"
  cp -- "$LEGACY_CONFIG_FILE" "$dst"
  chmod 600 "$dst"
  [[ -r $ACTIVE_FILE ]] || set_active_instance "$cname"
  return 0
}

save_config() {
  local name="${CONTAINER_NAME:-default}"
  CONFIG_FILE=$(instance_file_for "$name")
  if (( DRY_RUN )); then
    printf '%s guardar configuracion (sin contraseñas) en %s\n' "${C_DIM}[simulacion]${C_RESET}" "$CONFIG_FILE"
    return 0
  fi
  local k
  mkdir -p "$CONFIG_DIR" "$INSTANCES_DIR"
  chmod 700 "$CONFIG_DIR" "$INSTANCES_DIR"
  {
    printf '# Configuracion de %s (instancia %s; nunca contiene contraseñas)\n' "$APP_CMD" "$name"
    for k in "${CONFIG_KEYS[@]}"; do printf '%s=%s\n' "$k" "${!k}"; done
  } >"$CONFIG_FILE"
  chmod 600 "$CONFIG_FILE"
  # Mantener copia en config clasico para compatibilidad si es la instancia activa
  cp -- "$CONFIG_FILE" "$LEGACY_CONFIG_FILE"
  chmod 600 "$LEGACY_CONFIG_FILE"
  set_active_instance "$name"
}

load_config() {
  local wanted="${1:-}"
  migrate_single_config
  if [[ -z $wanted ]]; then
    wanted=$(get_active_instance)
  fi
  local f=""
  if [[ -n $wanted && -r $(instance_file_for "$wanted") ]]; then
    f=$(instance_file_for "$wanted")
  elif [[ -n $TARGET_INSTANCE ]]; then
    return 1
  elif [[ -r $LEGACY_CONFIG_FILE ]]; then
    f="$LEGACY_CONFIG_FILE"
  else
    return 1
  fi
  CONFIG_FILE="$f"
  reset_instance_vars
  local line key value safe='^[A-Za-z0-9_.:/+@ -]*$'
  while IFS= read -r line || [[ -n $line ]]; do
    [[ $line =~ ^([A-Z_]+)=(.*)$ ]] || continue
    key="${BASH_REMATCH[1]}"
    value="${BASH_REMATCH[2]}"
    [[ " ${CONFIG_KEYS[*]} " == *" $key "* ]] || continue
    [[ $value =~ $safe ]] || continue
    printf -v "$key" '%s' "$value"
  done <"$f"
  valid_container_name "$CONTAINER_NAME" || CONTAINER_NAME=""
  [[ $HOST_PORT =~ ^[1-9][0-9]{3,4}$ ]] || HOST_PORT="1521"
  if ! valid_ipv4 "$BIND_ADDR"; then BIND_ADDR="127.0.0.1"; fi
  [[ -n $VOLUME_NAME || -z $CONTAINER_NAME ]] || VOLUME_NAME="${CONTAINER_NAME}-datos"
  [[ $DATA_IS_BIND == 1 ]] || DATA_IS_BIND=0
  [[ -n $USER_ROLE ]] || USER_ROLE="desarrollador"
  [[ -n $DB_PROFILE ]] || DB_PROFILE="$PROFILE_PRACTICE"
  [[ -n $USER_QUOTA ]] || USER_QUOTA="UNLIMITED"
  [[ -n $CHARSET ]] || CHARSET="AL32UTF8"
  [[ -n $SHM_SIZE ]] || SHM_SIZE="1g"
  [[ -n $PIDS_LIMIT ]] || PIDS_LIMIT="2048"
  if [[ -n $IMAGE ]]; then image_profile "$IMAGE" "$IMAGE_KEY" || true; fi
  INFO_FILE="$CONFIG_DIR/conexion-${CONTAINER_NAME:-actual}.txt"
  return 0
}

require_config() {
  if ! load_config; then
    if [[ -n $TARGET_INSTANCE ]]; then
      die "No existe la instancia '$TARGET_INSTANCE'. Mira las disponibles con: $APP_CMD listar"
    fi
    die "No hay ninguna instancia de Oracle registrada. Instala una con '$APP_CMD instalar' o practica sin Docker con '$APP_CMD laboratorio'."
  fi
  [[ -n $CONTAINER_NAME ]] || die "La configuracion guardada esta incompleta. Ejecuta: $APP_CMD instalar"
  [[ -n $ENGINE ]] || ENGINE="desktop"
  set_docker_cmd
}

# =============================================================================
#  sudo y apt
# =============================================================================
ensure_sudo() {
  (( SUDO_READY )) && return 0
  if (( DRY_RUN )); then SUDO_READY=1; return 0; fi
  command -v sudo >/dev/null 2>&1 || die "No se encontro 'sudo'. Usa un usuario administrador (o usa '$APP_CMD laboratorio' sin sudo)."
  if ! "${SUDO[@]}" -n true 2>/dev/null; then
    gui_note "Escribe tu contraseña de administrador en la ventana..."
    printf '\n'
    info "Se necesitan permisos de administrador (sudo): escribe la contraseña de tu usuario."
    "${SUDO[@]}" -v || die "No se pudieron obtener permisos de administrador (sudo)."
  fi
  SUDO_READY=1
  ( while kill -0 "$$" 2>/dev/null; do "${SUDO[@]}" -n true 2>/dev/null || true; sleep 45; done ) &
  SUDO_KEEPALIVE_PID=$!
  return 0
}

apt_update_once() {
  (( APT_UPDATED )) && return 0
  ensure_sudo
  if ! run "Actualizando la lista de paquetes (apt update)" "${SUDO[@]}" apt-get update -o DPkg::Lock::Timeout=300; then
    warn "apt update devolvio avisos (¿algun repositorio externo roto?). Se intenta continuar."
  fi
  APT_UPDATED=1
  return 0
}

apt_install() {
  local desc="$1"; shift
  local missing=() p
  for p in "$@"; do
    if ! pkg_installed "$p"; then missing+=("$p"); fi
  done
  if (( ${#missing[@]} == 0 )); then
    ok "$desc: ya instalado"
    return 0
  fi
  apt_update_once
  run "$desc (${missing[*]})" "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive \
    apt-get install -y -o DPkg::Lock::Timeout=300 "${missing[@]}"
}

# =============================================================================
#  Asistente de instalacion (Sencillo, Avanzado/Profesional y Bajo Consumo)
# =============================================================================
welcome_text() {
  local text
  text="Este asistente deja lista Oracle Database en Docker en tu equipo:

 1. Instala Docker (Desktop o Engine) si no lo tienes ya.
 2. Eliges la version (26ai, 23ai, 21c, 18c, 11g, 19c u otra).
 3. Crea el contenedor endurecido con volumen persistente y rotacion de logs.
 4. Configura contraseñas (por stdin, sin exponerlas) y tu usuario.
 5. Añade el comando '$APP_CMD' (multi-instancia, copias, auditoria y laboratorio).

Nota: si prefieres practicar SQL sin instalar Docker ni gastar RAM,
puedes usar '$APP_CMD laboratorio' o '$APP_CMD nube' en cualquier momento."
  if (( DRY_RUN )); then text+=$'\n\nMODO SIMULACION: solo se muestra lo que se haria.'; fi
  printf '%s' "$text"
}

wizard_mode() {
  if [[ -n $INSTALL_MODE ]]; then return 0; fi
  local def="sencillo"
  (( LOW_RESOURCE_MODE )) && def="bajo-consumo"
  INSTALL_MODE=$(ui_menu "Modo de instalacion" "Elige como quieres configurar Oracle Database:" "$def" \
    sencillo "Sencillo (recomendado): valores seguros por defecto, menos preguntas" \
    avanzado "Profesional / Avanzado: limites de RAM/CPU, red, perfil seguro, cuota, TZ, init scripts" \
    bajo-consumo "Bajo consumo (PCs modestos): 11g XE (~0,3 GB) o 23ai slim (~0,8 GB) con RAM limitada") || cancelled
  if [[ $INSTALL_MODE == bajo-consumo ]]; then
    [[ -n $ORACLE_PREF ]] || ORACLE_PREF="11g-xe"
    [[ -n $MEM_LIMIT ]] || MEM_LIMIT="1536m"
    [[ -n $SHM_SIZE ]] || SHM_SIZE="512m"
  fi
}

wizard() {
  ui_msg "Bienvenida" "$(welcome_text)"
  wizard_mode
  wizard_engine
  wizard_conflicts
  wizard_version
  wizard_container
  if [[ $EXISTING_ACTION != keep ]]; then
    wizard_port
    if [[ $INSTALL_MODE == avanzado ]]; then
      wizard_network_pro
      wizard_resources_pro
      wizard_storage_pro
      wizard_oracle_tuning_pro
    else
      wizard_network
    fi
  fi
  wizard_admin_password
  wizard_app_user
  wizard_autostart
  wizard_extras
  wizard_summary || cancelled
}

wizard_engine() {
  if [[ -n $CLI_ENGINE ]]; then
    ENGINE="$CLI_ENGINE"
    set_docker_cmd nosudo
    return 0
  fi
  local reasons=() text
  [[ $ARCH == amd64 ]] || reasons+=("Docker Desktop para Linux solo existe para x86-64 (amd64).")
  [[ $DOCKER_DISTRO == ubuntu || $DOCKER_DISTRO == debian ]] || reasons+=("Docker Desktop .deb solo se instala automaticamente en Ubuntu/Debian.")
  (( CPU_VIRT )) || reasons+=("La CPU no ofrece virtualizacion KVM$(virt_hint).")
  (( HAS_DESKTOP )) || reasons+=("No hay sesion de escritorio grafico.")
  (( HAS_SYSTEMD )) || reasons+=("systemd no esta activo.")
  if [[ $INSTALL_MODE == bajo-consumo ]]; then
    reasons+=("En modo bajo consumo Docker Engine evita la RAM extra de la maquina virtual de Docker Desktop.")
  fi
  if (( ${#reasons[@]} == 0 )); then
    text="¿Con que motor Docker quieres ejecutar Oracle?

- Docker Desktop: incluye interfaz grafica y ejecuta contenedores en una VM KVM aislada.
- Docker Engine: sin interfaz grafica, consume bastante menos RAM."
    if (( DD_INSTALLED )); then text+=$'\n\n(Docker Desktop ya esta instalado.)'; fi
    if (( ENGINE_INSTALLED )); then text+=$'\n(Docker Engine ya esta instalado.)'; fi
    local def="${ENGINE:-desktop}"
    ENGINE=$(ui_menu "Motor de contenedores" "$text" "$def" \
      desktop "Docker Desktop (recomendado en escritorio)" \
      engine "Docker Engine (mas ligero, ideal para servidores o poca RAM)") || cancelled
  else
    text="Se usara Docker Engine:
$(printf ' - %s\n' "${reasons[@]}")

Oracle funciona exactamente igual."
    ui_msg "Se usara Docker Engine" "$text"
    ENGINE="engine"
  fi
  set_docker_cmd nosudo
}

wizard_conflicts() {
  [[ -n $DOCKER_DISTRO ]] || return 0
  local list=() p
  REMOVE_CONFLICTS=()
  if [[ $ENGINE == desktop ]]; then
    (( DD_INSTALLED )) && return 0
    list=("${CONFLICTS_DESKTOP[@]}")
  else
    (( ENGINE_INSTALLED )) && return 0
    list=("${CONFLICTS_ENGINE[@]}")
  fi
  for p in "${list[@]}"; do
    if pkg_installed "$p"; then REMOVE_CONFLICTS+=("$p"); fi
  done
  (( ${#REMOVE_CONFLICTS[@]} )) || return 0
  ui_yesno "Paquetes en conflicto" "Tienes paquetes de Docker no oficiales que chocan con la version oficial:

   ${REMOVE_CONFLICTS[*]}

Hay que desinstalarlos. Tus imagenes y volumenes en /var/lib/docker NO se borran.

¿Desinstalarlos y continuar?" si || cancelled
}

wizard_version() {
  if [[ -n $CLI_IMAGE ]]; then
    valid_image_ref "$CLI_IMAGE" && image_profile "$CLI_IMAGE" || die "Imagen no reconocida en --imagen: $CLI_IMAGE"
    IMAGE="$CLI_IMAGE"
    IMAGE_KEY=$(catalog_key_for_image "$IMAGE") || IMAGE_KEY="personalizada"
    maybe_registry_login
    return 0
  fi
  local args=() entry key def="${ORACLE_PREF:-}" choice
  if [[ -z $def ]]; then
    if [[ -n $PREV_VERSION ]] && normalize_version "$PREV_VERSION" >/dev/null; then def="$PREV_VERSION"; else def="26ai"; fi
  fi
  for entry in "${VERSION_LIST[@]}"; do
    key="${entry%%|*}"
    args+=("$key" "${entry#*|}")
  done
  choice=$(ui_menu "Versión de Oracle Database" "¿Qué versión de Oracle Database quieres instalar?

Free y Express Edition (XE) son gratuitas y no necesitan cuenta.
Enterprise y Standard necesitan una cuenta gratuita de Oracle." "$def" "${args[@]}") || cancelled
  if [[ $choice == otra ]]; then
    wizard_image_other
  else
    wizard_variant "$choice"
  fi
}

wizard_variant() {
  local ver="$1" blocked=0 def="" first="" text args=() entry v key img desc size
  ui_busy_start "Comprobando la red (acceso a los registros de imágenes)..."
  if ! oracle_storage_ok; then blocked=1; fi
  ui_busy_stop
  for entry in "${IMAGE_CATALOG[@]}"; do
    IFS='|' read -r v key img desc size <<<"$entry"
    [[ $v == "$ver" ]] || continue
    [[ -n $first ]] || first="$key"
    if [[ $INSTALL_MODE == bajo-consumo && $key == *-slim ]]; then
      def="$key"
    elif [[ -z $def ]]; then
      if (( ! blocked )) || [[ $key == hub-* ]]; then def="$key"; fi
    fi
  done
  [[ -n $def ]] || def="$first"
  if [[ -n $IMAGE_KEY && $(catalog_version "$IMAGE_KEY") == "$ver" && $INSTALL_MODE != bajo-consumo ]]; then
    if (( ! blocked )) || [[ $IMAGE_KEY == hub-* ]]; then def="$IMAGE_KEY"; fi
  fi
  for entry in "${IMAGE_CATALOG[@]}"; do
    IFS='|' read -r v key img desc size <<<"$entry"
    [[ $v == "$ver" ]] || continue
    desc+=" · ~$size"
    [[ $key == "$def" ]] && desc+="  [recomendada]"
    args+=("$key" "$desc")
  done
  text="¿De dónde descargo $(version_label "$ver")?"
  if [[ $ver == *-ee ]]; then
    text+="
Enterprise y Standard solo existen como imagen oficial de Oracle y requieren cuenta."
  fi
  if (( blocked )); then
    text+="

AVISO: tu red bloquea Oracle Cloud Storage, de donde se descargan las
imágenes oficiales (habitual en redes de centros educativos)."
    if [[ $ver == *-ee ]]; then
      text+=" Es probable que esta descarga falle en esta red."
    else
      text+=" Usa Docker Hub (gvenzl): misma base de datos, sin bloqueo."
    fi
  fi
  IMAGE_KEY=$(ui_menu "Imagen de Oracle" "$text" "$def" "${args[@]}") || cancelled
  IMAGE=$(catalog_image "$IMAGE_KEY")
  DB_EDITION=""
  image_profile "$IMAGE" "$IMAGE_KEY" || die "Imagen no reconocida: $IMAGE"
  maybe_registry_login
}

wizard_image_other() {
  local args=() entry key repo desc tags tag img ed
  for entry in "${REPO_LIST[@]}"; do
    IFS='|' read -r key repo desc <<<"$entry"
    args+=("$key" "$desc")
  done
  key=$(ui_menu "Otra versión" "¿De dónde quieres elegir la versión?" "free-oficial" "${args[@]}") || cancelled
  if [[ $key == manual ]]; then
    while true; do
      img=$(ui_input "Imagen a mano" "Escribe la imagen completa (repositorio:etiqueta). Ejemplos:
docker.io/gvenzl/oracle-xe:21.3.0-slim
container-registry.oracle.com/database/free:23.4.0.0" "${IMAGE:-}") || cancelled
      if valid_image_ref "$img" && image_profile "$img"; then break; fi
      ui_msg "Imagen no reconocida" "Solo se admiten imágenes de Oracle Database de container-registry.oracle.com (database/free, database/express o database/enterprise) o Docker Hub (gvenzl/oracle-free o gvenzl/oracle-xe), con etiqueta."
    done
    IMAGE="$img"
  else
    repo=$(repo_of "$key")
    if [[ $key == ee-oficial ]]; then
      tags=$'19.3.0.0\n21.3.0.0'
    else
      ui_busy_start "Consultando las versiones disponibles en $repo..."
      tags=$(list_tags "$repo" 2>/dev/null) || tags=""
      ui_busy_stop
      [[ -n $tags ]] || die "No se pudo obtener la lista de versiones de $repo. Revisa la conexión o elige una versión principal."
    fi
    args=()
    while IFS= read -r tag; do
      [[ -n $tag ]] && args+=("$tag" "$tag")
    done <<<"$tags"
    tag=$(ui_menu "Versiones disponibles" "Elige la etiqueta de $repo.
Las más nuevas están arriba. slim = mínima, full = completa, faststart = arranca antes pero ocupa más, lite = reducida." "${args[0]}" "${args[@]}") || cancelled
    IMAGE="$repo:$tag"
  fi
  IMAGE_KEY="personalizada"
  DB_EDITION=""
  image_profile "$IMAGE" "$IMAGE_KEY" || die "Imagen no reconocida: $IMAGE"
  if [[ $DB_FAMILY == ee ]]; then
    ed=$(ui_menu "Edición" "¿Qué edición de $DB_LABEL quieres?" enterprise \
      enterprise "Enterprise Edition" standard "Standard Edition 2") || cancelled
    DB_EDITION="$ed"
    image_profile "$IMAGE" "$IMAGE_KEY"
  fi
  maybe_registry_login
}

maybe_registry_login() {
  (( NEEDS_LOGIN )) || return 0
  if docker_ready && image_exists "$IMAGE"; then return 0; fi
  ui_msg "Cuenta de Oracle necesaria" "$DB_LABEL solo se puede descargar con una cuenta de Oracle (gratuita) y aceptando su licencia:

1. Crea una cuenta en oracle.com si no la tienes.
2. Entra en https://container-registry.oracle.com, abre Database > enterprise y acepta la licencia.
3. En tu perfil del registro genera un Auth Token (es la contraseña que pide Docker).

Tu usuario y token solo se usan en una sesión temporal para descargar y se borran al instante."
  while true; do
    REG_USER=$(ui_input "Cuenta de Oracle" "Usuario de tu cuenta de Oracle (tu correo):" "${REG_USER:-}") || cancelled
    REG_TOKEN=$(ui_password "Cuenta de Oracle" "Auth Token del registro de contenedores de Oracle:") || cancelled
    if [[ -n $REG_USER && -n $REG_TOKEN ]]; then break; fi
    ui_msg "Faltan datos" "Escribe el usuario y el token."
  done
}

wizard_container() {
  local name state def
  if [[ -n $CLI_NAME ]]; then
    valid_container_name "$CLI_NAME" || die "Nombre de contenedor no valido: $CLI_NAME"
    CONTAINER_NAME="$CLI_NAME"
    VOLUME_NAME="${CONTAINER_NAME}-datos"
    EXISTING_ACTION=""
    if docker_ready; then
      state=$(container_state)
      [[ -n $state ]] && ask_existing_container "$state"
    fi
    return 0
  fi
  if [[ -n $CONTAINER_NAME && $PREV_VERSION == "$DB_VERSION" ]]; then def="$CONTAINER_NAME"; else def=$(default_container_name); fi
  while true; do
    name=$(ui_input "Nombre del contenedor" "Nombre del contenedor de Oracle (letras, números, guion y guion bajo):" "$def") || cancelled
    if ! valid_container_name "$name"; then
      ui_msg "Nombre no válido" "Usa solo letras sin tildes, números, guion (-), punto o guion bajo (_), empezando por letra o número."
      continue
    fi
    CONTAINER_NAME="$name"
    VOLUME_NAME="${CONTAINER_NAME}-datos"
    EXISTING_ACTION=""
    if docker_ready; then
      state=$(container_state)
      if [[ -n $state ]]; then ask_existing_container "$state"; fi
    fi
    [[ $EXISTING_ACTION == rename ]] && { def="${CONTAINER_NAME}-2"; continue; }
    break
  done
  return 0
}

read_container_settings() {
  local fmt out pb rp mtype msrc img ip port
  fmt='{{with index .HostConfig.PortBindings "1521/tcp"}}{{with index . 0}}{{.HostIp}} {{.HostPort}}{{end}}{{end}}'
  fmt+='|{{.HostConfig.RestartPolicy.Name}}'
  fmt+='|{{range .Mounts}}{{if or (eq .Destination "/opt/oracle/oradata") (eq .Destination "/u01/app/oracle/oradata")}}{{.Type}} {{if eq .Type "volume"}}{{.Name}}{{else}}{{.Source}}{{end}}{{end}}{{end}}'
  fmt+='|{{.Config.Image}}'
  out=$("${DOCKER[@]}" inspect -f "$fmt" "$CONTAINER_NAME" 2>/dev/null) || return 0
  IFS='|' read -r pb rp mtype img <<<"$out"
  if [[ -n $pb ]]; then
    read -r ip port <<<"$pb"
    [[ -z $port ]] && { port="$ip"; ip=""; }
    [[ $port =~ ^[0-9]+$ ]] && HOST_PORT="$port"
    if [[ $ip == 127.0.0.1 || $ip == localhost ]]; then
      BIND_ADDR="127.0.0.1"
    elif valid_ipv4 "$ip"; then
      BIND_ADDR="$ip"
    else
      BIND_ADDR="0.0.0.0"
    fi
  fi
  [[ -n $rp ]] && RESTART_POLICY="$rp"
  DATA_IS_BIND=0
  if [[ -n $mtype ]]; then
    msrc="${mtype#* }"
    if [[ ${mtype%% *} == bind ]]; then DATA_IS_BIND=1; fi
    [[ -n $msrc ]] && VOLUME_NAME="$msrc"
  fi
  [[ -n $img ]] && EXISTING_IMAGE="$img"
  return 0
}

ask_existing_container() {
  local state="$1" cur_img chosen_version="$DB_VERSION" chosen_label="$DB_LABEL" chosen_edition="$DB_EDITION" note=""
  EXISTING_IMAGE="?"
  read_container_settings
  cur_img="$EXISTING_IMAGE"
  if image_profile "$cur_img"; then
    if [[ $DB_VERSION != "$chosen_version" ]]; then
      note="
OJO: ese contenedor tiene $DB_LABEL y has elegido $chosen_label. Sus datos no sirven para otra versión: usa otro nombre o bórralo."
    fi
  else
    note="
OJO: ese contenedor usa una imagen que esta herramienta no reconoce."
  fi
  DB_EDITION="$chosen_edition"
  image_profile "$IMAGE" "$IMAGE_KEY" || true
  while true; do
    EXISTING_ACTION=$(ui_menu "El contenedor ya existe" "Ya existe un contenedor llamado '$CONTAINER_NAME' (estado: $state).
Imagen: $cur_img$note

¿Qué quieres hacer?" rename \
      rename "Usar otro nombre para el nuevo contenedor (pueden convivir con multi-instancia)" \
      keep "Conservarlo: arrancarlo y aplicar contraseñas y usuario" \
      recreate "Recrearlo conservando los datos (para cambiar puerto, límites u opciones)" \
      wipe "Borrarlo TODO (contenedor y datos) y empezar de cero") || cancelled
    if [[ $EXISTING_ACTION != wipe ]]; then break; fi
    if ui_yesno "Confirmar borrado" "Se borrarán el contenedor '$CONTAINER_NAME' y los datos en '$VOLUME_NAME'. No se puede deshacer.

¿Seguro que quieres borrarlo todo?" no; then break; fi
  done
  if [[ $EXISTING_ACTION == keep ]]; then
    image_profile "$cur_img" || die "No se puede gestionar el contenedor '$CONTAINER_NAME': su imagen ($cur_img) no es de Oracle Database."
    IMAGE="$cur_img"
    IMAGE_KEY=$(catalog_key_for_image "$cur_img") || IMAGE_KEY="personalizada"
  fi
  return 0
}

wizard_port() {
  if [[ -n $CLI_PORT ]]; then
    [[ $CLI_PORT =~ ^[1-9][0-9]{3,4}$ ]] && (( CLI_PORT >= 1024 && CLI_PORT <= 65535 )) || die "Puerto no valido: $CLI_PORT"
    HOST_PORT="$CLI_PORT"
    return 0
  fi
  local port def="$HOST_PORT"
  if [[ $EXISTING_ACTION != recreate && $EXISTING_ACTION != wipe ]] && port_in_use "$def"; then
    def=$(free_port_from "$def")
  fi
  while true; do
    port=$(ui_input "Puerto" "Puerto de tu equipo en el que escuchará Oracle.
El estándar es 1521; si ya lo usa otra base de datos (incluso detenida) se propone el siguiente libre." "$def") || cancelled
    if [[ ! $port =~ ^[1-9][0-9]{3,4}$ ]] || (( port < 1024 || port > 65535 )); then
      ui_msg "Puerto no válido" "Escribe un número entre 1024 y 65535."
      continue
    fi
    if [[ $EXISTING_ACTION != recreate && $EXISTING_ACTION != wipe ]] && port_in_use "$port"; then
      if ! ui_yesno "Puerto ocupado" "El puerto $port ya está en uso o asignado a otro contenedor.

¿Quieres usarlo igualmente? (Elige «No» para elegir otro)" no; then
        continue
      fi
    fi
    break
  done
  HOST_PORT="$port"
}

warn_network_exposure() {
  local addr="$1"
  [[ $addr == 127.0.0.1 ]] && return 0
  local msg="AVISO DE SEGURIDAD: vas a exponer el puerto $HOST_PORT en $addr.

- El listener estándar de Oracle (TCP $HOST_PORT) viaja SIN CIFRAR (contraseñas y consultas en claro por la red).
- Si alguien necesita conectarse desde otro equipo, la opción más segura es dejar 127.0.0.1 y usar un túnel SSH ('$APP_CMD tunel') o una VPN (WireGuard/Tailscale).
- Si continúas con $addr, restringe el puerto con tu cortafuegos (ufw) solo a IPs de confianza."
  if ! ui_yesno "Aviso de seguridad: red expuesta" "$msg

¿Seguro que quieres escuchar en $addr?" no; then
    BIND_ADDR="127.0.0.1"
    return 1
  fi
  return 0
}

wizard_network() {
  if [[ -n $CLI_BIND ]]; then
    valid_ipv4 "$CLI_BIND" || die "IP de escucha no valida en --bind: $CLI_BIND"
    BIND_ADDR="$CLI_BIND"
    [[ $BIND_ADDR != 127.0.0.1 ]] && warn "Seguridad: puerto $HOST_PORT expuesto en $BIND_ADDR (tráfico Oracle TCP sin cifrar; considera túnel SSH o VPN)."
    return 0
  fi
  local def="no"
  [[ $BIND_ADDR != 127.0.0.1 ]] && def="si"
  if ui_yesno "Acceso desde otros equipos" "¿Quieres que OTROS equipos de tu red puedan conectarse a esta base de datos?

- No (recomendado y seguro): solo acepta conexiones locales (127.0.0.1).
- Sí: escucha en red (0.0.0.0). El tráfico TCP 1521 de Oracle no va cifrado." "$def"; then
    BIND_ADDR="0.0.0.0"
    warn_network_exposure "$BIND_ADDR" || true
  else
    BIND_ADDR="127.0.0.1"
  fi
}

wizard_network_pro() {
  if [[ -n $CLI_BIND ]]; then
    valid_ipv4 "$CLI_BIND" || die "IP no valida en --bind: $CLI_BIND"
    BIND_ADDR="$CLI_BIND"
    [[ $BIND_ADDR != 127.0.0.1 ]] && warn "Seguridad: puerto $HOST_PORT expuesto en $BIND_ADDR (tráfico TCP sin cifrar)."
    return 0
  fi
  local mode ip
  mode=$(ui_menu "Dirección de escucha (red)" "¿En qué dirección IP escuchará el puerto $HOST_PORT?" "local" \
    local "127.0.0.1 - Solo este equipo (recomendado, seguro)" \
    ip "IP concreta de una interfaz (LAN o VPN tipo WireGuard/Tailscale)" \
    all "0.0.0.0 - Todas las interfaces (inseguro sin cortafuegos ni VPN)") || cancelled
  case $mode in
    local) BIND_ADDR="127.0.0.1" ;;
    all)
      BIND_ADDR="0.0.0.0"
      warn_network_exposure "$BIND_ADDR" || true ;;
    ip)
      local local_ips
      local_ips=$(hostname -I 2>/dev/null || true)
      while true; do
        ip=$(ui_input "IP de interfaz" "Escribe la IPv4 local en la que escuchar.
IPs detectadas en este equipo: ${local_ips:-ninguna}" "${local_ips%% *}") || cancelled
        if valid_ipv4 "$ip"; then
          BIND_ADDR="$ip"
          warn_network_exposure "$BIND_ADDR" || true
          break
        fi
        ui_msg "IP no válida" "Escribe una dirección IPv4 válida (por ejemplo 192.168.1.50 o 10.0.0.5)."
      done ;;
  esac
  if (( HAS_EM_EXPRESS )); then
    if ui_yesno "Enterprise Manager Express" "Esta versión incluye Oracle EM Express (interfaz web en puerto 5500).
¿Publicar EM Express en 127.0.0.1:5500?" no; then
      EM_PORT=$(free_port_from 5500)
      EM_PORT=$(ui_input "Puerto EM Express" "Puerto local (solo 127.0.0.1) para EM Express:" "$EM_PORT") || EM_PORT=""
      [[ $EM_PORT =~ ^[1-9][0-9]{3,4}$ ]] || EM_PORT=""
    else
      EM_PORT=""
    fi
  fi
}

wizard_resources_pro() {
  if [[ -n $CLI_MEM ]]; then valid_mem_limit "$CLI_MEM" || die "Memoria no valida: $CLI_MEM"; MEM_LIMIT="$CLI_MEM"; fi
  if [[ -n $CLI_CPUS ]]; then valid_cpu_limit "$CLI_CPUS" || die "CPUs no validas: $CLI_CPUS"; CPU_LIMIT="$CLI_CPUS"; fi
  if [[ -n $CLI_SHM ]]; then valid_mem_limit "$CLI_SHM" || die "SHM no valido: $CLI_SHM"; SHM_SIZE="$CLI_SHM"; fi
  local def_mem="${MEM_LIMIT:-4g}"
  [[ $DB_VERSION == 11g-xe ]] && def_mem="${MEM_LIMIT:-2g}"
  if [[ -z $CLI_MEM ]]; then
    while true; do
      MEM_LIMIT=$(ui_input "Límite de RAM del contenedor" "Límite máximo de RAM (p.ej. 2g, 4g, 6g). Vacío = sin límite (no recomendado: puede agotar la RAM del equipo)." "$def_mem") || cancelled
      if valid_mem_limit "$MEM_LIMIT"; then break; fi
      ui_msg "Valor no válido" "Usa un formato como 2g, 4g o 2048m (o déjalo vacío)."
    done
    [[ -z $MEM_LIMIT ]] && warn "Sin límite de RAM configurado: Oracle podría consumir toda la memoria del equipo."
  fi
  if [[ -z $CLI_CPUS ]]; then
    while true; do
      CPU_LIMIT=$(ui_input "Límite de CPUs" "Número máximo de núcleos CPU (p.ej. 2 o 4). Vacío = sin límite." "${CPU_LIMIT:-2}") || cancelled
      if valid_cpu_limit "$CPU_LIMIT"; then break; fi
      ui_msg "Valor no válido" "Escribe un número positivo (p.ej. 1, 2, 2.5) o déjalo vacío."
    done
  fi
  if [[ -z $CLI_SHM ]]; then
    local def_shm="1g"
    [[ $DB_FAMILY == ee ]] && def_shm="2g"
    while true; do
      SHM_SIZE=$(ui_input "Memoria compartida (--shm-size)" "Tamaño de /dev/shm para SGA/PGA (recomendado 1g en Free/XE, 2g en Enterprise):" "${SHM_SIZE:-$def_shm}") || cancelled
      if [[ -n $SHM_SIZE ]] && valid_mem_limit "$SHM_SIZE"; then break; fi
      ui_msg "Valor no válido" "Escribe un tamaño como 512m, 1g o 2g."
    done
  fi
}

wizard_storage_pro() {
  local st dir
  st=$(ui_menu "Almacenamiento de datos" "¿Dónde guardará Docker los ficheros de datos de Oracle?" "volume" \
    volume "Volumen gestionado por Docker: $VOLUME_NAME (recomendado, permisos automáticos)" \
    bind "Carpeta local del host (bind mount; útil para discos externos, requiere permisos UID 54321)") || cancelled
  if [[ $st == bind ]]; then
    while true; do
      dir=$(ui_input "Carpeta de datos" "Ruta absoluta de la carpeta en tu equipo:" "$HOME/oracle-datos/$CONTAINER_NAME") || cancelled
      if [[ $dir == /* ]]; then
        DATA_IS_BIND=1
        VOLUME_NAME="$dir"
        ui_warn "Permisos de bind mount" "La carpeta local $dir debe ser escribible por el usuario oracle del contenedor (UID 54321). Si falla el arranque, revisa permisos con 'chown -R 54321:54321 $dir'."
        break
      fi
      ui_msg "Ruta no válida" "Escribe una ruta absoluta que empiece por /."
    done
  else
    DATA_IS_BIND=0
    VOLUME_NAME="${CONTAINER_NAME}-datos"
  fi
}

wizard_oracle_tuning_pro() {
  local host_tz=""
  if [[ -r /etc/timezone ]]; then host_tz=$(tr -d '[:space:]' </etc/timezone); fi
  [[ -n $host_tz ]] || host_tz="Europe/Madrid"
  if [[ -n $CLI_CHARSET ]]; then
    CHARSET="${CLI_CHARSET^^}"
  else
    CHARSET=$(ui_menu "Juego de caracteres (CHARACTERSET)" "Codificación de caracteres de la base de datos:" "${CHARSET:-AL32UTF8}" \
      AL32UTF8 "AL32UTF8 (UTF-8, recomendado para cualquier idioma)" \
      WE8ISO8859P15 "WE8ISO8859P15 (Europa occidental con €)" \
      WE8MSWIN1252 "WE8MSWIN1252 (compatibilidad Windows legado)") || cancelled
  fi
  if [[ -n $CLI_TZ ]]; then
    TZ_NAME="$CLI_TZ"
  else
    TZ_NAME=$(ui_input "Zona horaria (TZ)" "Zona horaria del contenedor (para SYSDATE y logs):" "${TZ_NAME:-$host_tz}") || cancelled
    valid_tz "$TZ_NAME" || TZ_NAME="$host_tz"
  fi
  if [[ -n $CLI_INIT_DIR ]]; then
    INIT_DIR="$CLI_INIT_DIR"
  elif ui_yesno "Scripts de inicialización" "¿Montar una carpeta local (en modo solo lectura) con scripts .sql/.sh que se ejecuten al crear la BD?" no; then
    INIT_DIR=$(ui_input "Carpeta de scripts" "Ruta absoluta de la carpeta con scripts .sql/.sh:" "$HOME/oracle-init") || INIT_DIR=""
    if [[ -n $INIT_DIR && ! -d $INIT_DIR ]]; then
      ui_warn "Carpeta inexistente" "La carpeta '$INIT_DIR' no existe todavía; se ignorará el montaje de scripts."
      INIT_DIR=""
    fi
  else
    INIT_DIR=""
  fi
  if [[ -n $CLI_PROFILE ]]; then
    [[ ${CLI_PROFILE,,} == seguro ]] && DB_PROFILE="$PROFILE_SECURE" || DB_PROFILE="$PROFILE_PRACTICE"
  else
    DB_PROFILE=$(ui_menu "Perfil de seguridad en Oracle" "Política de contraseñas y bloqueo para usuarios de trabajo:" "$PROFILE_SECURE" \
      "$PROFILE_SECURE" "PERFIL_SEGURO: caduca en 90 días, bloqueo tras 5 fallos (1h), timeout 60 min [recomendado pro]" \
      "$PROFILE_PRACTICE" "PERFIL_PRACTICAS: sin caducidad de clave, bloqueo tras 10 fallos (cómodo en clase, menos seguro)") || cancelled
  fi
  if ui_yesno "Exportar docker-compose.yml" "¿Generar también un fichero docker-compose.yml limpio al terminar?" no; then
    EXPORT_COMPOSE_AFTER=1
  fi
}

ask_new_password() {
  local desc="$1" uname="${2:-}" p1 p2 problem weak
  while true; do
    p1=$(ui_password "Contraseña" "Contraseña para $desc.

$PWD_RULES
(Escribe GENERAR para crear una contraseña fuerte aleatoria.)") || return 1
    if [[ ${p1^^} == GENERAR ]]; then
      p1=$(generate_strong_password 16)
      ui_msg "Contraseña generada" "Contraseña fuerte generada para $desc:

   $p1

Apúntala ahora: no se guardará en ningún archivo ni registro."
      printf '%s' "$p1"
      return 0
    fi
    if problem=$(password_problem "$p1"); then
      ui_msg "Contraseña no válida" "$problem"
      continue
    fi
    if weak=$(password_weak_reason "$p1" "$uname"); then
      if ui_yesno "Aviso de seguridad: contraseña débil" "La contraseña cumple los requisitos mínimos de Oracle, pero es débil:
$weak

¿Quieres elegir una contraseña más segura?" si; then
        continue
      fi
      warn "Seguridad: se aceptó una contraseña débil para $desc ($weak)"
    fi
    p2=$(ui_password "Confirmar contraseña" "Vuelve a escribir la contraseña para $desc:") || return 1
    if [[ $p1 != "$p2" ]]; then
      ui_msg "No coinciden" "Las dos contraseñas no coinciden. Inténtalo otra vez."
      continue
    fi
    printf '%s' "$p1"
    return 0
  done
}

wizard_admin_password() {
  ADMIN_PWD=$(ask_new_password "los administradores $(admin_names)" "SYSTEM") || cancelled
}

wizard_app_user_pro_opts() {
  if [[ -n $CLI_ROLE ]]; then
    USER_ROLE="$CLI_ROLE"
  else
    USER_ROLE=$(ui_menu "Rol de $APP_USER" "Nivel de permisos para $APP_USER (principio de mínimo privilegio):" "desarrollador" \
      desarrollador "Desarrollador (recomendado: crear tablas, vistas, procedimientos, sin DBA)" \
      lectura "Solo conexión / lectura (CREATE SESSION; mínimo privilegio)" \
      dba "DBA (administración total; NO recomendado para trabajo diario)") || cancelled
  fi
  if [[ $USER_ROLE == dba ]]; then
    if ! ui_yesno "Aviso de seguridad: rol DBA" "Conceder el rol DBA a $APP_USER le da control total sobre la base de datos (equivale a un administrador).

¿Seguro que necesitas rol DBA para este usuario?" no; then
      USER_ROLE="desarrollador"
    fi
  fi
  if [[ -n $CLI_QUOTA ]]; then
    USER_QUOTA="${CLI_QUOTA^^}"
  else
    USER_QUOTA=$(ui_menu "Cuota de disco para $APP_USER" "Espacio máximo que puede usar $APP_USER en su tablespace:" "UNLIMITED" \
      UNLIMITED "Sin límite (UNLIMITED)" \
      500M "500 MB" \
      1G "1 GB" \
      2G "2 GB") || cancelled
  fi
  if ui_yesno "Tablespace dedicado" "¿Crear un tablespace propio para $APP_USER (en lugar de usar USERS)?" no; then
    local ts
    while true; do
      ts=$(ui_input "Nombre del tablespace" "Nombre del tablespace (letras, números y _, p.ej. TS_${APP_USER}):" "TS_${APP_USER}") || break
      if valid_oracle_ident "$ts"; then CUSTOM_TS="${ts^^}"; break; fi
      ui_msg "Nombre no válido" "Usa letras sin tildes, números y _, empezando por letra (2-30 caracteres)."
    done
  else
    CUSTOM_TS=""
  fi
}

wizard_app_user() {
  local name problem
  if [[ -n $CLI_USER ]]; then
    if problem=$(user_problem "$CLI_USER"); then die "Usuario no valido en --usuario: $problem"; fi
    APP_USER="${CLI_USER^^}"
    [[ -n $CLI_ROLE ]] && USER_ROLE="$CLI_ROLE"
    [[ -n $CLI_QUOTA ]] && USER_QUOTA="${CLI_QUOTA^^}"
    APP_PWD=$(ask_new_password "el usuario $APP_USER" "$APP_USER") || cancelled
    return 0
  fi
  if ! ui_yesno "Usuario de trabajo" "¿Crear un usuario propio para trabajar en $DB_SERVICE?

Es lo recomendado por seguridad: no conviene trabajar con SYS ni SYSTEM. Tendrá $(role_text)." si; then
    APP_USER=""
    APP_PWD=""
    return 0
  fi
  while true; do
    name=$(ui_input "Usuario de trabajo" "Nombre del usuario (letras sin tildes, números y _, empezando por letra):" "${APP_USER:-alumno}") || cancelled
    if problem=$(user_problem "$name"); then
      ui_msg "Nombre no válido" "$problem"
      continue
    fi
    break
  done
  APP_USER="${name^^}"
  if [[ $INSTALL_MODE == avanzado ]]; then
    wizard_app_user_pro_opts
  else
    USER_ROLE="desarrollador"
    DB_PROFILE="$PROFILE_PRACTICE"
    USER_QUOTA="UNLIMITED"
    CUSTOM_TS=""
  fi
  if ui_yesno "Contraseña de $APP_USER" "¿Usar una contraseña DISTINTA para $APP_USER (recomendado por seguridad)?

Si eliges «No», se reutilizará la de administración (menos seguro)." si; then
    APP_PWD=$(ask_new_password "el usuario $APP_USER" "$APP_USER") || cancelled
  else
    warn "Seguridad: $APP_USER compartirá la misma contraseña que SYS/SYSTEM."
    APP_PWD="$ADMIN_PWD"
  fi
}

wizard_autostart() {
  if [[ $EXISTING_ACTION != keep ]]; then
    local rdef="si"
    [[ $RESTART_POLICY == no ]] && rdef="no"
    if ui_yesno "Arranque automático de Oracle" "¿Arrancar Oracle automáticamente cada vez que se inicie Docker?" "$rdef"; then
      RESTART_POLICY="unless-stopped"
    else
      RESTART_POLICY="no"
    fi
  fi
  if [[ $ENGINE == desktop ]]; then
    local def="no"
    [[ $DD_AUTOSTART == yes ]] && def="si"
    if ui_yesno "Docker Desktop al iniciar sesión" "¿Abrir Docker Desktop al iniciar sesión?

Docker Desktop reserva varios GB de RAM mientras está abierto. Si eliges «No», '$APP_CMD iniciar' lo abrirá cuando haga falta." "$def"; then
      DD_AUTOSTART="yes"
    else
      DD_AUTOSTART="no"
    fi
  fi
}

wizard_extras() {
  local s1="OFF" s2="OFF" s3="OFF"
  [[ " $EXTRAS " == *" sqlcl "* ]] && s1="ON"
  [[ " $EXTRAS " == *" sqldeveloper "* ]] && s2="ON"
  [[ " $EXTRAS " == *" dbeaver "* ]] && s3="ON"
  EXTRAS=$(ui_checklist "Herramientas opcionales" "La base ya incluye SQL*Plus ('$APP_CMD sql'). También puedes instalar en tu equipo:" \
    sqlcl "SQLcl: cliente moderno de consola de Oracle (~120 MB + Java 17)" "$s1" \
    sqldeveloper "SQL Developer 24.3.1: entorno gráfico oficial (~560 MB + JDK 17)" "$s2" \
    dbeaver "DBeaver Community: cliente gráfico ligero multi-BD (~130 MB)" "$s3") || cancelled
}

sum_line() {
  if [[ $UI_MODE == gui ]]; then
    printf '\n• %s: %s' "$1" "$2"
  else
    local dots="................"
    printf '\n  %s %s %s' "$1" "${dots:0:$((16 - ${#1}))}" "$2"
  fi
}

wizard_summary() {
  local engine_txt image_txt extras_txt user_txt cont_txt dl="" sec_notes=""
  if [[ $ENGINE == desktop ]]; then
    if (( DD_INSTALLED )); then engine_txt="Docker Desktop (ya instalado)"; else engine_txt="Docker Desktop (se instalará)"; dl="Docker Desktop ~450 MB"; fi
  else
    if (( ENGINE_INSTALLED )); then engine_txt="Docker Engine (ya instalado)"; else engine_txt="Docker Engine (se instalará)"; fi
  fi
  image_txt="$IMAGE"
  if [[ $EXISTING_ACTION != keep ]]; then
    local size
    size=$(catalog_get "$IMAGE_KEY" 5 2>/dev/null) || size=""
    if [[ -n $size ]]; then dl+="${dl:+, }imagen ~$size"; else dl+="${dl:+, }imagen (según versión)"; fi
  fi
  case $EXISTING_ACTION in
    keep) cont_txt="$CONTAINER_NAME (se conserva)" ;;
    recreate) cont_txt="$CONTAINER_NAME (se recrea conservando datos)" ;;
    wipe) cont_txt="$CONTAINER_NAME (se BORRA y se crea de cero)" ;;
    *)
      if (( DATA_IS_BIND )); then cont_txt="$CONTAINER_NAME (carpeta local $VOLUME_NAME)"
      else cont_txt="$CONTAINER_NAME (volumen $VOLUME_NAME)"; fi ;;
  esac
  user_txt="${APP_USER:-no se crea}"
  extras_txt="${EXTRAS:-ninguna}"
  local restart_txt="sí, con Docker" text
  [[ $RESTART_POLICY == no ]] && restart_txt="no"
  local res_txt="SHM ${SHM_SIZE:-1g}"
  [[ -n $MEM_LIMIT ]] && res_txt="RAM max $MEM_LIMIT · $res_txt"
  [[ -n $CPU_LIMIT ]] && res_txt+=" · CPUs $CPU_LIMIT"
  text="Resumen de la instalación ($INSTALL_MODE):
$(sum_line "Versión" "$DB_LABEL")$(sum_line "Docker" "$engine_txt")$(sum_line "Imagen" "$image_txt")$(sum_line "Contenedor" "$cont_txt")$(sum_line "Puerto" "$BIND_ADDR:$HOST_PORT")$(sum_line "Recursos" "$res_txt")$(sum_line "Perfil clave" "$DB_PROFILE")$(sum_line "Arranque auto." "$restart_txt")$(sum_line "Usuario" "$user_txt (en $DB_SERVICE)")$(sum_line "Herramientas" "$extras_txt")"
  if [[ -n $EM_PORT ]]; then text+="$(sum_line "EM Express" "127.0.0.1:$EM_PORT")"; fi
  if [[ -n $INIT_DIR ]]; then text+="$(sum_line "Init scripts" "$INIT_DIR (solo lectura)")"; fi
  if (( ${#REMOVE_CONFLICTS[@]} )); then text+="$(sum_line "Se desinstala" "${REMOVE_CONFLICTS[*]}")"; fi

  # Avisos de seguridad visibles antes de confirmar
  [[ $BIND_ADDR != 127.0.0.1 ]] && sec_notes+=$'\n  ! Puerto expuesto en '"$BIND_ADDR"' (tráfico Oracle TCP sin cifrar).'
  [[ $USER_ROLE == dba ]] && sec_notes+=$'\n  ! El usuario '"$APP_USER"' tendrá rol DBA.'
  [[ -n $APP_USER && $APP_PWD == "$ADMIN_PWD" ]] && sec_notes+=$'\n  ! '"$APP_USER"' comparte contraseña con los administradores.'
  [[ $DB_PROFILE == "$PROFILE_PRACTICE" ]] && sec_notes+=$'\n  ! Perfil '"$PROFILE_PRACTICE"': las contraseñas no caducan (adecuado en local/clase).'
  [[ -z $MEM_LIMIT ]] && sec_notes+=$'\n  ! Sin límite de RAM en el contenedor.'
  if [[ -n $sec_notes ]]; then
    text+=$'\n\nAvisos de seguridad:'"$sec_notes"
  fi
  if [[ -n $dl ]]; then text+=$'\n\nDescargas aproximadas: '"$dl." ; fi
  if [[ $DB_FAMILY == ee && $EXISTING_ACTION != keep ]]; then text+=$'\nLa primera creación tarda '"$FIRST_HINT."; fi
  text+=$'\n\n¿Empezamos?'
  UI_YES="Instalar" UI_NO="Cancelar" ui_yesno "Resumen" "$text" si
}

wizard_gui() {
  local text
  text="$(welcome_text)"
  if (( ${#PF_WARN[@]} )); then text+=$'\n\nAvisos:\n'"$(printf -- '• %s\n' "${PF_WARN[@]}")"; fi
  UI_YES="Empezar" UI_NO="Salir" ui_yesno "Bienvenida" "$text" si || cancelled
  wizard_mode
  wizard_engine
  wizard_conflicts
  wizard_version
  wizard_container
  if [[ $EXISTING_ACTION != keep ]]; then
    wizard_port
  fi
  if [[ $INSTALL_MODE == avanzado ]]; then
    if [[ $EXISTING_ACTION != keep ]]; then
      wizard_network_pro
      wizard_resources_pro
      wizard_storage_pro
      wizard_oracle_tuning_pro
    fi
    wizard_gui_options
    [[ -n $APP_USER ]] && wizard_app_user_pro_opts
  else
    wizard_gui_options
  fi
  wizard_gui_passwords
  wizard_summary || cancelled
}

wizard_gui_options() {
  local items=() sel name problem
  local o_restart="ON" o_net="OFF" o_dd="OFF" o_sqlcl="OFF" o_sqldev="OFF" o_dbeaver="OFF"
  [[ $RESTART_POLICY == no ]] && o_restart="OFF"
  [[ $BIND_ADDR != 127.0.0.1 ]] && o_net="ON"
  [[ $DD_AUTOSTART == yes ]] && o_dd="ON"
  [[ " $EXTRAS " == *" sqlcl "* ]] && o_sqlcl="ON"
  [[ " $EXTRAS " == *" sqldeveloper "* ]] && o_sqldev="ON"
  [[ " $EXTRAS " == *" dbeaver "* ]] && o_dbeaver="ON"
  items+=(usuario "Crear un usuario de trabajo (recomendado: no usar SYS/SYSTEM)" ON)
  if [[ $EXISTING_ACTION != keep ]]; then
    items+=(autoarranque "Arrancar Oracle automáticamente cuando se inicie Docker" "$o_restart")
    if [[ $INSTALL_MODE != avanzado ]]; then
      items+=(red "Permitir conexiones desde otros equipos de la red (no recomendado: TCP sin cifrar)" "$o_net")
    fi
  fi
  if [[ $ENGINE == desktop ]]; then
    items+=(dd_login "Abrir Docker Desktop al iniciar sesión" "$o_dd")
  fi
  items+=(sqlcl "Instalar SQLcl, línea de comandos de Oracle (~120 MB + Java 17)" "$o_sqlcl")
  items+=(sqldeveloper "Instalar SQL Developer 24.3.1, entorno gráfico (~560 MB + JDK 17)" "$o_sqldev")
  items+=(dbeaver "Instalar DBeaver Community, cliente gráfico ligero (~130 MB)" "$o_dbeaver")
  sel=$(ui_checklist "Opciones" "Marca lo que quieras (las marcadas son las recomendadas):" "${items[@]}") || cancelled
  sel=" $sel "
  if [[ $EXISTING_ACTION != keep ]]; then
    if [[ $sel == *" autoarranque "* ]]; then RESTART_POLICY="unless-stopped"; else RESTART_POLICY="no"; fi
    if [[ $INSTALL_MODE != avanzado ]]; then
      if [[ $sel == *" red "* ]]; then
        BIND_ADDR="0.0.0.0"
        warn_network_exposure "$BIND_ADDR" || true
      else
        BIND_ADDR="127.0.0.1"
      fi
    fi
  fi
  if [[ $ENGINE == desktop ]]; then
    if [[ $sel == *" dd_login "* ]]; then DD_AUTOSTART="yes"; else DD_AUTOSTART="no"; fi
  fi
  EXTRAS=""
  [[ $sel == *" sqlcl "* ]] && EXTRAS="sqlcl"
  [[ $sel == *" sqldeveloper "* ]] && EXTRAS="${EXTRAS:+$EXTRAS }sqldeveloper"
  [[ $sel == *" dbeaver "* ]] && EXTRAS="${EXTRAS:+$EXTRAS }dbeaver"
  if [[ $sel != *" usuario "* ]]; then
    APP_USER=""
    return 0
  fi
  while true; do
    name=$(ui_input "Usuario de trabajo" "Nombre de tu usuario de trabajo en $DB_SERVICE (letras sin tildes, números y _, empezando por letra). Tendrá $(role_text)." "${CLI_USER:-${APP_USER:-alumno}}") || cancelled
    if problem=$(user_problem "$name"); then
      ui_msg "Nombre no válido" "$problem"
      continue
    fi
    break
  done
  APP_USER="${name^^}"
}

wizard_gui_passwords() {
  local out a1 a2 u1 u2 problem weak fields
  fields=(--add-password="Contraseña de $(admin_names)" --add-password="Repite esa contraseña")
  if [[ -n $APP_USER ]]; then
    fields+=(--add-password="Contraseña de $APP_USER (recomendado distinta; vacía = la misma)" --add-password="Repite la contraseña de $APP_USER")
  fi
  while true; do
    out=$(zen --forms --title="Contraseñas" --width=580 --separator=$'\x1f' \
      --text="$PWD_RULES
No se guardan en ningún archivo ni registro: apúntalas." \
      --ok-label="Aceptar" --cancel-label="Cancelar" "${fields[@]}") || cancelled
    a1="" a2="" u1="" u2=""
    IFS=$'\x1f' read -r a1 a2 u1 u2 <<<"$out" || true
    if problem=$(password_problem "$a1"); then
      ui_msg "Contraseña no válida" "Contraseña de administración: $problem"
      continue
    fi
    if [[ $a1 != "$a2" ]]; then
      ui_msg "No coinciden" "Las dos contraseñas de administración no coinciden."
      continue
    fi
    if weak=$(password_weak_reason "$a1" "SYSTEM"); then
      if ui_yesno "Aviso de seguridad: contraseña débil" "Contraseña de administración débil: $weak

¿Quieres volver y elegir una más segura?" si; then
        continue
      fi
    fi
    if [[ -n $APP_USER ]]; then
      if [[ -z $u1 && -z $u2 ]]; then
        if ! ui_yesno "Aviso de seguridad: misma contraseña" "Has dejado vacía la contraseña de $APP_USER: compartirá la misma contraseña que SYS/SYSTEM (menos seguro).

¿Continuar así de todas formas?" no; then
          continue
        fi
        u1="$a1"
      elif problem=$(password_problem "$u1"); then
        ui_msg "Contraseña no válida" "Contraseña de $APP_USER: $problem"
        continue
      elif [[ $u1 != "$u2" ]]; then
        ui_msg "No coinciden" "Las dos contraseñas de $APP_USER no coinciden."
        continue
      elif weak=$(password_weak_reason "$u1" "$APP_USER"); then
        if ui_yesno "Aviso de seguridad: contraseña débil" "Contraseña de $APP_USER débil: $weak

¿Quieres elegir una más segura?" si; then
          continue
        fi
      fi
    fi
    ADMIN_PWD="$a1"
    APP_PWD="$u1"
    return 0
  done
}

# =============================================================================
#  Pasos de instalacion
# =============================================================================
install_base_packages() {
  [[ -n $DOCKER_DISTRO ]] || { ok "Sistema sin apt: se omiten paquetes base Debian/Ubuntu"; return 0; }
  local pkgs=(ca-certificates curl gnupg)
  if [[ $ENGINE == desktop ]]; then
    pkgs+=(cpu-checker)
    [[ ${XDG_CURRENT_DESKTOP:-} == *GNOME* ]] || pkgs+=(gnome-terminal)
  fi
  if [[ -n $EXTRAS ]]; then pkgs+=(unzip); fi
  apt_install "Paquetes básicos" "${pkgs[@]}" || die "No se pudieron instalar los paquetes básicos."
}

setup_kvm() {
  if ! grep -Eqw 'vmx|svm' /proc/cpuinfo; then
    die "La CPU no ofrece virtualización$(virt_hint). Vuelve a ejecutar el asistente y elige Docker Engine."
  fi
  if [[ ! -e /dev/kvm ]]; then
    ensure_sudo
    local mod="kvm_intel"
    grep -qw svm /proc/cpuinfo && mod="kvm_amd"
    run "Cargando los módulos de KVM" "${SUDO[@]}" modprobe -a kvm "$mod" || true
    if [[ ! -e /dev/kvm ]] && (( ! DRY_RUN )); then
      die "No existe /dev/kvm. Activa Intel VT-x o AMD-V/SVM en la BIOS/UEFI y vuelve a intentarlo."
    fi
  fi
  if command -v kvm-ok >/dev/null 2>&1; then
    log "kvm-ok: $(kvm-ok 2>&1 || true)"
  fi
  ok "Virtualización KVM disponible"
  if ! in_group_db kvm; then
    ensure_sudo
    run "Añadiendo tu usuario al grupo kvm" "${SUDO[@]}" usermod -aG kvm "$USER" || die "No se pudo añadir tu usuario al grupo kvm."
  fi
  if [[ -r /dev/kvm && -w /dev/kvm ]] || (( DRY_RUN )); then
    ok "Tu usuario tiene acceso a /dev/kvm"
  else
    NEEDS_RELOGIN=1
    warn "Tu sesión actual aún no tiene acceso a /dev/kvm: hará falta cerrar sesión y volver a entrar."
  fi
}

remove_conflicts() {
  (( ${#REMOVE_CONFLICTS[@]} )) || return 0
  ensure_sudo
  run "Desinstalando paquetes de Docker no oficiales (${REMOVE_CONFLICTS[*]})" \
    "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get remove -y -o DPkg::Lock::Timeout=300 "${REMOVE_CONFLICTS[@]}" \
    || die "No se pudieron desinstalar los paquetes en conflicto."
}

setup_docker_repo() {
  if grep -rqsE '^[^#]*download\.docker\.com' /etc/apt/sources.list /etc/apt/sources.list.d/; then
    ok "Repositorio oficial de Docker ya configurado"
    return 0
  fi
  local repo_url="https://download.docker.com/linux/${DOCKER_DISTRO:-ubuntu}"
  local gpg_url="$repo_url/gpg"
  ensure_sudo
  make_tmp
  local key="$TMP_DIR/docker.asc" src="$TMP_DIR/docker.sources"
  run "Descargando la clave GPG de Docker" curl -fsSL --proto '=https' --tlsv1.2 --retry 3 -o "$key" "$gpg_url" \
    || die "No se pudo descargar la clave de Docker."
  if (( ! DRY_RUN )); then
    if command -v gpg >/dev/null 2>&1; then
      local fpr
      mkdir -p "$TMP_DIR/gnupg"
      chmod 700 "$TMP_DIR/gnupg"
      fpr=$(GNUPGHOME="$TMP_DIR/gnupg" gpg --batch --show-keys --with-colons "$key" 2>/dev/null \
        | awk -F: '/^fpr:/ {print $10; exit}') || fpr=""
      [[ $fpr == "$DOCKER_GPG_FPR" ]] || die "La clave descargada NO coincide con la huella oficial de Docker ($DOCKER_GPG_FPR). Se aborta por seguridad."
      ok "Huella GPG oficial de Docker verificada"
    else
      warn "gpg no está disponible: no se pudo verificar la huella GPG de Docker."
    fi
  fi
  printf 'Types: deb\nURIs: %s\nSuites: %s\nComponents: stable\nArchitectures: %s\nSigned-By: /etc/apt/keyrings/docker.asc\n' \
    "$repo_url" "$OS_CODENAME" "$ARCH" >"$src"
  run "Instalando clave GPG en /etc/apt/keyrings/docker.asc" "${SUDO[@]}" install -D -m 0644 "$key" /etc/apt/keyrings/docker.asc \
    || die "No se pudo instalar la clave de Docker."
  run "Añadiendo repositorio oficial de Docker ($DOCKER_DISTRO/$OS_CODENAME)" "${SUDO[@]}" install -m 0644 "$src" /etc/apt/sources.list.d/docker.sources \
    || die "No se pudo añadir el repositorio de Docker."
  APT_UPDATED=0
  apt_update_once
}

install_docker_desktop() {
  if pkg_installed docker-desktop; then
    ok "Docker Desktop ya está instalado (versión $(pkg_version docker-desktop))"
    return 0
  fi
  remove_conflicts
  setup_docker_repo
  # Directorio temporal separado para _apt: $TMP_DIR permanece siempre en modo 700
  APT_TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/$APP_CMD-apt.XXXXXX")
  chmod 755 "$APT_TMP_DIR"
  local deb="$APT_TMP_DIR/docker-desktop-amd64.deb" sums="$APT_TMP_DIR/checksums.txt" attempt expected actual
  for attempt in 1 2; do
    info "Descargando Docker Desktop (~450 MB)..."
    download "$DD_DEB_URL" "$deb" || die "No se pudo descargar Docker Desktop."
    (( DRY_RUN )) && break
    if ! curl -fsSL --proto '=https' --tlsv1.2 --retry 3 -o "$sums" "$DD_SUMS_URL"; then
      warn "AVISO DE SEGURIDAD: no se pudo descargar checksums.txt para verificar SHA-256; se comprueba solo estructura del .deb."
      dpkg-deb --info "$deb" >/dev/null 2>&1 || die "El paquete descargado está dañado."
      break
    fi
    expected=$(awk '$2 ~ /docker-desktop-amd64\.deb$/ {print $1}' "$sums")
    actual=$(sha256sum "$deb" | awk '{print $1}')
    if [[ -n $expected && $expected == "$actual" ]]; then
      ok "Suma SHA-256 del paquete Docker Desktop verificada"
      break
    fi
    (( attempt == 2 )) && die "La suma SHA-256 de Docker Desktop no coincide. Se aborta por seguridad."
    warn "La suma SHA-256 no coincide (¿nueva versión publicada durante la descarga?). Reintentando..."
  done
  chmod 644 "$deb" 2>/dev/null || true
  ensure_sudo
  apt_update_once
  run "Instalando Docker Desktop (puede tardar varios minutos)" "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive \
    apt-get install -y -o DPkg::Lock::Timeout=300 "$deb" || die "No se pudo instalar Docker Desktop."
}

install_docker_engine() {
  if (( ENGINE_INSTALLED )); then
    ok "Docker Engine ya está instalado"
  elif [[ -n $DOCKER_DISTRO ]]; then
    remove_conflicts
    setup_docker_repo
    apt_install "Instalando Docker Engine" docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin \
      || die "No se pudo instalar Docker Engine."
  else
    die "Docker Engine no está instalado en $OS_NAME. Instálalo con el gestor de paquetes de tu distribución."
  fi
}

start_docker() {
  if [[ $ENGINE == desktop ]]; then start_docker_desktop; else start_docker_engine; fi
}

relogin_exit() {
  INSTALL_STAGE="relogin"
  save_config
  printf '\n%s\n' "${C_YELLOW}${C_BOLD}$S_RULE${C_RESET}"
  printf '%s\n' "${C_YELLOW}${C_BOLD}  Hace falta CERRAR SESIÓN para continuar${C_RESET}"
  printf '%s\n\n' "${C_YELLOW}${C_BOLD}$S_RULE${C_RESET}"
  printf '%s\n' "Tu usuario se ha añadido al grupo «kvm», pero la sesión actual todavía no lo aplica."
  printf '%s\n\n' "Cierra sesión, vuelve a entrar y ejecuta de nuevo:"
  printf '    %s\n\n' "${C_BOLD}$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo ./oracle-db.sh) instalar${C_RESET}"
  if [[ $UI_MODE == gui ]]; then
    gui_progress_close
    ui_msg "Hace falta cerrar sesión" "Tu usuario se ha añadido al grupo «kvm».
1. Cierra sesión y vuelve a entrar (o reinicia).
2. Vuelve a ejecutar el instalador: recordará tus respuestas (salvo las contraseñas)."
  fi
  exit 0
}

start_docker_desktop() {
  (( NEEDS_RELOGIN )) && relogin_exit
  if [[ $DD_AUTOSTART == yes ]]; then
    run "Activando inicio automático de Docker Desktop" systemctl --user enable docker-desktop || true
  fi
  set_docker_cmd
  if docker_desktop_ready; then
    ok "Docker Desktop ya está en marcha"
  else
    run "Abriendo Docker Desktop" systemctl --user start docker-desktop || die "No se pudo arrancar Docker Desktop."
    printf '\n%s\n' "${C_YELLOW}${C_BOLD}  ACCIÓN NECESARIA en la ventana de Docker Desktop:${C_RESET}"
    printf '%s\n' "  1. Si es la primera vez, acepta el «Docker Subscription Service Agreement» (gratuito uso personal/educativo)."
    printf '%s\n\n' "  2. Puedes saltarte el inicio de sesión («Skip»). La instalación continúa sola."
    if command -v notify-send >/dev/null 2>&1 && (( ! DRY_RUN )); then
      notify-send "$APP_NAME" "Acepta el acuerdo de Docker Desktop para continuar" 2>/dev/null || true
    fi
    if [[ $UI_MODE == gui ]] && (( ! DRY_RUN )); then
      zen --info --title="Acción necesaria en Docker Desktop" --no-markup --width=540 --ok-label="Entendido" \
        --text="Se está abriendo Docker Desktop.

1. La primera vez aparece el acuerdo de Docker: pulsa «Accept».
2. Puedes saltarte el inicio de sesión («Skip»).

La instalación seguirá sola en cuanto Docker Desktop esté listo." &
      GUI_INFO_PID=$!
    fi
    wait_for "Esperando a que Docker Desktop esté listo" 1200 docker_desktop_ready \
      || die "Docker Desktop no ha arrancado en 20 minutos. Revisa ~/.docker/desktop/log/."
    if [[ -n $GUI_INFO_PID ]]; then
      kill "$GUI_INFO_PID" 2>/dev/null || true
      GUI_INFO_PID=""
    fi
  fi
  if (( ! DRY_RUN )); then
    docker context use desktop-linux >>"$LOG_FILE" 2>&1 || true
  fi
  check_desktop_memory
}

check_desktop_memory() {
  (( DRY_RUN )) && return 0
  local bytes mb choice
  while true; do
    bytes=$("${DOCKER[@]}" info --format '{{.MemTotal}}' 2>/dev/null) || bytes=0
    [[ $bytes =~ ^[0-9]+$ ]] || bytes=0
    mb=$((bytes / 1048576))
    if (( mb >= VM_MEM_MIN_MB )); then
      ok "Memoria disponible para Docker: $(mb_to_gb "$mb") GB"
      return 0
    fi
    choice=$(ui_menu "Poca memoria para Docker" "Docker Desktop solo tiene $(mb_to_gb "$mb") GB y $DB_LABEL recomienda al menos $(mb_to_gb "$VM_MEM_MIN_MB") GB.

En Docker Desktop: Settings > Resources > Advanced > Memory limit > Apply & restart." check \
      check "Ya lo he cambiado: comprobar otra vez" \
      continue "Continuar de todas formas (puede fallar)" \
      cancel "Cancelar la instalación") || choice="cancel"
    case $choice in
      check) wait_for "Esperando a Docker Desktop" 300 docker_desktop_ready || true ;;
      continue) warn "Se continúa con poca memoria para Docker."; return 0 ;;
      *) die "Instalación detenida. Aumenta la memoria de Docker Desktop y reintenta." ;;
    esac
  done
}

start_docker_engine() {
  if (( HAS_SYSTEMD )) && ! systemctl is-active --quiet docker 2>/dev/null; then
    ensure_sudo
    run "Arrancando el servicio de Docker" "${SUDO[@]}" systemctl enable --now docker.service || die "No se pudo arrancar Docker."
  elif docker --context default info >/dev/null 2>&1 || docker info >/dev/null 2>&1; then
    ok "El servicio de Docker está en marcha"
  fi
  if getent group docker >/dev/null 2>&1 && ! in_group_db docker; then
    ensure_sudo
    run "Añadiendo tu usuario al grupo docker" "${SUDO[@]}" usermod -aG docker "$USER" || true
    DOCKER_GROUP_ADDED=1
    warn "AVISO DE SEGURIDAD: pertenecer al grupo 'docker' otorga privilegios equivalentes a root en este equipo."
  fi
  set_docker_cmd
  wait_for "Comprobando que Docker responde" 120 docker_ready || die "Docker no responde. Prueba: sudo systemctl status docker"
  if (( ! DRY_RUN )); then
    local bytes
    bytes=$("${DOCKER[@]}" info --format '{{.MemTotal}}' 2>/dev/null) || bytes=0
    [[ $bytes =~ ^[0-9]+$ ]] || bytes=0
    if (( bytes / 1048576 < VM_MEM_MIN_MB )); then
      warn "Memoria justa para $DB_LABEL (recomendado $(mb_to_gb "$VM_MEM_MIN_MB") GB)."
    fi
  fi
}

pull_progress() {
  local line id start=$SECONDS
  local -A seen=() finished=()
  while IFS= read -r line; do
    printf '%s\n' "$line" >>"${LOG_FILE:-/dev/null}"
    if [[ $line =~ ^([0-9a-f]{12}):\ (.*)$ ]]; then
      id="${BASH_REMATCH[1]}"
      seen[$id]=1
      case ${BASH_REMATCH[2]} in
        "Pull complete"* | "Already exists"*) finished[$id]=1 ;;
      esac
    fi
    if (( ${#seen[@]} )); then
      gui_note "Descargando imagen: ${#finished[@]} de ${#seen[@]} capas ($(fmt_time $((SECONDS - start))))"
    else
      gui_note "Descargando imagen ($(fmt_time $((SECONDS - start))))"
    fi
  done
  return 0
}

docker_pull() {
  local img="$1" errf="$TMP_DIR/pull.err"
  if (( DRY_RUN )); then
    printf '%s docker pull %s\n' "${C_DIM}[simulacion]${C_RESET}" "$img"
    return 0
  fi
  log "PULL $img"
  if [[ $UI_MODE == gui ]]; then
    if "${DOCKER[@]}" pull "$img" 2>"$errf" | pull_progress; then return 0; fi
  elif "${DOCKER[@]}" pull "$img" 2>"$errf"; then
    return 0
  fi
  cat "$errf" >&2
  cat "$errf" >>"$LOG_FILE"
  if [[ $ENGINE == desktop ]] && grep -qi 'error getting credentials' "$errf"; then
    warn "Reintentando la descarga sin el almacén de credenciales de Docker Desktop..."
    mkdir -p "$TMP_DIR/docker-anon"
    chmod 700 "$TMP_DIR/docker-anon"
    printf '{}\n' >"$TMP_DIR/docker-anon/config.json"
    if DOCKER_CONFIG="$TMP_DIR/docker-anon" docker -H "unix://$HOME/.docker/desktop/docker.sock" pull "$img" 2>"$errf"; then
      return 0
    fi
    cat "$errf" >&2
  fi
  return 1
}

registry_pull() {
  local img="$1" cfg="$TMP_DIR/registro-oracle" sock rc=0 d=()
  if (( DRY_RUN )); then
    printf '%s docker login %s (cuenta de Oracle) + docker pull %s\n' "${C_DIM}[simulacion]${C_RESET}" "$ORACLE_REGISTRY" "$img"
    return 0
  fi
  [[ -n $REG_USER && -n $REG_TOKEN ]] || maybe_registry_login
  mkdir -p "$cfg"
  chmod 700 "$cfg"
  printf '{}\n' >"$cfg/config.json"
  if [[ $ENGINE == desktop ]]; then sock="unix://$HOME/.docker/desktop/docker.sock"; else sock="unix:///var/run/docker.sock"; fi
  d=(env DOCKER_CONFIG="$cfg" docker -H "$sock")
  [[ ${DOCKER[0]} == sudo ]] && d=("${SUDO[@]}" "${d[@]}")
  info "Iniciando sesión temporal en $ORACLE_REGISTRY como $REG_USER..."
  if ! printf '%s\n' "$REG_TOKEN" | "${d[@]}" login "$ORACLE_REGISTRY" --username "$REG_USER" --password-stdin >>"$LOG_FILE" 2>&1; then
    rm -rf -- "$cfg"
    err "No se pudo iniciar sesión: revisa tu correo y el Auth Token."
    return 1
  fi
  ok "Sesión iniciada en el registro de Oracle"
  if [[ $UI_MODE == gui ]]; then
    "${d[@]}" pull "$img" 2>"$TMP_DIR/pull.err" | pull_progress || rc=$?
  else
    "${d[@]}" pull "$img" 2>"$TMP_DIR/pull.err" || rc=$?
  fi
  "${d[@]}" logout "$ORACLE_REGISTRY" >/dev/null 2>&1 || true
  rm -rf -- "$cfg"
  REG_TOKEN=""
  if (( rc != 0 )); then
    cat "$TMP_DIR/pull.err" >&2
    cat "$TMP_DIR/pull.err" >>"$LOG_FILE"
  fi
  return "$rc"
}

pull_image() {
  if image_exists "$IMAGE"; then
    ok "Imagen ya descargada: $IMAGE"
    return 0
  fi
  make_tmp
  if (( NEEDS_LOGIN )); then
    info "Descargando $IMAGE (puede tardar bastante)..."
    if registry_pull "$IMAGE"; then
      ok "Imagen descargada: $IMAGE"
      return 0
    fi
    die "No se pudo descargar $IMAGE. Comprueba usuario, Auth Token, licencia aceptada en $ORACLE_REGISTRY y tu red."
  fi
  local attempt
  for attempt in 1 2 3; do
    info "Descargando $IMAGE (intento $attempt de 3)..."
    if docker_pull "$IMAGE"; then
      ok "Imagen descargada: $IMAGE"
      return 0
    fi
    if is_oracle_registry_image "$IMAGE" \
      && grep -qiE 'objectstorage|oraclecloud|i/o timeout|no such host|connection refused|tls' "$TMP_DIR/pull.err" 2>/dev/null; then
      break
    fi
    if (( attempt < 3 )); then
      warn "La descarga falló; reintento en 10 segundos."
      sleep 10
    fi
  done
  local alt
  if alt=$(hub_equivalent_image "$IMAGE"); then
    if ui_yesno "No se pudo descargar la imagen oficial" "Falló la descarga oficial (suele pasar cuando la red bloquea Oracle Cloud Storage).

¿Descargar la imagen equivalente de Docker Hub?

   $alt" si; then
      IMAGE="$alt"
      IMAGE_KEY=$(catalog_key_for_image "$alt") || IMAGE_KEY="personalizada"
      image_profile "$IMAGE" "$IMAGE_KEY" || true
      pull_image
      return
    fi
  fi
  die "No se pudo descargar la imagen $IMAGE."
}

wait_db() {
  local mode="$1" timeout="$FIRST_TIMEOUT" start=$SECONDS i=0 frames='|/-\' st state restarts logs last
  if (( DRY_RUN )); then
    printf '%s Esperar el mensaje «DATABASE IS READY TO USE!»\n' "${C_DIM}[simulacion]${C_RESET}"
    return 0
  fi
  if [[ $mode == reinicio ]]; then
    timeout=900
    if db_sql_ready; then ok "Base de datos abierta y lista"; return 0; fi
  fi
  if [[ $mode == nueva ]]; then
    info "Oracle está inicializando la base de datos ($FIRST_HINT)..."
  else
    info "Arrancando Oracle (normalmente menos de un minuto)..."
  fi
  while true; do
    st=$("${DOCKER[@]}" inspect -f '{{.State.Status}} {{.RestartCount}}' "$CONTAINER_NAME" 2>/dev/null) || st="missing 0"
    state=${st%% *}
    restarts=${st##* }
    if [[ $state != running ]] || (( restarts > 0 )); then
      [[ -t 1 ]] && printf '\r\e[K'
      err "El contenedor se ha detenido inesperadamente (estado: $state)."
      print_container_logs 40
      return 1
    fi
    logs=$("${DOCKER[@]}" logs --tail 200 --since "$CONTAINER_SINCE" "$CONTAINER_NAME" 2>&1) || logs=""
    if [[ $logs == *"DATABASE IS READY TO USE"* ]]; then break; fi
    if [[ $logs == *"DATABASE SETUP WAS NOT SUCCESSFUL"* ]]; then
      [[ -t 1 ]] && printf '\r\e[K'
      err "La creación de la base de datos ha fallado."
      print_container_logs 40
      return 1
    fi
    if [[ $mode == reinicio ]] && db_sql_ready; then break; fi
    if (( SECONDS - start > timeout )); then
      [[ -t 1 ]] && printf '\r\e[K'
      err "Oracle no ha arrancado en $((timeout / 60)) minutos."
      print_container_logs 30
      return 1
    fi
    last=$(printf '%s\n' "$logs" | grep -v '^[[:space:]]*$' | tail -n 1 | cut -c1-45) || last=""
    gui_note "Preparando Oracle... $(fmt_time $((SECONDS - start))) · ${last}"
    if [[ -t 1 ]]; then
      printf '\r\e[K %s Preparando Oracle... %s  %s' "${C_CYAN}${frames:i++%4:1}${C_RESET}" \
        "$(fmt_time $((SECONDS - start)))" "${C_DIM}${last}${C_RESET}"
    fi
    sleep 4
  done
  [[ -t 1 ]] && printf '\r\e[K'
  ok "Base de datos lista (en $(fmt_time $((SECONDS - start))))"
}

create_or_reuse_container() {
  local state fresh=1
  state=$(container_state)
  if [[ -n $state && -z $EXISTING_ACTION ]]; then ask_existing_container "$state"; fi
  if [[ $EXISTING_ACTION == rename ]]; then
    die "Ya existe un contenedor '$CONTAINER_NAME'. Vuelve a ejecutar '$APP_CMD instalar' y elige otro nombre."
  fi
  if [[ -n $state ]]; then
    case $EXISTING_ACTION in
      keep)
        if [[ $state != running ]]; then
          CONTAINER_SINCE=$(( $(date +%s) - 5 ))
          run "Arrancando el contenedor existente '$CONTAINER_NAME'" "${DOCKER[@]}" start "$CONTAINER_NAME" \
            || die "No se pudo arrancar el contenedor existente."
        else
          ok "El contenedor '$CONTAINER_NAME' ya está en marcha"
        fi
        wait_db reinicio || die "La base de datos existente no arranca."
        return 0 ;;
      recreate)
        run "Eliminando el contenedor anterior (los datos se conservan)" "${DOCKER[@]}" rm -f "$CONTAINER_NAME" \
          || die "No se pudo eliminar el contenedor anterior." ;;
      wipe)
        run "Eliminando el contenedor anterior" "${DOCKER[@]}" rm -f "$CONTAINER_NAME" \
          || die "No se pudo eliminar el contenedor anterior."
        if (( DATA_IS_BIND )); then
          warn "Los datos antiguos están en la carpeta $VOLUME_NAME: no se borran automáticamente."
          VOLUME_NAME="${CONTAINER_NAME}-datos"
          DATA_IS_BIND=0
        fi
        if volume_exists; then
          run "Eliminando el volumen de datos anterior" "${DOCKER[@]}" volume rm -f "$VOLUME_NAME" \
            || die "No se pudo eliminar el volumen anterior."
        fi ;;
    esac
  fi
  if (( DATA_IS_BIND )); then
    fresh=0
    if [[ ! -d $VOLUME_NAME ]]; then
      fresh=1
      (( DRY_RUN )) || mkdir -p "$VOLUME_NAME"
    elif [[ -z $(ls -A "$VOLUME_NAME" 2>/dev/null) ]]; then
      fresh=1
    fi
    info "Datos en carpeta local: $VOLUME_NAME"
  else
    if volume_exists; then
      fresh=0
      info "Se reutilizan los datos existentes del volumen '$VOLUME_NAME'."
    fi
    run "Creando volumen de datos '$VOLUME_NAME'" "${DOCKER[@]}" volume create "$VOLUME_NAME" \
      || die "No se pudo crear el volumen de datos."
  fi

  local args=(run -d --name "$CONTAINER_NAME"
    -p "$BIND_ADDR:$HOST_PORT:1521"
    -v "$VOLUME_NAME:$DATA_PATH"
    --restart "$RESTART_POLICY"
    --log-driver json-file --log-opt max-size=20m --log-opt max-file=3
    --pids-limit "${PIDS_LIMIT:-2048}"
    --shm-size "${SHM_SIZE:-1g}"
    --label "$APP_CMD.gestionado-por=$APP_CMD.sh"
    --label "$APP_CMD.version=$DB_VERSION"
    --label "$APP_CMD.servicio=$DB_SERVICE")

  [[ -n $EM_PORT ]] && args+=(-p "127.0.0.1:$EM_PORT:5500")
  [[ -n $MEM_LIMIT ]] && args+=(--memory "$MEM_LIMIT")
  [[ -n $CPU_LIMIT ]] && args+=(--cpus "$CPU_LIMIT")
  [[ -n $TZ_NAME ]] && args+=(-e "TZ=$TZ_NAME")
  if [[ -n $INIT_DIR && -d $INIT_DIR ]]; then
    args+=(-v "$INIT_DIR:$INIT_DEST:ro")
  fi

  # Healthcheck nativo en imagenes gvenzl modernas
  if [[ $PWD_STYLE == gvenzl && $DB_VERSION != 11g-xe ]]; then
    args+=(--health-cmd "/opt/oracle/healthcheck.sh" --health-interval 30s --health-timeout 10s --health-retries 5 --health-start-period 180s)
  fi

  # Sin contraseña en variables de entorno: siempre se fija luego por SQL via stdin
  if [[ $PWD_STYLE == gvenzl ]]; then
    args+=(-e ORACLE_RANDOM_PASSWORD=yes)
  else
    args+=(-e "ORACLE_CHARACTERSET=${CHARSET:-AL32UTF8}")
    if [[ $DB_FAMILY == ee ]]; then
      args+=(-e "ORACLE_SID=$CDB_NAME" -e "ORACLE_PDB=$PDB_NAME" -e "ORACLE_EDITION=$DB_EDITION")
    fi
  fi

  args+=("$IMAGE")
  CONTAINER_SINCE=$(( $(date +%s) - 5 ))
  run "Creando y arrancando el contenedor '$CONTAINER_NAME'" "${DOCKER[@]}" "${args[@]}" \
    || die "No se pudo crear el contenedor. Comprueba si el puerto $HOST_PORT está libre: ss -ltnp | grep $HOST_PORT"
  if (( fresh )); then
    wait_db nueva || die "La base de datos no se ha podido crear."
  else
    wait_db reinicio || die "La base de datos no ha arrancado con los datos existentes."
  fi
}

configure_db() {
  { admin_sql "$ADMIN_PWD"; printf 'EXIT SUCCESS\n'; } \
    | run_sql_script "Contraseña de $(admin_names) configurada" \
    || die "No se pudo configurar la contraseña de administración."
  if [[ -n $APP_USER ]]; then
    { pdb_switch_sql; user_sql "$APP_USER" "$APP_PWD" "$USER_ROLE" "$DB_PROFILE" "$USER_QUOTA" "$CUSTOM_TS"; printf 'EXIT SUCCESS\n'; } \
      | run_sql_script "Usuario $APP_USER listo en $DB_SERVICE ($USER_ROLE · $DB_PROFILE)" \
      || die "No se pudo crear el usuario $APP_USER."
  fi
  (( DRY_RUN )) && return 0
  if verify_login SYSTEM "$ADMIN_PWD"; then
    ok "Conexión verificada: SYSTEM@$DB_SERVICE"
  else
    warn "No se pudo comprobar la conexión de SYSTEM (revisa con: $APP_CMD sql system)."
  fi
  if [[ -n $APP_USER ]]; then
    if verify_login "$APP_USER" "$APP_PWD"; then
      ok "Conexión verificada: $APP_USER@$DB_SERVICE"
    else
      warn "No se pudo comprobar la conexión de $APP_USER."
    fi
  fi
}

write_wrapper() {
  local dest="$1" target="$2" pre_line="${3:-}"
  if (( DRY_RUN )); then
    printf '%s crear %s -> %s\n' "${C_DIM}[simulacion]${C_RESET}" "$dest" "$target"
    return 0
  fi
  mkdir -p "$(dirname "$dest")"
  {
    printf '#!/bin/sh\n# Creado por %s.sh\n' "$APP_CMD"
    [[ -n $pre_line ]] && printf '%s\n' "$pre_line"
    printf 'exec %s "$@"\n' "$(printf '%q' "$target")"
  } >"$dest"
  chmod 0755 "$dest"
}

unpack_zip() {
  run "$1" bash -c 'rm -rf -- "$3" && mkdir -p "$2" && unzip -q "$1" -d "$2"' _ "$2" "$(dirname "$3")" "$3"
}

java_major() {
  local v
  v=$(java -version 2>&1 | awk -F'"' '/version/ {print $2; exit}') || v=""
  v=${v#1.}
  printf '%s' "${v%%.*}"
}

jdk17_home() { printf '/usr/lib/jvm/java-17-openjdk-%s' "$ARCH"; }

install_sqlcl() {
  local major
  major=$(java_major 2>/dev/null) || major=""
  if [[ ! $major =~ ^[0-9]+$ ]] || (( major < 17 )); then
    [[ -n $DOCKER_DISTRO ]] && apt_install "Java 17 para SQLcl" openjdk-17-jre-headless || { warn "Instala Java 17 para usar SQLcl."; return 1; }
  fi
  [[ -n $DOCKER_DISTRO ]] && apt_install "unzip" unzip || true
  make_tmp
  warn "Nota de integridad: Oracle no publica suma SHA-256 fija para sqlcl-latest.zip; se descarga solo por HTTPS TLS 1.2+ oficial."
  info "Descargando SQLcl (~120 MB)..."
  download "$SQLCL_URL" "$TMP_DIR/sqlcl.zip" || return 1
  if (( ! DRY_RUN )) && ! unzip -tq "$TMP_DIR/sqlcl.zip" >/dev/null 2>&1; then
    err "El archivo de SQLcl está dañado."
    return 1
  fi
  unpack_zip "Instalando SQLcl en $DATA_DIR/sqlcl" "$TMP_DIR/sqlcl.zip" "$DATA_DIR/sqlcl" || return 1
  write_wrapper "$BIN_DIR/sql" "$DATA_DIR/sqlcl/bin/sql"
  ok "SQLcl instalado: comando 'sql'"
}

write_sqldeveloper_launcher() {
  mkdir -p "$APPS_DIR"
  cat >"$APPS_DIR/$APP_CMD-sqldeveloper.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Oracle SQL Developer
Comment=Cliente gráfico para Oracle Database
Exec="$BIN_DIR/sqldeveloper"
Icon=$DATA_DIR/sqldeveloper/icon.png
Terminal=false
Categories=Development;Database;
EOF
}

install_sqldeveloper() {
  local jdk
  jdk=$(jdk17_home)
  [[ -n $DOCKER_DISTRO ]] && apt_install "JDK 17 para SQL Developer" openjdk-17-jdk || { warn "Instala JDK 17 para usar SQL Developer."; return 1; }
  [[ -n $DOCKER_DISTRO ]] && apt_install "unzip" unzip || true
  make_tmp
  warn "Nota de integridad: Oracle no ofrece SHA-256 descargable para SQL Developer; se verifica HTTPS TLS 1.2+ oficial e integridad del ZIP."
  info "Descargando SQL Developer 24.3.1 (~560 MB)..."
  download "$SQLDEV_URL" "$TMP_DIR/sqldeveloper.zip" || return 1
  if (( ! DRY_RUN )) && ! unzip -tq "$TMP_DIR/sqldeveloper.zip" >/dev/null 2>&1; then
    err "El archivo de SQL Developer está dañado."
    return 1
  fi
  unpack_zip "Instalando SQL Developer en $DATA_DIR/sqldeveloper" "$TMP_DIR/sqldeveloper.zip" "$DATA_DIR/sqldeveloper" || return 1
  if (( ! DRY_RUN )); then
    printf '\n# Añadido por %s.sh\nSetJavaHome %s\n' "$APP_CMD" "$jdk" \
      >>"$DATA_DIR/sqldeveloper/sqldeveloper/bin/sqldeveloper.conf"
    chmod +x "$DATA_DIR/sqldeveloper/sqldeveloper.sh"
    write_sqldeveloper_launcher
  fi
  write_wrapper "$BIN_DIR/sqldeveloper" "$DATA_DIR/sqldeveloper/sqldeveloper.sh" "export JAVA_HOME=\"$jdk\""
  ok "SQL Developer instalado"
}

install_dbeaver() {
  if command -v dbeaver-ce >/dev/null 2>&1 || command -v dbeaver >/dev/null 2>&1; then
    ok "DBeaver ya está instalado"
    return 0
  fi
  [[ -n $DOCKER_DISTRO && $ARCH == amd64 ]] || { warn "Instalación automática de DBeaver disponible en Ubuntu/Debian amd64. Descárgalo desde https://dbeaver.io/download/"; return 1; }
  local ddir
  ddir=$(mktemp -d "${TMPDIR:-/tmp}/$APP_CMD-dbv.XXXXXX")
  chmod 755 "$ddir"
  warn "Nota de integridad: DBeaver se descarga por HTTPS TLS 1.2+ desde dbeaver.io."
  info "Descargando DBeaver Community (~130 MB)..."
  if ! download "$DBEAVER_DEB_URL" "$ddir/dbeaver.deb"; then
    rm -rf -- "$ddir"
    return 1
  fi
  if (( ! DRY_RUN )); then
    chmod 644 "$ddir/dbeaver.deb"
    ensure_sudo
    apt_update_once
    run "Instalando DBeaver Community" "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y -o DPkg::Lock::Timeout=300 "$ddir/dbeaver.deb" || { rm -rf -- "$ddir"; return 1; }
  fi
  rm -rf -- "$ddir"
  ok "DBeaver Community instalado"
}

install_extras() {
  if [[ -z $EXTRAS ]]; then
    ok "Sin herramientas opcionales (SQL*Plus del contenedor: '$APP_CMD sql')"
    return 0
  fi
  [[ " $EXTRAS " == *" sqlcl "* ]] && { install_sqlcl || warn "No se pudo instalar SQLcl."; }
  [[ " $EXTRAS " == *" sqldeveloper "* ]] && { install_sqldeveloper || warn "No se pudo instalar SQL Developer."; }
  [[ " $EXTRAS " == *" dbeaver "* ]] && { install_dbeaver || warn "No se pudo instalar DBeaver."; }
  return 0
}

install_helper() {
  local self
  self=$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null) || self=""
  if [[ -z $self || ! -f $self ]]; then
    warn "No se pudo instalar el comando '$APP_CMD'."
    return 0
  fi
  if [[ -e $BIN_DIR/$APP_CMD && $self -ef $BIN_DIR/$APP_CMD ]]; then
    ok "Comando '$APP_CMD' ya instalado en $BIN_DIR"
  else
    run "Instalando el comando '$APP_CMD' en $BIN_DIR" install -D -m 0755 "$self" "$BIN_DIR/$APP_CMD" \
      || warn "No se pudo instalar el comando '$APP_CMD'."
  fi
  # Instalar tambien el modulo del laboratorio SQL ligero si existe junto al script
  local lab_src=""
  if [[ -r "$SCRIPT_DIR/lib/oracle_lab.py" ]]; then
    lab_src="$SCRIPT_DIR/lib/oracle_lab.py"
  elif [[ -r "$(dirname "$self")/lib/oracle_lab.py" ]]; then
    lab_src="$(dirname "$self")/lib/oracle_lab.py"
  fi
  if [[ -n $lab_src ]]; then
    run "Instalando laboratorio SQL sin Docker en $DATA_DIR" install -D -m 0755 "$lab_src" "$DATA_DIR/oracle_lab.py" || true
  fi
  return 0
}

write_icon() {
  cat >"$1" <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">
  <rect x="8" y="8" width="112" height="112" rx="26" fill="#c74634"/>
  <g fill="none" stroke="#ffffff" stroke-width="7" stroke-linecap="round">
    <ellipse cx="64" cy="38" rx="31" ry="11"/>
    <path d="M33 38v52c0 6 14 11 31 11s31-5 31-11V38"/>
    <path d="M33 64c0 6 14 11 31 11s31-5 31-11"/>
  </g>
</svg>
SVG
}

install_desktop_entry() {
  [[ -n ${XDG_CURRENT_DESKTOP:-}${WAYLAND_DISPLAY:-}${DISPLAY:-} ]] || return 0
  if (( DRY_RUN )); then
    printf '%s crear acceso «Oracle Database (Docker)» en el menú\n' "${C_DIM}[simulacion]${C_RESET}"
    return 0
  fi
  mkdir -p "$DATA_DIR" "$APPS_DIR"
  write_icon "$DATA_DIR/$APP_CMD.svg"
  cat >"$APPS_DIR/$APP_CMD.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Oracle Database (Docker)
GenericName=Base de datos Oracle
Comment=Gestiona Oracle Database, copias de seguridad, auditoria y laboratorio SQL
Exec="$BIN_DIR/$APP_CMD" --gui
Icon=$DATA_DIR/$APP_CMD.svg
Terminal=false
Categories=Development;Database;
Keywords=oracle;sql;database;dba;
EOF
  ok "Acceso «Oracle Database (Docker)» añadido al menú de aplicaciones"
}

connection_text() {
  local host_note="" user_hint="${APP_USER:-SYSTEM}" admins="SYSTEM · SYS (como SYSDBA)"
  [[ $BIND_ADDR != 127.0.0.1 ]] && host_note="  (escuchando en $BIND_ADDR - tráfico TCP sin cifrar)"
  [[ -n $PDB_NAME && $PWD_STYLE == oficial ]] && admins+=" · PDBADMIN"
  printf 'Versión: %s · instancia: %s\n\n' "${DB_LABEL:-Oracle Database}" "${CONTAINER_NAME:-?}"
  printf 'Datos de conexión\n'
  printf '  Host ............. localhost%s\n' "$host_note"
  printf '  Puerto ........... %s\n' "$HOST_PORT"
  if [[ -n $PDB_NAME ]]; then
    printf '  Servicio (PDB) ... %s   <- usa este para trabajar\n' "$PDB_NAME"
    printf '  Servicio (CDB) ... %s\n' "$CDB_NAME"
  else
    printf '  Servicio ......... %s\n' "$CDB_NAME"
  fi
  [[ -n $EM_PORT ]] && printf '  EM Express ....... https://localhost:%s/em\n' "$EM_PORT"
  cat <<EOF
  Tu usuario ....... ${APP_USER:-(no creado)} (${USER_ROLE:-desarrollador} · ${DB_PROFILE:-$PROFILE_PRACTICE})
  Administración ... $admins

Cadenas de conexión
  SQL*Plus / SQLcl . $user_hint@//localhost:$HOST_PORT/$DB_SERVICE
  JDBC ............. jdbc:oracle:thin:@//localhost:$HOST_PORT/$DB_SERVICE
  Python oracledb .. oracledb.connect(user="$user_hint", password="...", dsn="localhost:$HOST_PORT/$DB_SERVICE")
  SQL Developer .... Tipo «Básico» · Host localhost · Puerto $HOST_PORT · Nombre del servicio $DB_SERVICE

Entrada tnsnames.ora
  ${CONTAINER_NAME^^} = (DESCRIPTION=(ADDRESS=(PROTOCOL=TCP)(HOST=localhost)(PORT=$HOST_PORT))(CONNECT_DATA=(SERVICE_NAME=$DB_SERVICE)))

Acceso remoto seguro (túnel SSH sin exponer el puerto 1521)
  ssh -N -L $HOST_PORT:127.0.0.1:$HOST_PORT <usuario>@<ip-de-este-equipo>

Comandos principales
  $APP_CMD estado · iniciar · parar · reiniciar · sql · ejecutar · backup · seguridad · listar
EOF
}

write_info_file() {
  INFO_FILE="$CONFIG_DIR/conexion-${CONTAINER_NAME:-actual}.txt"
  if (( DRY_RUN )); then
    printf '%s guardar datos de conexión en %s\n' "${C_DIM}[simulacion]${C_RESET}" "$INFO_FILE"
    return 0
  fi
  mkdir -p "$CONFIG_DIR"
  chmod 700 "$CONFIG_DIR"
  {
    printf '%s · contenedor %s · imagen %s\n' "$DB_LABEL" "$CONTAINER_NAME" "$IMAGE"
    printf 'Generado el %(%F %H:%M)T (las contraseñas no se guardan)\n\n' -1
    connection_text
  } >"$INFO_FILE"
  chmod 600 "$INFO_FILE"
  cp -- "$INFO_FILE" "$CONFIG_DIR/conexion.txt"
  chmod 600 "$CONFIG_DIR/conexion.txt"
}

show_final_summary() {
  if (( DRY_RUN )); then
    printf '\n%s\n' "${C_BOLD}Simulación terminada: no se ha cambiado nada.${C_RESET}"
    if [[ $UI_MODE == gui ]]; then
      gui_progress_close
      ui_msg "Simulación terminada" "No se ha cambiado nada. Con una instalación real, estos serían tus datos:

$(connection_text)"
    fi
    return 0
  fi
  printf '\n%s\n' "${C_GREEN}${C_BOLD}$S_RULE${C_RESET}"
  printf '%s\n' "${C_GREEN}${C_BOLD}  $S_OK $DB_LABEL ($CONTAINER_NAME) lista para usar${C_RESET}"
  printf '%s\n\n' "${C_GREEN}${C_BOLD}$S_RULE${C_RESET}"
  connection_text
  printf '\n'
  if [[ ":$PATH:" != *":$BIN_DIR:"* ]]; then
    info "Para usar '$APP_CMD' en esta terminal: source ~/.profile (al reiniciar sesión funciona siempre)."
  fi
  info "Las contraseñas no se guardan en disco. Si olvidas una: $APP_CMD password"
  info "La contraseña aleatoria que aparece en 'docker logs' era temporal: ya no sirve."
  if (( DOCKER_GROUP_ADDED )); then
    warn "Te añadí al grupo docker (privilegios equivalentes a root): tras cerrar sesión podrás usar 'docker' sin sudo."
  fi
  info "Ejecuta '$APP_CMD seguridad' en cualquier momento para auditar tu instalación."
  info "Datos de conexión: $INFO_FILE"
  info "Registro: $LOG_FILE"
  if [[ $UI_MODE == gui ]]; then
    gui_progress_close
    local btn args=(--info --title="$DB_LABEL lista" --no-markup --width=680 --ok-label="Cerrar")
    [[ -z ${GUI_IN_PANEL:-} ]] && args+=(--extra-button="Abrir el panel")
    btn=$(zen "${args[@]}" --text="$(connection_text)

Las contraseñas no se guardan en ningún archivo. Si olvidas una, usa «Cambiar contraseña» en el panel.") || true
    if [[ $btn == "Abrir el panel" ]]; then gui_panel; fi
  fi
  return 0
}

install_run() {
  make_tmp
  STEP_N=0
  if [[ $ENGINE == desktop ]]; then STEP_TOTAL=8; else STEP_TOTAL=7; fi
  step "Paquetes básicos del sistema"
  install_base_packages
  if [[ $ENGINE == desktop ]]; then
    step "Virtualización (KVM)"
    setup_kvm
    step "Docker Desktop"
    install_docker_desktop
  else
    step "Docker Engine"
    install_docker_engine
  fi
  step "Arrancando Docker"
  start_docker
  step "Imagen de $DB_LABEL"
  pull_image
  step "Contenedor de Oracle"
  create_or_reuse_container
  step "Contraseñas y usuario de trabajo"
  configure_db
  step "Herramientas, comando '$APP_CMD' y acceso en el menú"
  install_extras
  install_helper
  install_desktop_entry
  INSTALL_STAGE="completo"
  INSTALLED_AT=$(date '+%F %H:%M')
  save_config
  write_info_file
  if (( EXPORT_COMPOSE_AFTER )); then
    cmd_compose "$PWD/docker-compose-${CONTAINER_NAME}.yml" || true
  fi
  show_final_summary
}

migrate_legacy() {
  local old_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/$LEGACY_CMD"
  local old_state="${XDG_STATE_HOME:-$HOME/.local/state}/$LEGACY_CMD"
  local old_data="${XDG_DATA_HOME:-$HOME/.local/share}/$LEGACY_CMD"
  [[ -d $old_cfg && ! -e $CONFIG_DIR ]] || return 0
  if (( DRY_RUN )); then
    printf '%s migrar %s -> %s\n' "${C_DIM}[simulacion]${C_RESET}" "$old_cfg" "$CONFIG_DIR"
    return 0
  fi
  mkdir -p "$(dirname "$CONFIG_DIR")"
  mv -- "$old_cfg" "$CONFIG_DIR"
  [[ -d $old_state && ! -e $STATE_DIR ]] && mv -- "$old_state" "$STATE_DIR"
  [[ -d $old_data && ! -e $DATA_DIR ]] && mv -- "$old_data" "$DATA_DIR"
  rm -f -- "$DATA_DIR/$LEGACY_CMD.svg" "$APPS_DIR/$LEGACY_CMD.desktop"
  if [[ -f $BIN_DIR/$LEGACY_CMD ]] && grep -q "$LEGACY_CMD.sh" "$BIN_DIR/$LEGACY_CMD" 2>/dev/null; then
    rm -f -- "$BIN_DIR/$LEGACY_CMD"
  fi
  if [[ -f $BIN_DIR/sql ]] && grep -q "$old_data" "$BIN_DIR/sql" 2>/dev/null; then
    write_wrapper "$BIN_DIR/sql" "$DATA_DIR/sqlcl/bin/sql"
  fi
  if [[ -f $BIN_DIR/sqldeveloper ]] && grep -q "$old_data" "$BIN_DIR/sqldeveloper" 2>/dev/null; then
    write_wrapper "$BIN_DIR/sqldeveloper" "$DATA_DIR/sqldeveloper/sqldeveloper.sh" "export JAVA_HOME=\"$(jdk17_home)\""
  fi
  if [[ -f $APPS_DIR/$LEGACY_CMD-sqldeveloper.desktop ]]; then
    rm -f -- "$APPS_DIR/$LEGACY_CMD-sqldeveloper.desktop"
    write_sqldeveloper_launcher
  fi
  MIGRATED=1
  return 0
}

after_migration() {
  (( MIGRATED )) || return 0
  load_config || true
  install_helper
  install_desktop_entry
  [[ -n $IMAGE && -n $CONTAINER_NAME ]] && write_info_file
  info "Tu instalación anterior se ha migrado al comando '$APP_CMD'."
  return 0
}

# =============================================================================
#  Comandos de instalacion, ciclo de vida y multi-instancia
# =============================================================================
cmd_install() {
  init_log instalacion
  ui_init
  load_config || true
  PREV_VERSION="$DB_VERSION"
  preflight_collect
  local m msg
  for m in "${PF_OK[@]}"; do log "OK    $m"; done
  if (( ${#PF_ERR[@]} )); then
    for m in "${PF_WARN[@]}"; do warn "$m"; done
    for m in "${PF_ERR[@]}"; do err "$m"; done
    msg="No se puede instalar Oracle en Docker en este equipo:
$(printf -- '- %s\n' "${PF_ERR[@]}")

Aun así puedes aprender o trabajar con Oracle sin instalar Docker:
- '$APP_CMD laboratorio': consola SQL compatible con Oracle (<15 MB RAM, 20 ejercicios).
- '$APP_CMD remoto': conecta a un servidor Oracle de clase o a Oracle Cloud.
- '$APP_CMD nube': Oracle Live SQL y Autonomous Database gratis en la nube."
    [[ $UI_MODE == gui ]] || ui_msg "No se puede instalar en Docker" "$msg"
    die "$msg"
  fi
  [[ $INSTALL_STAGE == relogin ]] && info "Continuando la instalación que quedó pendiente de cerrar sesión."
  if [[ $UI_MODE == gui ]]; then
    wizard_gui
  else
    if (( ${#PF_WARN[@]} )); then
      for m in "${PF_WARN[@]}"; do warn "$m"; done
      ui_yesno "Avisos" "Se han encontrado estos avisos:

$(printf -- '- %s\n\n' "${PF_WARN[@]}")¿Quieres continuar?" si || cancelled
    fi
    wizard
    [[ -t 1 ]] && clear
  fi
  printf '%s\n' "${C_BOLD}$APP_NAME · v$APP_VERSION · $DB_LABEL${C_RESET}"
  info "Registro detallado: $LOG_FILE"
  gui_progress_open "Preparando la instalación de $DB_LABEL..."
  install_run
}

ensure_docker_running() {
  docker_ready && return 0
  if [[ $ENGINE == desktop ]]; then
    run "Abriendo Docker Desktop" systemctl --user start docker-desktop || die "No se pudo arrancar Docker Desktop."
    wait_for "Esperando a Docker Desktop" 600 docker_ready \
      || die "Docker Desktop no arranca. Ábrelo desde el menú y revisa si muestra algún error."
  else
    if (( HAS_SYSTEMD )); then
      ensure_sudo
      run "Arrancando el servicio de Docker" "${SUDO[@]}" systemctl start docker.service || die "No se pudo arrancar Docker."
    fi
    set_docker_cmd
    wait_for "Esperando a Docker" 120 docker_ready || die "Docker no responde. Prueba: sudo systemctl status docker"
  fi
}

ensure_container_running() {
  ensure_docker_running
  local state
  state=$(container_state)
  [[ -n $state ]] || die "No existe el contenedor '$CONTAINER_NAME'. Ejecuta: $APP_CMD instalar"
  if [[ $state != running ]]; then
    CONTAINER_SINCE=$(( $(date +%s) - 5 ))
    run "Arrancando el contenedor '$CONTAINER_NAME'" "${DOCKER[@]}" start "$CONTAINER_NAME" \
      || die "No se pudo arrancar el contenedor."
  fi
  wait_db reinicio || die "La base de datos no está disponible. Revisa: $APP_CMD logs"
}

cmd_start() {
  require_config
  init_log "$APP_CMD" anexar
  ensure_container_running
  printf '\n'
  connection_text
}

cmd_stop() {
  require_config
  init_log "$APP_CMD" anexar
  if [[ $ENGINE == desktop ]] && (( ! STOP_ALL )) && [[ -z ${STOP_ASKED:-} ]] \
    && { [[ $UI_MODE == gui ]] || [[ -t 0 && -t 1 ]]; }; then
    ui_init
    if ui_yesno "Cerrar Docker Desktop" "¿Cerrar también Docker Desktop para liberar memoria?" no; then STOP_ALL=1; fi
  fi
  if ! docker_ready; then
    ok "Docker no está en marcha: Oracle ya está detenido."
    return 0
  fi
  if [[ $(container_state) == running ]]; then
    run "Deteniendo '$CONTAINER_NAME' de forma ordenada (hasta 2 minutos)" "${DOCKER[@]}" stop -t 120 "$CONTAINER_NAME" \
      || die "No se pudo detener el contenedor."
  else
    ok "Oracle ('$CONTAINER_NAME') ya estaba detenido."
  fi
  if [[ $ENGINE == desktop ]] && (( STOP_ALL )); then
    run "Cerrando Docker Desktop" systemctl --user stop docker-desktop || true
  fi
}

cmd_restart() {
  require_config
  init_log "$APP_CMD" anexar
  ensure_docker_running
  if [[ $(container_state) == running ]]; then
    run "Deteniendo '$CONTAINER_NAME' de forma ordenada" "${DOCKER[@]}" stop -t 120 "$CONTAINER_NAME" \
      || die "No se pudo detener el contenedor."
  fi
  CONTAINER_SINCE=$(( $(date +%s) - 5 ))
  run "Arrancando '$CONTAINER_NAME'" "${DOCKER[@]}" start "$CONTAINER_NAME" \
    || die "No se pudo arrancar el contenedor."
  wait_db reinicio || die "Oracle no ha respondido tras el reinicio."
}

cmd_list() {
  migrate_single_config
  local active names=() n st port_str bind_badge
  active=$(get_active_instance)
  mapfile -t names < <(list_instance_names)
  printf '%s\n' "${C_BOLD}Instancias gestionadas por $APP_CMD${C_RESET}"
  if (( ${#names[@]} == 0 )); then
    info "No hay instancias registradas todavía."
    info "Instala una con '$APP_CMD instalar' o practica sin Docker con '$APP_CMD laboratorio'."
  else
    printf '  %-2s %-20s %-10s %-18s %-14s %s\n' "" "INSTANCIA" "VERSION" "PUERTO" "ESTADO" "SERVICIO"
    printf '  %s\n' "--------------------------------------------------------------------------------"
    local mark
    for n in "${names[@]}"; do
      load_config "$n" || continue
      [[ -n $ENGINE ]] || ENGINE="desktop"
      set_docker_cmd nosudo
      mark=" "
      [[ $n == "$active" ]] && mark="*"
      if docker_ready; then
        st=$(container_state)
        [[ -n $st ]] || st="no existe"
      else
        st="docker off"
      fi
      bind_badge=""
      [[ $BIND_ADDR != 127.0.0.1 ]] && bind_badge=" [RED]"
      port_str="$BIND_ADDR:$HOST_PORT$bind_badge"
      printf '  %-2s %-20s %-10s %-18s %-14s %s\n' "$mark" "$CONTAINER_NAME" "${DB_VERSION:-?}" "$port_str" "$st" "${DB_SERVICE:-?}"
    done
    printf '\n%s\n' "${C_DIM}* = instancia activa por defecto. Cambia con: $APP_CMD usar <nombre> (o usa -i <nombre>).${C_RESET}"
  fi

  # Detectar tambien contenedores Oracle externos en Docker
  local dcmd=() ext_found=0 cname cimg cst
  if docker_desktop_ready; then
    dcmd=(docker --context desktop-linux)
  elif command -v docker >/dev/null 2>&1 && docker --context default info >/dev/null 2>&1; then
    dcmd=(docker --context default)
  fi
  if (( ${#dcmd[@]} )); then
    while IFS='|' read -r cname cimg cst; do
      [[ -n $cname ]] || continue
      [[ $cimg == *oracle* || $cimg == */database/* ]] || continue
      [[ -r $(instance_file_for "$cname") ]] && continue
      if (( ! ext_found )); then
        printf '\n%s\n' "${C_BOLD}Otros contenedores Oracle detectados en Docker (no registrados)${C_RESET}"
        ext_found=1
      fi
      printf '  - %-20s %-40s (%s)\n' "$cname" "$cimg" "$cst"
    done < <("${dcmd[@]}" ps -a --format '{{.Names}}|{{.Image}}|{{.Status}}' 2>/dev/null)
  fi
}

cmd_use() {
  migrate_single_config
  local wanted="${1:-}" names=()
  mapfile -t names < <(list_instance_names)
  (( ${#names[@]} )) || die "No hay instancias registradas. Ejecuta: $APP_CMD instalar"
  if [[ -z $wanted ]]; then
    ui_init
    local args=() n active
    active=$(get_active_instance)
    for n in "${names[@]}"; do
      load_config "$n" || continue
      args+=("$n" "$n · ${DB_LABEL:-Oracle} · $BIND_ADDR:$HOST_PORT · servicio ${DB_SERVICE:-?}")
    done
    wanted=$(ui_menu "Cambiar instancia activa" "Elige la instancia con la que quieres trabajar por defecto:" "$active" "${args[@]}") || exit 0
  fi
  [[ -r $(instance_file_for "$wanted") ]] || die "No existe la instancia '$wanted'. Usa '$APP_CMD listar'."
  set_active_instance "$wanted"
  load_config "$wanted"
  cp -- "$(instance_file_for "$wanted")" "$LEGACY_CONFIG_FILE" 2>/dev/null || true
  chmod 600 "$LEGACY_CONFIG_FILE" 2>/dev/null || true
  ok "Instancia activa cambiada a: $CONTAINER_NAME ($DB_LABEL · $BIND_ADDR:$HOST_PORT · $DB_SERVICE)"
  ui_done "Instancia activa: $CONTAINER_NAME ($DB_LABEL · $BIND_ADDR:$HOST_PORT)"
}

cmd_status() {
  require_config
  local label state health img ports stats_line sess_cnt
  if [[ $ENGINE == desktop ]]; then label="Docker Desktop"; else label="Docker Engine"; fi
  printf '%s\n' "${C_BOLD}${DB_LABEL:-Oracle Database} · instancia $CONTAINER_NAME${C_RESET}"
  if ! docker_ready; then
    printf '  %-15s %s\n' "Docker:" "$label (detenido)"
    info "Arráncalo todo con: $APP_CMD iniciar"
    return 0
  fi
  printf '  %-15s %s\n' "Docker:" "$label (en marcha)"
  state=$(container_state)
  if [[ -z $state ]]; then
    warn "No existe el contenedor '$CONTAINER_NAME'. Ejecuta: $APP_CMD instalar"
    return 0
  fi
  health=$("${DOCKER[@]}" inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{end}}' "$CONTAINER_NAME" 2>/dev/null) || health=""
  img=$("${DOCKER[@]}" inspect -f '{{.Config.Image}}' "$CONTAINER_NAME" 2>/dev/null) || img="?"
  ports=$("${DOCKER[@]}" port "$CONTAINER_NAME" 1521/tcp 2>/dev/null) || ports=""
  ports="${ports%%$'\n'*}"
  printf '  %-15s %s\n' "Contenedor:" "$CONTAINER_NAME ($state${health:+, $health})"
  printf '  %-15s %s\n' "Imagen:" "$img"
  printf '  %-15s %s' "Puerto:" "${ports:-$BIND_ADDR:$HOST_PORT}"
  if [[ $BIND_ADDR == 127.0.0.1 ]]; then
    printf ' %s\n' "${C_GREEN}[solo local]${C_RESET}"
  else
    printf ' %s\n' "${C_YELLOW}[EXPUESTO EN RED: TCP sin cifrar]${C_RESET}"
  fi
  printf '  %-15s %s\n' "Servicio:" "$DB_SERVICE"
  if (( DATA_IS_BIND )); then
    printf '  %-15s %s\n' "Datos:" "carpeta local $VOLUME_NAME"
  else
    printf '  %-15s %s\n' "Datos:" "volumen Docker $VOLUME_NAME"
  fi
  if [[ -n $MEM_LIMIT || -n $CPU_LIMIT ]]; then
    printf '  %-15s %s\n' "Límites:" "RAM=${MEM_LIMIT:-sin límite} · CPU=${CPU_LIMIT:-sin límite} · SHM=${SHM_SIZE:-1g}"
  fi
  if [[ $state == running ]]; then
    stats_line=$("${DOCKER[@]}" stats --no-stream --format 'CPU {{.CPUPerc}} · RAM {{.MemUsage}} ({{.MemPerc}})' "$CONTAINER_NAME" 2>/dev/null) || stats_line=""
    [[ -n $stats_line ]] && printf '  %-15s %s\n' "Consumo:" "$stats_line"
    if db_sql_ready; then
      sess_cnt=$(printf 'SET HEADING OFF FEEDBACK OFF PAGESIZE 0\nSELECT COUNT(*) FROM v$session WHERE type = '\''USER'\'';\nEXIT\n' | sql_pdb_sysdba 2>/dev/null | tr -dc '0-9') || sess_cnt=""
      [[ -n $sess_cnt ]] && printf '  %-15s %s\n' "Sesiones:" "$sess_cnt usuario(s) conectado(s)"
      ok "Base de datos $DB_SERVICE abierta y lista para conectar."
    else
      warn "El contenedor corre pero la base aún no está abierta (¿arrancando?). Revisa: $APP_CMD logs"
    fi
  else
    info "Oracle está detenido. Arráncalo con: $APP_CMD iniciar"
  fi
}

# =============================================================================
#  SQL interactivo, ejecucion de scripts y administracion DBA
# =============================================================================
cmd_sql() {
  require_config
  ensure_container_running
  local user="${1:-${APP_USER:-SYSTEM}}"
  [[ $user =~ ^[A-Za-z][A-Za-z0-9_]{0,127}$ ]] || die "Nombre de usuario no válido: $user"
  if [[ -t 0 && -t 1 ]]; then
    info "Conectando como ${user^^} a $DB_SERVICE (escribe 'exit' para salir)"
    exec "${DOCKER[@]}" exec -it "$CONTAINER_NAME" sqlplus -L "$user@//localhost:1521/$DB_SERVICE"
  fi
  printf '%s\n' "(Sin terminal: la entrada debe empezar con CONNECT usuario/contraseña@//localhost:1521/$DB_SERVICE)" >&2
  exec "${DOCKER[@]}" exec -i "$CONTAINER_NAME" sqlplus -s -L /nolog
}

cmd_sysdba() {
  require_config
  ensure_container_running
  local tty=(-i)
  [[ -t 0 && -t 1 ]] && tty=(-it)
  if [[ -n $PDB_NAME ]]; then
    info "Conectando como SYSDBA al CDB (usa ALTER SESSION SET CONTAINER = $PDB_NAME; para ir a la PDB)"
  else
    info "Conectando como SYSDBA a $CDB_NAME"
  fi
  exec "${DOCKER[@]}" exec "${tty[@]}" "$CONTAINER_NAME" sqlplus / as sysdba
}

cmd_sqlcl() {
  require_config
  [[ -x $BIN_DIR/sql ]] || die "SQLcl no está instalado. Instálalo con '$APP_CMD instalar' (herramientas opcionales)."
  ensure_container_running
  local user="${1:-${APP_USER:-SYSTEM}}"
  [[ $user =~ ^[A-Za-z][A-Za-z0-9_]{0,127}$ ]] || die "Nombre de usuario no válido: $user"
  exec "$BIN_DIR/sql" "$user@//localhost:$HOST_PORT/$DB_SERVICE"
}

cmd_exec_sql() {
  require_config
  ui_init
  local sql_file="${1:-}" as_user="${2:-}" as_sysdba=0
  if [[ -z $sql_file ]]; then
    if [[ $UI_MODE == gui ]]; then
      sql_file=$(zen --file-selection --title="Seleccionar script .sql" --file-filter="Scripts SQL (*.sql)|*.sql|Todos (*)|*") || exit 0
    else
      sql_file=$(ui_input "Ejecutar script SQL" "Ruta del fichero .sql a ejecutar en $DB_SERVICE:" "") || exit 0
    fi
  fi
  [[ -r $sql_file ]] || die "No se puede leer el fichero SQL: $sql_file"
  if [[ $as_user == --sysdba || ${as_user^^} == SYSDBA ]]; then
    as_sysdba=1
  elif [[ -z $as_user ]]; then
    local mode
    mode=$(ui_menu "Usuario para ejecutar $(basename "$sql_file")" "¿Con qué cuenta ejecutar el script en $DB_SERVICE?" "app" \
      app "Usuario de trabajo (${APP_USER:-SYSTEM})" \
      sysdba "SYSDBA en $DB_SERVICE (administración sin pedir clave)") || exit 0
    if [[ $mode == sysdba ]]; then as_sysdba=1; else as_user="${APP_USER:-SYSTEM}"; fi
  fi

  ensure_container_running
  local out rc=0
  if (( as_sysdba )); then
    info "Ejecutando $(basename "$sql_file") como SYSDBA en $DB_SERVICE..."
    out=$({ printf 'WHENEVER SQLERROR CONTINUE\nSET ECHO ON\n'; cat "$sql_file"; printf '\nEXIT\n'; } | sql_pdb_sysdba 2>&1) || rc=$?
  else
    [[ $as_user =~ ^[A-Za-z][A-Za-z0-9_]{0,127}$ ]] || die "Usuario no válido: $as_user"
    local pwd
    pwd=$(ui_password "Contraseña de ${as_user^^}" "Contraseña para conectar como ${as_user^^}@$DB_SERVICE:") || exit 1
    info "Ejecutando $(basename "$sql_file") como ${as_user^^} en $DB_SERVICE..."
    out=$({ printf 'CONNECT %s/"%s"@//localhost:1521/%s\nSET ECHO ON\n' "$as_user" "$pwd" "$DB_SERVICE"; cat "$sql_file"; printf '\nEXIT\n'; } \
      | "${DOCKER[@]}" exec -i "$CONTAINER_NAME" sqlplus -s -L /nolog 2>&1) || rc=$?
    pwd=""
  fi
  printf '%s\n' "$out"
  if (( rc != 0 )) || [[ $out == *ORA-* || $out == *SP2-* ]]; then
    warn "El script terminó con errores o avisos de Oracle."
    return 1
  fi
  ok "Script ejecutado correctamente."
}

cmd_logs() {
  require_config
  ensure_docker_running
  info "Registro de '$CONTAINER_NAME' (Ctrl+C para salir)"
  exec "${DOCKER[@]}" logs -f --tail 100 "$CONTAINER_NAME"
}

cmd_info() {
  require_config
  printf '%s\n' "${C_BOLD}Contenedor $CONTAINER_NAME · imagen $IMAGE${C_RESET}"
  printf '%s\n\n' "${C_DIM}Instalado: ${INSTALLED_AT:-?}${C_RESET}"
  connection_text
}

cmd_password() {
  require_config
  init_log "$APP_CMD" anexar
  ui_init
  ensure_container_running
  local opts=(admin "$(admin_names) (administración)") target user pwd problem
  [[ -n $APP_USER ]] && opts+=(app "Tu usuario de trabajo ($APP_USER)")
  opts+=(otro "Otro usuario de $DB_SERVICE")
  target=$(ui_menu "Cambiar contraseña" "¿Qué contraseña quieres cambiar? (también desbloquea la cuenta)" \
    "${APP_USER:+app}" "${opts[@]}") || exit 1
  case $target in
    admin)
      pwd=$(ask_new_password "$(admin_names)" "SYSTEM") || exit 1
      { admin_sql "$pwd"; printf 'EXIT SUCCESS\n'; } | run_sql_script "Contraseña de administración cambiada" || exit 1
      ui_done "Contraseña de $(admin_names) cambiada." ;;
    app|otro)
      if [[ $target == app ]]; then
        user="$APP_USER"
      else
        while true; do
          user=$(ui_input "Usuario" "Nombre del usuario de $DB_SERVICE:" "") || exit 1
          if problem=$(user_problem "$user"); then ui_msg "Nombre no válido" "$problem"; continue; fi
          break
        done
        user="${user^^}"
      fi
      pwd=$(ask_new_password "el usuario $user" "$user") || exit 1
      { alter_user_sql "$user" "$pwd"; printf 'EXIT SUCCESS\n'; } | run_sql_script "Contraseña de $user cambiada (y desbloqueada)" || exit 1
      ui_done "Contraseña de $user cambiada (y cuenta desbloqueada)." ;;
  esac
}

cmd_create_user() {
  require_config
  init_log "$APP_CMD" anexar
  ui_init
  ensure_container_running
  local user pwd problem role prof quota cts=""
  while true; do
    user=$(ui_input "Nuevo usuario" "Nombre del nuevo usuario en $DB_SERVICE (letras sin tildes, números y _):" "") || exit 1
    if problem=$(user_problem "$user"); then ui_msg "Nombre no válido" "$problem"; continue; fi
    break
  done
  user="${user^^}"
  role=$(ui_menu "Permisos de $user" "Elige el nivel de privilegios:" "desarrollador" \
    desarrollador "Desarrollador (recomendado: crear tablas, vistas, procedimientos)" \
    lectura "Solo conexión / lectura (CREATE SESSION)" \
    dba "DBA (administración total; usar con precaución)") || exit 1
  if [[ $role == dba ]]; then
    ui_yesno "Aviso de seguridad" "Conceder DBA otorga control total sobre la base de datos. ¿Confirmas?" no || role="desarrollador"
  fi
  prof=$(ui_menu "Perfil de contraseña" "Política de caducidad y bloqueo:" "$DB_PROFILE" \
    "$PROFILE_SEGURO" "PERFIL_SEGURO (caduca 90 días, bloqueo tras 5 fallos)" \
    "$PROFILE_PRACTICE" "PERFIL_PRACTICAS (sin caducidad, cómodo para clase)") || exit 1
  quota=$(ui_menu "Cuota de disco" "Cuota máxima en el tablespace:" "UNLIMITED" \
    UNLIMITED "Sin límite (UNLIMITED)" 500M "500 MB" 1G "1 GB" 2G "2 GB") || exit 1
  pwd=$(ask_new_password "el usuario $user" "$user") || exit 1
  { pdb_switch_sql; user_sql "$user" "$pwd" "$role" "$prof" "$quota" "$cts"; printf 'EXIT SUCCESS\n'; } \
    | run_sql_script "Usuario $user creado en $DB_SERVICE ($role · $prof)" || exit 1
  if verify_login "$user" "$pwd"; then ok "Conexión comprobada: $user@$DB_SERVICE"; fi
  info "Conéctate con: $APP_CMD sql $user"
  ui_done "Usuario $user creado en $DB_SERVICE ($role · cuota $quota).
Conéctate con: $APP_CMD sql $user"
}

# --- Gestion de usuarios existentes ------------------------------------------
users_query_sql() {
  if [[ -n $PDB_NAME ]]; then
    cat <<'SQL'
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 LINESIZE 200 TRIMSPOOL ON
SELECT username || '|' || account_status || '|' || profile || '|' || default_tablespace || '|' || TO_CHAR(created, 'YYYY-MM-DD')
FROM dba_users
WHERE oracle_maintained = 'N'
ORDER BY username;
EXIT
SQL
  else
    cat <<'SQL'
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 LINESIZE 200 TRIMSPOOL ON
SELECT username || '|' || account_status || '|' || profile || '|' || default_tablespace || '|' || TO_CHAR(created, 'YYYY-MM-DD')
FROM dba_users
WHERE username NOT IN ('SYS','SYSTEM','OUTLN','DIP','ORACLE_OCM','DBSNMP','APPQOSSYS','WMSYS','EXFSYS','CTXSYS','XDB','ANONYMOUS','XS$NULL','MDSYS','SI_INFORMTN_SCHEMA','ORDPLUGINS','ORDDATA','ORDSYS','FLOWS_FILES','APEX_040000','APEX_PUBLIC_USER')
ORDER BY username;
EXIT
SQL
  fi
}

cmd_users() {
  require_config
  ensure_container_running
  local sub="${1:-listar}" target="${2:-}" out u st prof ts cr problem
  case $sub in
    listar|list)
      out=$(users_query_sql | sql_pdb_sysdba 2>/dev/null) || die "No se pudieron consultar los usuarios."
      printf '%s\n' "${C_BOLD}Usuarios en $DB_SERVICE ($CONTAINER_NAME)${C_RESET}"
      printf '  %-20s %-22s %-18s %-14s %s\n' "USUARIO" "ESTADO" "PERFIL" "TABLESPACE" "CREADO"
      printf '  %s\n' "-------------------------------------------------------------------------------------"
      local count=0
      while IFS='|' read -r u st prof ts cr; do
        [[ -n $u ]] || continue
        printf '  %-20s %-22s %-18s %-14s %s\n' "$u" "$st" "$prof" "$ts" "$cr"
        count=$((count + 1))
      done <<<"$out"
      if (( count == 0 )); then
        info "No hay usuarios personalizados creados todavía."
      fi
      ;;
    bloquear|lock|desbloquear|unlock|borrar|drop)
      ui_init
      if [[ -z $target ]]; then
        target=$(ui_input "Usuario" "Nombre del usuario en $DB_SERVICE:" "") || exit 0
      fi
      if problem=$(user_problem "$target"); then die "$problem"; fi
      target="${target^^}"
      case $sub in
        bloquear|lock)
          { printf 'WHENEVER SQLERROR EXIT FAILURE\n'; pdb_switch_sql; printf 'ALTER USER %s ACCOUNT LOCK;\nEXIT SUCCESS\n' "$target"; } \
            | run_sql_script "Usuario $target bloqueado" ;;
        desbloquear|unlock)
          { printf 'WHENEVER SQLERROR EXIT FAILURE\n'; pdb_switch_sql; printf 'ALTER USER %s ACCOUNT UNLOCK;\nEXIT SUCCESS\n' "$target"; } \
            | run_sql_script "Usuario $target desbloqueado" ;;
        borrar|drop)
          local conf
          conf=$(ui_input "Confirmar borrado de usuario" "Se eliminará el usuario $target y TODOS sus objetos (CASCADE) en $DB_SERVICE.
Escribe $target para confirmar:" "") || exit 0
          [[ ${conf^^} == "$target" ]] || die "Confirmación incorrecta: no se borró nada."
          { printf 'WHENEVER SQLERROR EXIT FAILURE\n'; pdb_switch_sql; printf 'DROP USER %s CASCADE;\nEXIT SUCCESS\n' "$target"; } \
            | run_sql_script "Usuario $target eliminado (CASCADE)" ;;
      esac ;;
    *) die "Uso: $APP_CMD usuarios [listar | bloquear <u1> | desbloquear <u1> | borrar <u1>]" ;;
  esac
}

# --- Gestion de tablespaces --------------------------------------------------
cmd_tablespaces() {
  require_config
  ensure_container_running
  local sub="${1:-listar}" name="${2:-}" size_mb="${3:-100}"
  case $sub in
    listar|list)
      local out ts used alloc max pct
      out=$(sql_pdb_sysdba <<'SQL' 2>/dev/null
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 LINESIZE 200 TRIMSPOOL ON
SELECT t.tablespace_name || '|' ||
       ROUND(NVL(u.used_mb, 0), 1) || '|' ||
       ROUND(d.alloc_mb, 1) || '|' ||
       ROUND(d.max_mb, 1) || '|' ||
       ROUND(CASE WHEN d.max_mb > 0 THEN (NVL(u.used_mb, 0) / d.max_mb) * 100 ELSE 0 END, 1)
FROM dba_tablespaces t
JOIN (
  SELECT tablespace_name,
         SUM(bytes)/1048576 AS alloc_mb,
         SUM(CASE WHEN autoextensible='YES' AND maxbytes > bytes THEN maxbytes ELSE bytes END)/1048576 AS max_mb
  FROM dba_data_files GROUP BY tablespace_name
) d ON t.tablespace_name = d.tablespace_name
LEFT JOIN (
  SELECT tablespace_name, SUM(bytes)/1048576 AS used_mb
  FROM dba_segments GROUP BY tablespace_name
) u ON t.tablespace_name = u.tablespace_name
ORDER BY t.tablespace_name;
EXIT
SQL
) || die "No se pudieron consultar los tablespaces."
      printf '%s\n' "${C_BOLD}Tablespaces en $DB_SERVICE ($CONTAINER_NAME)${C_RESET}"
      printf '  %-20s %10s %12s %12s %8s\n' "TABLESPACE" "USADO MB" "ASIGNADO MB" "MAXIMO MB" "% USO"
      printf '  %s\n' "--------------------------------------------------------------------"
      while IFS='|' read -r ts used alloc max pct; do
        [[ -n $ts ]] || continue
        local note=""
        if awk -v p="$pct" 'BEGIN {exit !(p >= 85)}'; then note=" ${C_RED}[ALTO]${C_RESET}"; fi
        printf '  %-20s %10s %12s %12s %7s%%%s\n' "$ts" "$used" "$alloc" "$max" "$pct" "$note"
      done <<<"$out" ;;
    crear|create)
      ui_init
      if [[ -z $name ]]; then
        name=$(ui_input "Nuevo tablespace" "Nombre del tablespace (letras, números y _):" "TS_PROYECTO") || exit 0
        size_mb=$(ui_input "Tamaño inicial (MB)" "Tamaño inicial en MB (con autoextend hasta 2 GB):" "100") || exit 0
      fi
      valid_oracle_ident "$name" || die "Nombre de tablespace no válido: $name"
      [[ $size_mb =~ ^[1-9][0-9]{1,4}$ ]] || die "Tamaño no válido (MB): $size_mb"
      name="${name^^}"
      { printf 'WHENEVER SQLERROR EXIT FAILURE\n'; pdb_switch_sql
        printf 'CREATE TABLESPACE %s DATAFILE SIZE %sM AUTOEXTEND ON NEXT 50M MAXSIZE 2G;\nEXIT SUCCESS\n' "$name" "$size_mb"
      } | run_sql_script "Tablespace $name creado (${size_mb}M, autoextend 2G)" ;;
    *) die "Uso: $APP_CMD tablespaces [listar | crear <nombre> [mb]]" ;;
  esac
}

# --- Gestion de PDBs (Pluggable Databases) -----------------------------------
cmd_pdb() {
  require_config
  [[ -n $PDB_NAME ]] || die "$DB_LABEL (11g) no usa arquitectura multitenant (CDB/PDB)."
  ensure_container_running
  local sub="${1:-listar}" p1="${2:-}" p2="${3:-}"
  case $sub in
    listar|list)
      local out nm mode sz
      out=$(sql_sysdba <<'SQL' 2>/dev/null
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 LINESIZE 200 TRIMSPOOL ON
SELECT name || '|' || open_mode || '|' || ROUND(total_size/1048576, 1)
FROM v$pdbs
ORDER BY con_id;
EXIT
SQL
) || die "No se pudieron listar las PDBs."
      printf '%s\n' "${C_BOLD}Pluggable Databases en $CONTAINER_NAME (CDB $CDB_NAME)${C_RESET}"
      printf '  %-22s %-14s %s\n' "PDB" "ESTADO" "TAMAÑO MB"
      printf '  %s\n' "------------------------------------------------"
      while IFS='|' read -r nm mode sz; do
        [[ -n $nm ]] || continue
        printf '  %-22s %-14s %s MB\n' "$nm" "$mode" "$sz"
      done <<<"$out" ;;
    crear|create)
      ui_init
      if [[ -z $p1 ]]; then
        p1=$(ui_input "Nueva PDB" "Nombre de la nueva PDB (p.ej. PDB_PROYECTO). Nota: Oracle Free/XE permite hasta 3 PDBs de usuario:" "") || exit 0
      fi
      valid_oracle_ident "$p1" || die "Nombre de PDB no válido: $p1"
      p1="${p1^^}"
      local admin_p
      admin_p=$(ask_new_password "PDBADMIN de $p1" "PDBADMIN") || exit 1
      { cat <<SQL
WHENEVER SQLERROR EXIT FAILURE
CREATE PLUGGABLE DATABASE $p1 ADMIN USER pdbadmin IDENTIFIED BY "$admin_p"
  FILE_NAME_CONVERT = ('pdbseed', '${p1,,}');
ALTER PLUGGABLE DATABASE $p1 OPEN;
ALTER PLUGGABLE DATABASE $p1 SAVE STATE;
EXIT SUCCESS
SQL
      } | run_sql_script "PDB $p1 creada, abierta y guardada para futuros reinicios" ;;
    clonar|clone)
      ui_init
      if [[ -z $p1 ]]; then p1=$(ui_input "Clonar PDB" "Nombre de la PDB origen:" "$PDB_NAME") || exit 0; fi
      if [[ -z $p2 ]]; then p2=$(ui_input "Clonar PDB" "Nombre de la nueva PDB clonada:" "${p1}_CLON") || exit 0; fi
      valid_oracle_ident "$p1" && valid_oracle_ident "$p2" || die "Nombre de PDB no válido."
      p1="${p1^^}"; p2="${p2^^}"
      { cat <<SQL
WHENEVER SQLERROR EXIT FAILURE
CREATE PLUGGABLE DATABASE $p2 FROM $p1
  FILE_NAME_CONVERT = ('${p1,,}', '${p2,,}');
ALTER PLUGGABLE DATABASE $p2 OPEN;
ALTER PLUGGABLE DATABASE $p2 SAVE STATE;
EXIT SUCCESS
SQL
      } | run_sql_script "PDB $p2 clonada desde $p1 y abierta" ;;
    abrir|open)
      valid_oracle_ident "$p1" || die "Indica el nombre de la PDB: $APP_CMD pdb abrir <nombre>"
      p1="${p1^^}"
      { printf 'WHENEVER SQLERROR EXIT FAILURE\nALTER PLUGGABLE DATABASE %s OPEN;\nALTER PLUGGABLE DATABASE %s SAVE STATE;\nEXIT SUCCESS\n' "$p1" "$p1"; } \
        | run_sql_script "PDB $p1 abierta" ;;
    cerrar|close)
      valid_oracle_ident "$p1" || die "Indica el nombre de la PDB: $APP_CMD pdb cerrar <nombre>"
      p1="${p1^^}"
      { printf 'WHENEVER SQLERROR EXIT FAILURE\nALTER PLUGGABLE DATABASE %s CLOSE IMMEDIATE;\nEXIT SUCCESS\n' "$p1"; } \
        | run_sql_script "PDB $p1 cerrada" ;;
    borrar|drop)
      ui_init
      valid_oracle_ident "$p1" || die "Indica el nombre de la PDB: $APP_CMD pdb borrar <nombre>"
      p1="${p1^^}"
      [[ $p1 != 'PDB$SEED' ]] || die "No se puede borrar PDB\$SEED."
      local conf
      conf=$(ui_input "Confirmar borrado de PDB" "Se borrará DEFINITIVAMENTE la PDB $p1 y todos sus ficheros de datos.
Escribe BORRAR para confirmar:" "") || exit 0
      [[ $conf == BORRAR ]] || die "Confirmación incorrecta."
      { cat <<SQL
WHENEVER SQLERROR EXIT FAILURE
ALTER PLUGGABLE DATABASE $p1 CLOSE IMMEDIATE;
DROP PLUGGABLE DATABASE $p1 INCLUDING DATAFILES;
EXIT SUCCESS
SQL
      } | run_sql_script "PDB $p1 eliminada con sus ficheros" ;;
    *) die "Uso: $APP_CMD pdb [listar | crear <pdb> | clonar <origen> <destino> | abrir <pdb> | cerrar <pdb> | borrar <pdb>]" ;;
  esac
}

# --- Cifrado autenticado AES-256-CBC PBKDF2 (contraseña por FD 3, nunca argv) -
encrypt_file_aes() {
  local src="$1" dst="${1}.enc" p1 p2
  command -v openssl >/dev/null 2>&1 || die "Hace falta 'openssl' para cifrar copias de seguridad."
  ui_init
  while true; do
    p1=$(ui_password "Cifrar copia (AES-256)" "Clave de cifrado para $(basename "$src") (mínimo 10 caracteres):") || return 1
    if (( ${#p1} < 10 )); then ui_msg "Clave corta" "Usa al menos 10 caracteres para cifrar la copia."; continue; fi
    p2=$(ui_password "Confirmar clave de cifrado" "Vuelve a escribir la clave de cifrado:") || return 1
    [[ $p1 == "$p2" ]] && break
    ui_msg "No coinciden" "Las claves no coinciden."
  done
  openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -in "$src" -out "$dst" -pass fd:3 3<<<"$p1" \
    || { rm -f -- "$dst"; return 1; }
  chmod 600 "$dst"
  rm -f -- "$src"
  p1=""; p2=""
  printf '%s' "$dst"
}

decrypt_file_aes() {
  local src="$1" dst="$2" p1
  command -v openssl >/dev/null 2>&1 || die "Hace falta 'openssl' para descifrar la copia."
  ui_init
  p1=$(ui_password "Descifrar copia (AES-256)" "Introduce la clave de cifrado de $(basename "$src"):") || return 1
  openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -in "$src" -out "$dst" -pass fd:3 3<<<"$p1" \
    || { rm -f -- "$dst"; p1=""; err "Clave incorrecta o archivo cifrado dañado."; return 1; }
  chmod 600 "$dst"
  p1=""
}

# --- Copias de seguridad (Data Pump expdp y volumen en frio) -----------------
cmd_backup() {
  require_config
  init_log "$APP_CMD" anexar
  ui_init
  local btype="${1:-}" scope="${2:-}" stamp out_file
  if [[ -z $btype ]]; then
    btype=$(ui_menu "Copia de seguridad" "Elige el tipo de copia para $CONTAINER_NAME ($DB_SERVICE):" "logico" \
      logico "Lógica (Data Pump expdp): exporta un esquema o la BD completa sin parar Oracle" \
      volumen "Física (volumen Docker .tar.gz): para Oracle brevemente y guarda todos los ficheros") || exit 0
  fi
  mkdir -p "$BACKUPS_DIR"
  chmod 700 "$BACKUPS_DIR"
  stamp=$(date +%Y%m%d-%H%M%S)

  case $btype in
    logico|expdp|esquema)
      ensure_container_running
      if [[ -z $scope ]]; then
        scope=$(ui_input "Ámbito de la copia Data Pump" "Escribe el nombre del esquema a exportar (p.ej. ${APP_USER:-ALUMNO}) o TODO para toda la BD:" "${APP_USER:-TODO}") || exit 0
      fi
      scope="${scope^^}"
      [[ $scope == TODO || $scope == FULL ]] || valid_oracle_ident "$scope" || die "Esquema no válido: $scope"
      local cdir="/tmp/orabkp_$$" dmp="bkp_${CONTAINER_NAME}_${scope,,}_${stamp}.dmp" dlog="bkp_${CONTAINER_NAME}_${scope,,}_${stamp}.log"
      local exp_args=("'/ as sysdba'" "directory=ORADB_TMP_BKP" "dumpfile=$dmp" "logfile=$dlog")
      if [[ $scope == TODO || $scope == FULL ]]; then
        exp_args+=("full=y")
      else
        exp_args+=("schemas=$scope")
      fi
      info "Exportando con Data Pump ($scope) en $DB_SERVICE..."
      if (( DRY_RUN )); then
        printf '%s expdp %s -> %s/%s\n' "${C_DIM}[simulacion]${C_RESET}" "$scope" "$BACKUPS_DIR" "$dmp"
        return 0
      fi
      "${DOCKER[@]}" exec "$CONTAINER_NAME" mkdir -p "$cdir" || die "No se pudo crear carpeta temporal en el contenedor."
      { printf 'WHENEVER SQLERROR EXIT FAILURE\n'; pdb_switch_sql
        printf "CREATE OR REPLACE DIRECTORY ORADB_TMP_BKP AS '%s';\nEXIT SUCCESS\n" "$cdir"
      } | run_sql_script "Directorio temporal Data Pump creado" || { "${DOCKER[@]}" exec "$CONTAINER_NAME" rm -rf "$cdir" 2>/dev/null || true; exit 1; }

      local rc=0 exp_env=()
      [[ -n $PDB_NAME ]] && exp_env=(-e "ORACLE_PDB_SID=$PDB_NAME")
      if [[ $scope == TODO || $scope == FULL ]]; then
        "${DOCKER[@]}" exec "${exp_env[@]}" "$CONTAINER_NAME" expdp "'/ as sysdba'" "directory=ORADB_TMP_BKP" "dumpfile=$dmp" "logfile=$dlog" "full=y" >>"$LOG_FILE" 2>&1 || rc=$?
      else
        "${DOCKER[@]}" exec "${exp_env[@]}" "$CONTAINER_NAME" expdp "'/ as sysdba'" "directory=ORADB_TMP_BKP" "dumpfile=$dmp" "logfile=$dlog" "schemas=$scope" >>"$LOG_FILE" 2>&1 || rc=$?
      fi
      out_file="$BACKUPS_DIR/$dmp"
      "${DOCKER[@]}" cp "$CONTAINER_NAME:$cdir/$dmp" "$out_file" 2>/dev/null || true
      "${DOCKER[@]}" cp "$CONTAINER_NAME:$cdir/$dlog" "$BACKUPS_DIR/$dlog" 2>/dev/null || true
      "${DOCKER[@]}" exec "$CONTAINER_NAME" rm -rf "$cdir" 2>/dev/null || true
      { pdb_switch_sql; printf 'DROP DIRECTORY ORADB_TMP_BKP;\nEXIT\n'; } | sql_sysdba >/dev/null 2>&1 || true
      chmod 600 "$out_file" "$BACKUPS_DIR/$dlog" 2>/dev/null || true
      if (( rc != 0 )) || [[ ! -s $out_file ]]; then
        show_log_tail
        die "Data Pump (expdp) falló. Revisa $BACKUPS_DIR/$dlog y $LOG_FILE."
      fi
      ok "Volcado Data Pump guardado en $out_file"
      ;;
    volumen|fisico)
      (( DATA_IS_BIND )) && die "Esta instancia usa carpeta local ($VOLUME_NAME); copia esa carpeta con Oracle detenido."
      ensure_docker_running
      out_file="$BACKUPS_DIR/vol_${CONTAINER_NAME}_${stamp}.tar.gz"
      if (( DRY_RUN )); then
        printf '%s parar contenedor -> tar volumen %s -> %s -> arrancar\n' "${C_DIM}[simulacion]${C_RESET}" "$VOLUME_NAME" "$out_file"
        return 0
      fi
      local was_running=0
      if [[ $(container_state) == running ]]; then
        was_running=1
        run "Deteniendo '$CONTAINER_NAME' para copia consistente en frío" "${DOCKER[@]}" stop -t 120 "$CONTAINER_NAME" \
          || die "No se pudo detener Oracle antes de la copia."
      fi
      run "Empaquetando volumen '$VOLUME_NAME'" "${DOCKER[@]}" run --rm \
        -v "$VOLUME_NAME:/origen:ro" -v "$BACKUPS_DIR:/destino" \
        --entrypoint sh "$IMAGE" -c 'tar -czf "/destino/$1" -C /origen .' _ "$(basename "$out_file")" \
        || { (( was_running )) && "${DOCKER[@]}" start "$CONTAINER_NAME" >/dev/null 2>&1 || true; die "No se pudo empaquetar el volumen."; }
      chmod 600 "$out_file" 2>/dev/null || true
      if (( was_running )); then
        CONTAINER_SINCE=$(( $(date +%s) - 5 ))
        run "Arrancando '$CONTAINER_NAME' tras la copia" "${DOCKER[@]}" start "$CONTAINER_NAME" || warn "No se pudo rearrancar el contenedor."
        wait_db reinicio || true
      fi
      ok "Copia de volumen guardada en $out_file"
      ;;
    *) die "Uso: $APP_CMD backup [logico [esquema|TODO] | volumen] [--cifrar]" ;;
  esac

  if (( ENCRYPT_BACKUP )) || { [[ $UI_MODE != texto || -t 0 ]] && ui_yesno "Cifrar copia de seguridad" "¿Cifrar la copia con AES-256 (recomendado si contiene datos reales o saldrá de este equipo)?" no; }; then
    out_file=$(encrypt_file_aes "$out_file") || die "Falló el cifrado de la copia."
    ok "Copia cifrada con AES-256: $out_file"
  else
    warn "AVISO DE SEGURIDAD: la copia $(basename "$out_file") NO está cifrada (permisos 600 en disco). Usa '--cifrar' para protegerla con AES-256."
  fi
  ( cd "$(dirname "$out_file")" && sha256sum "$(basename "$out_file")" >"$(basename "$out_file").sha256" )
  chmod 600 "${out_file}.sha256"
  ok "Suma de integridad generada: ${out_file}.sha256"
  ui_done "Copia completada:
$out_file
SHA-256: ${out_file}.sha256"
}

cmd_restore() {
  require_config
  init_log "$APP_CMD" anexar
  ui_init
  local src="${1:-}" remap_from="${2:-}" remap_to="${3:-}"
  if [[ -z $src ]]; then
    if [[ $UI_MODE == gui ]]; then
      src=$(zen --file-selection --title="Seleccionar copia a restaurar" --filename="$BACKUPS_DIR/" \
        --file-filter="Copias Oracle (*.dmp *.tar.gz *.enc)|*.dmp *.tar.gz *.enc|Todos (*)|*") || exit 0
    else
      src=$(ui_input "Restaurar copia" "Ruta del archivo (.dmp, .tar.gz o .enc) a restaurar:" "$BACKUPS_DIR/") || exit 0
    fi
  fi
  [[ -r $src ]] || die "No se puede leer el archivo de copia: $src"

  # Verificar integridad SHA-256 si existe el fichero .sha256
  if [[ -r "${src}.sha256" ]]; then
    if ( cd "$(dirname "$src")" && sha256sum -c "$(basename "$src").sha256" >/dev/null 2>&1 ); then
      ok "Integridad SHA-256 verificada"
    else
      die "ALERTA DE INTEGRIDAD: la suma SHA-256 de '$src' NO coincide. El archivo está dañado o manipulado. Se aborta."
    fi
  else
    warn "AVISO DE SEGURIDAD: no existe archivo ${src}.sha256; no se puede verificar la integridad previa."
  fi

  make_tmp
  local work="$src"
  if [[ $src == *.enc ]]; then
    local plain_name
    plain_name=$(basename "${src%.enc}")
    work="$TMP_DIR/$plain_name"
    decrypt_file_aes "$src" "$work" || die "No se pudo descifrar la copia."
    ok "Copia descifrada temporalmente en directorio seguro (modo 700)"
  fi

  if [[ $work == *.dmp ]]; then
    ensure_container_running
    local cdir="/tmp/orarest_$$" dmp
    dmp=$(basename "$work")
    if [[ -z $remap_from ]] && ui_yesno "Remapear esquema (REMAP_SCHEMA)" "¿Importar los objetos en otro usuario distinto al original?" no; then
      remap_from=$(ui_input "Esquema origen" "Nombre del esquema dentro del volcado:" "") || exit 0
      remap_to=$(ui_input "Esquema destino" "Nombre del usuario destino en $DB_SERVICE:" "${APP_USER:-}") || exit 0
    fi
    local imp_extra=()
    if [[ -n $remap_from && -n $remap_to ]]; then
      valid_oracle_ident "$remap_from" && valid_oracle_ident "$remap_to" || die "Esquema inválido en REMAP_SCHEMA."
      imp_extra+=("remap_schema=${remap_from^^}:${remap_to^^}")
    fi
    "${DOCKER[@]}" exec "$CONTAINER_NAME" mkdir -p "$cdir" || die "No se pudo crear directorio temporal."
    "${DOCKER[@]}" cp "$work" "$CONTAINER_NAME:$cdir/$dmp" || die "No se pudo copiar el .dmp al contenedor."
    { printf 'WHENEVER SQLERROR EXIT FAILURE\n'; pdb_switch_sql
      printf "CREATE OR REPLACE DIRECTORY ORADB_TMP_BKP AS '%s';\nEXIT SUCCESS\n" "$cdir"
    } | run_sql_script "Directorio temporal Data Pump creado" || exit 1
    local rc=0 imp_env=()
    [[ -n $PDB_NAME ]] && imp_env=(-e "ORACLE_PDB_SID=$PDB_NAME")
    info "Importando con Data Pump (impdp)..."
    "${DOCKER[@]}" exec "${imp_env[@]}" "$CONTAINER_NAME" impdp "'/ as sysdba'" \
      "directory=ORADB_TMP_BKP" "dumpfile=$dmp" "logfile=imp_${dmp}.log" "table_exists_action=replace" "${imp_extra[@]}" \
      >>"$LOG_FILE" 2>&1 || rc=$?
    "${DOCKER[@]}" exec "$CONTAINER_NAME" rm -rf "$cdir" 2>/dev/null || true
    { pdb_switch_sql; printf 'DROP DIRECTORY ORADB_TMP_BKP;\nEXIT\n'; } | sql_sysdba >/dev/null 2>&1 || true
    if (( rc != 0 )); then
      show_log_tail
      warn "impdp finalizó con código $rc (revisa $LOG_FILE; algunos avisos de objetos existentes pueden ser normales)."
    else
      ok "Volcado Data Pump restaurado en $DB_SERVICE"
    fi
    ui_done "Restauración Data Pump terminada (revisa $LOG_FILE si hubo avisos)."
  elif [[ $work == *.tar.gz ]]; then
    (( DATA_IS_BIND )) && die "Restauración automática de volumen no aplica a bind mounts ($VOLUME_NAME)."
    local conf
    conf=$(ui_input "Confirmar restauración de volumen" "Esto REEMPLAZARÁ TODOS los datos actuales del volumen '$VOLUME_NAME'.
Escribe RESTAURAR para confirmar:" "") || exit 0
    [[ $conf == RESTAURAR ]] || die "Confirmación incorrecta: no se restauró nada."
    ensure_docker_running
    if [[ $(container_state) == running ]]; then
      run "Deteniendo '$CONTAINER_NAME'" "${DOCKER[@]}" stop -t 120 "$CONTAINER_NAME" || die "No se pudo detener el contenedor."
    fi
    local src_dir src_base
    src_dir=$(cd "$(dirname "$work")" && pwd)
    src_base=$(basename "$work")
    run "Restaurando volumen '$VOLUME_NAME'" "${DOCKER[@]}" run --rm \
      -v "$VOLUME_NAME:/destino" -v "$src_dir:/origen:ro" \
      --entrypoint sh "$IMAGE" -c 'rm -rf /destino/* /destino/.[!.]* 2>/dev/null || true; tar -xzf "/origen/$1" -C /destino' _ "$src_base" \
      || die "Falló la restauración del volumen."
    CONTAINER_SINCE=$(( $(date +%s) - 5 ))
    run "Arrancando '$CONTAINER_NAME'" "${DOCKER[@]}" start "$CONTAINER_NAME" || die "No se pudo arrancar tras restaurar."
    wait_db reinicio || die "La base no arrancó tras restaurar el volumen."
    ok "Volumen restaurado y base de datos abierta."
    ui_done "Volumen '$VOLUME_NAME' restaurado correctamente."
  else
    die "Formato no reconocido: '$work'. Usa archivos .dmp, .tar.gz o .enc."
  fi
}

# --- Exportar docker-compose.yml endurecido ----------------------------------
cmd_compose() {
  require_config
  local out="${1:-docker-compose-${CONTAINER_NAME}.yml}"
  if (( DRY_RUN )); then
    printf '%s generar %s\n' "${C_DIM}[simulacion]${C_RESET}" "$out"
    return 0
  fi
  {
    cat <<EOF
# Generado por $APP_CMD v$APP_VERSION para la instancia $CONTAINER_NAME ($DB_LABEL)
# Seguridad: nunca pongas contraseñas reales en este fichero ni subas .env a Git.
services:
  oracle:
    image: $IMAGE
    container_name: $CONTAINER_NAME
    restart: $RESTART_POLICY
    ports:
      - "$BIND_ADDR:$HOST_PORT:1521"
EOF
    [[ -n $EM_PORT ]] && printf '      - "127.0.0.1:%s:5500"\n' "$EM_PORT"
    printf '    shm_size: "%s"\n' "${SHM_SIZE:-1g}"
    printf '    pids_limit: %s\n' "${PIDS_LIMIT:-2048}"
    if [[ -n $MEM_LIMIT || -n $CPU_LIMIT ]]; then
      printf '    deploy:\n      resources:\n        limits:\n'
      [[ -n $CPU_LIMIT ]] && printf '          cpus: "%s"\n' "$CPU_LIMIT"
      [[ -n $MEM_LIMIT ]] && printf '          memory: %s\n' "$MEM_LIMIT"
    fi
    printf '    logging:\n      driver: "json-file"\n      options:\n        max-size: "20m"\n        max-file: "3"\n'
    printf '    environment:\n'
    if [[ $PWD_STYLE == gvenzl ]]; then
      printf '      ORACLE_RANDOM_PASSWORD: "yes"\n'
    else
      printf '      ORACLE_CHARACTERSET: "%s"\n' "${CHARSET:-AL32UTF8}"
      if [[ $DB_FAMILY == ee ]]; then
        printf '      ORACLE_SID: "%s"\n      ORACLE_PDB: "%s"\n      ORACLE_EDITION: "%s"\n' "$CDB_NAME" "$PDB_NAME" "$DB_EDITION"
      fi
    fi
    [[ -n $TZ_NAME ]] && printf '      TZ: "%s"\n' "$TZ_NAME"
    printf '    volumes:\n'
    printf '      - %s:%s\n' "$VOLUME_NAME" "$DATA_PATH"
    [[ -n $INIT_DIR ]] && printf '      - %s:%s:ro\n' "$INIT_DIR" "$INIT_DEST"
    if [[ $PWD_STYLE == gvenzl && $DB_VERSION != 11g-xe ]]; then
      cat <<'EOF'
    healthcheck:
      test: ["CMD", "/opt/oracle/healthcheck.sh"]
      interval: 30s
      timeout: 10s
      retries: 5
      start_period: 180s
EOF
    fi
    if (( ! DATA_IS_BIND )); then
      printf '\nvolumes:\n  %s:\n    external: true\n' "$VOLUME_NAME"
    fi
  } >"$out"
  chmod 600 "$out"
  ok "Archivo Docker Compose generado en: $out"
  info "Tras arrancar por primera vez, fija contraseñas por SQL sin exponerlas: $APP_CMD password"
}

# =============================================================================
#  Auditoria real de seguridad (5 dominios, sin teatro)
# =============================================================================
cmd_security() {
  local ok_n=0 warn_n=0 risk_n=0
  sec_ok()   { ok_n=$((ok_n + 1));   printf '  %s %s\n' "${C_GREEN}[OK]    ${C_RESET}" "$*"; }
  sec_warn() { warn_n=$((warn_n + 1)); printf '  %s %s\n' "${C_YELLOW}[AVISO] ${C_RESET}" "$*"; }
  sec_risk() { risk_n=$((risk_n + 1)); printf '  %s %s\n' "${C_RED}[RIESGO]${C_RESET}" "$*"; }

  printf '%s\n' "${C_BOLD}Auditoría de seguridad · $APP_CMD v$APP_VERSION${C_RESET}"

  local has_inst=0
  if load_config && [[ -n $CONTAINER_NAME ]]; then
    has_inst=1
    [[ -n $ENGINE ]] || ENGINE="desktop"
    set_docker_cmd nosudo
    printf '%s\n' "${C_DIM}Instancia analizada: $CONTAINER_NAME ($DB_LABEL · $BIND_ADDR:$HOST_PORT)${C_RESET}"
  else
    printf '%s\n' "${C_DIM}Sin instancia Docker registrada: se auditan permisos locales y entorno.${C_RESET}"
  fi

  # 1. Permisos de archivos locales y copias
  printf '\n%s\n' "${C_BOLD}1. Permisos locales y gestión de archivos${C_RESET}"
  local d p
  for d in "$CONFIG_DIR" "$INSTANCES_DIR" "$REMOTES_DIR" "$STATE_DIR" "$BACKUPS_DIR"; do
    [[ -d $d ]] || continue
    p=$(stat -c '%a' "$d" 2>/dev/null) || p=""
    if [[ $p == 700 ]]; then
      sec_ok "Directorio $d con permisos estrictos (700)"
    else
      sec_risk "Directorio $d tiene permisos $p (debería ser 700). Corrige: chmod 700 \"$d\""
    fi
  done
  if [[ -d $BACKUPS_DIR ]]; then
    local unenc_cnt=0 loose_cnt=0 f
    for f in "$BACKUPS_DIR"/*; do
      [[ -f $f ]] || continue
      p=$(stat -c '%a' "$f" 2>/dev/null) || p="600"
      [[ $p != 600 && $p != 400 ]] && loose_cnt=$((loose_cnt + 1))
      [[ $f == *.dmp || $f == *.tar.gz ]] && unenc_cnt=$((unenc_cnt + 1))
    done
    (( loose_cnt > 0 )) && sec_risk "$loose_cnt copia(s) de seguridad con permisos distintos de 600 en $BACKUPS_DIR."
    (( unenc_cnt > 0 )) && sec_warn "$unenc_cnt copia(s) de seguridad sin cifrar en $BACKUPS_DIR (usa '$APP_CMD backup ... --cifrar')."
    (( loose_cnt == 0 && unenc_cnt == 0 )) && sec_ok "Copias de seguridad sin exposiciones evidentes"
  fi
  if in_group_db docker; then
    sec_warn "Tu usuario pertenece al grupo 'docker': en Linux equivale a privilegios de root locales."
  else
    sec_ok "Tu usuario no pertenece al grupo 'docker' (o usas Docker Desktop aislado en VM)."
  fi

  if (( has_inst )); then
    # 2. Red y exposicion
    printf '\n%s\n' "${C_BOLD}2. Red y cifrado en tránsito${C_RESET}"
    if [[ $BIND_ADDR == 127.0.0.1 ]]; then
      sec_ok "Oracle escucha solo en 127.0.0.1:$HOST_PORT (no accesible desde la red)."
    elif [[ $BIND_ADDR == 0.0.0.0 ]]; then
      sec_risk "Oracle escucha en 0.0.0.0:$HOST_PORT (todas las interfaces). El tráfico TCP 1521 NO está cifrado: credenciales y SQL viajan en claro."
      printf '           Recomendación: recrea con 127.0.0.1 y usa túnel SSH (%s tunel) o restringe con ufw.\n' "$APP_CMD"
    else
      sec_warn "Oracle escucha en $BIND_ADDR:$HOST_PORT. El protocolo TCP 1521 no cifra el tráfico: asegúrate de que sea una interfaz VPN o red aislada."
    fi
    if command -v ufw >/dev/null 2>&1; then
      local ufw_st
      ufw_st=$(ufw status 2>/dev/null | head -n 1) || ufw_st=""
      if [[ $ufw_st == *inactive* && $BIND_ADDR != 127.0.0.1 ]]; then
        sec_risk "Cortafuegos ufw inactivo mientras el puerto $HOST_PORT está expuesto en $BIND_ADDR."
      elif [[ $ufw_st == *active* ]]; then
        sec_ok "Cortafuegos ufw activo."
      fi
    fi

    # 3. Endurecimiento y fugas en el contenedor Docker
    printf '\n%s\n' "${C_BOLD}3. Contenedor Docker y fugas de credenciales${C_RESET}"
    if docker_ready && [[ -n $(container_state) ]]; then
      local env_dump mem_b pids_l priv_f log_max img_created
      env_dump=$("${DOCKER[@]}" inspect -f '{{range .Config.Env}}{{println .}}{{end}}' "$CONTAINER_NAME" 2>/dev/null) || env_dump=""
      if grep -qE '^(ORACLE_PWD|ORACLE_PASSWORD|APP_USER_PASSWORD)=' <<<"$env_dump"; then
        sec_risk "El contenedor tiene contraseñas en variables de entorno (.Config.Env) visibles con 'docker inspect'. Recréalo con '$APP_CMD instalar'."
      else
        sec_ok "Sin contraseñas en variables de entorno del contenedor ('docker inspect' limpio)."
      fi
      priv_f=$("${DOCKER[@]}" inspect -f '{{.HostConfig.Privileged}}' "$CONTAINER_NAME" 2>/dev/null) || priv_f="false"
      if [[ $priv_f == true ]]; then
        sec_risk "El contenedor se ejecuta en modo --privileged."
      else
        sec_ok "Contenedor sin modo --privileged."
      fi
      mem_b=$("${DOCKER[@]}" inspect -f '{{.HostConfig.Memory}}' "$CONTAINER_NAME" 2>/dev/null) || mem_b=0
      if (( mem_b > 0 )); then
        sec_ok "Límite de memoria configurado ($(mb_to_gb $((mem_b / 1048576))) GB)."
      else
        sec_warn "Contenedor sin límite de RAM (--memory): un pico puede afectar al equipo anfitrión."
      fi
      pids_l=$("${DOCKER[@]}" inspect -f '{{.HostConfig.PidsLimit}}' "$CONTAINER_NAME" 2>/dev/null) || pids_l=0
      if [[ $pids_l =~ ^[0-9]+$ ]] && (( pids_l > 0 )); then
        sec_ok "Límite de procesos configurado (--pids-limit $pids_l)."
      else
        sec_warn "Sin límite de procesos (--pids-limit)."
      fi
      log_max=$("${DOCKER[@]}" inspect -f '{{index .HostConfig.LogConfig.Config "max-size"}}' "$CONTAINER_NAME" 2>/dev/null) || log_max=""
      if [[ -n $log_max ]]; then
        sec_ok "Rotación de logs activa (max-size=$log_max)."
      else
        sec_warn "Sin rotación de logs de Docker: los logs pueden crecer indefinidamente."
      fi
      # Edad de la imagen
      img_created=$("${DOCKER[@]}" image inspect -f '{{.Created}}' "$IMAGE" 2>/dev/null | cut -dT -f1) || img_created=""
      if [[ $img_created =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
        local img_ts now_ts age_d
        img_ts=$(date -d "$img_created" +%s 2>/dev/null || echo 0)
        now_ts=$(date +%s)
        age_d=$(( (now_ts - img_ts) / 86400 ))
        if (( age_d > 180 )); then
          sec_warn "La imagen $IMAGE tiene $age_d días ($img_created): revisa si hay parches más recientes."
        else
          sec_ok "Imagen relativamente reciente ($img_created, $age_d días)."
        fi
      fi

      # 4. Seguridad interna de Oracle Database
      printf '\n%s\n' "${C_BOLD}4. Seguridad interna de Oracle Database${C_RESET}"
      if [[ $(container_state) == running ]] && db_sql_ready; then
        local defpwd dba_users prof_info params
        defpwd=$(printf 'SET HEADING OFF FEEDBACK OFF PAGESIZE 0\nSELECT COUNT(*) FROM dba_users_with_defpwd;\nEXIT\n' | sql_pdb_sysdba 2>/dev/null | tr -dc '0-9') || defpwd=""
        if [[ $defpwd == "0" ]]; then
          sec_ok "Ninguna cuenta usa contraseñas por defecto conocidas (DBA_USERS_WITH_DEFPWD = 0)."
        elif [[ -n $defpwd ]]; then
          sec_risk "$defpwd cuenta(s) con contraseña por defecto conocida en DBA_USERS_WITH_DEFPWD."
        fi
        # Usuarios personalizados con rol DBA
        if [[ -n $PDB_NAME ]]; then
          dba_users=$(sql_pdb_sysdba <<'SQL' 2>/dev/null | tr '\n' ' ' | sed 's/ *$//'
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT r.grantee FROM dba_role_privs r JOIN dba_users u ON r.grantee = u.username
WHERE r.granted_role = 'DBA' AND u.oracle_maintained = 'N';
EXIT
SQL
) || dba_users=""
        else
          dba_users=$(sql_pdb_sysdba <<'SQL' 2>/dev/null | tr '\n' ' ' | sed 's/ *$//'
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT grantee FROM dba_role_privs WHERE granted_role = 'DBA' AND grantee NOT IN ('SYS','SYSTEM');
EXIT
SQL
) || dba_users=""
        fi
        if [[ -n $dba_users ]]; then
          sec_warn "Usuario(s) no del sistema con rol DBA: $dba_users (verifica si realmente lo necesitan)."
        else
          sec_ok "Ningún usuario de trabajo tiene rol DBA innecesario."
        fi
        # Perfil del APP_USER
        if [[ -n $APP_USER ]]; then
          prof_info=$(sql_pdb_sysdba <<SQL 2>/dev/null
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT p.resource_name || '=' || p.limit FROM dba_profiles p
JOIN dba_users u ON p.profile = u.profile
WHERE u.username = '$APP_USER' AND p.resource_name IN ('PASSWORD_LIFE_TIME','FAILED_LOGIN_ATTEMPTS');
EXIT
SQL
) || prof_info=""
          if [[ $prof_info == *"PASSWORD_LIFE_TIME=UNLIMITED"* ]]; then
            sec_warn "El perfil de $APP_USER tiene PASSWORD_LIFE_TIME=UNLIMITED (cómodo en prácticas, no recomendable en producción)."
          else
            sec_ok "El perfil de $APP_USER tiene caducidad de contraseñas configurada."
          fi
        fi
        # Parametros clave
        params=$(sql_pdb_sysdba <<'SQL' 2>/dev/null
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT name || '=' || value FROM v$parameter
WHERE name IN ('audit_trail','remote_os_authent','sql92_security','os_roles');
EXIT
SQL
) || params=""
        if [[ $params == *"audit_trail=NONE"* ]]; then
          sec_warn "AUDIT_TRAIL=NONE: la auditoría clásica interna de Oracle está desactivada."
        elif [[ -n $params ]]; then
          sec_ok "Auditoría de Oracle habilitada."
        fi
        if [[ $params == *"remote_os_authent=TRUE"* ]]; then
          sec_risk "REMOTE_OS_AUTHENT=TRUE: permite autenticación remota sin contraseña (desactívalo)."
        fi
        if [[ $params == *"os_roles=TRUE"* ]]; then
          sec_risk "OS_ROLES=TRUE activo."
        else
          sec_ok "OS_ROLES=FALSE."
        fi
      else
        sec_warn "Contenedor detenido: arráncalo con '$APP_CMD iniciar' para auditar parámetros internos de Oracle."
      fi
    else
      sec_warn "Docker no está en marcha o el contenedor '$CONTAINER_NAME' no existe."
    fi
  fi

  printf '\n%s\n' "${C_BOLD}Resumen de seguridad: ${C_GREEN}$ok_n OK${C_RESET} · ${C_YELLOW}$warn_n aviso(s)${C_RESET} · ${C_RED}$risk_n riesgo(s)${C_RESET}"
  if (( risk_n > 0 )); then return 2; fi
  return 0
}

# =============================================================================
#  Herramientas sin Docker / equipos con pocos recursos (0 sudo, <15 MB RAM)
# =============================================================================
find_oracle_lab() {
  local self_dir
  self_dir=$(dirname "$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")")
  local p
  for p in "$SCRIPT_DIR/lib/oracle_lab.py" "$self_dir/lib/oracle_lab.py" "$DATA_DIR/oracle_lab.py"; do
    if [[ -r $p ]]; then printf '%s' "$p"; return 0; fi
  done
  return 1
}

cmd_lab() {
  command -v python3 >/dev/null 2>&1 || die "El laboratorio local requiere python3 (viene preinstalado en Ubuntu/Debian)."
  local lab
  lab=$(find_oracle_lab) || die "No se encontró lib/oracle_lab.py. Clona el repositorio completo o colócalo en $DATA_DIR/oracle_lab.py."
  exec python3 "$lab" "$@"
}

cmd_exercises() {
  cmd_lab --ejercicios "$@"
}

cmd_lint_sql() {
  local file="${1:-}" strict=0
  [[ ${2:-} == --estricto ]] && strict=1
  if [[ -z $file ]]; then
    ui_init
    if [[ $UI_MODE == gui ]]; then
      file=$(zen --file-selection --title="Validar script .sql" --file-filter="Scripts SQL (*.sql)|*.sql|Todos (*)|*") || exit 0
    else
      file=$(ui_input "Validar script SQL" "Ruta del fichero .sql a analizar:" "") || exit 0
    fi
  fi
  [[ -r $file ]] || die "No se puede leer el fichero: $file"
  local lab
  if command -v python3 >/dev/null 2>&1 && lab=$(find_oracle_lab); then
    local extra=()
    (( strict )) && extra=(--estricto)
    python3 "$lab" --validar "$file" "${extra[@]}"
    return $?
  fi
  # Respaldo minimo si se descargo solo oracle-db.sh sin lib/oracle_lab.py
  warn "Análisis básico (instala lib/oracle_lab.py para el analizador completo):"
  grep -niE '(=|!=|<>)[[:space:]]*NULL\b|IDENTIFIED[[:space:]]+BY|GRANT[[:space:]]+(DBA|ALL)|DELETE[[:space:]]+FROM[[:space:]]+[^;]+;$' "$file" \
    || ok "Sin patrones básicos sospechosos en $file."
}

# --- Perfiles remotos (servidores de clase, empresa o Oracle Cloud Wallet) ---
remote_file_for() { printf '%s/%s.conf' "$REMOTES_DIR" "$1"; }

cmd_remote() {
  local sub="${1:-listar}"
  (( $# )) && shift
  mkdir -p "$REMOTES_DIR"
  chmod 700 "$CONFIG_DIR" "$REMOTES_DIR" 2>/dev/null || true
  case $sub in
    listar|list)
      printf '%s\n' "${C_BOLD}Conexiones remotas guardadas (sin contraseñas)${C_RESET}"
      local f found=0 nm rhost rport rsvc rusr rwal sec
      for f in "$REMOTES_DIR"/*.conf; do
        [[ -r $f ]] || continue
        if (( ! found )); then
          printf '  %-16s %-26s %-14s %-14s %s\n' "PERFIL" "DESTINO" "SERVICIO" "USUARIO" "SEGURIDAD"
          printf '  %s\n' "--------------------------------------------------------------------------------------"
          found=1
        fi
        nm=$(basename "$f" .conf)
        rhost=$(awk -F= '/^R_HOST=/{print $2}' "$f")
        rport=$(awk -F= '/^R_PORT=/{print $2}' "$f")
        rsvc=$(awk -F= '/^R_SERVICE=/{print $2}' "$f")
        rusr=$(awk -F= '/^R_USER=/{print $2}' "$f")
        rwal=$(awk -F= '/^R_WALLET=/{print $2}' "$f")
        if [[ -n $rwal ]]; then
          sec="${C_GREEN}[Wallet mTLS]${C_RESET}"
          printf '  %-16s %-26s %-14s %-14s %s\n' "$nm" "Autonomous/TNS" "$rsvc" "${rusr:-?}" "$sec"
        elif [[ $rhost == 127.0.0.1 || $rhost == localhost ]]; then
          sec="${C_GREEN}[Local/Túnel]${C_RESET}"
          printf '  %-16s %-26s %-14s %-14s %s\n' "$nm" "$rhost:$rport" "$rsvc" "${rusr:-?}" "$sec"
        else
          sec="${C_YELLOW}[TCP sin cifrar]${C_RESET}"
          printf '  %-16s %-26s %-14s %-14s %s\n' "$nm" "$rhost:$rport" "$rsvc" "${rusr:-?}" "$sec"
        fi
      done
      if (( ! found )); then
        info "No tienes conexiones remotas guardadas. Añade una con: $APP_CMD remoto agregar"
      fi ;;
    agregar|add)
      ui_init
      local nm rtype rhost="" rport="1521" rsvc="" rusr="" rwal=""
      while true; do
        nm=$(ui_input "Nombre del perfil remoto" "Nombre corto para este perfil (p.ej. clase, nube-oci, empresa):" "clase") || exit 0
        valid_container_name "$nm" && break
        ui_msg "Nombre no válido" "Usa solo letras, números, guion o guion bajo."
      done
      rtype=$(ui_menu "Tipo de servidor remoto" "¿A qué tipo de Oracle te vas a conectar?" "tcp" \
        tcp "Servidor Oracle estándar (host, puerto, servicio o túnel SSH)" \
        wallet "Oracle Cloud Autonomous Database (carpeta o .zip de Wallet mTLS)") || exit 0
      if [[ $rtype == wallet ]]; then
        rwal=$(ui_input "Ruta del Wallet" "Ruta de la carpeta (descomprimida) o .zip del Wallet de Oracle Cloud:" "$HOME/wallet_oracle") || exit 0
        if [[ -f $rwal && $rwal == *.zip ]]; then
          local wdest="$DATA_DIR/wallets/$nm"
          mkdir -p "$wdest"
          chmod 700 "$DATA_DIR" "$DATA_DIR/wallets" "$wdest"
          unzip -oq "$rwal" -d "$wdest" || die "No se pudo descomprimir el Wallet."
          chmod 600 "$wdest"/* 2>/dev/null || true
          rwal="$wdest"
          ok "Wallet descomprimido con permisos estrictos (700/600) en $wdest"
        elif [[ -d $rwal ]]; then
          local wp
          wp=$(stat -c '%a' "$rwal" 2>/dev/null || echo "")
          [[ $wp != 700 ]] && warn "AVISO DE SEGURIDAD: el directorio Wallet $rwal tiene permisos $wp; conviene restringirlo con: chmod 700 \"$rwal\" && chmod 600 \"$rwal\"/*"
        else
          die "No existe el Wallet indicado: $rwal"
        fi
        local tns_aliases=""
        if [[ -r $rwal/tnsnames.ora ]]; then
          tns_aliases=$(grep -oE '^[A-Za-z0-9_]+[[:space:]]*=' "$rwal/tnsnames.ora" | tr -d ' =' | tr '\n' ' ') || true
        fi
        rsvc=$(ui_input "Servicio TNS del Wallet" "Alias de tnsnames.ora a usar (detectados: ${tns_aliases:-ninguno}):" "${tns_aliases%% *}") || exit 0
      else
        rhost=$(ui_input "Host remoto" "IP o dominio del servidor Oracle (o 127.0.0.1 si usarás túnel SSH):" "127.0.0.1") || exit 0
        rport=$(ui_input "Puerto" "Puerto del listener Oracle:" "1521") || exit 0
        [[ $rport =~ ^[1-9][0-9]{0,4}$ ]] && (( rport <= 65535 )) || die "Puerto no válido."
        rsvc=$(ui_input "Nombre del servicio" "Nombre del servicio (p.ej. FREEPDB1, XEPDB1, ORCLPDB1, XE):" "FREEPDB1") || exit 0
        if [[ $rhost != 127.0.0.1 && $rhost != localhost ]]; then
          ui_warn "Conexión TCP sin cifrar" "El destino $rhost:$rport usará TCP plano salvo que el servidor exija TCPS/TLS o pases por VPN/túnel SSH ('$APP_CMD tunel')."
        fi
      fi
      rusr=$(ui_input "Usuario" "Nombre de tu usuario en el servidor remoto (la contraseña nunca se guarda):" "ADMIN") || exit 0
      local rf
      rf=$(remote_file_for "$nm")
      cat >"$rf" <<EOF
R_HOST=$rhost
R_PORT=$rport
R_SERVICE=$rsvc
R_USER=${rusr^^}
R_WALLET=$rwal
EOF
      chmod 600 "$rf"
      ok "Perfil remoto '$nm' guardado en $rf (sin contraseña)."
      ui_done "Perfil remoto '$nm' guardado. Conéctate con: $APP_CMD remoto conectar $nm" ;;
    probar|test)
      local nm="${1:-}" rf rhost rport rwal
      [[ -n $nm ]] || die "Uso: $APP_CMD remoto probar <perfil>"
      rf=$(remote_file_for "$nm")
      [[ -r $rf ]] || die "No existe el perfil remoto '$nm'."
      rhost=$(awk -F= '/^R_HOST=/{print $2}' "$rf")
      rport=$(awk -F= '/^R_PORT=/{print $2}' "$rf")
      rwal=$(awk -F= '/^R_WALLET=/{print $2}' "$rf")
      if [[ -n $rwal ]]; then
        [[ -r $rwal/tnsnames.ora && -r $rwal/cwallet.sso ]] && ok "Wallet íntegro en $rwal (tnsnames.ora y cwallet.sso presentes)." \
          || warn "Revisa los ficheros del Wallet en $rwal."
        return 0
      fi
      info "Probando conectividad TCP hacia $rhost:$rport..."
      if python3 -c "import socket, time, sys
t0=time.perf_counter()
s=socket.create_connection((sys.argv[1], int(sys.argv[2])), timeout=5)
s.close()
print(f'Latencia TCP: {(time.perf_counter()-t0)*1000:.1f} ms')" "$rhost" "$rport" 2>/dev/null; then
        ok "Puerto $rhost:$rport alcanzable."
      else
        err "No se pudo conectar a $rhost:$rport (¿servidor detenido, cortafuegos o falta abrir túnel SSH?)."
        return 1
      fi ;;
    conectar|connect)
      local nm="${1:-}" rf rhost rport rsvc rusr rwal dsn
      [[ -n $nm ]] || die "Uso: $APP_CMD remoto conectar <perfil>"
      rf=$(remote_file_for "$nm")
      [[ -r $rf ]] || die "No existe el perfil remoto '$nm'."
      rhost=$(awk -F= '/^R_HOST=/{print $2}' "$rf")
      rport=$(awk -F= '/^R_PORT=/{print $2}' "$rf")
      rsvc=$(awk -F= '/^R_SERVICE=/{print $2}' "$rf")
      rusr=$(awk -F= '/^R_USER=/{print $2}' "$rf")
      rwal=$(awk -F= '/^R_WALLET=/{print $2}' "$rf")
      if [[ -n $rwal ]]; then
        export TNS_ADMIN="$rwal"
        dsn="$rusr@$rsvc"
      else
        dsn="$rusr@//$rhost:$rport/$rsvc"
      fi
      if [[ -x $BIN_DIR/sql ]]; then
        info "Conectando con SQLcl a $dsn..."
        exec "$BIN_DIR/sql" "$dsn"
      elif command -v sql >/dev/null 2>&1; then
        exec sql "$dsn"
      elif command -v sqlplus >/dev/null 2>&1; then
        exec sqlplus "$dsn"
      else
        warn "No tienes instalado SQLcl ni SQL*Plus en este equipo."
        printf '\nUsa estos datos en SQL Developer, DBeaver o instala SQLcl (120 MB, sin Docker):\n'
        printf '  Easy Connect / TNS : %s\n' "$dsn"
        [[ -n $rwal ]] && printf '  Wallet (TNS_ADMIN) : %s\n' "$rwal" \
          || printf '  JDBC               : jdbc:oracle:thin:@//%s:%s/%s\n' "$rhost" "$rport" "$rsvc"
      fi ;;
    borrar|rm|delete)
      local nm="${1:-}" rf
      [[ -n $nm ]] || die "Uso: $APP_CMD remoto borrar <perfil>"
      rf=$(remote_file_for "$nm")
      [[ -e $rf ]] || die "No existe el perfil remoto '$nm'."
      rm -f -- "$rf"
      ok "Perfil remoto '$nm' eliminado." ;;
    *) die "Uso: $APP_CMD remoto [listar | agregar | probar <perfil> | conectar <perfil> | borrar <perfil>]" ;;
  esac
}

cmd_tunnel() {
  ui_init
  command -v ssh >/dev/null 2>&1 || die "No se encontró el cliente 'ssh'."
  local target="${1:-}" lport="${2:-1521}" rport="${3:-1521}"
  if [[ -z $target ]]; then
    target=$(ui_input "Túnel SSH seguro hacia Oracle" "Destino SSH (usuario@servidor, p.ej. alumno@192.168.1.50):" "") || exit 0
    lport=$(ui_input "Puerto local" "Puerto en este equipo (localhost) para el túnel:" "1521") || exit 0
    rport=$(ui_input "Puerto Oracle remoto" "Puerto en el servidor remoto (normalmente 1521):" "1521") || exit 0
  fi
  [[ $lport =~ ^[1-9][0-9]{0,4}$ && $rport =~ ^[1-9][0-9]{0,4}$ ]] || die "Puerto no válido."
  info "Abriendo túnel SSH cifrado: localhost:$lport -> $target (127.0.0.1:$rport)"
  info "Mientras esta ventana esté abierta, conéctate a host 'localhost' puerto $lport (Ctrl+C para cerrar)."
  if (( DRY_RUN )); then
    printf '%s ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:%s:127.0.0.1:%s %s\n' "${C_DIM}[simulacion]${C_RESET}" "$lport" "$rport" "$target"
    return 0
  fi
  exec ssh -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=60 -L "127.0.0.1:$lport:127.0.0.1:$rport" "$target"
}

cmd_cloud() {
  cat <<EOF
${C_BOLD}Usar y aprender Oracle con pocos recursos (sin instalar Docker)${C_RESET}

1. Laboratorio SQL local incluido (0 Docker, <15 MB RAM, sin Internet)
   $APP_CMD laboratorio
   $APP_CMD ejercicios
   Incluye esquemas SCOTT (EMP/DEPT), HR y TIENDA, funciones Oracle (DUAL, NVL,
   DECODE, TO_CHAR, TO_DATE, TRUNC...) y 20 ejercicios autocorregidos.

2. Oracle Live SQL en el navegador (Oracle 23ai/26ai real, 0 MB de disco y RAM)
   https://livesql.oracle.com
   Ideal para practicar PL/SQL completo, paquetes, triggers y vistas del diccionario
   desde cualquier ordenador antiguo o Chromebook.

3. Oracle Cloud Free Tier - Autonomous Database (Always Free, 2 BD de 20 GB gratis)
   https://www.oracle.com/cloud/free/
   Descarga el Wallet (.zip) desde OCI y regístralo aquí con cifrado mTLS:
   $APP_CMD remoto agregar   (elige «Oracle Cloud Autonomous Database»)

4. Túnel SSH hacia un servidor o PC potente de clase/empresa
   $APP_CMD tunel usuario@ip-servidor 1521 1521
   El tráfico viaja cifrado por SSH y tu portátil no gasta RAM ni disco en Oracle.

5. Modo bajo consumo en Docker (si tienes 2-4 GB RAM y 3-6 GB libres)
   $APP_CMD --modo bajo-consumo instalar
   Propone 11g XE (~0,3 GB descarga) o 23ai slim (~0,8 GB) con límite de RAM.

6. Utilidades offline siempre disponibles (0 MB extra)
   $APP_CMD chuleta [tema]          Referencia rápida SQL, PL/SQL y DBA
   $APP_CMD error ORA-12514         Causa y solución de errores ORA-*
   $APP_CMD validar-sql fichero.sql Revisa sintaxis y seguridad sin servidor
   $APP_CMD plantillas scott        Genera scripts .sql de práctica listos para usar
EOF
}

cmd_cheatsheet() {
  local topic="${1:-indice}"
  case ${topic,,} in
    indice|index|lista|"")
      cat <<EOF
${C_BOLD}Chuleta rápida de Oracle (offline)${C_RESET}

Uso: $APP_CMD chuleta <tema>

  basico     SELECT, filtros, ordenación, nulos y paginación
  funciones  Cadenas, fechas (TO_CHAR/TO_DATE), NVL, DECODE y CASE
  joins      INNER, LEFT, SELF JOIN, CTE (WITH) y operaciones de conjuntos
  ddl        CREATE/ALTER TABLE, restricciones, secuencias, IDENTITY y vistas
  dml        INSERT, UPDATE, DELETE, MERGE y transacciones (COMMIT/ROLLBACK)
  plsql      Bloques, cursores, procedimientos, funciones, triggers y excepciones
  dba        Usuarios, roles, perfiles, tablespaces, PDBs y Data Pump
  errores    Tabla de los errores ORA-* más frecuentes (o usa: $APP_CMD error <num>)
EOF
      ;;
    basico|select)
      cat <<'EOF'
=== Oracle SQL: consultas básicas ===
SELECT ename, sal, sal * 12 AS anual
FROM emp
WHERE deptno IN (10, 20)
  AND sal BETWEEN 1000 AND 3000
  AND comm IS NULL                 -- NUNCA uses '= NULL' en Oracle
  AND ename LIKE 'A%'              -- % = varios caracteres, _ = un carácter
ORDER BY sal DESC, ename ASC
FETCH FIRST 5 ROWS ONLY;           -- 12c+ (en 11g: WHERE ROWNUM <= 5)

-- Tabla DUAL (siempre 1 fila, para evaluar expresiones o funciones):
SELECT SYSDATE, USER, 2 + 2 FROM dual;
EOF
      ;;
    funciones|func)
      cat <<'EOF'
=== Oracle SQL: funciones habituales ===
-- Nulos y condicionales
NVL(comm, 0)                                    -- sustituye NULL por 0
NVL2(comm, 'Con comisión', 'Sin comisión')      -- si no nulo -> 2º, si nulo -> 3º
COALESCE(a, b, 0)                               -- primer valor no nulo
DECODE(deptno, 10, 'Contab', 20, 'Inv', 'Otro')
CASE WHEN sal >= 3000 THEN 'Alto' ELSE 'Base' END

-- Texto
UPPER(s), LOWER(s), INITCAP(s), LENGTH(s), TRIM(s)
SUBSTR('ORACLE', 2, 3) -> 'RAC'                 -- empieza en 1
INSTR('BANANA', 'A', 1, 2) -> 4
LPAD('7', 4, '0') -> '0007'   |   a || ' ' || b  (concatenación)

-- Fechas
SYSDATE, SYSTIMESTAMP, CURRENT_DATE
TO_CHAR(hiredate, 'DD/MM/YYYY HH24:MI')
TO_DATE('25/12/2026', 'DD/MM/YYYY')
TRUNC(SYSDATE, 'MM')                            -- primer día del mes
ADD_MONTHS(SYSDATE, 3), MONTHS_BETWEEN(d1, d2), LAST_DAY(SYSDATE)

-- Agregación
COUNT(*), COUNT(DISTINCT job), SUM(sal), AVG(sal), MIN(sal), MAX(sal)
SELECT deptno, ROUND(AVG(sal), 2) FROM emp GROUP BY deptno HAVING AVG(sal) > 2000;
EOF
      ;;
    joins|join)
      cat <<'EOF'
=== Oracle SQL: JOINs, subconsultas y CTE ===
-- INNER y LEFT JOIN (estándar ANSI, recomendado frente al (+) antiguo)
SELECT e.ename, d.dname
FROM emp e
INNER JOIN dept d ON e.deptno = d.deptno;

SELECT d.dname, COUNT(e.empno)
FROM dept d
LEFT JOIN emp e ON d.deptno = e.deptno
GROUP BY d.dname;

-- SELF JOIN (empleado y su jefe)
SELECT e.ename AS empleado, j.ename AS jefe
FROM emp e LEFT JOIN emp j ON e.mgr = j.empno;

-- CTE (WITH) y conjuntos (UNION, UNION ALL, INTERSECT, MINUS)
WITH medias AS (
  SELECT deptno, AVG(sal) AS media FROM emp GROUP BY deptno
)
SELECT e.ename, e.sal, m.media
FROM emp e JOIN medias m ON e.deptno = m.deptno
WHERE e.sal > m.media;
EOF
      ;;
    ddl)
      cat <<'EOF'
=== Oracle SQL: DDL (tablas, restricciones, vistas e índices) ===
CREATE TABLE clientes (
  id_cliente NUMBER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, -- 12c+
  nombre     VARCHAR2(100) NOT NULL,
  email      VARCHAR2(120) CONSTRAINT uq_cli_email UNIQUE,
  alta       DATE DEFAULT SYSDATE NOT NULL,
  activo     CHAR(1) DEFAULT 'S' CHECK (activo IN ('S', 'N'))
);

CREATE TABLE pedidos (
  id_pedido  NUMBER PRIMARY KEY,
  id_cliente NUMBER NOT NULL CONSTRAINT fk_ped_cli REFERENCES clientes(id_cliente),
  total      NUMBER(10, 2) CHECK (total >= 0)
);

-- En 11g (sin IDENTITY): usa SEQUENCE + TRIGGER o seq.NEXTVAL
CREATE SEQUENCE seq_pedidos START WITH 1 INCREMENT BY 1;

ALTER TABLE clientes ADD (telefono VARCHAR2(20));
CREATE INDEX idx_ped_cliente ON pedidos(id_cliente);
CREATE OR REPLACE VIEW v_resumen AS SELECT id_cliente, COUNT(*) n FROM pedidos GROUP BY id_cliente;
EOF
      ;;
    dml)
      cat <<'EOF'
=== Oracle SQL: DML y transacciones ===
INSERT INTO dept (deptno, dname, loc) VALUES (50, 'IT', 'MADRID');

UPDATE emp SET sal = sal * 1.05 WHERE deptno = 20;   -- SIEMPRE revisa el WHERE

DELETE FROM emp WHERE empno = 7900;                  -- SIEMPRE revisa el WHERE

-- Transacciones (Oracle NO hace autocommit por defecto en SQL*Plus)
SAVEPOINT antes_cambio;
UPDATE emp SET sal = sal + 100 WHERE deptno = 10;
ROLLBACK TO antes_cambio;
COMMIT;
EOF
      ;;
    plsql|pl/sql)
      cat <<'EOF'
=== Oracle PL/SQL: bloques, procedimientos, funciones y triggers ===
SET SERVEROUTPUT ON;

DECLARE
  v_nombre emp.ename%TYPE;
  v_sal    emp.sal%TYPE;
BEGIN
  SELECT ename, sal INTO v_nombre, v_sal FROM emp WHERE empno = 7839;
  DBMS_OUTPUT.PUT_LINE(v_nombre || ': ' || v_sal);
EXCEPTION
  WHEN NO_DATA_FOUND THEN DBMS_OUTPUT.PUT_LINE('No existe el empleado');
  WHEN TOO_MANY_ROWS THEN DBMS_OUTPUT.PUT_LINE('Demasiadas filas');
END;
/

CREATE OR REPLACE PROCEDURE subir_salario(p_dept NUMBER, p_pct NUMBER) IS
BEGIN
  IF p_pct <= 0 OR p_pct > 50 THEN
    RAISE_APPLICATION_ERROR(-20010, 'Porcentaje fuera de rango (1-50)');
  END IF;
  UPDATE emp SET sal = ROUND(sal * (1 + p_pct / 100), 2) WHERE deptno = p_dept;
END;
/

-- Recuerda: en SQL*Plus/SQLcl termina SIEMPRE los bloques PL/SQL con '/' en una línea aparte.
EOF
      ;;
    dba)
      cat <<'EOF'
=== Oracle DBA: administración esencial ===
-- Contenedores (CDB/PDB)
SHOW CON_NAME;
SHOW PDBS;
ALTER SESSION SET CONTAINER = FREEPDB1;
ALTER PLUGGABLE DATABASE mi_pdb OPEN;
ALTER PLUGGABLE DATABASE mi_pdb SAVE STATE;

-- Usuarios, cuotas y perfiles
CREATE PROFILE perfil_seguro LIMIT FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LIFE_TIME 90;
CREATE USER app1 IDENTIFIED BY "ClaveFuerte#9" DEFAULT TABLESPACE users QUOTA 1G ON users PROFILE perfil_seguro;
GRANT CREATE SESSION, DB_DEVELOPER_ROLE TO app1;     -- 23ai/26ai
ALTER USER app1 ACCOUNT UNLOCK;

-- Diagnóstico rápido
SELECT username, account_status, profile FROM dba_users WHERE oracle_maintained = 'N';
SELECT tablespace_name, status FROM dba_tablespaces;
SELECT sid, serial#, username, status FROM v$session WHERE type = 'USER';
EOF
      ;;
    errores|ora)
      cat <<EOF
=== Errores ORA-* más frecuentes (detalle: $APP_CMD error <numero>) ===
  ORA-00001  Violación de restricción UNIQUE / PRIMARY KEY
  ORA-00904  Identificador (columna o función) no válido
  ORA-00933  Orden SQL no terminada correctamente (sobra AS en alias de tabla, etc.)
  ORA-00942  La tabla o vista no existe (o falta permiso SELECT / esquema)
  ORA-01017  Usuario o contraseña incorrectos (distingue mayúsculas/minúsculas)
  ORA-01031  Privilegios insuficientes
  ORA-01400  Intento de insertar NULL en columna NOT NULL
  ORA-01422  SELECT INTO devolvió más de una fila (en PL/SQL)
  ORA-01722  Número no válido (texto donde se esperaba número o coma/punto decimal)
  ORA-01843  Mes no válido en fecha (revisa NLS_DATE_FORMAT o usa TO_DATE)
  ORA-01950  Sin cuota en el tablespace (ALTER USER u QUOTA UNLIMITED ON USERS)
  ORA-02291  Clave foránea sin clave padre (inserta primero en tabla padre)
  ORA-02292  Existen registros hijos al intentar borrar en tabla padre
  ORA-04091  Tabla mutante en trigger FOR EACH ROW
  ORA-06502  Error numérico o de tamaño de cadena en PL/SQL
  ORA-12514  El listener no conoce el servicio (usa FREEPDB1/XEPDB1/XE, no SID)
  ORA-12541  No hay listener activo (Oracle o Docker detenidos -> $APP_CMD iniciar)
  ORA-28000  Cuenta bloqueada ($APP_CMD password para desbloquear)
  ORA-65096  Creando usuario común en CDB sin C## (cambia a la PDB antes)
EOF
      ;;
    *) die "Tema desconocido '$topic'. Usa: $APP_CMD chuleta [basico|funciones|joins|ddl|dml|plsql|dba|errores]" ;;
  esac
}

cmd_ora_error() {
  local raw="${1:-}"
  if [[ -z $raw ]]; then
    cmd_cheatsheet errores
    return 0
  fi
  local code
  code=$(printf '%s' "$raw" | tr -dc '0-9')
  [[ -n $code ]] || die "Indica un código ORA, por ejemplo: $APP_CMD error 12514  o  $APP_CMD error ORA-00942"
  code=$(printf '%05d' "$((10#$code))")
  case $code in
    00001) printf 'ORA-00001: Violación de restricción única (PRIMARY KEY o UNIQUE).\nCausa: intentas insertar/actualizar un valor duplicado.\nSolución: comprueba qué clave ya existe o usa MERGE.\n' ;;
    00845) printf 'ORA-00845: MEMORY_TARGET not supported on this system.\nCausa: /dev/shm del contenedor es demasiado pequeño (muy típico en 11g XE).\nSolución: arranca el contenedor con --shm-size=1g (o 2g).\n' ;;
    00904) printf 'ORA-00904: Identificador no válido.\nCausa: nombre de columna mal escrito, alias usado en el mismo WHERE o columna inexistente en esa versión.\nSolución: revisa con DESC <tabla> y recuerda que WHERE se evalúa antes que los alias de SELECT.\n' ;;
    00933) printf 'ORA-00933: Orden SQL no terminada correctamente.\nCausa: sintaxis incorrecta (en Oracle NO se usa AS para alias de tabla: usa "FROM emp e", no "FROM emp AS e").\n' ;;
    00942) printf 'ORA-00942: La tabla o vista no existe.\nCausa: la tabla no existe en tu esquema, estás conectado a la CDB en lugar de la PDB, o no tienes GRANT SELECT.\nSolución: comprueba con SHOW CON_NAME y SELECT table_name FROM user_tables;\n' ;;
    01017) printf 'ORA-01017: Nombre de usuario o contraseña no válidos.\nCausa: contraseña incorrecta (Oracle distingue MAYÚSCULAS y minúsculas) o servicio equivocado.\nSolución: restablece la clave con "%s password".\n' "$APP_CMD" ;;
    01031) printf 'ORA-01031: Privilegios insuficientes.\nCausa: tu usuario no tiene permiso para esa operación (p.ej. CREATE VIEW o CREATE TRIGGER).\nSolución: concede el rol/permiso desde SYSDBA en la PDB correspondiente.\n' ;;
    01400) printf 'ORA-01400: No se puede insertar NULL en una columna NOT NULL.\nSolución: proporciona valor en INSERT o define un DEFAULT en la tabla.\n' ;;
    01403) printf 'ORA-01403: No se han encontrado datos (NO_DATA_FOUND en PL/SQL).\nSolución: captura EXCEPTION WHEN NO_DATA_FOUND THEN ... en tu bloque PL/SQL.\n' ;;
    01422) printf 'ORA-01422: SELECT INTO devuelve más filas de las solicitadas (TOO_MANY_ROWS).\nSolución: filtra por clave primaria, añade ROWNUM = 1 o usa un cursor FOR.\n' ;;
    01427) printf 'ORA-01427: Subconsulta de una fila devuelve más de una fila.\nSolución: cambia "=" por "IN" o agrega MAX/MIN/agrupación en la subconsulta.\n' ;;
    01653) printf 'ORA-01653: No se puede ampliar la tabla en el tablespace.\nSolución: revisa espacio con "%s tablespaces" o añade/amplía un datafile con AUTOEXTEND.\n' "$APP_CMD" ;;
    01722) printf 'ORA-01722: Número no válido.\nCausa: conversión implícita fallida de texto a número (o separador decimal "," vs ".").\nSolución: usa TO_NUMBER explícito y revisa los datos no numéricos.\n' ;;
    01843) printf 'ORA-01843: Mes no válido.\nCausa: el formato de fecha no coincide con NLS_DATE_FORMAT (p.ej. DD/MM/YYYY vs MM/DD/YYYY).\nSolución: usa siempre TO_DATE('\''25/12/2026'\'', '\''DD/MM/YYYY'\'').\n' ;;
    01919) printf 'ORA-01919: El rol no existe (p.ej. DB_DEVELOPER_ROLE en 21c/19c/18c/11g).\nSolución: DB_DEVELOPER_ROLE solo existe desde 23ai; concede los privilegios CREATE TABLE, VIEW, etc.\n' ;;
    01950) printf 'ORA-01950: Sin privilegios/cuota en el tablespace USERS.\nSolución: como SYSDBA en la PDB ejecuta: ALTER USER <usuario> QUOTA UNLIMITED ON USERS;\n' ;;
    02291) printf 'ORA-02291: Restricción de integridad violada - clave padre no encontrada.\nSolución: inserta antes el registro padre en la tabla referenciada por la FOREIGN KEY.\n' ;;
    02292) printf 'ORA-02292: Restricción de integridad violada - registro hijo encontrado.\nSolución: borra primero las filas hijas (o define ON DELETE CASCADE si corresponde).\n' ;;
    04091) printf 'ORA-04091: La tabla está mutando (trigger no puede consultar/modificar la misma tabla que lo disparó).\nSolución: usa :NEW/:OLD directamente o un COMPOUND TRIGGER.\n' ;;
    04092) printf 'ORA-04092: No se puede hacer COMMIT o ROLLBACK dentro de un trigger.\nSolución: quita COMMIT del trigger (la transacción la controla quien ejecuta el DML) o usa PRAGMA AUTONOMOUS_TRANSACTION solo para auditoría.\n' ;;
    06502) printf 'ORA-06502: PL/SQL: error numérico o de valor.\nCausa: variable VARCHAR2 demasiado corta para el texto asignado o conversión a número inválida.\nSolución: declara variables con tabla.columna%%TYPE.\n' ;;
    12154) printf 'ORA-12154: TNS no pudo resolver el identificador de conexión.\nSolución: usa sintaxis Easy Connect //localhost:1521/FREEPDB1 o revisa TNS_ADMIN y tnsnames.ora.\n' ;;
    12514) printf 'ORA-12514: El listener no conoce el servicio solicitado.\nCausa: la BD aún está arrancando o usaste un nombre de servicio incorrecto (o SID en vez de Service Name).\nSolución: ejecuta "%s estado" y "%s info" para ver el servicio exacto.\n' "$APP_CMD" "$APP_CMD" ;;
    12541) printf 'ORA-12541: TNS: no hay listener.\nCausa: el contenedor o Docker están detenidos, o el puerto no coincide.\nSolución: arranca con "%s iniciar" y verifica el puerto con "%s info".\n' "$APP_CMD" "$APP_CMD" ;;
    28000) printf 'ORA-28000: La cuenta está bloqueada (demasiados intentos fallidos o bloqueada por defecto).\nSolución: desbloquéala con "%s password" o "%s usuarios desbloquear <usuario>".\n' "$APP_CMD" "$APP_CMD" ;;
    28001) printf 'ORA-28001: La contraseña ha caducado.\nSolución: cámbiala con "%s password".\n' "$APP_CMD" ;;
    65096) printf 'ORA-65096: Nombre de usuario común o rol no válido.\nCausa: estás intentando hacer CREATE USER en la CDB raíz en lugar de en la PDB.\nSolución: ejecuta antes ALTER SESSION SET CONTAINER = FREEPDB1; (o XEPDB1 / ORCLPDB1), o usa "%s crear-usuario".\n' "$APP_CMD" ;;
    *) printf 'ORA-%s no está en el diccionario local rápido.\nConsulta: https://docs.oracle.com/en/error-help/db/ora-%s/\n' "$code" "$code" ;;
  esac
}

cmd_templates() {
  local kind="${1:-}" out="${2:-}"
  if [[ -z $kind ]]; then
    cat <<EOF
${C_BOLD}Plantillas SQL listas para usar (sin Docker ni instalación)${C_RESET}

Uso: $APP_CMD plantillas <tipo> [fichero_destino.sql]

  scott              Esquema clásico EMP, DEPT y SALGRADE (14 empleados)
  tienda             Esquema de tienda en español (CLIENTES, PRODUCTOS, PEDIDOS)
  plsql              Plantilla de bloque PL/SQL, procedimiento, función y trigger
  seguridad-usuario  Script endurecido para crear perfil, tablespace y usuario seguro
EOF
    return 0
  fi
  local content=""
  case ${kind,,} in
    scott)
      content="-- Esquema clasico SCOTT para Oracle Database
CREATE TABLE dept (
  deptno NUMBER(2) PRIMARY KEY,
  dname  VARCHAR2(14) NOT NULL,
  loc    VARCHAR2(13)
);

CREATE TABLE emp (
  empno    NUMBER(4) PRIMARY KEY,
  ename    VARCHAR2(10) NOT NULL,
  job      VARCHAR2(9),
  mgr      NUMBER(4),
  hiredate DATE,
  sal      NUMBER(7,2),
  comm     NUMBER(7,2),
  deptno   NUMBER(2) REFERENCES dept(deptno)
);

INSERT INTO dept VALUES (10, 'ACCOUNTING', 'NEW YORK');
INSERT INTO dept VALUES (20, 'RESEARCH',   'DALLAS');
INSERT INTO dept VALUES (30, 'SALES',      'CHICAGO');
INSERT INTO dept VALUES (40, 'OPERATIONS', 'BOSTON');

INSERT INTO emp VALUES (7839, 'KING',  'PRESIDENT', NULL, DATE '1981-11-17', 5000, NULL, 10);
INSERT INTO emp VALUES (7698, 'BLAKE', 'MANAGER',   7839, DATE '1981-05-01', 2850, NULL, 30);
INSERT INTO emp VALUES (7782, 'CLARK', 'MANAGER',   7839, DATE '1981-06-09', 2450, NULL, 10);
INSERT INTO emp VALUES (7566, 'JONES', 'MANAGER',   7839, DATE '1981-04-02', 2975, NULL, 20);
INSERT INTO emp VALUES (7788, 'SCOTT', 'ANALYST',   7566, DATE '1987-04-19', 3000, NULL, 20);
INSERT INTO emp VALUES (7369, 'SMITH', 'CLERK',     7788, DATE '1980-12-17',  800, NULL, 20);
INSERT INTO emp VALUES (7499, 'ALLEN', 'SALESMAN',  7698, DATE '1981-02-20', 1600,  300, 30);
COMMIT;" ;;
    tienda)
      content="-- Esquema TIENDA con integridad referencial y restricciones CHECK
CREATE TABLE clientes (
  id_cliente NUMBER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
  nombre     VARCHAR2(80) NOT NULL,
  ciudad     VARCHAR2(50) NOT NULL,
  email      VARCHAR2(120) UNIQUE,
  fecha_alta DATE DEFAULT SYSDATE NOT NULL
);

CREATE TABLE productos (
  id_producto NUMBER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
  nombre      VARCHAR2(100) NOT NULL,
  categoria   VARCHAR2(50) NOT NULL,
  precio      NUMBER(10,2) NOT NULL CHECK (precio >= 0),
  stock       NUMBER(6) DEFAULT 0 NOT NULL CHECK (stock >= 0)
);

CREATE TABLE pedidos (
  id_pedido  NUMBER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
  id_cliente NUMBER NOT NULL REFERENCES clientes(id_cliente),
  fecha      DATE DEFAULT SYSDATE NOT NULL,
  estado     VARCHAR2(15) DEFAULT 'PENDIENTE' CHECK (estado IN ('PENDIENTE','PAGADO','ENVIADO','CANCELADO'))
);

CREATE TABLE lineas_pedido (
  id_pedido   NUMBER NOT NULL REFERENCES pedidos(id_pedido),
  id_producto NUMBER NOT NULL REFERENCES productos(id_producto),
  cantidad    NUMBER(5) NOT NULL CHECK (cantidad > 0),
  precio_unit NUMBER(10,2) NOT NULL CHECK (precio_unit >= 0),
  PRIMARY KEY (id_pedido, id_producto)
);
COMMIT;" ;;
    plsql)
      content="-- Plantilla PL/SQL para Oracle Database
SET SERVEROUTPUT ON;

CREATE OR REPLACE FUNCTION calcular_iva(p_base NUMBER, p_tipo NUMBER DEFAULT 21)
RETURN NUMBER IS
BEGIN
  IF p_base IS NULL OR p_base < 0 THEN
    RAISE_APPLICATION_ERROR(-20001, 'La base imponible no puede ser negativa ni nula.');
  END IF;
  RETURN ROUND(p_base * (1 + p_tipo / 100), 2);
END calcular_iva;
/

DECLARE
  v_total NUMBER;
BEGIN
  v_total := calcular_iva(100);
  DBMS_OUTPUT.PUT_LINE('Importe con IVA: ' || v_total);
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/" ;;
    seguridad-usuario)
      content="-- Plantilla endurecida para crear un usuario de aplicación en una PDB
-- Ejecutar conectado como SYSDBA dentro de la PDB (ALTER SESSION SET CONTAINER = FREEPDB1;)
-- Sustituye &CLAVE_SEGURA al ejecutar en SQL*Plus/SQLcl (no guardes la contraseña en el fichero).

CREATE PROFILE perfil_app_seguro LIMIT
  FAILED_LOGIN_ATTEMPTS 5
  PASSWORD_LOCK_TIME    1/24
  PASSWORD_LIFE_TIME    90
  PASSWORD_GRACE_TIME   7
  PASSWORD_REUSE_TIME   365
  PASSWORD_REUSE_MAX    5
  IDLE_TIME             60;

CREATE TABLESPACE ts_app_datos
  DATAFILE SIZE 100M AUTOEXTEND ON NEXT 50M MAXSIZE 2G;

CREATE USER app_proyecto IDENTIFIED BY \"&CLAVE_SEGURA\"
  DEFAULT TABLESPACE ts_app_datos
  QUOTA 1G ON ts_app_datos
  PROFILE perfil_app_seguro;

-- Principio de minimo privilegio (nunca GRANT DBA a usuarios de aplicación)
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE, CREATE PROCEDURE TO app_proyecto;" ;;
    *) die "Plantilla desconocida: $kind. Usa: scott, tienda, plsql o seguridad-usuario." ;;
  esac

  if [[ -n $out ]]; then
    printf '%s\n' "$content" >"$out"
    ok "Plantilla '$kind' guardada en $out"
  else
    printf '%s\n' "$content"
  fi
}

cmd_gen_password() {
  local len="${1:-16}"
  [[ $len =~ ^[0-9]+$ ]] || die "Longitud no válida: $len"
  local pwd
  pwd=$(generate_strong_password "$len")
  printf '%s\n' "$pwd"
}

cmd_conn_builder() {
  ui_init
  local host port svc usr
  host=$(ui_input "Generador de cadenas de conexión" "Host o IP del servidor Oracle:" "localhost") || exit 0
  port=$(ui_input "Puerto" "Puerto del listener:" "1521") || exit 0
  svc=$(ui_input "Servicio" "Nombre del servicio (FREEPDB1, XEPDB1, ORCLPDB1, XE):" "FREEPDB1") || exit 0
  usr=$(ui_input "Usuario" "Nombre de usuario:" "ALUMNO") || exit 0
  cat <<EOF

${C_BOLD}Cadenas de conexión para ${usr^^}@$host:$port/$svc${C_RESET}
  Easy Connect (SQL*Plus / SQLcl) : ${usr^^}@//$host:$port/$svc
  JDBC Thin (Java / DBeaver)      : jdbc:oracle:thin:@//$host:$port/$svc
  Python (python-oracledb thin)   : oracledb.connect(user="${usr^^}", password="<clave>", dsn="$host:$port/$svc")
  Node.js (node-oracledb)         : { user: "${usr^^}", password: "<clave>", connectString: "$host:$port/$svc" }
  C# (.NET ODP.NET)               : User Id=${usr^^};Password=<clave>;Data Source=$host:$port/$svc;
  tnsnames.ora                    : MI_ORACLE = (DESCRIPTION=(ADDRESS=(PROTOCOL=TCP)(HOST=$host)(PORT=$port))(CONNECT_DATA=(SERVICE_NAME=$svc)))
EOF
  if [[ $host != localhost && $host != 127.0.0.1 ]]; then
    warn "Aviso: estas cadenas usan TCP sin cifrar hacia $host:$port. En redes no confiables usa TCPS/Wallet o un túnel SSH."
  fi
}

# =============================================================================
#  Versiones, diagnostico y desinstalacion
# =============================================================================
cmd_versions() {
  local entry v row ver key img desc size
  printf '%s\n\n' "${C_BOLD}Versiones de Oracle Database compatibles con $APP_CMD${C_RESET}"
  for entry in "${VERSION_LIST[@]}"; do
    v="${entry%%|*}"
    [[ $v == otra ]] && continue
    printf '%s\n' "${C_BOLD}${entry#*|}${C_RESET}   (--oracle $v)"
    for row in "${IMAGE_CATALOG[@]}"; do
      IFS='|' read -r ver key img desc size <<<"$row"
      [[ $ver == "$v" ]] || continue
      printf '   %-62s %-44s ~%s\n' "$img" "$desc" "$size"
    done
  done
  printf '\n%s\n' "Y en «Otra versión» del asistente, cualquier etiqueta de:"
  for entry in "${REPO_LIST[@]}"; do
    IFS='|' read -r key img desc <<<"$entry"
    [[ $key == manual ]] || printf '   %s\n' "$img"
  done
  printf '\n%s\n' "Sin Docker (0 GB de imagen, <15 MB RAM): '$APP_CMD laboratorio' o '$APP_CMD nube'"
}

cmd_check() {
  local m
  printf '%s\n' "${C_BOLD}Sistema${C_RESET}"
  preflight_collect
  for m in "${PF_OK[@]}"; do ok "$m"; done
  for m in "${PF_WARN[@]}"; do warn "$m"; done
  for m in "${PF_ERR[@]}"; do err "$m"; done
  printf '\n%s\n' "${C_BOLD}Docker${C_RESET}"
  if (( DD_INSTALLED )); then ok "Docker Desktop instalado ($(pkg_version docker-desktop))"; else info "Docker Desktop no instalado"; fi
  if (( ENGINE_INSTALLED )); then ok "Docker Engine instalado"; else info "Docker Engine no instalado"; fi
  if [[ -e /dev/kvm ]]; then
    if [[ -r /dev/kvm && -w /dev/kvm ]]; then ok "Acceso a /dev/kvm"; else warn "Sin acceso a /dev/kvm: añade tu usuario al grupo kvm y cierra sesión."; fi
  else
    info "No existe /dev/kvm"
  fi
  if docker_desktop_ready; then ok "Docker Desktop en marcha"; elif (( DD_INSTALLED )); then info "Docker Desktop detenido"; fi
  if command -v docker >/dev/null 2>&1 && docker --context default info >/dev/null 2>&1; then ok "Docker Engine en marcha"; fi
  printf '\n%s\n' "${C_BOLD}Red${C_RESET}"
  if oracle_storage_ok; then
    ok "Registro oficial de Oracle: accesible"
  else
    warn "Almacenamiento de Oracle Cloud bloqueado o inaccesible: usa imágenes de Docker Hub (gvenzl)."
  fi
  if dockerhub_ok; then ok "Docker Hub: accesible"; else warn "Docker Hub no accesible"; fi
  printf '\n%s\n' "${C_BOLD}Modo sin Docker (bajo consumo)${C_RESET}"
  if command -v python3 >/dev/null 2>&1 && find_oracle_lab >/dev/null 2>&1; then
    ok "Laboratorio SQL local listo ('$APP_CMD laboratorio' y '$APP_CMD ejercicios')"
  else
    info "Laboratorio SQL local requiere python3 y lib/oracle_lab.py"
  fi
  printf '\n%s\n' "${C_BOLD}Instancias registradas${C_RESET}"
  if load_config && [[ -n $CONTAINER_NAME ]]; then
    [[ -n $ENGINE ]] || ENGINE="desktop"
    set_docker_cmd nosudo
    ok "Activa: $CONTAINER_NAME ($DB_LABEL) · $BIND_ADDR:$HOST_PORT · $IMAGE"
    if docker_ready; then
      local state
      state=$(container_state)
      if [[ -n $state ]]; then ok "Contenedor $CONTAINER_NAME: $state"; else warn "El contenedor $CONTAINER_NAME no existe"; fi
    fi
  else
    info "No hay instancias Docker registradas (usa '$APP_CMD instalar' o '$APP_CMD laboratorio')"
  fi
}

cmd_uninstall() {
  init_log desinstalacion
  ui_init
  load_config || warn "No se encontró configuración guardada: se usan los valores por defecto."
  [[ -n $CONTAINER_NAME ]] || CONTAINER_NAME="oracle-26ai"
  [[ -n $VOLUME_NAME ]] || VOLUME_NAME="${CONTAINER_NAME}-datos"
  if [[ -z $ENGINE ]]; then
    if pkg_installed docker-desktop; then ENGINE="desktop"; else ENGINE="engine"; fi
  fi
  set_docker_cmd
  local items=() choice confirm
  items+=(contenedor "Contenedor '$CONTAINER_NAME' y su registro en $APP_CMD" ON)
  if (( ! DATA_IS_BIND )); then
    items+=(datos "Datos: volumen '$VOLUME_NAME' (borra definitivamente tus tablas)" OFF)
  fi
  [[ -n $IMAGE ]] && items+=(imagen "Imagen $IMAGE" OFF)
  if [[ -e $DATA_DIR/sqlcl || -e $DATA_DIR/sqldeveloper ]]; then
    items+=(extras "SQLcl y SQL Developer instalados por esta herramienta" OFF)
  fi
  if [[ $ENGINE == desktop ]] && pkg_installed docker-desktop; then
    items+=(docker "Docker Desktop entero (con TODOS sus contenedores e imágenes)" OFF)
  fi
  items+=(comando "Desinstalar completamente '$APP_CMD', acceso del menú, todas las configs y registros" OFF)
  choice=$(ui_checklist "Desinstalar ($CONTAINER_NAME)" "Marca lo que quieres eliminar:" "${items[@]}") || exit 0
  if [[ -z $choice ]]; then
    info "No se marcó nada."
    return 0
  fi
  has() { [[ " $choice " == *" $1 "* ]]; }
  if has datos || has docker; then
    confirm=$(ui_input "Confirmar borrado de datos" "Vas a borrar DEFINITIVAMENTE datos de la base de datos. No se puede deshacer.
Escribe BORRAR para confirmar:" "") || exit 1
    [[ $confirm == BORRAR ]] || die "Confirmación incorrecta: no se borró nada."
  fi
  if has contenedor || has datos || has imagen; then
    if ensure_docker_running; then
      if [[ -n $(container_state) ]]; then
        run "Eliminando el contenedor '$CONTAINER_NAME'" "${DOCKER[@]}" rm -f "$CONTAINER_NAME" || true
      fi
      if has datos; then
        run "Eliminando el volumen de datos '$VOLUME_NAME'" "${DOCKER[@]}" volume rm -f "$VOLUME_NAME" || true
      fi
      if has imagen; then
        run "Eliminando la imagen $IMAGE" "${DOCKER[@]}" image rm "$IMAGE" || true
      fi
    fi
    if has contenedor && ! has comando; then
      rm -f -- "$(instance_file_for "$CONTAINER_NAME")" "$CONFIG_DIR/conexion-${CONTAINER_NAME}.txt"
      local next_inst
      next_inst=$(list_instance_names | head -n 1) || next_inst=""
      if [[ -n $next_inst ]]; then
        set_active_instance "$next_inst"
        info "Instancia activa cambiada a '$next_inst'."
      else
        rm -f -- "$ACTIVE_FILE" "$LEGACY_CONFIG_FILE"
      fi
    fi
  fi
  if has extras; then
    run "Eliminando SQLcl y SQL Developer" rm -rf -- "$DATA_DIR/sqlcl" "$DATA_DIR/sqldeveloper" \
      "$BIN_DIR/sql" "$BIN_DIR/sqldeveloper" "$APPS_DIR/$APP_CMD-sqldeveloper.desktop" || true
  fi
  if has docker; then
    ensure_sudo
    run "Cerrando Docker Desktop" systemctl --user stop docker-desktop || true
    run "Desactivando inicio automático" systemctl --user disable docker-desktop || true
    run "Desinstalando Docker Desktop" "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get purge -y docker-desktop || true
    run "Borrando VM de Docker Desktop" rm -rf -- "$HOME/.docker/desktop" || true
    run "Borrando /usr/local/bin/com.docker.cli" "${SUDO[@]}" rm -f /usr/local/bin/com.docker.cli || true
    if [[ -f $HOME/.docker/config.json ]] && command -v python3 >/dev/null 2>&1; then
      run "Limpiando ~/.docker/config.json" python3 - "$HOME/.docker/config.json" <<'PY' || true
import json, sys
path = sys.argv[1]
try:
    with open(path) as f:
        cfg = json.load(f)
except Exception:
    sys.exit(0)
changed = False
if cfg.get("credsStore") == "desktop":
    cfg.pop("credsStore"); changed = True
if cfg.get("currentContext") == "desktop-linux":
    cfg.pop("currentContext"); changed = True
if changed:
    with open(path, "w") as f:
        json.dump(cfg, f, indent=2)
PY
    fi
  fi
  if has comando; then
    local log_copy=""
    if [[ -n $LOG_FILE && -f $LOG_FILE ]]; then
      log_copy=$(mktemp "${TMPDIR:-/tmp}/$APP_CMD-desinstalacion.XXXXXX.log")
      chmod 600 "$log_copy"
      cp -- "$LOG_FILE" "$log_copy" 2>/dev/null || true
    fi
    LOG_FILE=""
    run "Eliminando '$APP_CMD', acceso del menú, configuración y registros" \
      rm -rf -- "$BIN_DIR/$APP_CMD" "$APPS_DIR/$APP_CMD.desktop" "$DATA_DIR/$APP_CMD.svg" \
      "$DATA_DIR/oracle_lab.py" "$CONFIG_DIR" "$STATE_DIR" || true
    [[ -n $log_copy && -f $log_copy ]] && info "Copia del registro (modo 600): $log_copy"
  fi
  ok "Desinstalación terminada."
  ui_done "Desinstalación terminada."
}

cmd_help() {
  cat <<EOF
${C_BOLD}$APP_NAME · v$APP_VERSION${C_RESET}

Uso: $APP_CMD [opciones] [comando] [args]   (sin comando abre el panel o menú)

${C_BOLD}Instalación y multi-instancia (Docker)${C_RESET}
  instalar                  Asistente (sencillo, avanzado/profesional o bajo consumo)
  listar                    Lista todas las instancias gestionadas y contenedores Oracle
  usar [nombre]             Cambia la instancia activa por defecto
  versiones                 Catálogo de versiones e imágenes disponibles
  comprobar                 Diagnóstico de requisitos, Docker, red y modo sin Docker
  desinstalar               Elimina contenedor, volumen, imagen, extras o herramienta

${C_BOLD}Uso diario y administración DBA${C_RESET}
  estado                    Estado, consumo RAM/CPU, sesiones activas y badge de seguridad
  iniciar / parar / reiniciar   Control de Docker y Oracle (parar --todo cierra Desktop)
  sql [usuario]             SQL*Plus interactivo en la base de trabajo
  sysdba                    SQL*Plus como SYSDBA
  sqlcl [usuario]           SQLcl local (si está instalado)
  ejecutar <fichero.sql>    Ejecuta un script .sql de forma segura (sin exponer claves)
  info                      Datos de conexión, JDBC, Python, tnsnames.ora y túnel SSH
  password                  Cambiar o desbloquear contraseñas
  crear-usuario             Crear usuario (rol desarrollador/lectura/dba, perfil y cuota)
  usuarios [accion]         listar | bloquear <u> | desbloquear <u> | borrar <u>
  tablespaces [accion]      listar (% de uso) | crear <nombre> [mb]
  pdb [accion]              listar | crear | clonar | abrir | cerrar | borrar
  backup [logico|volumen]   Copia Data Pump o de volumen en frío + SHA-256 (--cifrar AES-256)
  restaurar <archivo>       Verifica SHA-256, descifra si .enc y restaura .dmp o .tar.gz
  compose [archivo]         Exporta docker-compose.yml endurecido (sin contraseñas)
  seguridad                 Auditoría de seguridad (red, fugas, contenedor, Oracle y permisos)
  logs                      Registro del contenedor en vivo

${C_BOLD}Sin instalar Docker / equipos con pocos recursos (<15 MB RAM)${C_RESET}
  laboratorio               Consola SQL Oracle local (SCOTT, HR y TIENDA; 0 Docker)
  ejercicios                20 ejercicios progresivos de SQL Oracle autocorregidos
  validar-sql <archivo.sql> Analizador estático de sintaxis y seguridad (--estricto)
  remoto [accion]           listar | agregar | probar | conectar | borrar (incluye Wallet OCI)
  tunel [u@host] [lp] [rp]  Abre un túnel SSH cifrado hacia un servidor Oracle remoto
  nube                      Guía para trabajar con 0 RAM/disco (Live SQL, OCI Free, túnel)
  chuleta [tema]            Referencia rápida offline (basico|funciones|joins|ddl|dml|plsql|dba|errores)
  error <codigo>            Explica un código ORA-* concreto (p.ej. $APP_CMD error 12514)
  plantillas [tipo] [ruta]  Genera scripts .sql listos (scott|tienda|plsql|seguridad-usuario)
  generar-password [len]    Genera una contraseña fuerte válida para Oracle
  generador-conexion        Genera cadenas Easy Connect, JDBC, Python, Node y tnsnames.ora

${C_BOLD}Opciones globales${C_RESET}
  -i, --instancia NOMBRE    Aplica el comando a una instancia concreta
  --modo MODO               sencillo | avanzado | bajo-consumo
  --oracle VERSION          26ai, 23ai, 21c, 18c, 11g, 19c o 21c-ee
  --imagen REF              Imagen Docker exacta (instalación desatendida/avanzada)
  --nombre NOMBRE           Nombre del contenedor
  --puerto PUERTO           Puerto del host (1024-65535)
  --bind IP                 Dirección de escucha (127.0.0.1, IP concreta o 0.0.0.0)
  --memoria TAM             Límite de RAM (p.ej. 4g, 2048m)
  --cpus NUM                Límite de CPUs (p.ej. 2)
  --shm TAM                 Tamaño de /dev/shm (p.ej. 1g, 2g)
  --usuario NOMBRE          Usuario de trabajo
  --rol ROL                 desarrollador | lectura | dba
  --perfil PERFIL           practicas | seguro
  --cuota CUOTA             UNLIMITED | 500M | 1G | 2G
  --charset COD             Juego de caracteres (p.ej. AL32UTF8)
  --tz ZONA                 Zona horaria (p.ej. Europe/Madrid)
  --init-dir CARPETA        Carpeta de scripts de inicialización (:ro)
  --motor desktop|engine    Motor Docker
  --cifrar                  Cifrar copia de seguridad con AES-256-CBC PBKDF2
  --todo                    Con 'parar', cierra también Docker Desktop
  --gui / --tui / --texto   Modo de interfaz
  --simular                 Muestra lo que haría sin realizar cambios
  -y, --si                  Acepta confirmaciones por defecto
  -h, --ayuda / -V, --version
EOF
}

# =============================================================================
#  Panel grafico (Zenity) y menu de terminal (TUI/texto)
# =============================================================================
gui_status_line() {
  local state sec_flag=""
  if [[ $INSTALL_STAGE != completo ]]; then
    printf 'Oracle Database todavía no está instalado en este equipo (puedes usar el laboratorio SQL sin Docker).'
    return 0
  fi
  [[ $BIND_ADDR != 127.0.0.1 ]] && sec_flag=" · AVISO: expuesto en $BIND_ADDR"
  if ! docker_ready; then
    printf '%s (%s) · Docker detenido%s' "$DB_LABEL" "$CONTAINER_NAME" "$sec_flag"
    return 0
  fi
  state=$(container_state)
  case $state in
    running)
      if db_sql_ready; then
        printf '[ACTIVA] %s (%s) · %s:%s · %s%s' "$DB_LABEL" "$CONTAINER_NAME" "$BIND_ADDR" "$HOST_PORT" "$DB_SERVICE" "$sec_flag"
      else
        printf '[ARRANCANDO] %s (%s)...' "$DB_LABEL" "$CONTAINER_NAME"
      fi ;;
    "") printf '[FALTA CONTENEDOR] %s: usa Instalar o reparar.' "$CONTAINER_NAME" ;;
    *) printf '[DETENIDA] %s (%s)%s' "$DB_LABEL" "$CONTAINER_NAME" "$sec_flag" ;;
  esac
}

gui_dba_submenu() {
  local sub
  sub=$(zen --list --title="Administración DBA · $CONTAINER_NAME" --text="Herramientas de administración para $DB_SERVICE:" \
    --width=600 --height=480 --column="id" --column="Acción" --hide-column=1 --print-column=1 --hide-header \
    --ok-label="Abrir" --cancel-label="Volver" \
    password "Cambiar o desbloquear contraseñas" \
    crear-usuario "Crear nuevo usuario (rol, perfil y cuota)" \
    usuarios "Ver usuarios del sistema (y bloquear/desbloquear)" \
    tablespaces "Ver espacio de tablespaces (% de uso)" \
    pdb "Ver Pluggable Databases (PDBs)" \
    ejecutar "Ejecutar un script .sql en $DB_SERVICE" \
    backup "Hacer copia de seguridad (Data Pump o volumen)" \
    restaurar "Restaurar copia de seguridad (.dmp / .tar.gz / .enc)" \
    compose "Exportar docker-compose.yml") || return 0
  [[ -n $sub ]] && gui_action "$sub" || true
}

gui_nodocker_submenu() {
  local sub
  sub=$(zen --list --title="Modo ligero / Aprendizaje (sin Docker)" --text="Herramientas que funcionan con <15 MB de RAM y sin instalar Docker:" \
    --width=640 --height=460 --column="id" --column="Acción" --hide-column=1 --print-column=1 --hide-header \
    --ok-label="Abrir" --cancel-label="Volver" \
    laboratorio "Laboratorio SQL Oracle local (SCOTT, HR, TIENDA)" \
    ejercicios "20 ejercicios autocorregidos de SQL Oracle" \
    validar-sql "Validar sintaxis y seguridad de un fichero .sql" \
    remoto-listar "Ver conexiones remotas / Oracle Cloud Wallet" \
    remoto-agregar "Añadir servidor remoto o Wallet de Oracle Cloud" \
    chuleta "Chuleta rápida de SQL, PL/SQL y DBA" \
    nube "Opciones sin instalar nada (Live SQL, Cloud Free, túnel SSH)" \
    generar-password "Generar contraseña fuerte para Oracle") || return 0
  case $sub in
    remoto-listar) gui_action remoto-listar ;;
    remoto-agregar) (cmd_remote agregar) || true ;;
    *) [[ -n $sub ]] && gui_action "$sub" || true ;;
  esac
}

gui_panel() {
  local choice status
  export GUI_IN_PANEL=1
  while true; do
    INSTALL_STAGE=""
    load_config || true
    [[ -n $ENGINE ]] || ENGINE="desktop"
    set_docker_cmd nosudo
    status=$(gui_status_line 2>/dev/null) || status=""
    if [[ $INSTALL_STAGE == completo ]]; then
      choice=$(zen --list --title="Oracle Database (Docker)" --text="$status" --width=640 --height=640 \
        --column="id" --column="Acción" --hide-column=1 --print-column=1 --hide-header \
        --ok-label="Abrir" --cancel-label="Salir" \
        iniciar "Arrancar Oracle" \
        parar "Detener Oracle" \
        reiniciar "Reiniciar Oracle" \
        sql "Abrir SQL*Plus con tu usuario" \
        sysdba "Abrir SQL*Plus como SYSDBA" \
        info "Datos de conexión (JDBC, Python, tnsnames, túnel SSH)" \
        estado "Estado detallado, consumo y sesiones" \
        seguridad "Auditoría de seguridad" \
        dba "Administración DBA (usuarios, PDBs, tablespaces, backups...)" \
        usar "Cambiar instancia activa / ver todas" \
        nodocker "Modo ligero y aprendizaje (laboratorio sin Docker, remotos, chuleta)" \
        logs "Registro de Oracle en vivo" \
        comprobar "Diagnóstico del sistema y red" \
        instalar "Instalar otra versión, reinstalar o reparar" \
        desinstalar "Desinstalar") || return 0
    else
      choice=$(zen --list --title="$APP_NAME" --text="$status" --width=640 --height=440 \
        --column="id" --column="Acción" --hide-column=1 --print-column=1 --hide-header \
        --ok-label="Abrir" --cancel-label="Salir" \
        instalar "Instalar Oracle Database en Docker (sencillo, pro o bajo consumo)" \
        laboratorio "Practicar SQL ahora sin Docker (<15 MB RAM · SCOTT/HR/TIENDA)" \
        ejercicios "20 ejercicios autocorregidos de SQL Oracle (sin Docker)" \
        nodocker "Más herramientas sin Docker (remotos OCI, validador SQL, chuleta, nube)" \
        versiones "Ver versiones disponibles" \
        comprobar "Comprobar requisitos del sistema y red") || return 0
    fi
    case $choice in
      dba) gui_dba_submenu ;;
      nodocker) gui_nodocker_submenu ;;
      "") ;;
      *) gui_action "$choice" || true ;;
    esac
  done
}

gui_action() {
  local out rc=0 title
  case $1 in
    estado|info|comprobar|versiones|seguridad|usuarios|tablespaces|pdb|nube|chuleta|listar|remoto-listar)
      case $1 in
        estado) title="Estado de Oracle" ;;
        info) title="Datos de conexión" ;;
        versiones) title="Versiones disponibles" ;;
        seguridad) title="Auditoría de seguridad" ;;
        usuarios) title="Usuarios de la base de datos" ;;
        tablespaces) title="Tablespaces" ;;
        pdb) title="Pluggable Databases" ;;
        nube) title="Trabajar con Oracle sin instalar Docker" ;;
        chuleta) title="Chuleta SQL / PL/SQL / DBA" ;;
        listar) title="Instancias de Oracle" ;;
        remoto-listar) title="Conexiones remotas" ;;
        *) title="Diagnóstico del sistema" ;;
      esac
      gui_progress_open "Consultando..." pulsate
      if [[ $1 == remoto-listar ]]; then
        out=$( (GUI_QUIET_ERRORS=1 cmd_remote listar) 2>&1 ) || rc=$?
      else
        out=$( (GUI_QUIET_ERRORS=1 dispatch "$1") 2>&1 ) || rc=$?
      fi
      gui_progress_close
      gui_show_text "$title" "$(strip_ansi <<<"$out")" ;;
    generar-password)
      local gp
      gp=$(generate_strong_password 16)
      ui_msg "Contraseña fuerte generada" "Contraseña válida para Oracle (no se guarda en ningún sitio):

   $gp" ;;
    iniciar|parar|reiniciar)
      if [[ $1 == parar && $ENGINE == desktop ]]; then
        STOP_ALL=0
        if ui_yesno "Detener Oracle" "¿Cerrar también Docker Desktop para liberar memoria?" no; then STOP_ALL=1; fi
        export STOP_ASKED=1
      fi
      case $1 in
        iniciar)   gui_progress_open "Arrancando Oracle (y Docker si hace falta)..." pulsate ;;
        reiniciar) gui_progress_open "Reiniciando Oracle de forma ordenada..." pulsate ;;
        parar)     gui_progress_open "Deteniendo Oracle de forma ordenada..." pulsate ;;
      esac
      out=$( (GUI_QUIET_ERRORS=1 dispatch "$1") 2>&1 ) || rc=$?
      gui_progress_close
      if (( rc != 0 )); then
        gui_show_text "No se pudo completar" "$(strip_ansi <<<"$out")"
      elif [[ $1 == parar ]]; then
        ui_msg "Oracle detenido" "Oracle se ha detenido correctamente."
      else
        ui_msg "Oracle en marcha" "$(connection_text)"
      fi ;;
    sql) open_in_terminal "SQL*Plus · $CONTAINER_NAME" sql ;;
    sysdba) open_in_terminal "SQL*Plus SYSDBA · $CONTAINER_NAME" sysdba ;;
    logs) open_in_terminal "Logs · $CONTAINER_NAME" logs ;;
    laboratorio) open_in_terminal "Laboratorio SQL Oracle (sin Docker)" laboratorio ;;
    ejercicios) open_in_terminal "Ejercicios SQL Oracle (sin Docker)" ejercicios ;;
    validar-sql)
      out=$( (GUI_QUIET_ERRORS=1 cmd_lint_sql) 2>&1 ) || rc=$?
      [[ -n $out ]] && gui_show_text "Validación de script SQL" "$(strip_ansi <<<"$out")" ;;
    compose)
      out=$( (GUI_QUIET_ERRORS=1 cmd_compose) 2>&1 ) || rc=$?
      gui_show_text "Exportación Docker Compose" "$(strip_ansi <<<"$out")" ;;
    *) (dispatch "$1") || true ;;
  esac
  return 0
}

cmd_menu() {
  ui_init
  if [[ $UI_MODE == gui ]]; then
    gui_panel
    return 0
  fi
  local choice installed=0
  if load_config && [[ $INSTALL_STAGE == completo ]]; then installed=1; fi
  if (( installed )); then
    choice=$(ui_menu "$APP_NAME" "$DB_LABEL · instancia $CONTAINER_NAME · $BIND_ADDR:$HOST_PORT · $DB_SERVICE

¿Qué quieres hacer?" estado \
      estado "Estado, consumo y sesiones" \
      iniciar "Arrancar Oracle" \
      parar "Detener Oracle" \
      reiniciar "Reiniciar Oracle" \
      sql "Abrir SQL*Plus" \
      info "Datos de conexión" \
      seguridad "Auditoría de seguridad" \
      backup "Copia de seguridad (Data Pump o volumen)" \
      listar "Ver todas las instancias / cambiar activa" \
      laboratorio "Laboratorio SQL sin Docker (<15 MB RAM)" \
      password "Cambiar o desbloquear contraseñas" \
      crear-usuario "Crear otro usuario" \
      comprobar "Diagnóstico del sistema" \
      instalar "Instalar otra versión / reparar" \
      desinstalar "Desinstalar" \
      salir "Salir") || exit 0
  else
    choice=$(ui_menu "$APP_NAME" "Instala Oracle en Docker o practica al instante sin instalar nada.

¿Qué quieres hacer?" instalar \
      instalar "Instalar Oracle Database en Docker (sencillo, pro o bajo consumo)" \
      laboratorio "Laboratorio SQL local sin Docker (<15 MB RAM · 20 ejercicios)" \
      nube "Opciones para equipos con pocos recursos (Live SQL, Cloud, túnel)" \
      remoto "Gestionar conexiones remotas / Wallet Oracle Cloud" \
      chuleta "Chuleta offline de SQL, PL/SQL y DBA" \
      versiones "Ver versiones disponibles" \
      comprobar "Comprobar requisitos y red" \
      ayuda "Ver todos los comandos" \
      salir "Salir") || exit 0
  fi
  [[ $choice == salir ]] && exit 0
  [[ -t 1 && $UI_MODE == tui ]] && clear
  dispatch "$choice"
}

# =============================================================================
#  Despachador y entrada principal
# =============================================================================
dispatch() {
  local cmd="${1:-}"
  (( $# )) && shift
  case $cmd in
    instalar|install) cmd_install ;;
    estado|status) cmd_status ;;
    iniciar|arrancar|start) cmd_start ;;
    parar|detener|stop) cmd_stop ;;
    reiniciar|restart) cmd_restart ;;
    listar|ls|instancias) cmd_list ;;
    usar|use|seleccionar) cmd_use "$@" ;;
    sql|sqlplus|conectar) cmd_sql "$@" ;;
    sysdba) cmd_sysdba ;;
    sqlcl) cmd_sqlcl "$@" ;;
    ejecutar|run-sql) cmd_exec_sql "$@" ;;
    logs|log) cmd_logs ;;
    info|conexion) cmd_info ;;
    password|contrasena|contraseña) cmd_password ;;
    crear-usuario|usuario) cmd_create_user ;;
    usuarios|users) cmd_users "$@" ;;
    tablespaces|ts) cmd_tablespaces "$@" ;;
    pdb|pdbs) cmd_pdb "$@" ;;
    backup|copia) cmd_backup "$@" ;;
    restaurar|restore) cmd_restore "$@" ;;
    compose|exportar-compose) cmd_compose "$@" ;;
    seguridad|audit|auditoria) cmd_security ;;
    laboratorio|lab|sandbox) cmd_lab "$@" ;;
    ejercicios|practica) cmd_exercises "$@" ;;
    validar-sql|lint-sql|lint) cmd_lint_sql "$@" ;;
    remoto|remote) cmd_remote "$@" ;;
    tunel|tunnel) cmd_tunnel "$@" ;;
    nube|cloud|sin-instalar) cmd_cloud ;;
    chuleta|cheatsheet|referencia) cmd_cheatsheet "$@" ;;
    error|ora) cmd_ora_error "$@" ;;
    plantillas|templates|esquemas) cmd_templates "$@" ;;
    generar-password|gen-pass) cmd_gen_password "$@" ;;
    generador-conexion|dsn) cmd_conn_builder ;;
    versiones|versions) cmd_versions ;;
    comprobar|check|diagnostico) cmd_check ;;
    desinstalar|uninstall) cmd_uninstall ;;
    ayuda|help) cmd_help ;;
    *) err "Comando desconocido: $cmd"; cmd_help; exit 1 ;;
  esac
}

main() {
  setup_output
  local cmd="" args=()
  while (( $# )); do
    case $1 in
      --simular|--dry-run) DRY_RUN=1 ;;
      --gui|--grafico) UI_MODE="gui" ;;
      --tui|--terminal) UI_MODE="tui" ;;
      --sin-tui|--no-tui|--texto) UI_MODE="texto" ;;
      --todo|--all) STOP_ALL=1 ;;
      --cifrar|--encrypt) ENCRYPT_BACKUP=1 ;;
      -y|--si|--yes) AUTO_YES=1 ;;
      -i|--instancia) [[ $# -ge 2 ]] || die "Falta el nombre tras $1."; TARGET_INSTANCE="$2"; shift ;;
      --instancia=*) TARGET_INSTANCE="${1#*=}" ;;
      --modo) [[ $# -ge 2 ]] || die "Falta el modo tras --modo (sencillo|avanzado|bajo-consumo)."; INSTALL_MODE="$2"; shift ;;
      --modo=*) INSTALL_MODE="${1#*=}" ;;
      --oracle=*) ORACLE_PREF="${1#*=}" ;;
      --oracle) [[ $# -ge 2 ]] || die "Falta la versión tras --oracle."; ORACLE_PREF="$2"; shift ;;
      --imagen=*) CLI_IMAGE="${1#*=}" ;;
      --imagen) [[ $# -ge 2 ]] || die "Falta la imagen tras --imagen."; CLI_IMAGE="$2"; shift ;;
      --nombre=*) CLI_NAME="${1#*=}" ;;
      --nombre) [[ $# -ge 2 ]] || die "Falta el nombre tras --nombre."; CLI_NAME="$2"; shift ;;
      --puerto=*) CLI_PORT="${1#*=}" ;;
      --puerto) [[ $# -ge 2 ]] || die "Falta el puerto tras --puerto."; CLI_PORT="$2"; shift ;;
      --bind=*) CLI_BIND="${1#*=}" ;;
      --bind) [[ $# -ge 2 ]] || die "Falta la IP tras --bind."; CLI_BIND="$2"; shift ;;
      --memoria=*) CLI_MEM="${1#*=}" ;;
      --memoria) [[ $# -ge 2 ]] || die "Falta el tamaño tras --memoria."; CLI_MEM="$2"; shift ;;
      --cpus=*) CLI_CPUS="${1#*=}" ;;
      --cpus) [[ $# -ge 2 ]] || die "Falta el número tras --cpus."; CLI_CPUS="$2"; shift ;;
      --shm=*) CLI_SHM="${1#*=}" ;;
      --shm) [[ $# -ge 2 ]] || die "Falta el tamaño tras --shm."; CLI_SHM="$2"; shift ;;
      --charset=*) CLI_CHARSET="${1#*=}" ;;
      --charset) [[ $# -ge 2 ]] || die "Falta el charset tras --charset."; CLI_CHARSET="$2"; shift ;;
      --tz=*) CLI_TZ="${1#*=}" ;;
      --tz) [[ $# -ge 2 ]] || die "Falta la zona horaria tras --tz."; CLI_TZ="$2"; shift ;;
      --usuario=*) CLI_USER="${1#*=}" ;;
      --usuario) [[ $# -ge 2 ]] || die "Falta el usuario tras --usuario."; CLI_USER="$2"; shift ;;
      --rol=*) CLI_ROLE="${1#*=}" ;;
      --rol) [[ $# -ge 2 ]] || die "Falta el rol tras --rol (desarrollador|lectura|dba)."; CLI_ROLE="$2"; shift ;;
      --perfil=*) CLI_PROFILE="${1#*=}" ;;
      --perfil) [[ $# -ge 2 ]] || die "Falta el perfil tras --perfil (practicas|seguro)."; CLI_PROFILE="$2"; shift ;;
      --cuota=*) CLI_QUOTA="${1#*=}" ;;
      --cuota) [[ $# -ge 2 ]] || die "Falta la cuota tras --cuota."; CLI_QUOTA="$2"; shift ;;
      --init-dir=*) CLI_INIT_DIR="${1#*=}" ;;
      --init-dir) [[ $# -ge 2 ]] || die "Falta la carpeta tras --init-dir."; CLI_INIT_DIR="$2"; shift ;;
      --motor=*) CLI_ENGINE="${1#*=}" ;;
      --motor) [[ $# -ge 2 ]] || die "Falta el motor tras --motor (desktop|engine)."; CLI_ENGINE="$2"; shift ;;
      -h|--help|--ayuda) cmd="ayuda" ;;
      -V|--version) printf '%s %s\n' "$APP_CMD" "$APP_VERSION"; exit 0 ;;
      --) shift; args+=("$@"); break ;;
      -*)
        # Permitir pasar opciones propias a subcomandos (p.ej. laboratorio --exec, validar-sql --estricto)
        if [[ -n $cmd ]]; then args+=("$1"); else die "Opción desconocida: $1 (usa '$APP_CMD ayuda')"; fi ;;
      *) if [[ -z $cmd ]]; then cmd="$1"; else args+=("$1"); fi ;;
    esac
    shift
  done
  if [[ -n $INSTALL_MODE && $INSTALL_MODE != sencillo && $INSTALL_MODE != avanzado && $INSTALL_MODE != bajo-consumo ]]; then
    die "Modo no válido en --modo. Usa: sencillo, avanzado o bajo-consumo."
  fi
  if [[ -n $ORACLE_PREF ]]; then
    ORACLE_PREF=$(normalize_version "$ORACLE_PREF") \
      || die "Versión no válida en --oracle. Usa: 26ai, 23ai, 21c, 18c, 11g, 19c o 21c-ee."
  fi
  if (( EUID == 0 )); then
    die "No ejecutes esta herramienta como root ni con sudo: usa tu usuario normal (./oracle-db.sh)."
  fi
  trap cleanup EXIT
  trap on_interrupt INT TERM
  trap 'on_error "$LINENO"' ERR
  migrate_legacy
  after_migration
  if [[ -z $cmd ]]; then
    cmd_menu
  else
    dispatch "$cmd" "${args[@]}"
  fi
}

main "$@"
