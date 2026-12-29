# PC de estudio, paso 1

Configura la cuenta del alumno, el control de apps e instalaciones, Brave con filtro web, OnlyOffice y el DNS 1.1.1.3 en Debian 13. **Pruébalo primero en una máquina virtual.**

## Preparar la máquina virtual

1. Crea una con 4 GB de RAM y 40 GB de disco, e instala Debian 13.
2. Deja **vacía** la contraseña de root. Así tu usuario queda como administrador.
3. En la selección de programas, marca solo **Xfce** y las utilidades estándar.
4. Toma una instantánea de la máquina antes de seguir.

## Usarlo

Copia `pc-estudio.sh`, `pc-estudio.conf` y la carpeta `monito-app` al mismo lugar. Sin `monito-app` se instala todo menos el monito. Edita el `.conf` (lo marcado con SUPUESTO) y ejecuta:

```
sudo bash pc-estudio.sh --revisar     # muestra el plan sin cambiar nada
sudo bash pc-estudio.sh --aplicar     # pide las contraseñas de los alumnos y la de arranque
sudo reboot
sudo pc-estudio --verificar           # comprueba los bloqueos
```

- Después de aplicarlo queda instalado como `sudo pc-estudio`.
- `--web` aplica solo los cambios de `SITIOS` y `VIDEOS`.
- `--deshacer` devuelve la configuración original. No borra cuentas, archivos ni programas.

## Permitir un sitio nuevo

- **Con el botón:** el candado abierto de la barra, "Permitir sitio". Funciona en la sesión del alumno, pero pide la contraseña del administrador. Pega la dirección y listo; en unos 5 segundos funciona, sin reiniciar. Si Brave se estaba abriendo en ese momento, puede tardar hasta medio minuto.
- **Con comandos:** `sudo pc-estudio --permitir https://ejemplo.org "Nombre"`, `--quitar ejemplo.org` y `--sitios` para ver la lista.
- Se permite el dominio completo con sus subdominios. De YouTube solo acepta enlaces de videos o listas, y los agrega a "Videos de la tarea".
- Lo agregado así se guarda aparte, en `/etc/pc-estudio/agregados`, y no se pierde al volver a aplicar el script.

## Descansos y enlaces de la Prepa

- La app del monito abre los sitios de `SITIOS_DESCANSO` (YouTube) solo durante un descanso, 15 minutos como máximo.
- Un enlace tocado dentro del portal de la Prepa se abre por 2 horas; el tope es de 4. De YouTube se abre solo ese video.
- Todo se cierra solo al vencer, al reiniciar o si la app se detiene. La cuenta del alumno no puede pedirlo por su cuenta.
- La clave de la IA se pone con `sudo monito-clave`. Sin ella, el monito usa frases ya escritas.
- Para no instalarlo, pon `MONITO="no"`.

## Sitios

- **Comprobado en páginas oficiales:** los portales públicos de Prepa en Línea, que el correo institucional es Gmail, y las direcciones que piden Canva, Prezi, Office y Khan Academy.
- **No es pública:** la dirección exacta del aula virtual. Por eso se permite todo `sep.gob.mx`. Si el aula abre en otra dirección, agrégala con el botón.
- **Supuesto:** las direcciones de apoyo de Google y de las cuentas personales de Microsoft.
- Si un sitio carga a medias, casi siempre le falta una dirección: el filtro también se aplica a lo insertado dentro de cada página.

## YouTube

- Las recomendaciones se limitan al mismo canal del video, también en los insertados en Khan Academy, Canva o la Prepa. Lo hace una extensión que el alumno no puede quitar.
- Pega el enlace de un video o de una lista de reproducción en `VIDEOS` y ejecuta `--web`.
- Para permitir un canal, haz una lista de reproducción con sus videos.
- youtube.com sigue bloqueado, pero se ven los videos insertados en Khan Academy y Prepa en Línea. Canva, Prezi y Google Docs también pueden insertar videos; con `YOUTUBE_INSERTADO="no"` se cierra todo, incluidos los de Khan Academy.

## Qué deberías intentar como alumno

- Entrar al aula, al correo, a Canva y a Office, y abrir un video de la tarea. **Es lo que no pude probar sin internet abierto.**
- Abrir youtube.com o cualquier sitio fuera de la lista.
- Abrir una terminal con Ctrl+Alt+T o Alt+F2, o entrar en Ctrl+Alt+F3.
- Descargar un AppImage y ejecutarlo, instalar algo o conectar una memoria USB.

## Límites que conviene saber

- Frena distracciones, no a alguien muy decidido: un alumno que sepa programar todavía podría correr scripts, por ejemplo con macros de LibreOffice o Python.
- OnlyOffice funciona sin internet, a propósito: trae un navegador interno que se saltaría el filtro. Sus botones de nube e IA no funcionarán.
- El filtro de Brave también te afecta a ti, así que tu cuenta tiene Firefox aparte. El DNS 1.1.1.3 solo se impone al alumno.
- Permitir Google Docs o Drive permite también lo que otros compartan ahí.
- La contraseña del BIOS y desactivar el arranque por USB se hacen a mano en la PC real.
- En tu cuenta tampoco se ejecutan programas guardados en tu carpeta. Los scripts van con `bash archivo.sh`.
