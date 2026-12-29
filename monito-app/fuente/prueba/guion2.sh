cd /home/user/app/prueba
pid=$(pgrep -f '/opt/monito/app.py' | head -1); kill $pid; sleep 1
./x sh -c 'nohup monito > ~/monito.log 2>&1 &' ; sleep 5
c(){ ./x xdotool mousemove $1 $2 click 1; sleep ${3:-1}; }
W=$(./x xdotool search --name '^Monito de estudio$' | tail -1); ./x xdotool windowsize $W 1120 760; ./x xdotool mousemove 800 600; ./x xdotool click --repeat 15 5; sleep 1
c 614 732 2; ./x foto e3
# al frente el ensayo
E=$(./x xdotool search --name 'ensayo.txt' | tail -1); ./x xdotool windowactivate $E; sleep 1.5
./x xdotool mousemove 1130 720; sleep 1; ./x foto e4
