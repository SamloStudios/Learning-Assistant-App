# Oculta y muestra deprisa con la CPU cargada, $1 veces
bash uno.sh 0 r0 >/dev/null
timeout 40 sh -c 'for i in 1 2 3 4 5 6 7 8; do (while :;do :;done)& done; wait' &
(./x monito &) >/dev/null 2>&1; sleep 4; ./x mousepad >/dev/null 2>&1 & sleep 3
A=$(./x xdotool search --name '^Monito de estudio$' | tail -1); B=$(./x xdotool search --name 'Mousepad' | tail -1)
for i in $(seq $1); do ./x xdotool windowactivate $A; sleep 0.$((i%4)); ./x xdotool windowactivate $B; [ $((i%5)) = 0 ] && { sleep 1.5; ./x foto r$((i/5)); }; done
