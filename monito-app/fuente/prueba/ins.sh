# Instala lo de /home/user/app en el Debian de prueba
cd /home/user/app; rm -rf /srv/deb/srv/monito-app/opt; cp -r opt instalar.sh requisitos.txt /srv/deb/srv/monito-app/
chroot /srv/deb env PATH=/usr/sbin:/usr/bin:/sbin:/bin HTTPS_PROXY="$HTTPS_PROXY" HTTP_PROXY="$HTTP_PROXY" http_proxy="$HTTP_PROXY" PIP_CERT=/root/.ccr/ca-bundle.crt timeout 100 bash /srv/monito-app/instalar.sh --instalar --alumno alumno --maestro maestro 2>&1 | tail -2
