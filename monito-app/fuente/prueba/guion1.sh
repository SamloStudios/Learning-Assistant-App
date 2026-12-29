c(){ ./x xdotool mousemove $1 $2 click 1; sleep ${3:-1}; }
c 603 463; ./x xdotool key --clearmodifiers End; sleep .5
./x foto e1
W=$(./x xdotool search --name '^Monito de estudio$' | tail -1); ./x xdotool windowsize $W 1120 760; ./x xdotool mousemove 800 600; ./x xdotool click --repeat 15 5; sleep 1; ./x foto e2
