# El monito arranca antes que el gestor de ventanas, como puede pasar al entrar a la sesión. $1: segundos de ventaja
D=/srv/deb; U=$(chroot $D id -u alumno)
[ -e $D/tmp/.X11-unix/X7 ] && pgrep -f 'Xvfb :7' >/dev/null || { nohup chroot $D Xvfb :7 -screen 0 1280x800x24 >/tmp/x.log 2>&1 & sleep 1.5; }
CW=${CW:---compositor=on}
cat > $D/home/alumno/ses.sh <<X
export DISPLAY=:7 HOME=/home/alumno USER=alumno LANG=C.UTF-8 XDG_RUNTIME_DIR=/run/user/$U PATH=/usr/local/bin:/usr/bin:/bin XDG_CURRENT_DESKTOP=XFCE
cd ~; echo "\$DBUS_SESSION_BUS_ADDRESS" > ~/bus
xfconf-query -c xfwm4 -p /general/use_compositing -n -t bool -s true
taskset -c 0 monito --fondo > ~/monito.log 2>&1 &
sleep $1; taskset -c 0 xfwm4 $CW > ~/xfwm.log 2>&1 & sleep $1; sleep .3; xfdesktop >/dev/null 2>&1 & xfce4-panel >/dev/null 2>&1 &
wait
X
nohup setsid env -i PATH=/usr/sbin:/usr/bin:/bin chroot --userspec=alumno $D dbus-run-session bash /home/alumno/ses.sh > /tmp/ses.log 2>&1 &
