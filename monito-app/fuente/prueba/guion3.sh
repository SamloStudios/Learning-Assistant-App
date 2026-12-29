./x xdotool mousemove 1130 450; sleep .4; ./x xdotool click 1; sleep 2; ./x foto g1; sleep 4; ./x foto g2
./x xdotool mousemove 1130 700; sleep .3; ./x xdotool mousedown 1; for i in 1 2 3 4 5 6 7 8; do ./x xdotool mousemove_relative -- -45 -15; done; ./x foto g3; ./x xdotool mouseup 1; sleep 1
cat /srv/deb/home/alumno/.config/monito-posicion.json; echo
./x xdotool getwindowname $(./x xdotool getactivewindow)
./x xdotool mousemove 300 300 click 1; sleep .5; ./x xdotool type 'hola'; ./x xdotool mousemove 770 580; sleep .7; ./x foto g4
