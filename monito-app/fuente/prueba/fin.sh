bash uno.sh 0 z0 >/dev/null
./x mousepad /home/alumno/ensayo.txt >/dev/null 2>&1 & sleep 2
(./x monito &) >/dev/null 2>&1; sleep 2; ./x foto z1
./x xdotool windowactivate $(./x xdotool search --name Mousepad | tail -1); sleep .6; ./x foto z2
