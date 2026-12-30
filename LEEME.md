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
- Después de actualizar, **reinicia**: Brave renueva sus extensiones cuando el alumno inicia sesión.
- `--web` aplica solo los cambios de `SITIOS` y `VIDEOS`.
- `--deshacer` devuelve la configuración original. No borra cuentas, archivos ni programas.

## Panel del maestro

Ábrelo con el candado abierto de la barra del alumno o desde el menú de tu cuenta. Cualquiera puede verlo, pero guardar pide la contraseña del administrador. Los cambios se notan en unos segundos, sin reiniciar; las pestañas ya abiertas siguen abiertas.

- **Internet abierto sin distracciones** (el modo normal): se puede investigar en cualquier página, con Google. Se bloquean redes, chats, juegos, apuestas y series. YouTube está abierto, sin Shorts. Para volver a cerrarlo, escribe `youtube.com` en "Bloquear además".
- **Solo sitios aprobados:** se bloquea todo, menos `SITIOS` y lo que permitas en el panel.
- **Sin bloqueo:** se abre todo, también los Shorts. Sigue el filtro 1.1.1.3 de contenido para adultos.
- **Tiempo libre:** por cada actividad terminada, 1 hora con todas las páginas abiertas. Eliges cuántas actividades y cuánto tiempo, o lo desactivas. La app del monito confirma las actividades y lleva el saldo, que se puede acumular; cada petición abre 4 horas como máximo. Se cierra solo al vencer.
- **Permitir siempre / Bloquear además:** agrega o quita sitios. Vale el dominio completo con sus subdominios. De YouTube acepta enlaces de videos o listas, y los agrega a "Videos de la tarea".

La lista de distracciones está en `DISTRACCIONES`, dentro de `pc-estudio.sh`. No incluye música (Spotify) ni toda página que pueda distraer.

Lo mismo con comandos: `sudo pc-estudio --modo abierto` (o `aprobados`, `libre`), `--premio "1 60"` (actividades y minutos), `--permitir`, `--quitar`, `--bloquear` y `--desbloquear`, seguidos de la dirección. `--sitios` muestra la lista. Lo elegido en el panel manda sobre `MODO_WEB` del `.conf` y no se pierde al volver a aplicar.

## Descansos y enlaces de la Prepa

- La app del monito abre los sitios de `SITIOS_DESCANSO` (YouTube) durante un descanso, 15 minutos como máximo. Solo hace falta en "Solo sitios aprobados" o si bloqueaste YouTube.
- Los videos de YouTube enlazados en la Prepa se abren en una página propia, solo con ese video.
- En modo "Solo sitios aprobados", cualquier otro enlace tocado en la Prepa se abre por 2 horas, salvo redes, juegos y video.
- Todo se cierra solo al vencer, al reiniciar o si la app se detiene. La cuenta del alumno no puede pedirlo por su cuenta.
- La clave de la IA se pone con `sudo monito-clave`. Sin ella, el monito usa frases ya escritas.
- Para no instalarlo, pon `MONITO="no"`.

## Sitios

- **Comprobado en páginas oficiales:** los portales públicos de Prepa en Línea, que el correo institucional es Gmail, y las direcciones que piden Canva, Prezi, Office y Khan Academy.
- **El aula** está en `g01.prepaenlinea.sep.gob.mx`. Se permite todo `sep.gob.mx`, así que entran el aula y los portales.
- **Supuesto:** las direcciones de apoyo de Google y de las cuentas personales de Microsoft.
- Si un sitio carga a medias, casi siempre le falta una dirección: el filtro también se aplica a lo insertado dentro de cada página.

## YouTube

- Las recomendaciones se limitan al mismo canal del video, también en los insertados en Khan Academy, Canva o la Prepa. Lo hace una extensión que el alumno no puede quitar.
- Pega el enlace de un video o de una lista de reproducción en `VIDEOS` y ejecuta `--web`.
- Para permitir un canal, haz una lista de reproducción con sus videos.
- Los Shorts se quitan de la portada, del menú y de los canales, y no se abren aunque se escriba su dirección. Vuelven en el tiempo libre y en el modo sin bloqueo. Si YouTube cambia su diseño, puede volver a verse alguna miniatura, pero no se abrirá.
- En "Solo sitios aprobados", youtube.com está bloqueado fuera de los descansos, pero se ven los videos insertados en Khan Academy y Prepa en Línea. Canva, Prezi y Google Docs también pueden insertar videos; con `YOUTUBE_INSERTADO="no"` se cierra todo, incluidos los de Khan Academy.

## Qué deberías intentar como alumno

- Entrar al aula, al correo, a Canva y a Office, y abrir un video de la tarea. **Es lo que no pude probar sin internet abierto.**
- Abrir un Short de YouTube, una red social o un juego.
- Abrir una terminal con Ctrl+Alt+T o Alt+F2, o entrar en Ctrl+Alt+F3.
- Descargar un AppImage y ejecutarlo, instalar algo o conectar una memoria USB.

## Límites que conviene saber

- Con internet abierto, alguna distracción se colará. Bloquéala en el panel cuando la veas.
- Frena distracciones, no a alguien muy decidido: un alumno que sepa programar todavía podría correr scripts, por ejemplo con macros de LibreOffice o Python.
- OnlyOffice funciona sin internet, a propósito: trae un navegador interno que se saltaría el filtro. Sus botones de nube e IA no funcionarán.
- El filtro de Brave también te afecta a ti, así que tu cuenta tiene Firefox aparte. El DNS 1.1.1.3 solo se impone al alumno.
- Permitir Google Docs o Drive permite también lo que otros compartan ahí.
- La contraseña del BIOS y desactivar el arranque por USB se hacen a mano en la PC real.
- En tu cuenta tampoco se ejecutan programas guardados en tu carpeta. Los scripts van con `bash archivo.sh`.
