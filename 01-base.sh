#!/usr/bin/env bash
# ============================================================
# 01-base.sh - Puesta a punto inicial del servidor
# Gómez Saavedra, Andrés  |  github.com/saavdr15
# ============================================================
# Es lo primero que se ejecuta en un VPS recién creado:
# actualiza todo, instala las herramientas básicas de seguridad,
# activa las actualizaciones automáticas y ajusta lo básico del sistema.

set -euo pipefail
source "$(dirname "$0")/lib/comun.sh"
comprobar_root
cargar_config
logo "01-base.sh"

# ------------------------------------------------------------
paso "1/7" "Actualizando el sistema"
# ------------------------------------------------------------
# full-upgrade en vez de upgrade porque también instala/quita lo que
# haga falta para actualizar (kernel nuevo, por ejemplo)
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get full-upgrade -y
ok "Sistema actualizado"

# ------------------------------------------------------------
paso "2/7" "Instalando herramientas básicas"
# ------------------------------------------------------------
# - ufw / fail2ban: firewall y bloqueo de ataques (scripts 03 y 04)
# - python3-systemd: fail2ban lo necesita para leer el journal
# - unattended-upgrades: parches de seguridad automáticos
# - needrestart: avisa de qué servicios reiniciar tras actualizar
# - apt-listbugs, apt-show-versions, debsums, libpam-tmpdir: los pide Lynis
DEBIAN_FRONTEND=noninteractive apt-get install -y \
    sudo curl vim git ufw fail2ban python3-systemd \
    unattended-upgrades needrestart \
    apt-listbugs apt-show-versions debsums libpam-tmpdir
ok "Herramientas instaladas"

# ------------------------------------------------------------
paso "3/7" "Activando actualizaciones automáticas de seguridad"
# ------------------------------------------------------------
cat > /etc/apt/apt.conf.d/20auto-upgrades << 'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF
systemctl enable --now unattended-upgrades
ok "unattended-upgrades activo"

# ------------------------------------------------------------
paso "4/7" "Zona horaria y nombre del servidor"
# ------------------------------------------------------------
timedatectl set-timezone "$ZONA_HORARIA"
ok "Zona horaria: $ZONA_HORARIA"

if [ -n "$NOMBRE_HOST" ]; then
    nombre_viejo="$(hostname)"
    hostnamectl set-hostname "$NOMBRE_HOST"
    sed -i "s/\b${nombre_viejo}\b/${NOMBRE_HOST}/g" /etc/hosts
    # En OVH, cloud-init vuelve a poner el nombre original al reiniciar
    # si no se le dice que lo respete
    if [ -d /etc/cloud/cloud.cfg.d ]; then
        echo "preserve_hostname: true" > /etc/cloud/cloud.cfg.d/99-hostname.cfg
    fi
    ok "Nombre del servidor: $NOMBRE_HOST"
else
    aviso "NOMBRE_HOST vacío, no lo cambio"
fi

# ------------------------------------------------------------
paso "5/7" "Swap"
# ------------------------------------------------------------
# Con poca RAM, MariaDB + PHP pueden quedarse sin memoria y el sistema
# los mata. Un poco de swap evita que la web se caiga por un pico.
if [ "$SWAP_MB" -gt 0 ] && ! swapon --show | grep -q .; then
    fallocate -l "${SWAP_MB}M" /swapfile
    chmod 600 /swapfile
    mkswap /swapfile > /dev/null
    swapon /swapfile
    grep -q '^/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
    # Que solo use el swap cuando de verdad haga falta
    echo 'vm.swappiness = 10' > /etc/sysctl.d/90-swap.conf
    sysctl -q -p /etc/sysctl.d/90-swap.conf
    ok "Swap de ${SWAP_MB} MB creado"
else
    aviso "Ya hay swap o SWAP_MB=0, no hago nada"
fi

# ------------------------------------------------------------
paso "6/7" "Ajustes de seguridad del sistema"
# ------------------------------------------------------------
# umask 027: los ficheros nuevos no son legibles por "otros" usuarios
# En Debian 13 la línea UMASK puede no venir en login.defs: si está la
# cambio, y si no, la añado
respaldar /etc/login.defs
if grep -q '^UMASK' /etc/login.defs; then
    sed -i 's/^UMASK.*/UMASK\t\t027/' /etc/login.defs
else
    printf 'UMASK\t\t027\n' >> /etc/login.defs
fi
ok "umask por defecto 027"

# Banner legal: no protege nada técnicamente, pero deja claro
# que el acceso no autorizado está prohibido
# Lleva también la versión en inglés, que es la que reconocen las
# herramientas de auditoría como Lynis
BANNER="Acceso restringido. Solo usuarios autorizados.
Toda la actividad queda registrada.
Authorized access only. All activity is monitored and logged.
Unauthorized access is prohibited and will be prosecuted."
echo "$BANNER" > /etc/issue
echo "$BANNER" > /etc/issue.net
ok "Banner legal en /etc/issue y /etc/issue.net"

# debsums comprueba cada semana que los ficheros de los paquetes
# no se han modificado (por ejemplo, un binario cambiado por un atacante)
if [ -f /etc/default/debsums ]; then
    sed -i 's/^CRON_CHECK=.*/CRON_CHECK=weekly/' /etc/default/debsums
    ok "Comprobación semanal de debsums activada"
fi

# LLMNR es para resolver nombres en redes locales de Windows,
# en un servidor en Internet no pinta nada y deja un puerto escuchando
if [ -f /etc/systemd/resolved.conf ]; then
    mkdir -p /etc/systemd/resolved.conf.d
    printf '[Resolve]\nLLMNR=no\nMulticastDNS=no\n' > /etc/systemd/resolved.conf.d/90-sin-llmnr.conf
    systemctl restart systemd-resolved
    ok "LLMNR y mDNS desactivados"
fi

# ------------------------------------------------------------
paso "7/7" "Limpieza"
# ------------------------------------------------------------
# Paquetes desinstalados pero con su configuración todavía en el disco
restos="$(dpkg -l | awk '/^rc/ {print $2}')"
if [ -n "$restos" ]; then
    # shellcheck disable=SC2086
    apt-get purge -y $restos
    ok "Restos de paquetes eliminados"
fi
apt-get autoremove -y
apt-get clean
ok "Limpieza hecha"

echo -e "\n${VERDE}${NEGRITA}01-base.sh terminado.${NORMAL}"
if [ -f /var/run/reboot-required ]; then
    aviso "Se actualizó el kernel: reinicia con 'sudo reboot' antes de seguir"
fi
echo "Siguiente paso: 02-ssh.sh"
