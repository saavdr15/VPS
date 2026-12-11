#!/usr/bin/env bash
# ============================================================
# 02-ssh.sh - Bastionado del servidor SSH
# Gómez Saavedra, Andrés  |  github.com/saavdr15
# ============================================================
# Deja el SSH entrando SOLO con clave pública, sin root, con un único
# usuario permitido y en otro puerto.
#
# ANTES de ejecutarlo, tu clave pública tiene que estar ya en el servidor.
# Desde tu PC:  ssh-copy-id -i ~/.ssh/id_ed25519.pub USUARIO@IP
#
# DESPUÉS de ejecutarlo, NO cierres esta sesión: abre otra terminal y
# comprueba que entras con:  ssh -p PUERTO USUARIO@IP
#
# Uso: sudo ./02-ssh.sh

set -euo pipefail
source "$(dirname "$0")/lib/comun.sh"
comprobar_root
cargar_config
logo "02-ssh.sh"

CONF=/etc/ssh/sshd_config.d/00-bastionado.conf

# ------------------------------------------------------------
paso "1/4" "Comprobando que no me voy a quedar fuera"
# ------------------------------------------------------------
# Si quito las contraseñas y el usuario no tiene clave, nadie puede entrar.
# Por eso el script se para si no encuentra una clave.
id "$SSH_USUARIO" &> /dev/null || error "El usuario $SSH_USUARIO no existe"
home_usuario="$(getent passwd "$SSH_USUARIO" | cut -d: -f6)"
claves="$home_usuario/.ssh/authorized_keys"
if [ ! -s "$claves" ]; then
    error "$SSH_USUARIO no tiene claves en $claves. Sube tu clave con ssh-copy-id primero."
fi
ok "$SSH_USUARIO tiene $(grep -c . "$claves" || true) clave(s) pública(s)"

# ------------------------------------------------------------
paso "2/4" "Escribiendo la configuración"
# ------------------------------------------------------------
# Va en un fichero aparte dentro de sshd_config.d. Se llama "00-" a propósito:
# SSH se queda con el PRIMER valor que lee, y OVH (cloud-init) deja un
# 50-cloud-init.conf con "PasswordAuthentication yes". Si el mío se
# llamara 99-, el de OVH ganaría y seguirían funcionando las contraseñas.
respaldar "$CONF"
cat > "$CONF" << EOF
# Bastionado SSH - generado por 02-ssh.sh (Gómez Saavedra, Andrés)

# Puerto no estándar: no es seguridad real, pero quita casi todo el ruido de bots
Port $SSH_PUERTO

# Solo clave pública. Nada de contraseñas ni de root
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitEmptyPasswords no
PubkeyAuthentication yes
AuthenticationMethods publickey

# Solo este usuario puede entrar
AllowUsers $SSH_USUARIO

# Menos intentos y menos tiempo para meter la clave
MaxAuthTries 3
LoginGraceTime 30
MaxSessions 2

# Cierra sesiones muertas (5 min sin respuesta x 2 intentos)
ClientAliveInterval 300
ClientAliveCountMax 2
TCPKeepAlive no

# Nada de reenvíos que no uso. El TCP lo dejo en "local" porque me hace
# falta para el túnel SSH (ssh -L) con el que instalo WordPress sin exponerlo
X11Forwarding no
AllowAgentForwarding no
AllowTcpForwarding local
PermitTunnel no

# Que no anuncie "Debian" ni la versión del parche en el banner
DebianBanner no

# Más detalle en los logs (registra con qué clave entra cada uno)
LogLevel VERBOSE

Banner /etc/issue.net
EOF
ok "Configuración escrita en $CONF"

# ------------------------------------------------------------
paso "3/4" "Comprobando la sintaxis"
# ------------------------------------------------------------
# Si hay un error y reinicio, el SSH no arranca y me quedo fuera
if ! sshd -t; then
    rm -f "$CONF"
    error "La configuración tiene errores, la he borrado. No se ha reiniciado nada."
fi
ok "Sintaxis correcta"

# ------------------------------------------------------------
paso "4/4" "Aplicando los cambios"
# ------------------------------------------------------------
# Si el firewall ya está activo, abro el puerto nuevo antes de reiniciar
if command -v ufw &> /dev/null && ufw status | grep -q "Status: active"; then
    ufw limit "$SSH_PUERTO/tcp" > /dev/null
    ok "Puerto $SSH_PUERTO abierto en UFW"
fi

# Reiniciar SSH NO corta las sesiones que ya están abiertas.
# Si SSH funciona por socket de systemd, el puerto se cambia en el socket;
# si no, basta con reiniciar el servicio normal.
if systemctl is-active --quiet ssh.socket; then
    mkdir -p /etc/systemd/system/ssh.socket.d
    printf '[Socket]\nListenStream=\nListenStream=%s\n' "$SSH_PUERTO" \
        > /etc/systemd/system/ssh.socket.d/puerto.conf
    systemctl daemon-reload
    systemctl restart ssh.socket
else
    systemctl restart ssh
fi
ok "SSH reiniciado en el puerto $SSH_PUERTO"

echo -e "\n${VERDE}${NEGRITA}02-ssh.sh terminado.${NORMAL}"
echo -e "${AMARILLO}${NEGRITA}NO CIERRES ESTA SESIÓN.${NORMAL} Abre otra terminal y prueba:"
echo -e "    ${NEGRITA}ssh -p $SSH_PUERTO $SSH_USUARIO@$(hostname -I | awk '{print $1}')${NORMAL}"
echo "Si entras bien, siguiente paso: 03-firewall.sh"
