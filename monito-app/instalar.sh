#!/bin/bash
# Instala la app del monito en Debian 13. Se ejecuta como administrador.
#   sudo bash instalar.sh --instalar --alumno alumno --maestro TU_CUENTA [--portal sep.gob.mx]
#   sudo bash instalar.sh --verificar
#   sudo bash instalar.sh --quitar            (conserva registros y clave; --quitar --todo los borra)
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
LIB=/opt/monito ETC=/etc/monito VAR=/var/lib/monito
ID=fgccpknfdfamnllggpifaifaaihcjlen HOST=mx.monito.puente
HOSTS=(/etc/opt/chrome/native-messaging-hosts /etc/chromium/native-messaging-hosts /etc/brave/native-messaging-hosts)
PAQ=(python3 python3-venv python3-gi python3-gi-cairo gir1.2-gtk-3.0 gir1.2-webkit2-4.1 gir1.2-wnck-3.0 poppler-utils libxss1 fontconfig)
fallo() { echo "✗ $*" >&2; exit 1; }
(( EUID == 0 )) || fallo "Ejecútalo con sudo"
accion="" todo="" alumnos=() maestros=() portales=()
while (($#)); do case $1 in
  --instalar|--quitar|--verificar) accion=$1;;
  --alumno) alumnos+=("${2:?}"); shift;;
  --maestro) maestros+=("${2:?}"); shift;;
  --portal) portales+=("${2:?}"); shift;;
  --todo) todo=si;;
  *) fallo "No conozco la opción $1";;
esac; shift; done
systemd_vivo() { [[ -d /run/systemd/system ]]; }

instalar() {
  local faltan=() p u h
  ((${#alumnos[@]})) || fallo "Falta --alumno CUENTA"
  ((${#maestros[@]})) || maestros=("${SUDO_USER:-root}")
  ((${#portales[@]})) || portales=(sep.gob.mx)
  for u in "${alumnos[@]}" "${maestros[@]}"; do id "$u" >/dev/null 2>&1 || fallo "No existe la cuenta $u"; done
  for p in "${PAQ[@]}"; do dpkg -s "$p" >/dev/null 2>&1 || faltan+=("$p"); done
  if ((${#faltan[@]})); then apt-get update -q; DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${faltan[@]}"; fi
  getent group monito >/dev/null || groupadd --system monito
  id monito >/dev/null 2>&1 || useradd --system --gid monito --home-dir "$VAR" --no-create-home --shell /usr/sbin/nologin monito
  install -d -m 755 "$LIB" "$LIB/web"
  install -m 644 "$AQUI"/opt/web/* "$LIB/web/"
  install -m 755 "$AQUI/opt/app.py" "$AQUI/opt/servicio.py" "$AQUI/opt/host.py" "$LIB/"
  install -m 644 "$AQUI/opt/monito.crx" "$AQUI/opt/monito.png" "$LIB/"
  cat > "$LIB/extension.xml" <<X
<?xml version="1.0" encoding="UTF-8"?>
<gupdate xmlns="http://www.google.com/update2/response" protocol="2.0"><app appid="$ID"><updatecheck codebase="file://$LIB/monito.crx" version="$(cat "$AQUI/opt/extension.version")"/></app></gupdate>
X
  if ! cmp -s "$AQUI/requisitos.txt" "$LIB/requisitos.txt"; then
    python3 -m venv --clear "$LIB/venv"
    "$LIB/venv/bin/pip" install -q --disable-pip-version-check --only-binary :all: -r "$AQUI/requisitos.txt"
    install -m 644 "$AQUI/requisitos.txt" "$LIB/requisitos.txt"
  fi
  chmod -R go-w,a+rX "$LIB"
  # La barra de la actividad usa las mismas letras que la app
  rm -rf /usr/share/fonts/monito; install -d -m 755 /usr/share/fonts/monito; install -m 644 "$AQUI"/opt/letras/*.ttf /usr/share/fonts/monito/
  fc-cache /usr/share/fonts/monito >/dev/null 2>&1 || true
  install -d -m 750 -o root -g monito "$ETC"
  python3 -I - "$ETC/config.json" "${alumnos[*]}" "${maestros[*]}" "${portales[*]}" <<'X'
import json, sys
r, a, m, p = sys.argv[1:]
json.dump({"alumnos": a.split(), "maestros": m.split(), "portales": p.split()}, open(r, "w"), indent=2)
X
  chown root:monito "$ETC/config.json"; chmod 640 "$ETC/config.json"
  install -d -m 700 -o monito -g monito "$VAR"
  cat > /usr/local/sbin/monito-clave <<'X'
#!/bin/bash
# Guarda la clave de la API de Claude. Solo la lee el servicio del monito.
(( EUID == 0 )) || { echo "Usa: sudo monito-clave"; exit 1; }
read -rsp "Pega la clave (no se verá) y presiona Enter: " c; echo
[[ $c == sk-ant-* ]] || { echo "Eso no parece una clave de la API de Claude; no cambié nada."; exit 1; }
umask 027; printf '%s\n' "$c" > /etc/monito/clave.nueva
chown root:monito /etc/monito/clave.nueva; chmod 640 /etc/monito/clave.nueva; mv /etc/monito/clave.nueva /etc/monito/clave
echo "Clave guardada. Cierra y abre la sesión del alumno para que la app la note."
X
  chmod 755 /usr/local/sbin/monito-clave
  printf '#!/bin/sh\nexec /opt/monito/app.py "$@"\n' > /usr/local/bin/monito; chmod 755 /usr/local/bin/monito
  for h in "${HOSTS[@]}"; do
    install -d -m 755 "$h"
    printf '{"name":"%s","description":"Monito de estudio","path":"%s/host.py","type":"stdio","allowed_origins":["chrome-extension://%s/"]}\n' "$HOST" "$LIB" "$ID" > "$h/$HOST.json"
    chmod 644 "$h/$HOST.json"
  done
  install -d -m 755 /etc/xdg/autostart /usr/share/applications /usr/share/icons/hicolor/256x256/apps; install -m 644 "$AQUI/opt/monito.png" /usr/share/icons/hicolor/256x256/apps/
  cat > /usr/share/applications/monito.desktop <<'X'
[Desktop Entry]
Type=Application
Name=Monito de estudio
Comment=Metas, tiempos y descansos
Exec=/usr/local/bin/monito
Icon=monito
Categories=Education;
StartupNotify=false
X
  sed 's|^Exec=.*|Exec=/usr/local/bin/monito --fondo|; $a X-GNOME-Autostart-enabled=true' /usr/share/applications/monito.desktop > /etc/xdg/autostart/monito.desktop
  chmod 644 /usr/share/applications/monito.desktop /etc/xdg/autostart/monito.desktop
  cat > /etc/systemd/system/monito.service <<'X'
[Unit]
Description=Monito de estudio: clave, gasto y registros
After=network-online.target
Wants=network-online.target
[Service]
User=monito
Group=monito
ExecStart=/opt/monito/venv/bin/python -I /opt/monito/servicio.py
Restart=always
RestartSec=2
RuntimeDirectory=monito
RuntimeDirectoryMode=0755
StateDirectory=monito
StateDirectoryMode=0700
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectKernelTunables=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6
CapabilityBoundingSet=
MemoryMax=600M
TasksMax=200
[Install]
WantedBy=multi-user.target
X
  if systemd_vivo; then systemctl daemon-reload; systemctl enable -q monito; systemctl restart monito
  else systemctl enable -q monito 2>/dev/null || true; fi
  gtk-update-icon-cache -q /usr/share/icons/hicolor 2>/dev/null || true
  echo "✓ Monito instalado para: ${alumnos[*]}"
  [[ -s $ETC/clave ]] || echo "! Falta la clave de la API. Ponla con: sudo monito-clave (sin ella funciona con frases ya escritas)"
}

verificar() {
  local mal=0
  ve() { if eval "$2"; then echo "✓ $1"; else echo "✗ $1"; mal=1; fi; }
  ve "archivos de la app" "[[ -x $LIB/app.py && -s $LIB/web/index.html && -s $LIB/monito.crx ]]"
  ve "biblioteca de Claude" "$LIB/venv/bin/python -c 'import anthropic' 2>/dev/null"
  ve "nadie más puede leer la clave" "[[ ! -e $ETC/clave || \$(stat -c %U:%G:%a $ETC/clave) == root:monito:640 ]]"
  ve "registros protegidos" "[[ \$(stat -c %U:%a $VAR) == monito:700 ]]"
  ve "puente con Brave" "[[ -s ${HOSTS[0]}/$HOST.json ]]"
  if systemd_vivo; then ve "servicio activo" "systemctl is-active -q monito && [[ -S /run/monito/app.sock ]]"; fi
  [[ -s $ETC/clave ]] || echo "! Sin clave de la API: usa frases ya escritas"
  return $mal
}

quitar() {
  if systemd_vivo; then systemctl disable -q --now monito 2>/dev/null || true; fi
  local h; for h in "${HOSTS[@]}"; do rm -f "$h/$HOST.json"; done
  rm -f /etc/systemd/system/monito.service /etc/systemd/system/multi-user.target.wants/monito.service /etc/xdg/autostart/monito.desktop /usr/share/applications/monito.desktop \
    /usr/share/icons/hicolor/256x256/apps/monito.png /usr/local/bin/monito /usr/local/sbin/monito-clave
  rm -rf /opt/monito /usr/share/fonts/monito
  if [[ $todo == si ]]; then rm -rf /etc/monito /var/lib/monito; userdel monito 2>/dev/null || true; fi
  if systemd_vivo; then systemctl daemon-reload; fi
  echo "✓ Monito quitado"
}
case $accion in --instalar) instalar;; --verificar) verificar;; --quitar) quitar;; *) sed -n '2,6p' "$0"; exit 1;; esac
