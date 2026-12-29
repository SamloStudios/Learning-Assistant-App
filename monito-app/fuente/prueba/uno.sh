# uno.sh SEGUNDOS NOMBRE: una entrada a la sesión y su captura
for p in $(pgrep -f '^/usr/bin/python3 -I /opt/monito|^xfwm4|^xfdesktop|^xfce4-panel|^bash /home/alumno'); do kill $p 2>/dev/null; done; sleep 1
bash /home/user/app/prueba/tarde.sh $1; sleep $(( $1 * 2 + 6 )); /home/user/app/prueba/x foto $2
/home/user/app/prueba/x xdotool search --onlyvisible --name flotante getwindowgeometry
