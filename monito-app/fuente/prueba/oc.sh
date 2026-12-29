# abre la app, la deja al frente $1 segundos, la cierra y mira el flotante
./x monito & sleep 3; ./x xdotool getactivewindow getwindowname; sleep $1
./x xdotool getactivewindow windowclose 2>/dev/null; sleep 0
