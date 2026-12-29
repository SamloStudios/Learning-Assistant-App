#!/bin/bash
# Empaqueta la extensión con la misma llave, para que conserve su identificador
cd "$(dirname "$0")" || exit 1; D=${1:-/srv/deb}; T=$(mktemp -d -p $D/srv)
cp -r ext $T/ext; cp extension.pem $T/k.pem
chroot $D env DISPLAY=:7 HOME=/root brave-browser --no-sandbox --user-data-dir=/srv/$(basename $T)/perfil --pack-extension=/srv/$(basename $T)/ext --pack-extension-key=/srv/$(basename $T)/k.pem >/dev/null 2>&1
cp $T/ext.crx opt/monito.crx && ls -l opt/monito.crx
