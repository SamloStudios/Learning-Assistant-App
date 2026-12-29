# Compara la versión entregada antes con la nueva cuando la pantalla pierde el dibujo
D=/srv/deb/opt/monito
prueba(){ bash uno.sh 0 s0 >/dev/null; sleep 18; ID=$(./x xdotool search --onlyvisible --name flotante | tail -1); ./x python3 /home/alumno/borra.py $ID; sleep .2; ./x foto $1a; sleep 7; ./x foto $1b; }
install -m 755 /mnt/project-files/monito-app/opt/app.py $D/app.py; prueba v
install -m 755 ../opt/app.py $D/app.py; prueba n
