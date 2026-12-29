#!/bin/bash
# Sesión Xfce del alumno en la pantalla :7
D=/srv/deb; U=$(chroot $D id -u alumno)
chroot $D install -d -o alumno -g alumno -m 700 /run/user/$U
cat > $D/home/alumno/ses.sh <<X
export DISPLAY=:7 HOME=/home/alumno USER=alumno LANG=C.UTF-8 XDG_RUNTIME_DIR=/run/user/$U PATH=/usr/local/bin:/usr/bin:/bin XDG_CURRENT_DESKTOP=XFCE
cd ~; echo "\$DBUS_SESSION_BUS_ADDRESS" > ~/bus
xfconf-query -c xfwm4 -p /general/use_compositing -n -t bool -s true
xsetroot -solid '#6d8299' 2>/dev/null; xfwm4 --compositor=on > ~/xfwm.log 2>&1 & sleep 2
xfdesktop >/dev/null 2>&1 & 
printf 'La Revolución Mexicana no terminó con la renuncia de Díaz.\nPrimera causa: los campesinos seguían sin tierras.\n' > ~/ensayo.txt
mousepad ~/ensayo.txt >/dev/null 2>&1 &
sleep 2; monito > ~/monito.log 2>&1 &
wait
X
chown $U $D/home/alumno/ses.sh
nohup setsid env -i PATH=/usr/sbin:/usr/bin:/bin chroot --userspec=alumno $D dbus-run-session bash /home/alumno/ses.sh > /tmp/ses.log 2>&1 &
sleep 10
