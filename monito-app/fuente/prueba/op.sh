# op.sh OPERACION [json extra]: una petición al servicio como el alumno
./x python3 -c "
import socket,json,sys;s=socket.socket(socket.AF_UNIX);s.connect('/run/monito/app.sock');s.sendall((json.dumps({'op':'$1',**json.loads('${2:-{\}}')})+chr(10)).encode());print(s.makefile().readline()[:300])"
