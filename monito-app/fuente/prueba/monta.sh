#!/bin/bash
# Prepara el Debian de prueba después de un reinicio del contenedor
D=/srv/deb
mountpoint -q $D/proc || mount -t proc proc $D/proc
mountpoint -q $D/dev || mount --rbind /dev $D/dev
mountpoint -q $D/sys || mount -t sysfs sys $D/sys
pgrep -f '^Xvfb :7' >/dev/null || { nohup chroot $D Xvfb :7 -screen 0 1280x800x24 >/tmp/x.log 2>&1 & sleep 2; }
