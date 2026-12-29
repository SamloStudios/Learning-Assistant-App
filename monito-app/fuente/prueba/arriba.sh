#!/bin/bash
# Levanta la API simulada, el control de sitios simulado y el servicio real en el Debian de prueba
cd /home/user/app/prueba || exit 1
[ -f /tmp/pids ] && kill $(cat /tmp/pids) 2>/dev/null
: > /tmp/pedidos.jsonl; : > /tmp/sitios.log
D=/srv/deb; U=$(chroot $D id -u monito); G=$(chroot $D id -g monito)
install -d -o "$U" -g "$G" -m 755 $D/run/monito
nohup python3 api_falsa.py > /tmp/api.log 2>&1 & echo $! > /tmp/pids
nohup python3 sitios_falso.py > /tmp/sit.log 2>&1 & echo $! >> /tmp/pids
nohup env -i PATH=/usr/sbin:/usr/bin:/bin LANG=C.UTF-8 ANTHROPIC_BASE_URL=http://127.0.0.1:9100 \
  chroot --userspec="$U:$G" --groups="$G" $D /opt/monito/venv/bin/python -I /opt/monito/servicio.py > /tmp/serv.log 2>&1 & echo $! >> /tmp/pids
sleep 1.5
