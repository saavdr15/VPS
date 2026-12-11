#!/usr/bin/env bash
# ============================================================
# 04-fail2ban.sh - Bloqueo automático de ataques por fuerza bruta
# Gómez Saavedra, Andrés  |  github.com/saavdr15
# ============================================================
# fail2ban vigila los logs y, si una IP falla muchas veces seguidas,
# la banea en el firewall durante un tiempo. Si reincide, cada vez
# la banea durante más tiempo.
#
# De momento solo protege SSH. La jaula de WordPress (wp-login.php)
# va en el script de la web, cuando exista Nginx.
#
# Uso: sudo ./04-fail2ban.sh

set -euo pipefail
source "$(dirname "$0")/lib/comun.sh"
comprobar_root
cargar_config
logo "04-fail2ban.sh"

# ------------------------------------------------------------
paso "1/3" "Comprobando que está instalado"
# ------------------------------------------------------------
if ! command -v fail2ban-client &> /dev/null; then
    apt-get install -y fail2ban python3-systemd
fi
ok "fail2ban instalado"

# ------------------------------------------------------------
paso "2/3" "Escribiendo la configuración"
# ------------------------------------------------------------
# Nunca se toca jail.conf (se machaca al actualizar), todo va en jail.local
JAIL=/etc/fail2ban/jail.local
respaldar "$JAIL"
cat > "$JAIL" << EOF
# fail2ban - generado por 04-fail2ban.sh (Gómez Saavedra, Andrés)

[DEFAULT]
# 5 fallos en 10 minutos = 1 hora de baneo
maxretry = 5
findtime = 10m
bantime  = 1h

# Si reincide, el baneo se va duplicando hasta un máximo de 1 semana
bantime.increment = true
bantime.maxtime   = 1w

# IPs que nunca se banean
ignoreip = 127.0.0.1/8 ::1 $IPS_CONFIANZA

# Debian 13 no tiene /var/log/auth.log, todo va al journal de systemd.
# Sin esta línea fail2ban no encuentra los logs y no arranca.
backend = systemd

# Banea con nftables, que es el firewall que hay por debajo de UFW
banaction = nftables-multiport
banaction_allports = nftables-allports

[sshd]
enabled  = true
port     = $SSH_PUERTO
# SSH es más sensible: 3 fallos y fuera
maxretry = 3

# Jaula de reincidentes: si una IP es baneada 3 veces en un día,
# se le cierran TODOS los puertos durante una semana
[recidive]
enabled  = true
backend  = auto
logpath  = /var/log/fail2ban.log
banaction = %(banaction_allports)s
findtime = 1d
bantime  = 1w
maxretry = 3
EOF
ok "Configuración escrita en $JAIL"

# ------------------------------------------------------------
paso "3/3" "Arrancando fail2ban"
# ------------------------------------------------------------
# Compruebo la configuración antes de reiniciar
fail2ban-client -t > /dev/null || error "La configuración de fail2ban tiene errores"
systemctl enable fail2ban > /dev/null 2>&1
systemctl restart fail2ban
sleep 2
ok "fail2ban activo"

echo
fail2ban-client status
echo -e "\n${VERDE}${NEGRITA}04-fail2ban.sh terminado.${NORMAL}"
echo "Para ver los baneos: sudo fail2ban-client status sshd"
echo "Para desbanear una IP: sudo fail2ban-client set sshd unbanip IP"
echo "Siguiente paso: 05-kernel.sh"
