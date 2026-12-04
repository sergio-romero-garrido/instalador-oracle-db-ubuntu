#!/usr/bin/env bash
# =============================================================================
#  Prueba automática del modo gráfico con zenity falso (no necesita escritorio).
#  Uso: tests/prueba-gui.sh
# =============================================================================
set -uo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home"
install -m 755 "$raiz/tests/zenity-falso" "$tmp/bin/zenity"
# df falso con espacio holgado para no depender del disco del runner
printf '%s\n' '#!/bin/sh' \
  'echo "Filesystem 1024-blocks Used Available Capacity Mounted on"' \
  'echo "/dev/falso 1048576000 0 1048576000 0% /"' >"$tmp/bin/df"
chmod 755 "$tmp/bin/df"
fallos=0

si() {
  if grep -qaE -- "$2" "$3"; then echo "  ✔ $1"; else echo "  ✘ $1"; fallos=$((fallos + 1)); fi
}
no() {
  if grep -qaE -- "$2" "$3"; then echo "  ✘ $1"; fallos=$((fallos + 1)); else echo "  ✔ $1"; fi
}

ejecutar() {
  local nombre="$1"
  printf '%b' "$2" >"$tmp/$nombre.resp"
  shift 2
  : >"$tmp/$nombre.log"
  rm -rf "${tmp:?}/home" && mkdir -p "$tmp/home"
  env -u XDG_CONFIG_HOME -u XDG_STATE_HOME -u XDG_DATA_HOME -u WAYLAND_DISPLAY \
    HOME="$tmp/home" PATH="$tmp/bin:$PATH" DISPLAY=":99" NO_COLOR=1 \
    ZENITY_LOG="$tmp/$nombre.log" ZENITY_RESPUESTAS="$tmp/$nombre.resp" \
    timeout 180 "$raiz/oracle-db.sh" "$@" </dev/null >"$tmp/$nombre.salida" 2>&1
  echo "  (código de salida: $?)"
}

# Contraseñas fuertes (no disparan aviso de debilidad) y distintas entre admin y usuario
claves='K9mP#vR4xT2q\\x1fK9mP#vR4xT2q\\x1fZ7nB_wL8cD3f\\x1fZ7nB_wL8cD3f'

echo "1) Asistente gráfico completo, modo sencillo, versión 26ai (simulación)"
ejecutar asistente "forms.*Contraseñas\t0\t$claves\n" --gui --simular --oracle 26ai instalar
L="$tmp/asistente.log" S="$tmp/asistente.salida"
no "zenity solo recibe opciones válidas" 'OPCION_DESCONOCIDA' "$L"
si "ventana de bienvenida" $'^DIALOGO\tquestion\tBienvenida' "$L"
si "elección de modo (sencillo/avanzado/bajo consumo)" $'^DIALOGO\tlist\tModo de instalacion' "$L"
si "elección del motor de Docker" $'^DIALOGO\t(list\tMotor de contenedores|info\tSe usara Docker Engine)' "$L"
si "elección de la versión de Oracle" $'^DIALOGO\tlist\tVersión de Oracle Database' "$L"
si "comprobación de red con ventana de espera" $'^PROGRESO\t# ' "$L"
si "elección de la imagen" $'^DIALOGO\tlist\tImagen de Oracle' "$L"
si "nombre del contenedor" $'^DIALOGO\tentry\tNombre del contenedor' "$L"
si "puerto" $'^DIALOGO\tentry\tPuerto' "$L"
si "lista de opciones" $'^DIALOGO\tlist\tOpciones' "$L"
si "usuario de trabajo" $'^DIALOGO\tentry\tUsuario de trabajo' "$L"
si "formulario de contraseñas" $'^DIALOGO\tforms\tContraseñas' "$L"
si "resumen con la versión 26ai" $'^DIALOGO\tquestion\tResumen\t.*Versión: Oracle AI Database 26ai Free' "$L"
si "resumen con la imagen 26ai" $'^DIALOGO\tquestion\tResumen\t.*Imagen: (container-registry.oracle.com/database/free:latest|docker.io/gvenzl/oracle-free:23) ' "$L"
si "resumen con el usuario ALUMNO en FREEPDB1" $'^DIALOGO\tquestion\tResumen\t.*Usuario: ALUMNO \\(en FREEPDB1\\)' "$L"
si "contenedor con nombre de la versión" $'^DIALOGO\tquestion\tResumen\t.*Contenedor: oracle-26ai ' "$L"
si "contenedor endurecido con rotación de logs y pids-limit" 'max-size=20m.*--pids-limit' "$S"
si "barra de progreso hasta el último paso" $'^PROGRESO\t# \\[(7/7|8/8)\\]' "$L"
si "la barra se completa" $'^PROGRESO\t100$' "$L"
si "ventana final" $'^DIALOGO\tinfo\tSimulación terminada' "$L"
no "las contraseñas no aparecen en la salida" 'K9mP#vR4xT2q|Z7nB_wL8cD3f' "$S"
no "las contraseñas no aparecen en los diálogos" 'K9mP#vR4xT2q|Z7nB_wL8cD3f' "$L"

echo "2) Modo avanzado/profesional (RAM, CPUs, SHM, perfil seguro, rol)"
ejecutar pro "forms.*Contraseñas\t0\t$claves\n" --gui --simular --modo avanzado --oracle 26ai instalar
si "pregunta dirección de escucha" $'^DIALOGO\tlist\tDirección de escucha' "$tmp/pro.log"
si "pregunta límite de RAM" $'^DIALOGO\tentry\tLímite de RAM' "$tmp/pro.log"
si "pregunta límite de CPUs" $'^DIALOGO\tentry\tLímite de CPUs' "$tmp/pro.log"
si "pregunta perfil de seguridad Oracle" $'^DIALOGO\tlist\tPerfil de seguridad en Oracle' "$tmp/pro.log"
si "pregunta rol del usuario" $'^DIALOGO\tlist\tRol de ALUMNO' "$tmp/pro.log"
si "docker run aplica --memory y --cpus" '--memory 4g --cpus 2' "$tmp/pro.salida"

echo "3) Oracle 11g Express Edition (sin PDB, otra ruta de datos)"
ejecutar v11g "forms.*Contraseñas\t0\t$claves\n" --gui --simular --oracle 11g instalar
si "resumen con 11g" $'^DIALOGO\tquestion\tResumen\t.*Versión: Oracle Database 11g Express Edition' "$tmp/v11g.log"
si "usuario en el servicio XE" $'^DIALOGO\tquestion\tResumen\t.*Usuario: ALUMNO \\(en XE\\)' "$tmp/v11g.log"
si "datos en /u01/app/oracle/oradata" 'oracle-11g-xe-datos:/u01/app/oracle/oradata' "$tmp/v11g.salida"

echo "4) Oracle 21c Express Edition"
ejecutar v21c "forms.*Contraseñas\t0\t$claves\n" --gui --simular --oracle 21c instalar
si "usuario en XEPDB1" $'^DIALOGO\tquestion\tResumen\t.*Usuario: ALUMNO \\(en XEPDB1\\)' "$tmp/v21c.log"
si "permisos clásicos (sin DB_DEVELOPER_ROLE)" $'^DIALOGO\tentry\tUsuario de trabajo\t.*permisos para crear tablas' "$tmp/v21c.log"

echo "5) Oracle 19c Enterprise: pide la cuenta de Oracle"
ejecutar v19c "entry.*Usuario de tu cuenta\t0\talumno@example.com\nentry.*Auth Token\t0\tTokenDePrueba\nforms.*Contraseñas\t0\t$claves\n" --gui --simular --oracle 19c instalar
si "explica cómo conseguir la cuenta y el token" $'^DIALOGO\tinfo\tCuenta de Oracle necesaria' "$tmp/v19c.log"
si "inicia sesión en el registro de Oracle" 'docker login container-registry.oracle.com' "$tmp/v19c.salida"
si "usuario en ORCLPDB1" $'^DIALOGO\tquestion\tResumen\t.*Usuario: ALUMNO \\(en ORCLPDB1\\)' "$tmp/v19c.log"
no "el token no aparece en la salida" 'TokenDePrueba' "$tmp/v19c.salida"

echo "6) «Otra versión»: etiquetas de Docker Hub (gvenzl/oracle-xe)"
ejecutar otra "list.*Versión de Oracle Database\t0\totra\nlist.*Otra versión\t0\txe-hub\nforms.*Contraseñas\t0\t$claves\n" --gui --simular instalar
si "lista de etiquetas disponibles" $'^DIALOGO\tlist\tVersiones disponibles' "$tmp/otra.log"
si "imagen elegida de gvenzl/oracle-xe" $'^DIALOGO\tquestion\tResumen\t.*Imagen: docker.io/gvenzl/oracle-xe:' "$tmp/otra.log"
si "la simulación termina" 'Simulación terminada' "$tmp/otra.salida"

echo "7) Contraseña previsible (Oracle123x): dispara aviso de seguridad y permite corregir"
ejecutar previsible "forms.*Contraseñas\t0\tOracle123x\\\\x1fOracle123x\\\\x1fZ7nB_wL8cD3f\\\\x1fZ7nB_wL8cD3f\nquestion.*contraseña débil\t0\t\nforms.*Contraseñas\t0\t$claves\n" --gui --simular instalar
si "avisa que la contraseña es débil/previsible" $'^DIALOGO\tquestion\tAviso de seguridad: contraseña débil' "$tmp/previsible.log"
si "termina tras corregirla" 'Simulación terminada' "$tmp/previsible.salida"

echo "8) Reutilizar misma contraseña para ALUMNO: dispara aviso de seguridad"
ejecutar reuso "forms.*Contraseñas\t0\tK9mP#vR4xT2q\\\\x1fK9mP#vR4xT2q\\\\x1f\\\\x1f\nquestion.*misma contraseña\t0\t\n" --gui --simular instalar
si "avisa sobre reutilización de contraseña admin" $'^DIALOGO\tquestion\tAviso de seguridad: misma contraseña' "$tmp/reuso.log"
si "termina al aceptar el aviso" 'Simulación terminada' "$tmp/reuso.salida"

echo "9) Contraseña sin mayúscula: rechaza con motivo claro"
ejecutar debil "forms.*Contraseñas\t0\tmiklave123x\\\\x1fmiklave123x\\\\x1fZ7nB_wL8cD3f\\\\x1fZ7nB_wL8cD3f\nforms.*Contraseñas\t0\t$claves\n" --gui --simular instalar
si "explica que falta una MAYÚSCULA" $'^DIALOGO\tinfo\tContraseña no válida\t.*MAYÚSCULA' "$tmp/debil.log"

echo "10) Cancelar en la bienvenida no cambia nada"
ejecutar cancelar "question.*Bienvenida\t1\t\n" --gui --simular instalar
si "mensaje de cancelación" 'Asistente cancelado' "$tmp/cancelar.salida"
no "no empieza la instalación" $'^PROGRESO\t# \\[1/' "$tmp/cancelar.log"

echo "11) Panel sin nada instalado: muestra opción de laboratorio sin Docker"
ejecutar panel "list.*todavía no está instalado\t1\t\n" --gui
si "panel con el estado y opción laboratorio" $'^DIALOGO\tlist\t.*todavía no está instalado' "$tmp/panel.log"

echo
if (( fallos == 0 )); then
  echo "TODAS LAS PRUEBAS DEL MODO GRÁFICO HAN PASADO"
else
  echo "$fallos comprobaciones han fallado"
  for f in "$tmp"/*.salida; do echo "--- $f"; tail -n 15 "$f"; done
  exit 1
fi
