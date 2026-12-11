#!/usr/bin/env bash
# ============================================================
# 05-kernel.sh - Bastionado del kernel (sysctl y módulos)
# Gómez Saavedra, Andrés  |  github.com/saavdr15
# ============================================================
# Aplica los valores de sysctl que Lynis marcó como "DIFFERENT" y
# desactiva protocolos de red que no se usan.
#
# Descartado a propósito:
#  - kernel.modules_disabled = 1: impide cargar módulos nuevos hasta
#    reiniciar, y rompe Docker y el propio firewall al añadir reglas.
#  - net.ipv4.ip_forward: no lo toco, Docker lo necesita activado.
#
# Uso: sudo ./05-kernel.sh

set -euo pipefail
source "$(dirname "$0")/lib/comun.sh"
comprobar_root
logo "05-kernel.sh"

# ------------------------------------------------------------
paso "1/3" "Escribiendo los valores de sysctl"
# ------------------------------------------------------------
SYSCTL=/etc/sysctl.d/99-bastionado.conf
respaldar "$SYSCTL"
cat > "$SYSCTL" << 'EOF'
# Bastionado del kernel - generado por 05-kernel.sh (Gómez Saavedra, Andrés)

# --- Kernel ---
# Oculta las direcciones de memoria del kernel (dificulta exploits)
kernel.kptr_restrict = 2
# Desactiva las teclas mágicas SysRq (en un VPS no hacen falta)
kernel.sysrq = 0
# Solo root puede usar BPF (muchos exploits recientes lo usan)
kernel.unprivileged_bpf_disabled = 1
net.core.bpf_jit_harden = 2
# Un proceso solo puede depurar (ptrace) a sus propios hijos
kernel.yama.ptrace_scope = 1
# No cargar módulos de terminal automáticamente
dev.tty.ldisc_autoload = 0
# Protección contra ataques con ficheros FIFO en /tmp
fs.protected_fifos = 2

# --- Red IPv4 ---
# No aceptar redirecciones ICMP (las usa el ataque man-in-the-middle)
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
# No enviarlas (esto no es un router)
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0
# Descartar paquetes con IP de origen falsa
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
# Registrar en el log los paquetes con direcciones imposibles
net.ipv4.conf.all.log_martians = 1
net.ipv4.conf.default.log_martians = 1

# --- Red IPv6 ---
net.ipv6.conf.all.accept_redirects = 0
net.ipv6.conf.default.accept_redirects = 0
EOF
ok "Configuración escrita en $SYSCTL"

# ------------------------------------------------------------
paso "2/3" "Desactivando protocolos de red que no se usan"
# ------------------------------------------------------------
# dccp, sctp, rds y tipc: protocolos raros que casi nadie usa y que han
# tenido vulnerabilidades. "install ... /bin/false" impide cargarlos.
cat > /etc/modprobe.d/protocolos-desactivados.conf << 'EOF'
# Generado por 05-kernel.sh (Gómez Saavedra, Andrés)
install dccp /bin/false
install sctp /bin/false
install rds  /bin/false
install tipc /bin/false
EOF
ok "dccp, sctp, rds y tipc desactivados"

# ------------------------------------------------------------
paso "3/3" "Aplicando los cambios"
# ------------------------------------------------------------
sysctl --system > /dev/null
ok "Valores aplicados (sin reiniciar)"

echo -e "\n${VERDE}${NEGRITA}05-kernel.sh terminado.${NORMAL}"
echo "Ahora es buen momento para repetir Lynis y comparar con el 'antes':"
echo "    sudo lynis audit system | tee ~/lynis-despues.txt"
