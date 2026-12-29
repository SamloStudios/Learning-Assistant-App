#!/bin/bash
# PC de estudio, paso 1: cuentas, control de apps e instalaciones, y filtro web.
# Uso (como root): bash pc-estudio.sh --revisar | --aplicar | --web | --verificar | --deshacer
#   Después de aplicarlo: sudo pc-estudio --sitios | --permitir DIRECCIÓN [NOMBRE] | --quitar DIRECCIÓN
set -euo pipefail
umask 022
export LC_ALL=C.UTF-8
PATH=/usr/sbin:/usr/bin:/sbin:/bin

AQUI=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
CONF=${PC_ESTUDIO_CONF:-$AQUI/pc-estudio.conf}
ESTADO=/var/lib/pc-estudio
G_ALUMNOS=pc-alumnos
G_MAESTRO=pc-maestro
XDG=/etc/xdg/pc-estudio
COMPARTIDO=/usr/share/pc-estudio
PUERTO=8765
HERRAMIENTAS=/usr/local/lib/pc-estudio
AGREGADOS=/etc/pc-estudio/agregados # sitios y videos añadidos con --permitir
BASE=/etc/pc-estudio/politica-base.json
SOCKET=/run/pc-estudio/sitios.sock
U_MONITO=monito                     # usuario y servicio de la app
BOTON=pc-estudio-sitio.desktop

paso()  { printf '\n== %s\n' "$*"; }
info()  { printf '   %s\n' "$*"; }
aviso() { printf '   AVISO: %s\n' "$*" >&2; }
fallo() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
en_grupo() { [[ " $(id -nG "$1" 2>/dev/null) " == *" $2 "* ]]; }

# ---------- Archivos: guarda el original una sola vez para poder deshacer ----------
respaldar() {
  local f=$1
  grep -qxF "$f" "$ESTADO/archivos" 2>/dev/null && return
  mkdir -p "$ESTADO/respaldo$(dirname "$f")"
  if [[ -e $f ]]; then cp -a "$f" "$ESTADO/respaldo$f"; fi
  echo "$f" >> "$ESTADO/archivos"
}
escribir() { # escribir ARCHIVO [MODO]  (contenido por la entrada estándar)
  local f=$1 modo=${2:-0644} tmp
  respaldar "$f"
  mkdir -p "$(dirname "$f")"
  tmp=$(mktemp "$(dirname "$f")/.pc-estudio.XXXXXX")
  cat > "$tmp"; chmod "$modo" "$tmp"; mv -f "$tmp" "$f"
}

# ---------- Configuración ----------
# De un enlace de YouTube a la ruta de su reproductor
id_video() {
  if [[ $1 =~ [?\&]list=([A-Za-z0-9_-]{12,}) ]]; then echo "videoseries?list=${BASH_REMATCH[1]}"
  elif [[ $1 =~ (youtu\.be/|[?\&]v=|/shorts/|/live/|/embed/)([A-Za-z0-9_-]{11})($|[?\&]) ]]; then echo "${BASH_REMATCH[2]}?"
  else return 1; fi
}

# Valores por si el .conf es de una versión anterior
SITIOS_DESCANSO=(youtube.com youtu.be)
MONITO=si
MONITO_EXT=fgccpknfdfamnllggpifaifaaihcjlen
cargar_conf() {
  [[ -r $CONF ]] || fallo "No encuentro $CONF"
  # shellcheck source=pc-estudio.conf disable=SC1091
  source "$CONF"
  MAESTRO=${MAESTRO:-${SUDO_USER:-}}
  [[ -n $MAESTRO && $MAESTRO != root ]] || fallo "Escribe tu usuario en MAESTRO, dentro de $CONF"
  id "$MAESTRO" >/dev/null 2>&1 || fallo "La cuenta '$MAESTRO' no existe. Usa la que creaste al instalar Debian."
  ((${#ALUMNOS[@]})) || fallo "La lista ALUMNOS está vacía"
  ((${#SITIOS[@]})) || fallo "La lista SITIOS está vacía"
  case $NAVEGADOR in
    brave) NAV_APP="brave-browser|brave-browser.desktop"; NAV_OTRO="/usr/lib/chromium /usr/bin/chromium"; POLITICA=/etc/brave/policies/managed/pc-estudio.json;;
    chromium) NAV_APP="chromium|chromium.desktop"; NAV_OTRO=/opt/brave.com; POLITICA=/etc/chromium/policies/managed/pc-estudio.json;;
    *) fallo "NAVEGADOR debe ser brave o chromium";;
  esac
  APPS=("$NAV_APP" "${APPS[@]}")
  read -ra NAV_OTRO <<<"$NAV_OTRO"; SOLO_MAESTRO+=("${NAV_OTRO[@]}")
  [[ -z $DNS_FILTRO || $DNS_FILTRO =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || fallo "DNS_FILTRO debe ser una dirección como 1.1.1.3"
  if [[ -f $AGREGADOS ]]; then
    local linea
    while IFS= read -r linea; do
      case $linea in
        "sitio "*) SITIOS+=("${linea#sitio }");;
        "video "*) VIDEOS+=("${linea#video }");;
      esac
    done < "$AGREGADOS"
  fi
  local a s
  for a in "${ALUMNOS[@]}"; do
    [[ $a =~ ^[a-z][a-z0-9-]{0,30}$ ]] || fallo "Nombre de alumno no válido: '$a'"
    [[ $a != "$MAESTRO" ]] || fallo "'$a' no puede ser maestro y alumno a la vez"
    if id "$a" >/dev/null 2>&1 && (( $(id -u "$a") < 1000 )); then fallo "'$a' es una cuenta del sistema"; fi
  done
  for s in "${SITIOS[@]}"; do
    [[ ${s%%|*} =~ ^[A-Za-z0-9.-]+\.[A-Za-z]{2,}(/[A-Za-z0-9._~/%-]*)?$ ]] ||
      fallo "Sitio no válido: '${s%%|*}'. Escríbelo sin https:// ni espacios."
  done
  for s in "${VIDEOS[@]}"; do
    id_video "${s%%|*}" >/dev/null || fallo "Video no válido: '${s%%|*}'. Pega el enlace de un video o de una lista."
  done
  for a in "${APPS[@]}"; do
    [[ $a =~ ^[a-z0-9.+-]+\|[A-Za-z0-9._-]+\.desktop$ ]] || fallo "App no válida: '$a'"
  done
}

comprobar_sistema() {
  # shellcheck disable=SC1091
  . /etc/os-release
  [[ ${ID:-} == debian ]] || fallo "Este script es para Debian y esto es ${PRETTY_NAME:-desconocido}"
  [[ ${VERSION_ID:-} == 13 ]] || aviso "Se probó en Debian 13; aquí hay ${VERSION_ID:-otra versión}."
  local dm
  for dm in gdm3 sddm; do
    if [[ $(dpkg-query -W -f='${Status}' "$dm" 2>/dev/null) == *"ok installed" ]]; then
      fallo "Hay otro escritorio instalado ($dm). Instala Debian eligiendo solo Xfce, o sin escritorio."
    fi
  done
  [[ ! -L /home && ! -L /tmp && ! -L /var/tmp ]] || fallo "/home, /tmp o /var/tmp son enlaces; no sé protegerlos."
}

# ---------- Pasos ----------
usa_onlyoffice() { [[ " ${APPS[*]%%|*} " == *" onlyoffice-desktopeditors "* ]]; }

# Clave oficial de OnlyOffice, huella E09C A29F 6E17 8040 EF22  B409 8320 CA65 CB2D E8E5
repo_onlyoffice() {
  escribir /etc/apt/keyrings/onlyoffice.asc <<'X'
-----BEGIN PGP PUBLIC KEY BLOCK-----
Version: SKS 1.1.6
Comment: Hostname: keyserver.ubuntu.com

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
81hkBVJuWbhRoNnqaVckis0fsqCr
=5jvL
-----END PGP PUBLIC KEY BLOCK-----
X
  escribir /etc/apt/sources.list.d/onlyoffice.sources <<'X'
Types: deb
URIs: https://download.onlyoffice.com/repo/debian
Suites: squeeze
Components: main
Architectures: amd64 arm64
Signed-By: /etc/apt/keyrings/onlyoffice.asc
X
}

repo_brave() {
  local u=https://brave-browser-apt-release.s3.brave.com k=/usr/share/keyrings/brave-browser-archive-keyring.gpg
  if [[ ! -s $k ]]; then curl -fsS "$u/brave-browser-archive-keyring.gpg" | escribir "$k"; fi
  escribir /etc/apt/sources.list.d/brave-browser-release.sources <<X
Types: deb
URIs: $u
Suites: stable
Components: main
Architectures: amd64 arm64
Signed-By: $k
X
}

# OnlyOffice trae un navegador interno que se saltaría el filtro: se queda sin internet
red_onlyoffice() {
  escribir /etc/apparmor.d/pc-estudio-onlyoffice <<'X'
abi <abi/4.0>,

profile pc-estudio-onlyoffice /opt/onlyoffice/desktopeditors/{DesktopEditors,editors_helper} flags=(attach_disconnected) {
  file,
  capability,
  mount,
  umount,
  pivot_root,
  ptrace,
  signal,
  dbus,
  unix,
  userns,
  network unix,
  network netlink,
  # OnlyOffice usa un socket UDP local para saber si ya está abierto; TCP queda bloqueado
  network inet dgram,
  deny network inet stream,
  deny network inet6,
}
X
  if [[ -d /sys/kernel/security/apparmor && -d /run/systemd/system ]]; then
    apparmor_parser -r /etc/apparmor.d/pc-estudio-onlyoffice || aviso "OnlyOffice todavía tiene internet; revisa AppArmor"
  fi
}

paquetes() {
  paso "Programas"
  local lista=(
    sudo xserver-xorg lightdm lightdm-gtk-greeter xfce4-session xfce4-panel xfdesktop4 xfwm4
    xfce4-settings xfce4-notifyd xfce4-pulseaudio-plugin xfce4-helpers xfconf xfce4-terminal
    thunar gvfs dbus-x11 polkitd lxpolkit udisks2 network-manager network-manager-applet
    pipewire-audio pavucontrol xdg-utils xdg-user-dirs desktop-base
    fonts-noto-core fonts-noto-color-emoji elementary-xfce-icon-theme
    unattended-upgrades apparmor nftables python3 openssl zenity pkexec
  )
  if [[ $NAVEGADOR == chromium ]]; then lista+=(chromium-sandbox chromium-l10n); fi
  local a
  for a in "${APPS[@]}"; do lista+=("${a%%|*}"); done
  lista+=("${PAQUETES_EXTRA[@]}")
  if [[ $FIREFOX_MAESTRO == si ]]; then lista+=(firefox-esr); fi
  export DEBIAN_FRONTEND=noninteractive
  apt-get update
  apt-get install -y --no-install-recommends ca-certificates curl
  if usa_onlyoffice; then repo_onlyoffice; fi
  if [[ $NAVEGADOR == brave ]]; then repo_brave; fi
  apt-get update
  apt-get install -y --no-install-recommends "${lista[@]}"
  escribir /etc/apt/apt.conf.d/52pc-estudio <<X
// Actualizaciones de seguridad automáticas
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
Unattended-Upgrade::Origins-Pattern { "origin=debian squeeze,codename=squeeze"; "origin=Brave Software"; };
// /tmp no permite ejecutar, así que apt usa su propia carpeta
APT::ExtractTemplates::TempDir "$ESTADO/apt";
X
  mkdir -p "$ESTADO/apt"
  if usa_onlyoffice; then red_onlyoffice; fi
}

cuentas() {
  paso "Cuentas"
  groupadd -f "$G_ALUMNOS"; groupadd -f "$G_MAESTRO"
  usermod -aG "sudo,$G_MAESTRO" "$MAESTRO"
  info "$MAESTRO: administrador"
  local a g p1 p2
  for a in "${ALUMNOS[@]}"; do
    if ! id "$a" >/dev/null 2>&1; then
      useradd -m -s /bin/bash "$a"
      info "$a: cuenta creada"
    fi
    usermod -aG "$G_ALUMNOS" "$a"
    for g in sudo adm root disk docker lxd libvirt kvm wheel "$G_MAESTRO"; do
      if en_grupo "$a" "$g"; then gpasswd -d "$a" "$g" >/dev/null; info "$a: quitado del grupo $g"; fi
    done
    chmod 0700 "$(getent passwd "$a" | cut -d: -f6)"
    if [[ $(passwd -S "$a" | awk '{print $2}') != P ]]; then
      while :; do
        read -rsp "   Contraseña para $a: " p1; echo
        read -rsp "   Repítela: " p2; echo
        if [[ -n $p1 && $p1 == "$p2" ]]; then break; fi
        aviso "Están vacías o no coinciden. Otra vez."
      done
      printf '%s:%s\n' "$a" "$p1" | chpasswd
    fi
  done
  # Quien ya no esté en la lista conserva las restricciones; solo se avisa.
  for a in $(getent group "$G_ALUMNOS" | cut -d: -f4 | tr ',' ' '); do
    [[ " ${ALUMNOS[*]} " == *" $a "* ]] || aviso "$a ya no está en ALUMNOS, pero su cuenta sigue activa."
  done
  # Sin consolas de texto (Ctrl+Alt+F2) ni SSH para alumnos
  if ! grep -q "notingroup $G_ALUMNOS" /etc/pam.d/login; then
    { echo "auth requisite pam_succeed_if.so quiet user notingroup $G_ALUMNOS"; cat /etc/pam.d/login; } |
      escribir /etc/pam.d/login
  fi
  echo "DenyGroups $G_ALUMNOS" | escribir /etc/ssh/sshd_config.d/pc-estudio.conf
  # Sin tareas programadas propias
  printf '%s\n' root "$MAESTRO" | escribir /etc/cron.allow
  printf '%s\n' root "$MAESTRO" | escribir /etc/at.allow
}

# Añade noexec,nosuid,nodev a un punto de montaje en fstab
fstab_noexec() { # DESTINO LINEA_SI_NO_EXISTE  (lee y escribe $1=archivo)
  local archivo=$1 destino=$2 nueva=$3
  if awk -v d="$destino" '$1 !~ /^#/ && $2==d {x=1} END{exit !x}' "$archivo"; then
    awk -v d="$destino" '
      $1 !~ /^#/ && $2==d {
        n=split($4,o,","); r=""
        for(i=1;i<=n;i++) if(o[i]!="exec"&&o[i]!="suid"&&o[i]!="dev"&&o[i]!="noexec"&&o[i]!="nosuid"&&o[i]!="nodev") r=r o[i] ","
        $4=r "noexec,nosuid,nodev"
      } {print}' "$archivo" > "$archivo.n"
    mv "$archivo.n" "$archivo"
  else
    printf '%s\n' "$nueva" >> "$archivo"
  fi
}

sin_ejecutar() {
  paso "Carpetas sin permiso de ejecución"
  local t; t=$(mktemp -d)
  cp /etc/fstab "$t/fstab"
  [[ -z $(tail -c1 "$t/fstab") ]] || echo >> "$t/fstab"
  local o=noexec,nosuid,nodev
  fstab_noexec "$t/fstab" /home    "/home /home none bind,$o 0 0"
  fstab_noexec "$t/fstab" /var/tmp "/var/tmp /var/tmp none bind,$o 0 0"
  fstab_noexec "$t/fstab" /tmp     "tmpfs /tmp tmpfs mode=1777,size=50%,$o 0 0"
  fstab_noexec "$t/fstab" /dev/shm "tmpfs /dev/shm tmpfs mode=1777,$o 0 0"
  if ! cmp -s "$t/fstab" /etc/fstab; then
    escribir /etc/fstab < "$t/fstab"
  fi
  rm -rf "$t"
  escribir /etc/systemd/system/user-runtime-dir@.service.d/pc-estudio.conf <<'X'
[Service]
ExecStartPost=/usr/bin/mount -o remount,noexec,nosuid,nodev /run/user/%i
X
  escribir /etc/udisks2/mount_options.conf <<'X'
[defaults]
defaults=noexec,nosuid,nodev
allow=noexec,nosuid,nodev,atime,noatime,nodiratime,relatime,strictatime,lazytime,ro,rw,sync,dirsync,noload
X
  info "/home, /tmp, /var/tmp, /dev/shm y /run/user (al reiniciar)"
}

red() {
  paso "Red de los alumnos"
  local a reglas="" usuarios=""
  for a in $(getent group "$G_ALUMNOS" | cut -d: -f4 | tr ',' ' '); do usuarios+="$(id -u "$a"), "; done
  if [[ -n $DNS_FILTRO ]]; then
    # Toda consulta DNS de un alumno termina en el filtro, diga lo que diga la red
    reglas="table ip pc_estudio_dns {
  chain salida {
    type nat hook output priority dstnat; policy accept;
    meta skuid { $usuarios} ip daddr != 127.0.0.0/8 udp dport 53 dnat to $DNS_FILTRO
    meta skuid { $usuarios} ip daddr != 127.0.0.0/8 tcp dport 53 dnat to $DNS_FILTRO
  }
}
table inet pc_estudio {
  chain salida {
    type filter hook output priority filter; policy accept;
    meta skuid { $usuarios} meta nfproto ipv6 meta l4proto { tcp, udp } th dport 53 reject
    meta skuid { $usuarios} meta l4proto { tcp, udp } th dport 853 reject
    meta skuid { $usuarios} udp dport 443 reject
  }
}"
  else
    reglas="table inet pc_estudio {
  chain salida {
    type filter hook output priority filter; policy accept;
    meta skuid { $usuarios} udp dport 443 reject
  }
}"
  fi
  escribir /etc/pc-estudio-red.nft <<X
#!/usr/sbin/nft -f
table ip pc_estudio_dns
delete table ip pc_estudio_dns
table inet pc_estudio
delete table inet pc_estudio
$reglas
X
  escribir /etc/systemd/system/pc-estudio-red.service <<'X'
[Unit]
Description=Reglas de red de la PC de estudio
Before=network-pre.target display-manager.service
Wants=network-pre.target
After=nftables.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/sbin/nft -f /etc/pc-estudio-red.nft

[Install]
WantedBy=multi-user.target
X
  systemctl enable pc-estudio-red.service >/dev/null 2>&1
  if [[ -d /run/systemd/system ]]; then systemctl daemon-reload; systemctl restart pc-estudio-red.service; fi
  info "Filtro DNS: ${DNS_FILTRO:-ninguno}"
}

permisos_admin() {
  paso "Instalaciones y USB"
  local usb=""
  if [[ $USB_ALUMNOS != si ]]; then usb='"org.freedesktop.udisks2.",'; fi
  escribir /etc/polkit-1/rules.d/10-pc-estudio.rules <<X
// Los alumnos no pueden instalar, tocar servicios ni montar discos.
polkit.addRule(function(action, subject) {
    if (!subject.isInGroup("$G_ALUMNOS")) return polkit.Result.NOT_HANDLED;
    var no = [$usb
              "org.freedesktop.packagekit.", "org.freedesktop.Flatpak.", "io.snapcraft.",
              "org.freedesktop.systemd1.", "org.freedesktop.policykit.exec",
              "org.freedesktop.accounts.", "org.freedesktop.timedate1.",
              "org.freedesktop.NetworkManager.settings.modify.system"];
    for (var i = 0; i < no.length; i++)
        if (action.id.indexOf(no[i]) === 0) return polkit.Result.NO;
    return polkit.Result.NOT_HANDLED;
});
X
  info "Memorias USB para alumnos: $USB_ALUMNOS"
}

quitar_bloqueos() {
  [[ -f $ESTADO/permisos ]] || return 0
  local modo dueno grupo f
  while read -r modo dueno grupo f; do
    dpkg-statoverride --remove "$f" >/dev/null 2>&1 || true
    if [[ -e $f ]]; then chown "$dueno:$grupo" "$f"; chmod "$modo" "$f"; fi
  done < "$ESTADO/permisos"
  rm -f "$ESTADO/permisos"
}

bloquear_programas() {
  paso "Programas solo para ti"
  quitar_bloqueos
  local f r n=0
  for f in "${SOLO_MAESTRO[@]}"; do
    [[ -e $f ]] || continue
    r=$(readlink -f "$f")
    case $r in /usr/bin/?*|/usr/sbin/?*|/usr/lib/?*|/opt/?*|/usr/games/?*) ;; *) aviso "$f fuera de las carpetas de programas; lo salto"; continue;; esac
    # Un enlace a un intérprete compartido (python, sh…) rompería el sistema
    case $r in */python3*|*/perl*|*/bash|*/dash|*/busybox) aviso "$f apunta a $r; lo salto"; continue;; esac
    if dpkg-statoverride --list "$r" >/dev/null 2>&1; then aviso "$r ya tenía permisos especiales; lo salto"; continue; fi
    stat -c '%a %U %G %n' "$r" >> "$ESTADO/permisos"
    dpkg-statoverride --update --add root "$G_MAESTRO" 0750 "$r"
    n=$((n+1))
  done
  info "$n programas bloqueados para alumnos"
}

escritorio() {
  paso "Escritorio del alumno"
  local a i=1 ids="" plugins="" d X=$XDG/xfce4/xfconf/xfce-perchannel-xml
  for a in "${APPS[@]}"; do
    d=${a##*|}
    if [[ ! -f /usr/share/applications/$d ]]; then aviso "No existe $d; no tendrá botón"; continue; fi
    ids+="<value type=\"int\" value=\"$i\"/>"
    plugins+="    <property name=\"plugin-$i\" type=\"string\" value=\"launcher\"><property name=\"items\" type=\"array\"><value type=\"string\" value=\"$d\"/></property></property>"$'\n'
    i=$((i+1))
  done
  ids+="<value type=\"int\" value=\"89\"/>"
  plugins+="    <property name=\"plugin-89\" type=\"string\" value=\"launcher\"><property name=\"items\" type=\"array\"><value type=\"string\" value=\"$BOTON\"/></property></property>"$'\n'
  for a in 90 91 92 93 94 95; do ids+="<value type=\"int\" value=\"$a\"/>"; done
  # locked="*": el alumno no puede cambiar estos ajustes
  escribir "$X/xfce4-panel.xml" <<X
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-panel" version="1.0" locked="*" unlocked="root">
  <property name="configver" type="int" value="2"/>
  <property name="panels" type="array">
    <value type="int" value="1"/>
    <property name="panel-1" type="empty">
      <property name="position" type="string" value="p=8;x=0;y=0"/>
      <property name="length" type="uint" value="100"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="size" type="uint" value="44"/>
      <property name="icon-size" type="uint" value="32"/>
      <property name="plugin-ids" type="array">$ids</property>
    </property>
  </property>
  <property name="plugins" type="empty">
$plugins    <property name="plugin-90" type="string" value="separator"/>
    <property name="plugin-91" type="string" value="tasklist"/>
    <property name="plugin-92" type="string" value="separator">
      <property name="expand" type="bool" value="true"/><property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-93" type="string" value="systray"/>
    <property name="plugin-94" type="string" value="clock"/>
    <property name="plugin-95" type="string" value="actions">
      <property name="appearance" type="uint" value="0"/>
      <property name="items" type="array">
        <value type="string" value="+lock-screen"/><value type="string" value="+logout"/>
        <value type="string" value="+restart"/><value type="string" value="+shutdown"/>
      </property>
    </property>
  </property>
</channel>
X
  escribir "$X/xfce4-desktop.xml" <<'X'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-desktop" version="1.0" locked="*" unlocked="root">
  <property name="desktop-menu" type="empty"><property name="show" type="bool" value="false"/></property>
  <property name="windowlist-menu" type="empty"><property name="show" type="bool" value="false"/></property>
  <property name="desktop-icons" type="empty"><property name="style" type="int" value="0"/></property>
</channel>
X
  local nav=${NAV_APP##*|} oo=onlyoffice-desktopeditors.desktop
  {
    printf '%s\n' "[Default Applications]" "application/pdf=atril.desktop"
    for a in x-scheme-handler/http x-scheme-handler/https text/html; do echo "$a=$nav"; done
    if usa_onlyoffice; then
      for a in msword vnd.openxmlformats-officedocument.wordprocessingml.document vnd.ms-excel \
        vnd.openxmlformats-officedocument.spreadsheetml.sheet vnd.ms-powerpoint \
        vnd.openxmlformats-officedocument.presentationml.presentation; do echo "application/$a=$oo"; done
    fi
  } | escribir "$XDG/mimeapps.list"
  # Solo atajos inofensivos: sin terminal, sin "Ejecutar" y sin menú
  escribir "$X/xfce4-keyboard-shortcuts.xml" <<'X'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-keyboard-shortcuts" version="1.0" locked="*" unlocked="root">
  <property name="commands" type="empty">
    <property name="custom" type="empty">
      <property name="override" type="bool" value="true"/>
      <property name="&lt;Primary&gt;&lt;Alt&gt;l" type="string" value="xflock4"/>
      <property name="&lt;Primary&gt;&lt;Alt&gt;Delete" type="string" value="xfce4-session-logout"/>
    </property>
  </property>
  <property name="xfwm4" type="empty">
    <property name="custom" type="empty">
      <property name="override" type="bool" value="true"/>
      <property name="&lt;Alt&gt;Tab" type="string" value="cycle_windows_key"/>
      <property name="&lt;Alt&gt;&lt;Shift&gt;Tab" type="string" value="cycle_reverse_windows_key"/>
      <property name="&lt;Alt&gt;F4" type="string" value="close_window_key"/>
      <property name="&lt;Alt&gt;F10" type="string" value="maximize_window_key"/>
      <property name="&lt;Super&gt;Left" type="string" value="tile_left_key"/>
      <property name="&lt;Super&gt;Right" type="string" value="tile_right_key"/>
      <property name="Escape" type="string" value="cancel_key"/>
      <property name="Left" type="string" value="left_key"/>
      <property name="Right" type="string" value="right_key"/>
      <property name="Up" type="string" value="up_key"/>
      <property name="Down" type="string" value="down_key"/>
    </property>
  </property>
</channel>
X
  escribir /etc/X11/Xsession.d/45pc-estudio <<X
# Aplica el escritorio restringido solo a los alumnos
if id -nG | tr ' ' '\n' | grep -qx $G_ALUMNOS; then
    XDG_CONFIG_DIRS=$XDG:/etc/xdg
    export XDG_CONFIG_DIRS
fi
X
  # Brave no muestra su bienvenida (bloqueada) la primera vez, sino la página de inicio
  if [[ $NAVEGADOR == brave ]]; then
    for a in "${ALUMNOS[@]}"; do
      # shellcheck disable=SC2016
      runuser -u "$a" -- env HOME="$(getent passwd "$a" | cut -d: -f6)" sh -c \
        'd="$HOME/.config/BraveSoftware/Brave-Browser"; mkdir -p "$d" && touch "$d/First Run"'
    done
  fi
  # Xfce copia cada botón a la carpeta del alumno y anota el cambio. Como no puede cambiar la
  # barra, lo reintentaría sin parar: se dejan ya copiados.
  local casa n b botones=()
  for a in "${APPS[@]}"; do
    if [[ -f /usr/share/applications/${a##*|} ]]; then botones+=("${a##*|}"); fi
  done
  for a in "${ALUMNOS[@]}"; do
    casa=$(getent passwd "$a" | cut -d: -f6); n=0
    for b in "${botones[@]}" "$BOTON"; do
      n=$((n+1)); if [[ $b == "$BOTON" ]]; then n=89; fi
      runuser -u "$a" -- mkdir -p "$casa/.config/xfce4/panel/launcher-$n"
      runuser -u "$a" -- cp "/usr/share/applications/$b" "$casa/.config/xfce4/panel/launcher-$n/$b"
    done
  done
  # Una sola sesión disponible: Xfce en X11
  if [[ -f /usr/share/xsessions/xfce.desktop ]]; then
    escribir "$XDG/sesiones/xfce.desktop" < /usr/share/xsessions/xfce.desktop
  else
    fallo "No encuentro la sesión de Xfce"
  fi
  escribir /etc/lightdm/lightdm.conf.d/50-pc-estudio.conf <<X
[LightDM]
sessions-directory=$XDG/sesiones

[Seat:*]
user-session=xfce
allow-guest=false
greeter-hide-users=false
X
  echo /usr/sbin/lightdm | escribir /etc/X11/default-display-manager
  if [[ -d /run/systemd/system ]]; then
    systemctl enable lightdm >/dev/null 2>&1 || true
    systemctl set-default graphical.target >/dev/null
  fi
  info "$((i-1)) apps en la barra"
}

json_lista() { local s c=""; for s in "$@"; do printf '%s\n    "%s"' "$c" "$s"; c=,; done; }
escapar_html() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g' <<<"$1"; }

# Extensión obligatoria: a todo video de YouTube insertado le pide solo recomendaciones
# de su mismo canal (rel=0). Se empaqueta aquí, con una clave propia de esta PC.
extension() {
  local d=$COMPARTIDO/extension clave=$ESTADO/extension.pem
  escribir "$d/manifest.json" <<'X'
{
  "manifest_version": 3,
  "name": "PC de estudio",
  "version": "1.0",
  "description": "Limita las recomendaciones de los videos insertados a su mismo canal.",
  "permissions": ["declarativeNetRequestWithHostAccess"],
  "host_permissions": ["<all_urls>"],
  "declarative_net_request": {"rule_resources": [{"id": "youtube", "enabled": true, "path": "youtube.json"}]}
}
X
  escribir "$d/youtube.json" <<'X'
[{
  "id": 1,
  "action": {"type": "redirect", "redirect": {"transform": {"queryTransform": {"addOrReplaceParams": [{"key": "rel", "value": "0"}]}}}},
  "condition": {"urlFilter": "/embed/", "requestDomains": ["youtube.com", "youtube-nocookie.com"], "resourceTypes": ["sub_frame"]}
}]
X
  [[ -s $clave ]] || (umask 077; openssl genrsa -out "$clave" 2048 2>/dev/null)
  mkdir -p "$COMPARTIDO/web/ext"
  # Imprime el identificador de la extensión
  python3 -I - "$d" "$clave" "$COMPARTIDO/web/ext" "http://127.0.0.1:$PUERTO/ext" <<'X'
import hashlib, io, json, pathlib, struct, subprocess, sys, zipfile
origen, clave, destino, url = pathlib.Path(sys.argv[1]), sys.argv[2], pathlib.Path(sys.argv[3]), sys.argv[4]

def varint(n):
    r = b""
    while n > 127:
        r += bytes([n & 127 | 128]); n >>= 7
    return r + bytes([n])

def campo(num, datos):
    return varint(num << 3 | 2) + varint(len(datos)) + datos

z = io.BytesIO()
with zipfile.ZipFile(z, "w") as f:
    for a in sorted(origen.iterdir()):
        f.writestr(zipfile.ZipInfo(a.name), a.read_bytes())
publica = subprocess.run(["openssl", "rsa", "-in", clave, "-pubout", "-outform", "DER"], check=True, capture_output=True).stdout
huella = hashlib.sha256(publica).digest()[:16]
firmado = campo(1, huella)
mensaje = b"CRX3 SignedData\0" + struct.pack("<I", len(firmado)) + firmado + z.getvalue()
firma = subprocess.run(["openssl", "dgst", "-sha256", "-sign", clave], input=mensaje, check=True, capture_output=True).stdout
cabecera = campo(2, campo(1, publica) + campo(2, firma)) + campo(10000, firmado)
(destino / "pc-estudio.crx").write_bytes(b"Cr24" + struct.pack("<II", 3, len(cabecera)) + cabecera + z.getvalue())
ident = "".join(chr(97 + int(c, 16)) for c in huella.hex())
version = json.loads((origen / "manifest.json").read_text())["version"]
(destino / "actualizar.xml").write_text(f"""<?xml version='1.0' encoding='UTF-8'?>
<gupdate xmlns='http://www.google.com/update2/response' protocol='2.0'>
  <app appid='{ident}'><updatecheck codebase='{url}/pc-estudio.crx' version='{version}'/></app>
</gupdate>
""")
print(ident)
X
}

pagina() { # pagina ARCHIVO TÍTULO  (cuerpo por la entrada estándar)
  escribir "$1" <<X
<!doctype html>
<html lang="es"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>$2</title>
<style>
  body{font:18px/1.5 "Noto Sans",sans-serif;background:#f4f1ea;color:#23302b;margin:0;padding:8vh 24px 24px}
  main{max-width:900px;margin:auto} h1{font-size:34px;margin:0 0 4px}
  nav{display:grid;grid-template-columns:repeat(auto-fill,minmax(230px,1fr));gap:14px;margin-top:28px}
  nav a{background:#fff;border:1px solid #cfd6cf;border-radius:10px;padding:20px;font-weight:600;text-decoration:none}
  nav a:hover,nav a:focus{border-color:#1c5a45;outline:2px solid #1c5a45} a{color:#1c5a45}
  nav a.v{background:#1c5a45;color:#fff}
  iframe{width:100%;aspect-ratio:16/9;border:0;border-radius:10px;background:#000;margin-top:16px}
</style>
<main>
$(cat)
</main></html>
X
}

videos() {
  local s t ruta n=0 enlaces=""
  rm -f "$COMPARTIDO"/web/v*.html
  for s in "${VIDEOS[@]}"; do
    n=$((n+1)); ruta=$(id_video "${s%%|*}")
    t="Video $n"; if [[ $s == *"|"* ]]; then t=$(escapar_html "${s#*|}"); fi
    # Sin allow-popups: los clics hacia youtube.com no abren nada
    pagina "$COMPARTIDO/web/v$n.html" "$t" <<X
<a href="index.html">Todos los videos</a>
<h1>$t</h1>
<iframe src="https://www.youtube-nocookie.com/embed/${ruta/%\?/?rel=0}" title="$t" allowfullscreen
  allow="fullscreen; encrypted-media" referrerpolicy="strict-origin-when-cross-origin"
  sandbox="allow-scripts allow-same-origin allow-presentation"></iframe>
X
    enlaces+="    <a href=\"v$n.html\">$t</a>"$'\n'
  done
  pagina "$COMPARTIDO/web/index.html" "Videos de la tarea" <<X
<h1>Videos de la tarea</h1><p><a href="http://127.0.0.1:$PUERTO/inicio.html">Volver a los sitios</a></p>
  <nav>
$enlaces  </nav>
X
  # YouTube exige que la página venga de un servidor, así que uno local entrega estos archivos
  escribir /etc/systemd/system/pc-estudio-web.service <<X
[Unit]
Description=Páginas locales de la PC de estudio

[Service]
ExecStart=/usr/bin/python3 -I -m http.server $PUERTO --bind 127.0.0.1 --directory $COMPARTIDO/web
DynamicUser=yes
ProtectHome=yes
ProtectSystem=strict
PrivateDevices=yes
NoNewPrivileges=yes
Restart=on-failure

[Install]
WantedBy=multi-user.target
X
  systemctl enable pc-estudio-web.service >/dev/null 2>&1
  if [[ -d /run/systemd/system ]]; then systemctl daemon-reload; systemctl restart pc-estudio-web.service; fi
  info "$n videos o listas"
}

web() {
  paso "Filtro web de $NAVEGADOR"
  local brave=""
  if [[ $NAVEGADOR == brave ]]; then
    brave=',
  "TorDisabled": true,
  "BraveRewardsDisabled": true,
  "BraveWalletDisabled": true,
  "BraveVPNDisabled": true,
  "BraveNewsDisabled": true,
  "BraveTalkDisabled": true,
  "BraveAIChatEnabled": false,
  "BraveWaybackMachineEnabled": false,
  "BravePlaylistEnabled": false,
  "BraveWebDiscoveryEnabled": false,
  "BraveP3AEnabled": false,
  "BraveStatsPingEnabled": false,
  "MetricsReportingEnabled": false'
  fi
  local s sitio nombre permitidos=() enlaces="" inicio="http://127.0.0.1:$PUERTO/inicio.html"
  if ((${#VIDEOS[@]})); then enlaces+="    <a class=\"v\" href=\"index.html\">Videos de la tarea</a>"$'\n'; fi
  for s in "${SITIOS[@]}"; do
    sitio=${s%%|*}
    permitidos+=("$sitio")
    if [[ $sitio =~ ^(www\.|m\.)?(youtube\.com|youtu\.be)(/|$) ]]; then aviso "Permitir YouTube abre todo el sitio, no solo la tarea."; fi
    if [[ $s == *"|"* ]]; then
      nombre=$(escapar_html "${s#*|}")
      enlaces+="    <a href=\"https://$sitio\">$nombre</a>"$'\n'
    fi
  done
  permitidos+=("127.0.0.1:$PUERTO")
  # La política también se aplica a lo insertado dentro de otras páginas
  if [[ $YOUTUBE_INSERTADO == si ]]; then
    permitidos+=("www.youtube.com/embed" "www.youtube-nocookie.com/embed")
  else
    for s in "${VIDEOS[@]}"; do
      sitio=$(id_video "${s%%|*}"); permitidos+=("www.youtube-nocookie.com/embed/${sitio%\?}")
    done
  fi
  pagina "$COMPARTIDO/web/inicio.html" "Inicio" <<X
<h1>Sitios para estudiar</h1><p>Los demás sitios están bloqueados. Si necesitas otro, pídelo.</p>
  <nav>
$enlaces  </nav>
X
  videos
  local ext; ext="\"$(extension);http://127.0.0.1:$PUERTO/ext/actualizar.xml\""
  if [[ -s /opt/monito/monito.crx ]]; then ext+=", \"$MONITO_EXT;file:///opt/monito/extension.xml\""; fi
  escribir "$BASE" <<X
{
  "URLBlocklist": ["*", "javascript://*", "view-source:*", "chrome://flags", "chrome://dino", "chrome://welcome"],
  "URLAllowlist": [$(json_lista "${permitidos[@]}")
  ],
  "HomepageLocation": "$inicio",
  "HomepageIsNewTabPage": false,
  "ShowHomeButton": true,
  "NewTabPageLocation": "$inicio",
  "RestoreOnStartup": 4,
  "RestoreOnStartupURLs": ["$inicio"],
  "ExtensionInstallBlocklist": ["*"],
  "ExtensionInstallForcelist": [$ext],
  "NativeMessagingBlocklist": ["*"],
  "NativeMessagingAllowlist": ["mx.monito.puente"],
  "DeveloperToolsAvailability": 2,
  "IncognitoModeAvailability": 1,
  "BrowserGuestModeEnabled": false,
  "BrowserAddPersonEnabled": false,
  "BrowserSignin": 0,
  "SyncDisabled": true,
  "ProxyMode": "direct",
  "DnsOverHttpsMode": "off",
  "BuiltInDnsClientEnabled": false,
  "QuicAllowed": false,
  "SafeBrowsingProtectionLevel": 1,
  "DownloadRestrictions": 1,
  "AlwaysOpenPdfExternally": true,
  "SearchSuggestEnabled": false,
  "DefaultSearchProviderEnabled": false,
  "AllowDinosaurEasterEgg": false,
  "TranslateEnabled": false,
  "BookmarkBarEnabled": false,
  "BackgroundModeEnabled": false,
  "PromotionalTabsEnabled": false,
  "DefaultBrowserSettingEnabled": false$brave
}
X
  printf '%s\n' "${SITIOS_DESCANSO[@]}" | python3 -I -c 'import json, sys; print(json.dumps(sys.stdin.read().split()))' |
    escribir /etc/pc-estudio/descanso.json
  servicio_sitios
  info "${#SITIOS[@]} sitios permitidos; el resto bloqueado"
}

# Instala la app del monito si su carpeta "monito-app" está junto a este script
monito() {
  local d="" a orden=()
  for a in "$AQUI/monito-app" "$AQUI/../monito-app"; do if [[ -f $a/instalar.sh ]]; then d=$a; break; fi; done
  if [[ $MONITO != si || -z $d ]]; then
    if [[ $MONITO == si && ! -d /opt/monito ]]; then paso "Monito"; info "No encontré la carpeta monito-app junto al script; sigo sin la app."; fi
    return 0
  fi
  paso "Monito"
  for a in "${ALUMNOS[@]}"; do orden+=(--alumno "$a"); done
  bash "$d/instalar.sh" --instalar "${orden[@]}" --maestro "$MAESTRO"
  escribir "$HERRAMIENTAS/monito-instalar.sh" 0755 < "$d/instalar.sh"
}

# Escribe la política de Brave: la lista base más lo que la app abra por un rato
servicio_sitios() {
  id "$U_MONITO" >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin "$U_MONITO"
  respaldar "$POLITICA"; mkdir -p "$(dirname "$POLITICA")"
  escribir "$HERRAMIENTAS/sitios.py" 0755 <<'X'
#!/usr/bin/python3 -I
"""Abre sitios por tiempo limitado a pedido de la app del monito.

Solo el usuario "monito" (y root) puede hablarle. Lo abierto vive en memoria: se cierra al
vencer, al reiniciar o si el servicio de la app se detiene.
"""
import grp, json, os, pwd, re, selectors, signal, socket, struct, subprocess, sys, tempfile, time
from urllib.parse import parse_qsl, urlsplit

POLITICA, BASE, DESCANSO, SOCKET, USUARIO, SERVICIO = sys.argv[1:7]
MAX_DESCANSO, MAX_ENLACE, MAX_ENLACES = 15, 240, 40
YOUTUBE = re.compile(r"(^|\.)(youtube\.com|youtu\.be|youtube-nocookie\.com)$")


class Rechazo(Exception):
    pass


def leer(ruta):
    with open(ruta, encoding="utf-8") as f:
        return json.load(f)


def partes(url):
    if not isinstance(url, str) or len(url) > 4000:
        raise Rechazo("Dirección no válida")
    try:
        u = urlsplit(url)
        host = (u.hostname or "").rstrip(".").encode("idna").decode().lower()
        puerto = u.port
    except ValueError:
        raise Rechazo("Dirección no válida")
    if u.scheme not in ("http", "https") or not host:
        raise Rechazo("Dirección no válida")
    return host, puerto, u.path or "/", parse_qsl(u.query, keep_blank_values=True)


def coincide(filtro, url):
    """Misma regla que URLAllowlist, para los filtros que usa este programa."""
    host, puerto, ruta, consulta = partes(url)
    f = urlsplit("//" + filtro)
    if f.port and f.port != puerto:
        return False
    if host != f.hostname and not host.endswith("." + f.hostname):
        return False
    if not ruta.startswith(f.path):
        return False
    for clave, valor in parse_qsl(f.query):
        valores = [v for c, v in consulta if c == clave]
        if not valores or any(v != valor for v in valores):
            return False
    return True


def filtros_enlace(url):
    host, _, ruta, consulta = partes(url)
    if YOUTUBE.search(host):
        # De YouTube, solo el video exacto
        ident = dict(consulta).get("v") or ruta.rstrip("/").rsplit("/", 1)[-1]
        if not re.fullmatch(r"[A-Za-z0-9_-]{11}", ident):
            raise Rechazo("De YouTube solo se abre un video")
        return [f"youtube.com/watch?v={ident}", f"youtu.be/{ident}"]
    host = host.removeprefix("www.")
    if not re.fullmatch(r"([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z][a-z0-9-]*[a-z0-9]", host):
        raise Rechazo("Dirección no válida")
    if re.fullmatch(r"(com|org|net|gob|edu|ac|co)\.[a-z]{2}", host):
        raise Rechazo("Dirección demasiado amplia")
    return [host]


class Sitios:
    def __init__(self):
        self.hasta_descanso = 0.0
        self.enlaces = {}  # filtro -> cuándo vence
        self.escrito = None
        self.reavisos = []
        self.vuelta = 0
        self.arranque = None

    def temporales(self):
        extra = list(self.enlaces)
        if self.hasta_descanso:
            extra += leer(DESCANSO)
        return extra

    def lista(self):
        return leer(BASE)["URLAllowlist"] + self.temporales()

    def aplicar(self, reaviso=False):
        politica = leer(BASE)
        # Si el cambio llega mientras Brave se está abriendo, Brave lo ignora hasta que haya
        # otro distinto. Una entrada inofensiva que cambia permite volver a avisarle.
        politica["URLAllowlist"] = list(dict.fromkeys(self.lista())) + [f"aviso-{self.vuelta}.invalid"]
        texto = json.dumps(politica, ensure_ascii=False, indent=2) + "\n"
        if texto == self.escrito and os.path.exists(POLITICA):
            return
        # El temporal va fuera de la carpeta: Brave lee todo lo que haya en ella
        carpeta = os.path.dirname(os.path.dirname(POLITICA))
        fd, tmp = tempfile.mkstemp(dir=carpeta)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(texto)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, 0o644)
        os.replace(tmp, POLITICA)
        self.escrito = texto
        if not reaviso:
            self.reavisos = [time.monotonic() + s for s in (8, 25)]

    def app_activa(self):
        """Identificador del arranque actual de la app; cambia si se reinicia."""
        r = subprocess.run(["/usr/bin/systemctl", "show", "-p", "ActiveState,InvocationID", SERVICIO],
                           capture_output=True, text=True)
        datos = dict(x.split("=", 1) for x in r.stdout.splitlines() if "=" in x)
        return datos.get("InvocationID") if datos.get("ActiveState") == "active" else None

    def revisar(self):
        """Cierra lo vencido, y todo si la app ya no está."""
        if self.reavisos and self.reavisos[0] <= time.monotonic():
            self.reavisos.pop(0)
            self.vuelta = (self.vuelta + 1) % 1000
            self.aplicar(reaviso=True)
        if not self.hasta_descanso and not self.enlaces:
            return
        ahora = time.monotonic()
        if self.app_activa() != self.arranque:
            self.hasta_descanso, self.enlaces = 0.0, {}
        if self.hasta_descanso and self.hasta_descanso <= ahora:
            self.hasta_descanso = 0.0
        self.enlaces = {f: t for f, t in self.enlaces.items() if t > ahora}
        self.aplicar()

    def proximo(self):
        plazos = [t for t in (self.hasta_descanso, *self.enlaces.values()) if t]
        if plazos:
            plazos.append(time.monotonic() + 3)  # para notar si la app se detuvo
        plazos += self.reavisos[:1]
        return max(0.05, min(plazos) - time.monotonic()) if plazos else None

    def minutos(self, p, tope):
        m = p.get("minutos")
        if isinstance(m, bool) or not isinstance(m, (int, float)) or not 0 < m <= tope:
            raise Rechazo(f"Los minutos van de 1 a {tope}")
        return m * 60

    def atender(self, p):
        self.revisar()
        op = p.get("op") if isinstance(p, dict) else None
        if op == "permitido":
            url = p.get("url")
            partes(url)
            return {"ok": True, "permitido": any(coincide(f, url) for f in self.lista())}
        if op == "fin_descanso":
            self.hasta_descanso = 0.0
            self.aplicar()
            return {"ok": True}
        if op not in ("descanso", "enlace"):
            raise Rechazo("Operación desconocida")
        self.arranque = self.app_activa()
        if not self.arranque:
            raise Rechazo("La app no está activa")
        if op == "descanso":
            dura = self.minutos(p, MAX_DESCANSO)
            self.hasta_descanso = time.monotonic() + dura
        else:
            dura = self.minutos(p, MAX_ENLACE)
            nuevos = filtros_enlace(p.get("url"))
            if len(self.enlaces) + len(nuevos) > MAX_ENLACES:
                raise Rechazo("Hay demasiados enlaces abiertos")
            for f in nuevos:
                self.enlaces[f] = time.monotonic() + dura
        self.aplicar()
        return {"ok": True, "hasta": int(time.time() + dura)}


def responder(sitios, con, permitidos):
    con.settimeout(2)
    _, uid, _ = struct.unpack("3i", con.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12))
    if uid not in permitidos:
        return
    datos = b""
    while b"\n" not in datos and len(datos) < 8192:
        trozo = con.recv(4096)
        if not trozo:
            break
        datos += trozo
    try:
        r = sitios.atender(json.loads(datos.split(b"\n", 1)[0]))
    except Rechazo as e:
        r = {"ok": False, "error": str(e)}
    except (ValueError, RecursionError):
        r = {"ok": False, "error": "Mensaje no válido"}
    con.sendall(json.dumps(r, ensure_ascii=False).encode() + b"\n")


def main():
    sitios = Sitios()
    sitios.aplicar()  # al arrancar no queda nada abierto
    if os.path.exists(SOCKET):
        os.unlink(SOCKET)
    srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    os.umask(0o177)
    srv.bind(SOCKET)
    os.chown(SOCKET, 0, grp.getgrnam(USUARIO).gr_gid)
    os.chmod(SOCKET, 0o660)
    srv.listen(8)
    permitidos = {0, pwd.getpwnam(USUARIO).pw_uid}
    aviso_r, aviso_w = os.pipe()
    os.set_blocking(aviso_w, False)
    signal.signal(signal.SIGHUP, lambda *_: None)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    signal.set_wakeup_fd(aviso_w)
    sel = selectors.DefaultSelector()
    sel.register(srv, selectors.EVENT_READ)
    sel.register(aviso_r, selectors.EVENT_READ)
    subprocess.run(["/usr/bin/systemd-notify", "--ready"])
    try:
        while True:
            for clave, _ in sel.select(sitios.proximo()):
                if clave.fileobj is srv:
                    con, _ = srv.accept()
                    with con:
                        try:
                            responder(sitios, con, permitidos)
                        except OSError as e:
                            print("Conexión:", e, file=sys.stderr)
                else:  # SIGHUP: cambió la lista base
                    os.read(aviso_r, 64)
                    sitios.aplicar()
            sitios.revisar()
    finally:
        sitios.hasta_descanso, sitios.enlaces = 0.0, {}
        sitios.aplicar()


main()
X
  escribir /etc/systemd/system/pc-estudio-sitios.service <<X
[Unit]
Description=Sitios por tiempo limitado de la PC de estudio
Before=display-manager.service

[Service]
Type=notify
NotifyAccess=all
ExecStart=$HERRAMIENTAS/sitios.py $POLITICA $BASE /etc/pc-estudio/descanso.json $SOCKET $U_MONITO $U_MONITO.service
ExecReload=/bin/kill -HUP \$MAINPID
RuntimeDirectory=pc-estudio
RuntimeDirectoryMode=0755
Restart=always
RestartSec=1
ProtectHome=yes
ProtectSystem=strict
ReadWritePaths=$(dirname "$(dirname "$POLITICA")")
PrivateTmp=yes
PrivateDevices=yes
PrivateNetwork=yes
NoNewPrivileges=yes
RestrictAddressFamilies=AF_UNIX

[Install]
WantedBy=multi-user.target
X
  systemctl enable pc-estudio-sitios.service >/dev/null 2>&1
  if [[ -d /run/systemd/system ]]; then
    systemctl daemon-reload
    if [[ ${accion:-} == --aplicar || ${accion:-} == --web ]]; then systemctl restart pc-estudio-sitios.service
    else systemctl reload-or-restart pc-estudio-sitios.service; fi # sin cortar un descanso
  else
    install -m 0644 "$BASE" "$POLITICA"
  fi
}

# Deja el programa instalado y el botón "Permitir sitio", que pide la contraseña del maestro
herramientas() {
  if [[ $AQUI != "$HERRAMIENTAS" ]]; then
    escribir "$HERRAMIENTAS/pc-estudio.sh" 0755 < "$AQUI/pc-estudio.sh"
    { cat "$CONF"; printf '\n# Añadido al instalar\nMAESTRO="%s"\n' "$MAESTRO"; } | escribir "$HERRAMIENTAS/pc-estudio.conf"
  fi
  escribir /usr/local/sbin/pc-estudio 0755 <<X
#!/bin/sh
exec /bin/bash $HERRAMIENTAS/pc-estudio.sh "\$@"
X
  escribir "$HERRAMIENTAS/sitio-admin" 0755 <<X
#!/bin/sh
case "\$1" in --permitir|--quitar) exec /bin/bash $HERRAMIENTAS/pc-estudio.sh "\$@";; esac
exit 2
X
  escribir /usr/share/polkit-1/actions/org.pcestudio.sitios.policy <<X
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE policyconfig PUBLIC "-//freedesktop//DTD PolicyKit Policy Configuration Library 1.0//EN" "http://www.freedesktop.org/standards/PolicyKit/1/policyconfig.dtd">
<policyconfig>
  <action id="org.pcestudio.sitios">
    <description>Cambiar los sitios permitidos</description>
    <message>Escribe la contraseña del administrador para cambiar los sitios permitidos</message>
    <defaults><allow_any>auth_admin</allow_any><allow_inactive>auth_admin</allow_inactive><allow_active>auth_admin</allow_active></defaults>
    <annotate key="org.freedesktop.policykit.exec.path">$HERRAMIENTAS/sitio-admin</annotate>
  </action>
</policyconfig>
X
  escribir "$HERRAMIENTAS/sitio" 0755 <<X
#!/bin/bash
# Ventana del botón "Permitir sitio". Corre sin privilegios; el cambio lo hace sitio-admin.
T="Sitios permitidos"
op=\$(zenity --list --title="\$T" --text="¿Qué quieres hacer?" --width=440 --height=300 --hide-header \\
  --column=id --column=Acción --hide-column=1 permitir "Permitir un sitio o un video de YouTube" quitar "Quitar uno agregado antes") || exit 0
if [[ \$op == permitir ]]; then
  datos=\$(zenity --forms --title="\$T" --width=520 --separator=\$'\\n' --text="Pega la dirección. Se permite el sitio completo." \\
    --add-entry="Dirección" --add-entry="Nombre del botón (opcional)") || exit 0
  mapfile -t d <<<"\$datos"
  [[ -n \${d[0]} ]] || exit 0
  orden=(--permitir "\${d[0]}" "\${d[1]:-}")
else
  mapfile -t lista < <(sed -E 's/^(sitio|video) //; s/[|].*//' "$AGREGADOS" 2>/dev/null)
  ((\${#lista[@]})) || { zenity --info --title="\$T" --text="Todavía no has agregado ninguno."; exit 0; }
  uno=\$(zenity --list --title="\$T" --width=520 --height=360 --column="Agregados" "\${lista[@]}") || exit 0
  orden=(--quitar "\$uno")
fi
salida=\$(pkexec $HERRAMIENTAS/sitio-admin "\${orden[@]}" 2>&1); rc=\$?
case \$rc in
  0) zenity --info --no-markup --title="\$T" --width=420 --text="\$(tail -n 1 <<<"\$salida" | sed 's/^ *//')";;
  126) ;;
  127) zenity --error --title="\$T" --text="La contraseña no es correcta.";;
  *) zenity --error --no-markup --title="\$T" --width=420 --text="\$(grep -m1 ERROR <<<"\$salida" || echo "No se pudo guardar.")";;
esac
X
  escribir "/usr/share/applications/$BOTON" <<X
[Desktop Entry]
Type=Application
Name=Permitir sitio
Comment=Pide la contraseña del administrador
Exec=$HERRAMIENTAS/sitio
Icon=changes-allow
Categories=Utility;
X
  # Xfce no abre por su cuenta la ventana que pide la contraseña
  escribir /etc/xdg/autostart/pc-estudio-polkit.desktop <<'X'
[Desktop Entry]
Type=Application
Name=Contraseña de administrador
Exec=lxpolkit
OnlyShowIn=XFCE;
NoDisplay=true
X
}

# Deja una dirección pegada en su dominio: https://www.ejemplo.org/a?b=1 -> ejemplo.org
dominio() {
  local d=${1,,}
  d=${d//[[:space:]]/}; d=${d#*://}; d=${d%%[/?#]*}; d=${d##*@}; d=${d%%:*}; d=${d#www.}; d=${d%.}
  [[ $d =~ ^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$ ]] || return 1
  echo "$d"
}

permitir() {
  local direccion=$1 nombre=${2:-} d linea
  nombre=${nombre//[^[:alnum:] .,()áéíóúüñÁÉÍÓÚÜÑ-]/}; nombre=${nombre:0:60}
  d=$(dominio "$direccion") || fallo "No es una dirección válida: escribe algo como ejemplo.org"
  mkdir -p "$(dirname "$AGREGADOS")"; touch "$AGREGADOS"
  if [[ $d =~ (^|\.)(youtube\.com|youtu\.be|youtube-nocookie\.com)$ ]]; then
    id_video "$direccion" >/dev/null || fallo "De YouTube solo se permite el enlace de un video o de una lista."
    direccion=${direccion//[[:space:]|]/}
    ! grep -qF "video $direccion|" "$AGREGADOS" || fallo "Ese video ya estaba agregado."
    linea="video $direccion|${nombre:-Video}"; d="El video"
  else
    [[ ! $d =~ ^(com|org|net|gob|edu|ac|co)\.[a-z]{2}$ ]] || fallo "$d es demasiado amplio."
    if grep -qE "^sitio ${d//./\\.}([|]|\$)" "$AGREGADOS"; then fallo "$d ya estaba agregado."; fi
    linea="sitio $d|${nombre:-$d}"
  fi
  echo "$linea" >> "$AGREGADOS"
  cargar_conf; web
  info "$d ya está permitido. Espera unos segundos y recarga la página."
}

quitar() {
  local que=$1 d resto
  [[ -s $AGREGADOS ]] || fallo "No hay sitios agregados."
  d=$(dominio "$que") || d=$que
  resto=$(QUE=$que DOM=$d awk '{x=$0; sub(/^(sitio|video) /,"",x); sub(/[|].*/,"",x)} x!=ENVIRON["QUE"] && x!=ENVIRON["DOM"]' "$AGREGADOS")
  [[ $resto != "$(cat "$AGREGADOS")" ]] || fallo "$que no está entre los agregados. Los del archivo de configuración se quitan ahí."
  printf '%s' "${resto:+$resto$'\n'}" > "$AGREGADOS"
  cargar_conf; web
  info "Quitado: $que"
}

grub() {
  [[ $PROTEGER_GRUB == si ]] || return 0
  paso "Arranque"
  if ! command -v grub-mkconfig >/dev/null || [[ ! -f /etc/grub.d/10_linux || ! -f /boot/grub/grub.cfg ]]; then
    aviso "No hay GRUB aquí; lo salto."; return 0
  fi
  if [[ ! -f /etc/grub.d/01_pc-estudio ]]; then
    local p1 p2 hash
    info "Elige una contraseña para editar el arranque. El teclado ahí es de EE. UU.: usa solo letras y números."
    while :; do
      read -rsp "   Contraseña de arranque: " p1; echo
      read -rsp "   Repítela: " p2; echo
      if [[ $p1 =~ ^[A-Za-z0-9]{6,}$ && $p1 == "$p2" ]]; then break; fi
      aviso "Deben coincidir y tener 6 o más letras y números."
    done
    hash=$(printf '%s\n%s\n' "$p1" "$p1" | grub-mkpasswd-pbkdf2 | grep -o 'grub\.pbkdf2\.[^ ]*')
    [[ -n $hash ]] || fallo "No pude generar la contraseña de GRUB"
    escribir /etc/grub.d/01_pc-estudio 0700 <<X
#!/bin/sh
cat <<'FIN'
set superusers="maestro"
password_pbkdf2 maestro $hash
FIN
X
  fi
  # Sin --unrestricted, hasta el arranque normal pediría contraseña
  if ! grep -q '^CLASS=.*--unrestricted' /etc/grub.d/10_linux; then
    sed 's/^CLASS="\(.*\)"$/CLASS="\1 --unrestricted"/' /etc/grub.d/10_linux | escribir /etc/grub.d/10_linux 0755
  fi
  echo 'GRUB_DISABLE_RECOVERY=true' | escribir /etc/default/grub.d/pc-estudio.cfg
  if grep -q '^CLASS=.*--unrestricted' /etc/grub.d/10_linux && grub-mkconfig -o /boot/grub/grub.cfg.pc-estudio 2>/dev/null &&
     grub-script-check /boot/grub/grub.cfg.pc-estudio; then
    mv /boot/grub/grub.cfg.pc-estudio /boot/grub/grub.cfg
    info "Usuario de GRUB: maestro"
  else
    rm -f /boot/grub/grub.cfg.pc-estudio /etc/grub.d/01_pc-estudio
    aviso "GRUB no quedó protegido; el arranque sigue como estaba."
  fi
}

# ---------- Comprobación ----------
verificar() {
  local a f r m mal=0 pend=0
  bien() { printf '   [bien]  %s\n' "$*"; }
  error() { printf '   [FALLA] %s\n' "$*"; mal=$((mal+1)); }
  como() { runuser -u "$1" -- "${@:2}" >/dev/null 2>&1; }
  paso "Comprobación"
  if en_grupo "$MAESTRO" sudo; then bien "$MAESTRO administra la PC"; else error "$MAESTRO no tiene sudo"; fi
  for a in "${ALUMNOS[@]}"; do
    if ! id "$a" >/dev/null 2>&1; then error "$a no existe"; continue; fi
    if en_grupo "$a" "$G_ALUMNOS" && ! en_grupo "$a" sudo; then bien "$a es alumno, sin sudo"; else error "grupos de $a"; fi
    r=""
    for f in "${SOLO_MAESTRO[@]}"; do
      [[ -e $f ]] || continue
      if como "$a" test -x "$(readlink -f "$f")"; then r+=" $f"; fi
    done
    if [[ -z $r ]]; then bien "$a no puede abrir los programas bloqueados"; else error "$a todavía puede abrir:$r"; fi
    # Prueba real: copiar un programa e intentar ejecutarlo
    for m in "$(getent passwd "$a" | cut -d: -f6)" /tmp /var/tmp /dev/shm; do
      f=$m/.pc-estudio-prueba-$$
      if ! como "$a" cp /usr/bin/true "$f"; then error "$a no pudo escribir en $m"; continue; fi
      if como "$a" "$f"; then
        if grep -Eq "^[^#]+[[:space:]]${m%/"$a"}[[:space:]].*noexec" /etc/fstab && [[ $(findmnt -no OPTIONS -T "$m") != *noexec* ]]; then
          printf '   [reiniciar] %s\n' "$m se protegerá al reiniciar"; pend=1
        else error "$a puede ejecutar programas desde $m"; fi
      else bien "$a no puede ejecutar programas desde $m"; fi
      rm -f "$f"
    done
  done
  if [[ -s $POLITICA ]] && python3 -m json.tool "$POLITICA" >/dev/null 2>&1; then bien "filtro web instalado"; else error "filtro web"; fi
  if [[ -d /run/systemd/system ]]; then
    if systemctl -q is-active pc-estudio-web.service; then bien "página de inicio y videos"; else error "no responde la página de inicio"; fi
    if systemctl -q is-active pc-estudio-sitios.service && [[ -S $SOCKET ]]; then bien "sitios por tiempo limitado"; else error "servicio de sitios"; fi
    if systemctl -q is-active pc-estudio-red.service && nft list table inet pc_estudio >/dev/null 2>&1; then bien "red de los alumnos (DNS: ${DNS_FILTRO:-sin filtro})"; else error "reglas de red"; fi
  fi
  if [[ -f $HERRAMIENTAS/monito-instalar.sh ]]; then
    while IFS= read -r f; do
      case $f in "✓ "*) bien "monito: ${f#✓ }";; "✗ "*) error "monito: ${f#✗ }";; "! "*) info "monito: ${f#! }";; esac
    done < <(bash "$HERRAMIENTAS/monito-instalar.sh" --verificar 2>&1)
  fi
  # Apps que un alumno podría abrir desde "Abrir con..." y no están en tu lista
  local permitidas=" $BOTON monito.desktop " d exe otras=()
  for a in "${APPS[@]}"; do permitidas+="${a##*|} "; done
  for f in /usr/share/applications/*.desktop; do
    d=${f##*/}
    [[ $permitidas == *" $d "* ]] && continue
    grep -Eqi '^(NoDisplay|Hidden)=true' "$f" && continue
    grep -q '^Categories=.*Settings' "$f" && continue
    exe=$(sed -n 's/^Exec=//p' "$f" | head -1 | awk '{gsub(/"/,"",$1); print $1}')
    exe=$(command -v "$exe" 2>/dev/null) || continue
    if id "${ALUMNOS[0]}" >/dev/null 2>&1 && como "${ALUMNOS[0]}" test -x "$(readlink -f "$exe")"; then otras+=("$exe"); fi
  done
  if ((${#otras[@]})); then
    info "Apps instaladas que no están en tu lista ni bloqueadas. Agrega a SOLO_MAESTRO las que no quieras:"
    printf '%s\n' "${otras[@]}" | sort -u | sed 's/^/     /'
  fi
  if ((pend)); then info "Reinicia y repite --verificar."; fi
  ((mal == 0)) || { printf '\n%s fallas\n' "$mal"; return 1; }
  printf '\nSin fallas.\n'
}

deshacer() {
  [[ -d $ESTADO ]] || fallo "No hay nada que deshacer"
  paso "Deshacer"
  if [[ -f $HERRAMIENTAS/monito-instalar.sh ]]; then bash "$HERRAMIENTAS/monito-instalar.sh" --quitar; fi
  quitar_bloqueos
  local f
  if [[ -f /etc/systemd/system/pc-estudio-sitios.service ]]; then
    systemctl disable --now pc-estudio-sitios.service >/dev/null 2>&1 || true
  fi
  if [[ -f /etc/systemd/system/pc-estudio-web.service ]]; then
    systemctl disable pc-estudio-web.service >/dev/null 2>&1 || true
    if [[ -d /run/systemd/system ]]; then systemctl stop pc-estudio-web.service || true; fi
  fi
  if [[ -f /etc/systemd/system/pc-estudio-red.service ]]; then
    systemctl disable pc-estudio-red.service >/dev/null 2>&1 || true
    nft delete table ip pc_estudio_dns 2>/dev/null || true
    nft delete table inet pc_estudio 2>/dev/null || true
  fi
  if [[ -f /etc/apparmor.d/pc-estudio-onlyoffice && -d /run/systemd/system ]]; then
    apparmor_parser -R /etc/apparmor.d/pc-estudio-onlyoffice 2>/dev/null || true
  fi
  if [[ -f $ESTADO/archivos ]]; then
    while read -r f; do
      if [[ -e $ESTADO/respaldo$f ]]; then cp -a "$ESTADO/respaldo$f" "$f"; else rm -f "$f"; fi
    done < "$ESTADO/archivos"
  fi
  if command -v update-grub >/dev/null && [[ -f /boot/grub/grub.cfg ]]; then update-grub >/dev/null 2>&1 || aviso "Ejecuta update-grub"; fi
  rm -rf "$ESTADO"
  if [[ -d /run/systemd/system ]]; then systemctl daemon-reload; fi
  info "Restaurado. Siguen las cuentas, sus archivos y los programas instalados. Reinicia para terminar."
}

revisar() {
  paso "Esto se haría"
  info "Administrador: $MAESTRO"
  info "Alumnos: ${ALUMNOS[*]}"
  info "Sitios permitidos:"; printf '     %s\n' "${SITIOS[@]%%|*}"
  info "Navegador: $NAVEGADOR | DNS: ${DNS_FILTRO:-sin filtro} | Videos: ${#VIDEOS[@]}"
  info "Apps en la barra:"; printf '     %s\n' "${APPS[@]%%|*}"
  info "Bloqueados para alumnos (los que existan):"; printf '     %s\n' "${SOLO_MAESTRO[@]}"
  info "USB para alumnos: $USB_ALUMNOS | Firefox para ti: $FIREFOX_MAESTRO | Contraseña de arranque: $PROTEGER_GRUB"
  info "No se cambió nada. Para aplicarlo: --aplicar"
}

accion=${1:-}
case $accion in
  --revisar|--aplicar|--web|--verificar|--deshacer|--sitios) ;;
  --permitir|--quitar) [[ -n ${2:-} ]] || fallo "Falta la dirección";;
  *) sed -n '2,4p' "$0"; exit 2;;
esac
(( EUID == 0 )) || fallo "Ejecútalo como root, con sudo"
if [[ $accion == --deshacer ]]; then deshacer; exit; fi
cargar_conf
comprobar_sistema
if [[ $accion == --permitir || $accion == --quitar ]] && [[ ! -d $ESTADO ]]; then fallo "Primero ejecuta --aplicar"; fi
case $accion in
  --revisar) revisar;;
  --verificar) verificar;;
  --sitios) printf '%s\n' "${SITIOS[@]%%|*}" "${VIDEOS[@]%%|*}";;
  --permitir) permitir "$2" "${3:-}";;
  --quitar) quitar "$2";;
  --web) install -d -m 0700 "$ESTADO"; web; herramientas; info "Los cambios se aplican solos en unos segundos.";;
  --aplicar)
    install -d -m 0700 "$ESTADO"
    paquetes; cuentas; red; permisos_admin; bloquear_programas; herramientas; escritorio; monito; web; sin_ejecutar; grub
    if [[ -d /run/systemd/system ]]; then systemctl daemon-reload; fi
    verificar || true
    paso "Listo. Reinicia y luego ejecuta: sudo pc-estudio --verificar";;
esac
