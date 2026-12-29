# Descanso con página de inicio en las pestañas nuevas, perfil limpio de Brave
for p in $(pgrep -f '^/usr/bin/python3 -I /opt/monito'); do kill $p; done; sleep 1
python3 pon.py resultado; bash uno.sh 0 p0 >/dev/null
bash brave.sh --user-data-dir=/home/alumno/p6 http://127.0.0.1:8765/inicio.html; sleep 9; cat /srv/deb/home/alumno/p6/Default/Extensions/fgcc*/*/manifest.json | grep '"version"'
(./x monito &) >/dev/null 2>&1; sleep 3; ./x foto w1
