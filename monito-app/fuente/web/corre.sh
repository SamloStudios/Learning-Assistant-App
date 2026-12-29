#!/bin/bash
# corre todas las pruebas web en paralelo (5 a la vez)
cd "$(dirname "$0")"; rm -f o_*; python3 -m http.server 8123 >/dev/null 2>&1 & H=$!; sleep 1
printf '%s\n' 'sin IA' tiempo IA ancho frases atorarse recargar PC datos ventanas crisis maestro pausa tope capturas tema tarea nombre | xargs -d '\n' -P5 -I{} sh -c 'timeout 55 node t.js "{}" > "o_{}" 2>&1'
kill $H; cat o_* | sort -u
