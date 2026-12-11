#!/usr/bin/env bash
# ============================================================
# 03-firewall.sh - Firewall con UFW
# Gómez Saavedra, Andrés  |  github.com/saavdr15
# ============================================================
# Cierra todo lo que entra menos SSH, HTTP y HTTPS.
#
# OJO con Docker: Docker escribe sus propias reglas y se SALTA UFW.
# Si publicas un contenedor con -p 8080:80, queda abierto a Internet
# aunque UFW diga lo contrario. Publica siempre en 127.0.0.1:8080:80
# y deja que Nginx haga de proxy.
#
# Uso: sudo ./03-firewall.sh

set -euo pipefail
source "$(dirname "$0")/lib/comun.sh"
comprobar_root
cargar_config
logo "03-firewall.sh"

# ------------------------------------------------------------
paso "1/4" "Comprobando que SSH escucha en el puerto $SSH_PUERTO"
# ------------------------------------------------------------
# Si activo el firewall con un puerto que SSH no usa, me quedo fuera
if ! ss -tln | grep -q ":$SSH_PUERTO\b"; then
    error "SSH no escucha en el puerto $SSH_PUERTO. ¿Has ejecutado 02-ssh.sh?"
fi
ok "SSH escuchando en $SSH_PUERTO"

# ------------------------------------------------------------
paso "2/4" "Políticas por defecto"
# ------------------------------------------------------------
# Que filtre también IPv6 (OVH da IPv6 al VPS)
sed -i 's/^IPV6=.*/IPV6=yes/' /etc/default/ufw
ufw default deny incoming > /dev/null
ufw default allow outgoing > /dev/null
ufw default deny routed > /dev/null
ok "Entrada: denegar | Salida: permitir | Reenvío: denegar"

# ------------------------------------------------------------
paso "3/4" "Reglas"
# ------------------------------------------------------------
# "limit" en vez de "allow": si una IP abre más de 6 conexiones en
# 30 segundos, UFW la corta. Es una primera barrera antes de fail2ban.
ufw limit "$SSH_PUERTO/tcp" comment 'SSH' > /dev/null
ufw allow 80/tcp comment 'HTTP' > /dev/null
ufw allow 443/tcp comment 'HTTPS' > /dev/null
ok "SSH ($SSH_PUERTO, limitado), HTTP (80) y HTTPS (443)"

# Si el 22 estaba abierto de antes y ya no se usa, lo quito
if [ "$SSH_PUERTO" != "22" ]; then
    ufw delete allow 22/tcp &> /dev/null || true
    ufw delete limit 22/tcp &> /dev/null || true
fi

# ------------------------------------------------------------
paso "4/4" "Activando el firewall"
# ------------------------------------------------------------
ufw logging low > /dev/null
ufw --force enable > /dev/null
ok "UFW activo"

echo
ufw status verbose
echo -e "\n${VERDE}${NEGRITA}03-firewall.sh terminado.${NORMAL}"
echo "Siguiente paso: 04-fail2ban.sh"
