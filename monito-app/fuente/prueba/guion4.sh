act(){ ./x xdotool windowactivate $(./x xdotool search --name "$1" | tail -1); sleep 1.5; }
act ensayo.txt; ./x xdotool mousemove 780 580; sleep .8; ./x xdotool mousemove 832 450 ; sleep .3; ./x foto h1; ./x xdotool click 1; sleep 1; ./x xdotool mousemove 300 600; sleep .5; ./x foto h2
