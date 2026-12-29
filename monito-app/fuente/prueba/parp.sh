# 14 capturas del flotante con el cronómetro andando; $1 = nombre, $2 = 1 para la forma anterior
D=/srv/deb
for p in $(pgrep -f '^/usr/bin/python3 -I /opt/monito'); do kill $p; done; sleep 1
python3 pon.py trabajo; [ -n "$2" ] && export VIEJO=1
sed -i "s/^\(export DISPLAY.*\)$/\1/" $D/home/alumno/ses.sh
bash uno.sh 0 p0 >/dev/null
[ -n "$2" ] && { for p in $(pgrep -f '^/usr/bin/python3 -I /opt/monito'); do kill $p; done; sleep 1; (./x env WEBKIT_DISABLE_COMPOSITING_MODE=1 monito --fondo >/dev/null 2>&1 &); sleep 4; }
sleep 11; ./x xdotool mousemove 60 500
for i in $(seq 14); do ./x foto $1$i; sleep .35; done
