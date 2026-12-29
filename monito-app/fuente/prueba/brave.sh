D=/srv/deb
cat > $D/home/alumno/br.sh <<'X'
nohup brave-browser --no-sandbox --no-first-run --ignore-certificate-errors --no-proxy-server --host-resolver-rules="MAP * 127.0.0.1:9443, EXCLUDE 127.0.0.1" --remote-debugging-port=9333 --remote-allow-origins='*' --window-size=1000,700 --window-position=100,40 "$@" > ~/brave.log 2>&1 &
X
/home/user/app/prueba/x bash /home/alumno/br.sh "$@"
