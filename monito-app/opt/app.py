#!/usr/bin/python3 -I
"""Monito de estudio: ventana principal y monito flotante. Corre en la sesión del alumno (Xfce, X11)."""
import ctypes, json, math, os, socket, subprocess, sys, threading, time

os.environ["GDK_BACKEND"] = "x11"
import cairo, gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("WebKit2", "4.1")
gi.require_version("Wnck", "3.0")
gi.require_version("PangoCairo", "1.0")
from gi.repository import Gdk, GdkPixbuf, Gio, GLib, Gtk, Pango, PangoCairo, WebKit2, Wnck

RUTA = os.environ.get("MONITO_SOCKET", "/run/monito/app.sock")
WEB = os.path.join(os.path.dirname(os.path.realpath(__file__)), "web")
ANCHO, ALTO = 300, 560
QUIETO, AUSENTE = 180, 300  # segundos sin teclado ni mouse: a los 3 minutos un consejo; a los 5 se cuenta como ausente
LETRAS = {"figtree": "Barra A", "atkinson": "Barra B", "lexend": "Barra C", "nunito": "Barra D", "lora": "Barra E", "pixel": "Barra F"}  # opt/letras


class Inactivo:
    """Segundos desde la última tecla o movimiento del mouse, según el servidor X. No sabe qué se escribió."""

    class Info(ctypes.Structure):
        _fields_ = [("window", ctypes.c_ulong), ("state", ctypes.c_int), ("kind", ctypes.c_int), ("til", ctypes.c_ulong), ("idle", ctypes.c_ulong), ("mask", ctypes.c_ulong)]

    def __init__(self):
        self.d = None
        try:
            self.x, self.ss = ctypes.CDLL("libX11.so.6"), ctypes.CDLL("libXss.so.1")
            self.x.XOpenDisplay.restype = self.x.XDefaultRootWindow.restype = ctypes.c_ulong
            self.x.XOpenDisplay.argtypes, self.x.XDefaultRootWindow.argtypes = [ctypes.c_char_p], [ctypes.c_ulong]
            self.ss.XScreenSaverQueryInfo.argtypes = [ctypes.c_ulong, ctypes.c_ulong, ctypes.POINTER(self.Info)]
            self.i, self.d = self.Info(), self.x.XOpenDisplay(None)
        except (OSError, AttributeError):
            pass

    def segundos(self):
        if not self.d or not self.ss.XScreenSaverQueryInfo(self.d, self.x.XDefaultRootWindow(self.d), ctypes.byref(self.i)):
            return 0
        return self.i.idle / 1000


def servicio(pedido, cada=None, corta=None, espera=150):
    """Una petición al servicio. «cada» recibe los trozos de una respuesta larga."""
    try:
        with socket.socket(socket.AF_UNIX) as s:
            s.settimeout(espera)
            s.connect(RUTA)
            if corta is not None:
                corta.append(s)
            s.sendall((json.dumps(pedido) + "\n").encode())
            for linea in s.makefile():
                d = json.loads(linea)
                if "d" in d and "ok" not in d:
                    cada and cada(d["d"])
                else:
                    return d
    except (OSError, ValueError):
        pass
    return {"ok": False, "code": "upstream_error", "error": "El servicio del monito no responde"}


def vista(nombre, alcance, transparente=False, guion=None):
    m = WebKit2.UserContentManager()
    m.register_script_message_handler_with_reply(nombre, None)
    if guion:
        m.add_script(WebKit2.UserScript.new(guion, WebKit2.UserContentInjectedFrames.TOP_FRAME, WebKit2.UserScriptInjectionTime.START, None, None))
    v = WebKit2.WebView(user_content_manager=m, web_context=alcance)
    a = v.get_settings()
    a.set_property("enable-developer-extras", False)
    a.set_property("enable-page-cache", False)
    if transparente:
        v.set_background_color(Gdk.RGBA(0, 0, 0, 0))
    v.connect("context-menu", lambda *_: True)

    def decide(_, d, tipo):  # la app solo muestra sus propias páginas
        if tipo == WebKit2.PolicyDecisionType.RESPONSE:
            return False
        if d.get_navigation_action().get_request().get_uri().startswith("file://" + WEB + "/"):
            return False
        d.ignore()
        return True

    v.connect("decide-policy", decide)
    return v, m


class Flota(Gtk.Window):
    """El monito encima de las demás ventanas. No toma el foco, para no quitarlo de la tarea."""

    def __init__(self, app, alcance):
        super().__init__(type=Gtk.WindowType.TOPLEVEL, title="Monito flotante", decorated=False, resizable=False, skip_taskbar_hint=True,
                         skip_pager_hint=True, accept_focus=False, app_paintable=True, type_hint=Gdk.WindowTypeHint.UTILITY)
        self.app, self.oculto, self.agarre, self.movio, self.lista = app, False, None, False, False
        self.set_keep_above(True)
        self.stick()
        self.set_default_size(ANCHO, ALTO)
        visual = self.get_screen().get_rgba_visual()
        if visual:
            self.set_visual(visual)
        self.connect("draw", self.fondo)
        self.connect("delete-event", lambda *_: True)
        self.vista, m = vista("flota", alcance, transparente=True)
        m.connect("script-message-with-reply-received::flota", self.mensaje)
        self.vista.set_size_request(ANCHO, ALTO)
        self.vista.connect("button-press-event", self.aprieta)
        self.vista.connect("motion-notify-event", self.mueve)
        self.vista.connect("button-release-event", self.suelta)
        self.vista.connect("enter-notify-event", lambda *_: self.encima(True))
        self.vista.connect("leave-notify-event", self.sale)
        self.add(self.vista)
        self.vista.load_uri(f"file://{WEB}/flota.html")
        self.pos = self.lee_pos()
        self.move(*self.pos)
        GLib.timeout_add_seconds(3, self.repinta)

    def fondo(self, _, c):
        c.set_source_rgba(0, 0, 0, 0)
        c.set_operator(cairo.OPERATOR_SOURCE)
        c.paint()
        c.set_operator(cairo.OPERATOR_OVER)
        return False

    def area(self):
        d = Gdk.Display.get_default()
        mon = d.get_monitor_at_window(self.get_window()) if self.get_window() else d.get_primary_monitor() or d.get_monitor(0)
        return mon.get_workarea()

    def archivo(self):
        return os.path.join(GLib.get_user_config_dir(), "monito-posicion.json")

    def lee_pos(self):
        a = self.area()
        try:
            with open(self.archivo()) as f:
                x, y = json.load(f)
            return self.dentro(int(x), int(y))
        except (OSError, ValueError, TypeError):
            return a.x + a.width - ANCHO, a.y + a.height - ALTO

    def dentro(self, x, y):
        a = self.area()  # la figura (abajo, al centro) siempre queda a la vista
        return max(a.x - 57, min(x, a.x + a.width - ANCHO + 57)), max(a.y - ALTO + 200, min(y, a.y + a.height - ALTO))

    def js(self, t):
        self.vista.evaluate_javascript(t, -1, None, None, None, None)

    def estado(self, e):
        if self.lista:
            self.js(f"FLOTA.estado({json.dumps(e)})")

    def encima(self, si):
        self.js(f"FLOTA.encima({'true' if si else 'false'})")

    def sale(self, _, e):
        if e.mode == Gdk.CrossingMode.NORMAL and not self.agarre:
            self.encima(False)

    def figura(self, e):
        return not self.oculto and ALTO - 194 <= e.y <= ALTO and 57 <= e.x <= ANCHO - 57

    def aprieta(self, _, e):
        if e.button == 1 and e.type == Gdk.EventType.BUTTON_PRESS and self.figura(e):
            x, y = self.get_position()
            self.agarre, self.movio = (e.x_root - x, e.y_root - y, e.x_root, e.y_root), False
            return True
        return self.figura(e)

    def mueve(self, _, e):
        if not self.agarre:
            return False
        if not e.state & Gdk.ModifierType.BUTTON1_MASK:
            self.agarre = None
            return False
        dx, dy, x0, y0 = self.agarre
        if not self.movio and abs(e.x_root - x0) + abs(e.y_root - y0) > 6:
            self.movio = True
            self.js("FLOTA.gesto('arrastra')")
        if self.movio:
            self.pos = self.dentro(int(e.x_root - dx), int(e.y_root - dy))
            self.move(*self.pos)
        return True

    def suelta(self, _, e):
        if not self.agarre:
            return False
        self.agarre = None
        if self.movio:
            self.js("FLOTA.gesto('cae',400)")
            try:
                with open(self.archivo(), "w") as f:
                    json.dump(self.pos, f)
            except OSError:
                pass
        else:
            self.app.muestra()
        return True

    def vuelve(self):
        # Invisible un instante, para no mostrar la frase y la hora de antes de ocultarse
        self.set_opacity(0)
        GLib.timeout_add(350, lambda: self.set_opacity(1))
        self.show()
        self.set_keep_above(True)
        self.oculta(self.oculto)
        self.repinta_pronto()

    def repinta(self):
        """Redibuja todo. En algunas pantallas se pierde el dibujo y solo vuelve lo que se mueve (los ojos)."""
        if self.lista and self.get_visible():
            self.js("FLOTA.repinta()")
            self.vista.queue_draw()
        return True

    def repinta_pronto(self):
        for ms in (50, 300, 1000):
            GLib.timeout_add(ms, lambda: self.repinta() and False)

    def oculta(self, si):
        self.oculto = si
        a = self.area()
        self.move(a.x + a.width - ANCHO, self.pos[1]) if si else self.move(*self.pos)
        self.js(f"FLOTA.oculta({'true' if si else 'false'})")

    def mensaje(self, _, valor, resp):
        d = json.loads(valor.to_string())
        op = d["op"]
        if op == "zonas":
            if self.get_window():
                self.get_window().input_shape_combine_region(cairo.Region([cairo.RectangleInt(*z) for z in d["z"]]), 0, 0)
        elif op == "listo":
            self.lista = True
            self.estado(self.app.ultimo)
            self.repinta_pronto()
        elif op == "oculta":
            self.oculta(True)
        elif op == "muestra":
            self.oculta(False)
        else:
            self.app.pide_flota(op)
        resp.return_value(valor)
        return True


class Barra(Gtk.Window):
    """Barra de la actividad, arriba al centro, sobre todas las ventanas. Es solo dibujo: los clics la atraviesan."""

    W, H = 520, 64

    def __init__(self, app):
        super().__init__(type=Gtk.WindowType.TOPLEVEL, title="Barra de la actividad", decorated=False, resizable=False, skip_taskbar_hint=True,
                         skip_pager_hint=True, accept_focus=False, app_paintable=True, type_hint=Gdk.WindowTypeHint.UTILITY)
        self.app, self.val, self.alfa, self.cambio, self.gana, self.pts, self.reloj, self.fuera = app, 0.0, 0.0, 0.0, None, None, 0, False
        self.set_keep_above(True)
        self.stick()
        self.set_default_size(self.W, self.H)
        self.set_size_request(self.W, self.H)
        if self.get_screen().get_rgba_visual():
            self.set_visual(self.get_screen().get_rgba_visual())
        self.connect("draw", self.pinta)
        self.connect("delete-event", lambda *_: True)
        self.connect("realize", lambda *_: self.get_window().input_shape_combine_region(cairo.Region(), 0, 0))
        GLib.timeout_add(250, self.pulso)

    def toca(self):
        """Qué se muestra ahora: («meta» | «resto», segundos que faltan) o nada."""
        e = self.app.ultimo
        if not e.get("barra") or not e.get("listo") or e.get("tapa") or self.app.tomando or self.app.propia:
            return None
        f, falta = e.get("fase"), ((e.get("queda") or 0) if e.get("pausa") else (e.get("fin") or 0) - time.time() * 1000) / 1000
        if f in ("trabajo", "entrega", "resultado"):
            return ("meta", falta) if e.get("n") else None
        if f in ("descanso", "libre") and 0 < falta <= (60 if f == "descanso" else 300):
            return "resto", falta
        return None

    def pulso(self):
        t = self.toca()
        if t and not self.get_visible():
            self.alfa = 0.0
            self.show()
            self.set_keep_above(True)
        elif not t and self.get_visible() and (self.app.tomando or self.app.propia or self.alfa < 0.03):
            self.hide()
        p = self.app.ultimo.get("pts")
        if p is not None and self.pts is not None and p > self.pts and self.app.ultimo.get("n"):
            self.gana = (p - self.pts, time.monotonic())
        self.pts = p if p is not None else self.pts
        if self.get_visible():
            a = (Gdk.Display.get_default().get_primary_monitor() or Gdk.Display.get_default().get_monitor(0)).get_workarea()
            aqui = (a.x + (a.width - self.W) // 2, a.y + 6)
            if self.get_position() != aqui:  # el panel de Xfce puede aparecer o moverse después
                self.move(*aqui)
            _, x, y = Gdk.Display.get_default().get_default_seat().get_pointer().get_position()
            x0, y0 = self.get_position()
            self.fuera = x0 - 10 <= x <= x0 + self.W + 10 and y0 - 10 <= y <= y0 + self.H + 10
            if not self.reloj:
                self.queue_draw()
                if self.moviendo():
                    self.reloj = GLib.timeout_add(33, self.cuadro)
        return True

    def meta(self):
        t = self.toca()
        if not t:
            return self.val, 0.0
        e = self.app.ultimo
        v = (e.get("gen") or 0) / 100 if t[0] == "meta" else t[1] / (60 if e.get("fase") == "descanso" else 300)
        return max(0.0, min(1.0, v)), 0.16 if self.fuera else 1.0

    def brillo(self):  # un destello recorre la barra cada 9 segundos
        return (time.monotonic() % 9) / 1.1

    def texto(self):
        """Alterna el título y el tiempo. Si queda poco, el tiempo se queda fijo."""
        e, t = self.app.ultimo, self.toca()
        if not t:
            return self.dice if hasattr(self, "dice") else ("", False)
        s = math.ceil(abs(t[1]))
        hora = f"{s // 60}:{s % 60:02d}"
        if t[0] == "resto":
            return ("Tu descanso termina en " if e.get("fase") == "descanso" else "Tu tiempo libre termina en ") + hora, True
        if self.gana and time.monotonic() - self.gana[1] < 5:
            return f"¡Meta cumplida!  +{self.gana[0]} puntos", False
        n, k, i = e.get("n") or 0, e.get("k") or 0, e.get("i") or 0
        if e.get("fase") == "trabajo" and (t[1] <= 120 or time.monotonic() % 18 > 11):
            if e.get("pausa"):
                return "En pausa, quedan " + hora, False
            return (f"Quedan {hora}" if t[1] > 0 else f"Tiempo extra {hora}") + (f"  ·  Meta {i} de {n}" if i else ""), t[1] <= 120
        return f"{e.get('titulo') or 'Tu actividad'}  ·  {k} de {n}", False

    def moviendo(self):
        v, a = self.meta()
        return abs(v - self.val) > 0.002 or abs(a - self.alfa) > 0.02 or self.brillo() < 1 or time.monotonic() - self.cambio < 0.4

    def cuadro(self):
        v, a = self.meta()
        self.val += (v - self.val) * 0.09
        self.alfa += (a - self.alfa) * 0.16
        self.queue_draw()
        if self.moviendo() and self.get_visible():
            return True
        self.val, self.alfa, self.reloj = v, a, 0
        return False

    @staticmethod
    def caja(c, x, y, w, h, r):
        r = min(r, w / 2, h / 2)
        c.new_sub_path()
        c.arc(x + w - r, y + r, r, -math.pi / 2, 0)
        c.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
        c.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
        c.arc(x + r, y + r, r, math.pi, 1.5 * math.pi)
        c.close_path()

    def pinta(self, _, c):
        c.set_operator(cairo.OPERATOR_SOURCE)
        c.set_source_rgba(0, 0, 0, 0)
        c.paint()
        c.set_operator(cairo.OPERATOR_OVER)
        dice = self.texto()
        if dice[0][:10] != getattr(self, "dice", ("",))[0][:10]:
            self.cambio = time.monotonic()
        self.dice = dice
        c.push_group()
        c.translate(0, -14 * (1 - min(1, self.alfa * 1.2)))  # entra desde arriba
        self.caja(c, 1, 1, self.W - 2, self.H - 2, 14)
        c.set_source_rgba(0.03, 0.07, 0.06, 0.5)
        c.fill()
        # Texto con sombra, para leerse sobre cualquier ventana
        l = PangoCairo.create_layout(c)
        l.set_font_description(Pango.FontDescription.from_string(f"{LETRAS.get(self.app.ultimo.get('letra'), 'Barra A')}, DejaVu Sans Bold 12"))
        l.set_width((self.W - 40) * Pango.SCALE)
        l.set_ellipsize(Pango.EllipsizeMode.MIDDLE)
        l.set_alignment(Pango.Alignment.CENTER)
        l.set_text(dice[0], -1)
        ver = min(1, (time.monotonic() - self.cambio) / 0.35)
        alto = l.get_pixel_size()[1]
        for dx, color in ((1.4, (0, 0, 0, 0.75 * ver)), (0, (1, 0.8, 0.45, ver) if dice[1] else (1, 1, 1, ver))):
            c.move_to(20 + dx, 19 - alto / 2 + dx)
            c.set_source_rgba(*color)
            PangoCairo.show_layout(c, l)
        # Barra con una marca por meta
        x, y, w, h = 18, 36, self.W - 36, 15
        self.caja(c, x - 2, y - 2, w + 4, h + 4, 6)
        c.set_source_rgba(0, 0, 0, 0.62)
        c.fill()
        c.save()
        self.caja(c, x, y, w, h, 4)
        c.clip()
        c.set_source_rgba(1, 1, 1, 0.13)
        c.paint()
        lleno = w * self.val
        alto_, bajo = ((1, 0.78, 0.42), (0.86, 0.42, 0.12)) if dice[1] else ((0.62, 0.95, 0.66), (0.16, 0.62, 0.40))
        g = cairo.LinearGradient(0, y, 0, y + h)
        g.add_color_stop_rgb(0, *alto_)
        g.add_color_stop_rgb(1, *bajo)
        c.rectangle(x, y, lleno, h)
        c.set_source(g)
        c.fill()
        c.rectangle(x, y + 2, lleno, 3)
        c.set_source_rgba(1, 1, 1, 0.35)
        c.fill()
        b = self.brillo()
        if b < 1:
            bx = x - 60 + (lleno + 120) * b
            g = cairo.LinearGradient(bx - 40, 0, bx + 40, 0)
            for p, o in ((0, 0), (0.5, 0.6), (1, 0)):
                g.add_color_stop_rgba(p, 1, 1, 1, o)
            c.rectangle(x, y, lleno, h)
            c.set_source(g)
            c.fill()
        n = (self.app.ultimo.get("n") or 0) if self.toca() and self.toca()[0] == "meta" else 0
        c.set_source_rgba(0, 0, 0, 0.6)
        for i in range(1, n):
            c.rectangle(x + w * i / n - 1, y, 2, h)
        c.fill()
        c.restore()
        c.pop_group_to_source()
        c.paint_with_alpha(max(0, min(1, self.alfa)))
        return False


class App(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="mx.monito.Estudio", flags=Gio.ApplicationFlags.HANDLES_COMMAND_LINE)
        self.add_main_option("fondo", 0, GLib.OptionFlags.NONE, GLib.OptionArg.NONE, "Empieza solo con el monito flotante", None)
        self.ventana = self.flota = self.barra = None
        self.propia, self.dormido, self.inactivo = False, False, Inactivo()
        self.ultimo, self.cortes, self.esperas, self.sig, self.activa, self.espera, self.tomando, self.intento = {}, {}, {}, 1, None, False, False, False

    def do_command_line(self, linea):
        fondo = linea.get_options_dict().contains("fondo")
        if self.ventana:
            self.muestra()
        else:
            self.hold()
            threading.Thread(target=self.arranca, args=(fondo,), daemon=True).start()
        return 0

    def arranca(self, fondo):
        for intento in range(20):  # al iniciar sesión el servicio puede tardar unos segundos
            ini = servicio({"op": "hola"}, espera=10)
            if ini.get("ok") or ini.get("code") == "sin_permiso":
                break
            time.sleep(1.5)
        GLib.idle_add(self.construye, ini, fondo)

    def construye(self, ini, fondo):
        if not ini.get("ok"):
            m = Gtk.MessageDialog(message_type=Gtk.MessageType.ERROR, buttons=Gtk.ButtonsType.CLOSE, text="El monito no pudo empezar", secondary_text=ini.get("error", ""))
            if not fondo:
                m.run()
            self.quit()
            return
        alcance = WebKit2.WebContext.new_ephemeral()
        try:
            with open(os.path.join(os.path.dirname(WEB), "extension.xml"), encoding="utf-8") as f:
                ini["extension"] = f.read().split('.crx" version="')[1].split('"')[0]
        except (OSError, IndexError):
            pass
        with open(f"{WEB}/puente.js", encoding="utf-8") as f:
            guion = f.read().replace("__INI__", json.dumps(ini).replace("</", "<\\/"))
        self.alumno = ini["rol"] == "alumno"
        self.vista, m = vista("monito", alcance, guion=guion)
        m.connect("script-message-with-reply-received::monito", self.mensaje)
        self.ventana = Gtk.ApplicationWindow(application=self, title="Monito de estudio", default_width=1120, default_height=740, icon_name="monito")
        self.ventana.add(self.vista)
        self.ventana.connect("delete-event", self.cierra)
        self.vista.load_uri(f"file://{WEB}/index.html")
        self.vista.show()
        self.vista.connect("web-process-terminated", lambda v, _: v.load_uri(f"file://{WEB}/index.html"))
        if self.alumno:
            self.flota = Flota(self, alcance)
            self.flota.show_all()
            self.barra = Barra(self)
            GLib.timeout_add_seconds(5, self.mira_quieto)
            p = Wnck.Screen.get_default()
            p.connect("active-window-changed", self.cambia_activa)
            threading.Thread(target=self.escucha, daemon=True).start()
        if not fondo or not self.alumno:
            self.ventana.show()
        else:
            self.vista.realize() if self.vista.get_window() else None

    def cierra(self, *_):
        if self.alumno:
            self.ventana.hide()
            return True
        self.release()
        self.quit()
        return False

    def muestra(self):
        self.ventana.show()
        self.ventana.present_with_time(Gtk.get_current_event_time() or int(time.monotonic() * 1000) & 0xFFFFFFFF)

    # ---- Captura de la ventana que está al frente ----
    def cambia_activa(self, pantalla, _):
        v = pantalla.get_active_window()
        # Con la app al frente sobra el flotante: ahí ya está el personaje
        if self.flota and not self.tomando:
            propia = self.propia = bool(v and v.get_pid() == os.getpid() and self.ventana.is_visible())
            if propia and not self.espera:
                self.flota.hide()
            elif not propia and not self.flota.get_visible():
                self.flota.vuelve()
        if v and v.get_pid() != os.getpid() and v.get_window_type() in (Wnck.WindowType.NORMAL, Wnck.WindowType.DIALOG):
            self.activa = v

    def captura(self):
        pantalla = Wnck.Screen.get_default()
        pantalla.force_update()
        al_frente = pantalla.get_active_window()
        v = al_frente if al_frente and al_frente.get_pid() != os.getpid() else None
        if not v or v.is_minimized() or v.get_window_type() not in (Wnck.WindowType.NORMAL, Wnck.WindowType.DIALOG):
            self.pon_espera(True)
            return
        self.pon_espera(False)
        x, y, w, h = v.get_client_window_geometry()
        titulo = v.get_name() or ""
        if self.intento and titulo.endswith("Brave"):
            self.moni(f"aviso({json.dumps('Esa ventana muestra las preguntas del cuestionario y no las reviso. Cuéntame qué tema te cuesta y lo vemos.')})")
            return
        self.fotografia((x, y, w, h), lambda url: self.pon_espera(True) if not url else (self.moni(f"progreso({json.dumps(url)},{json.dumps(titulo)})"), self.ultimo.get("fase") == "entrega" and self.muestra()))

    def mira_quieto(self):
        """Un consejo si deja de escribir en OnlyOffice. Una sola captura por pausa: no hay otra hasta que se mueva."""
        s = self.inactivo.segundos()
        if s < 10:
            self.dormido = False
        if self.dormido or not QUIETO <= s < AUSENTE or not self.ultimo.get("afk") or self.tomando or self.espera:
            return True
        v = Wnck.Screen.get_default().get_active_window()
        titulo = (v.get_name() or "") if v else ""
        if not v or v.is_minimized() or "onlyoffice" not in (titulo + (v.get_class_group_name() or "")).lower().replace("desktopeditors", "onlyoffice"):
            return True
        self.dormido = True
        self.fotografia(v.get_client_window_geometry(), lambda url: self.moni(f"quieto({json.dumps(url or '')},{json.dumps(titulo)})"))
        return True

    def fotografia(self, donde, listo):
        """Captura una zona de la pantalla sin el monito ni la barra encima."""
        x, y, w, h = donde
        self.tomando = True
        self.flota.hide()
        self.barra.hide()

        def toma():
            raiz = Gdk.get_default_root_window()
            W, A = raiz.get_width(), raiz.get_height()
            x0, y0, x1, y1 = max(0, x), max(0, y), min(W, x + w), min(A, y + h)
            pb = Gdk.pixbuf_get_from_window(raiz, x0, y0, x1 - x0, y1 - y0) if x1 - x0 > 60 and y1 - y0 > 60 else None
            self.tomando = False
            self.flota.vuelve()
            if not pb:
                listo("")
                return False
            e = min(1, 1400 / max(pb.get_width(), pb.get_height()))
            if e < 1:
                pb = pb.scale_simple(int(pb.get_width() * e), int(pb.get_height() * e), GdkPixbuf.InterpType.BILINEAR)
            _, b = pb.save_to_bufferv("jpeg", ["quality"], ["80"])
            listo("data:image/jpeg;base64," + GLib.base64_encode(b))
            return False

        GLib.timeout_add(260, toma)  # tiempo para que la pantalla se redibuje sin el monito

    def pon_espera(self, si):
        self.espera = si
        if si and not self.flota.get_visible():
            self.flota.vuelve()
        if self.flota.oculto:
            self.flota.oculta(False)
        self.flota.estado({"espera": si, **({"frase": "Muéstrame tu trabajo: pon su ventana al frente.", "cara": "atento"} if si else {"frase": self.ultimo.get("frase", ""), "cara": self.ultimo.get("cara", "feliz")})})

    # ---- Mensajes ----
    def moni(self, t):
        self.vista.evaluate_javascript(f"MONI.{t};0", -1, None, None, None, None)

    def pide_flota(self, op):
        if op == "progreso":
            self.captura()
        elif op == "cancela_captura":
            self.pon_espera(False)
        elif op == "abre":
            self.muestra()
        elif op == "termine":
            self.moni("termine()")
            self.muestra()
        elif op == "pausar":
            self.moni("pausar()")
        elif op == "pista":
            self.moni("pista()")
        elif op == "sirve":
            self.moni("sirve()")
        elif op == "vuelve":
            self.moni("vuelve()")
            threading.Thread(target=servicio, args=({"op": "a_ext", "dato": {"tipo": "vuelve"}},), daemon=True).start()
        elif op == "rechaza":
            self.moni("rechaza()")
        elif op == "acepta":
            self.moni("acepta()")
            self.muestra()
        elif op == "lee_activa":
            self.flota.estado({"frase": "Leyendo la página…", "cara": "revisa"})
            self.a_ext({"tipo": "lee_activa"}, lambda r: (self.moni(f"tarea({json.dumps(r)})"), self.muestra()) if r["ok"] else self.moni(f"aviso({json.dumps(r['error'])})"))

    def a_ext(self, dato, listo):
        """Pregunta a la extensión y espera su respuesta, que llega por «escucha»."""
        re = self.sig = self.sig + 1

        def falla(t):
            f = self.esperas.pop(re, None)
            f and f({"ok": False, "error": t})
            return False

        self.esperas[re] = listo
        GLib.timeout_add_seconds(40, falla, "La página tardó demasiado en contestar")

        def manda():
            r = servicio({"op": "a_ext", "dato": {**dato, "re": re}}, espera=10)
            if not r.get("llego"):
                GLib.idle_add(falla, "No encuentro Brave. Abre ahí tu tarea y vuelve a intentarlo.")

        threading.Thread(target=manda, daemon=True).start()

    def escucha(self):
        while True:
            try:
                with socket.socket(socket.AF_UNIX) as s:
                    s.connect(RUTA)
                    s.sendall(b'{"op":"escucha","como":"app"}\n')
                    for linea in s.makefile():
                        d = json.loads(linea)
                        if d.get("ok"):  # Brave pudo quedar abierto desde antes: se pregunta qué hay al frente
                            threading.Thread(target=servicio, args=({"op": "a_ext", "dato": {"tipo": "que_sitio"}},), daemon=True).start()
                        if "evento" in d:
                            GLib.idle_add(self.evento, d["evento"])
            except (OSError, ValueError):
                pass
            time.sleep(3)

    def evento(self, e):
        t = e.get("tipo")
        if t in ("tarea", "documento"):
            f = self.esperas.pop(e.get("re"), None)
            if f:
                f({**e, "ok": not e.get("error"), "adjuntos": e.get("adjuntos") or []})
        elif t == "parece_tarea":
            self.moni(f"ofrece({json.dumps(e)})")
        elif t == "leida":
            self.moni(f"leida({json.dumps({k: str(e.get(k) or '')[:160] for k in ('titulo', 'como')})})")
        elif t == "contexto":
            self.moni(f"contexto({json.dumps({k: str(e.get(k) or '')[:30000] for k in ('curso', 'titulo', 'texto')})})")
        elif t == "en_intento":
            self.moni(f"enIntentoDe({json.dumps({k: str(e.get(k) or '')[:500] for k in ('url', 'titulo')})})")
        elif t == "aula":
            self.moni(f"enAula({json.dumps(str(e.get('url') or '')[:500])},{max(1, int(e.get('n') or 1))})")
        elif t == "sitio":
            self.intento = bool(e.get("intento"))
            self.moni(f"sitio({json.dumps({k: str(e.get(k) or '')[:120] for k in ('sitio', 'titulo')} | {'intento': self.intento, 'v': str(e.get('v') or '')[:20]})})")
        elif t == "aviso":
            self.moni(f"aviso({json.dumps(str(e.get('texto'))[:300])})")
        elif t == "ordenes":
            threading.Thread(target=lambda: (lambda r: r.get("ordenes") and GLib.idle_add(self.moni, f"ordenes({json.dumps(r['ordenes'])})"))(servicio({"op": "ordenes"})), daemon=True).start()
        return False

    def mensaje(self, _, valor, resp):
        d = json.loads(valor.to_string())
        op = d["op"]

        def contesta(r):
            resp.return_value(type(valor).new_string(valor.get_context(), json.dumps(r)))
            return False

        if op == "flota":
            self.ultimo = d["e"]
            if self.flota:
                self.flota.estado(d["e"])
            contesta({"ok": True})
        elif op == "capturar":
            self.ventana.iconify()
            self.pon_espera(True)
            contesta({"ok": True})
        elif op == "bloquear":
            try:
                subprocess.Popen(["xflock4"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            except OSError:
                pass
            self.muestra()
            contesta({"ok": True})
        elif op == "cancela":
            for s in self.cortes.pop(d["id"], []):
                try:
                    s.shutdown(socket.SHUT_RDWR)
                except OSError:
                    pass
            contesta({"ok": True})
        elif op == "panel":  # el Panel del maestro es de pc-estudio y pide su propia contraseña
            try:
                Gio.DesktopAppInfo.new("pc-estudio-sitio.desktop").launch([], None)
                contesta({"ok": True})
            except TypeError:  # PyGObject avisa así cuando el programa no existe
                contesta({"ok": False, "error": "El Panel del maestro no está instalado en esta PC."})
            except GLib.Error:
                contesta({"ok": False, "error": "No pude abrirlo. Ábrelo desde el menú de aplicaciones: Panel del maestro."})
        elif op == "abre_url":
            url = str(d.get("url") or "")
            if url.startswith("https://"):  # Brave aplica además su lista de sitios permitidos
                self.ventana.iconify()
                try:
                    subprocess.Popen(["brave-browser", "--", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                except OSError:
                    pass
            contesta({"ok": True})
        elif op == "lee_activa":
            self.a_ext({"tipo": "lee_activa"}, contesta)
        elif op == "baja":
            self.a_ext({"tipo": "baja", "url": d["url"], "nombre": d.get("nombre", "")}, contesta)
        else:
            corta = []
            if op == "ia":
                self.cortes[d["id"]] = corta

            def trabaja():
                r = servicio(d, lambda t: GLib.idle_add(lambda: self.vista.evaluate_javascript(f"MONITO.trozo({d['id']},{json.dumps(t)})", -1, None, None, None, None) and False), corta)
                self.cortes.pop(d.get("id"), None)
                GLib.idle_add(contesta, r)

            threading.Thread(target=trabaja, daemon=True).start()
        return True


if __name__ == "__main__":
    GLib.set_prgname("monito")
    sys.exit(App().run(sys.argv))
