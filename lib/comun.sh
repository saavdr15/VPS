#!/usr/bin/env bash
# ============================================================
# lib/comun.sh - Funciones comunes para todos los scripts
# Gómez Saavedra, Andrés  |  github.com/saavdr15
# ============================================================
# Este fichero no se ejecuta solo: lo cargan los demás scripts con
# "source". Aquí va todo lo que se repite (logo, colores, mensajes,
# comprobaciones) para no copiarlo en cada script.

# --- Colores (solo si la salida es una terminal) ---
if [ -t 1 ]; then
    VERDE='\e[1;32m'; AMARILLO='\e[1;33m'; ROJO='\e[1;31m'
    AZUL='\e[1;36m'; NEGRITA='\e[1m'; NORMAL='\e[0m'
else
    VERDE=''; AMARILLO=''; ROJO=''; AZUL=''; NEGRITA=''; NORMAL=''
fi

# --- Logo ---
# Se muestra una sola vez al empezar cada script, con su nombre debajo.
logo() {
    echo -e "${AZUL}"
    cat << 'EOF'
  .-----------------.
  | [o] |||||||| :: |     _   ___ ___
  |-----------------|    /_\ / __/ __|
  | [x] |||||||| :: |   / _ \ (_ \__ \
  |-----------------|  /_/ \_\___|___/
  | [o] |||||||| :: |
  '-----------------'
EOF
    echo -e "${NORMAL}${NEGRITA} saavdr15 en GitHub · Debian 13${NORMAL}"
    echo -e " Script: ${NEGRITA}$1${NORMAL}"
    echo "------------------------------------------------------------"
}

# --- Mensajes ---
# paso "1/5" "Texto"  ->  [1/5] Texto
paso()  { echo -e "\n${NEGRITA}[$1]${NORMAL} $2"; }
ok()    { echo -e "  ${VERDE}[OK]${NORMAL} $1"; }
aviso() { echo -e "  ${AMARILLO}[AVISO]${NORMAL} $1"; }
error() { echo -e "  ${ROJO}[ERROR]${NORMAL} $1" >&2; exit 1; }

# --- Comprobaciones ---
# Los scripts tocan configuración del sistema, así que necesitan root
comprobar_root() {
    [ "$EUID" -eq 0 ] || error "Ejecútalo con sudo: sudo $0"
}

# Carga config.env (los datos propios de MI servidor, que no se suben a GitHub)
cargar_config() {
    local dir_repo
    dir_repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    if [ ! -f "$dir_repo/config.env" ]; then
        error "No existe config.env. Cópialo de la plantilla: cp config.env.example config.env"
    fi
    # shellcheck source=/dev/null
    source "$dir_repo/config.env"
}

# Copia de seguridad de un fichero antes de tocarlo (fichero.bak-FECHA)
respaldar() {
    if [ -f "$1" ]; then
        cp -a "$1" "$1.bak-$(date +%Y%m%d-%H%M%S)"
        ok "Copia de seguridad de $1"
    fi
}
