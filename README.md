# PC de estudio

Convierte una PC con Debian 13 y Xfce en una PC para estudiar: cuenta del alumno con apps controladas, un panel para que el maestro elija qué páginas se bloquean, y un monito que acuerda metas, mide tiempos y anima.

![El monito flotando sobre la tarea](capturas/captura-monito-flotante.png)

## Instalar

Pruébalo primero en una máquina virtual. Los detalles están en [LEEME.md](LEEME.md).

```
sudo apt install git
git clone https://github.com/SamloStudios/Learning-Assistant-App.git pc-estudio
cd pc-estudio
sudo bash pc-estudio.sh --revisar
sudo bash pc-estudio.sh --aplicar
sudo reboot
```

## Actualizar

Dentro de la carpeta `pc-estudio`:

```
git pull --autostash
sudo bash pc-estudio.sh --aplicar
sudo reboot
```

`--autostash` conserva lo que hayas cambiado en `pc-estudio.conf`. Si avisa de un conflicto en ese archivo, corrígelo antes de aplicar.

## Qué hay aquí

| Ruta | Contenido |
|---|---|
| `pc-estudio.sh`, `pc-estudio.conf` | Configuración de Debian: cuentas, bloqueos y sitios |
| `monito-app/` | App del monito y su instalador |
| `monito-app/fuente/` | Código de la página, la extensión y las pruebas |

La clave de la IA se guarda solo en la PC, con `sudo monito-clave`. Ni esa clave ni la llave que firma la extensión están en este repositorio: no las subas.
