#!/usr/bin/python3 -I
"""Monito de estudio: ventana principal y monito flotante. Corre en la sesión del alumno (Xfce, X11)."""
import json, os, socket, subprocess, sys, threading, time

os.environ["GDK_BACKEND"] = "x11"
import cairo, gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("WebKit2", "4.1")
gi.require_version("Wnck", "3.0")
from gi.repository import Gdk, GdkPixbuf, Gio, GLib, Gtk, WebKit2, Wnck

RUTA = os.environ.get("MONITO_SOCKET", "/run/monito/app.sock")
WEB = os.path.join(os.path.dirname(os.path.realpath(__file__)), "web")
ANCHO, ALTO = 300, 560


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


class App(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="mx.monito.Estudio", flags=Gio.ApplicationFlags.HANDLES_COMMAND_LINE)
        self.add_main_option("fondo", 0, GLib.OptionFlags.NONE, GLib.OptionArg.NONE, "Empieza solo con el monito flotante", None)
        self.ventana = self.flota = None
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
            propia = bool(v and v.get_pid() == os.getpid() and self.ventana.is_visible())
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
        self.tomando = True
        self.flota.hide()

        def toma():
            raiz = Gdk.get_default_root_window()
            W, A = raiz.get_width(), raiz.get_height()
            x0, y0, x1, y1 = max(0, x), max(0, y), min(W, x + w), min(A, y + h)
            pb = Gdk.pixbuf_get_from_window(raiz, x0, y0, x1 - x0, y1 - y0) if x1 - x0 > 60 and y1 - y0 > 60 else None
            self.tomando = False
            self.flota.vuelve()
            if not pb:
                self.pon_espera(True)
                return False
            e = min(1, 1400 / max(pb.get_width(), pb.get_height()))
            if e < 1:
                pb = pb.scale_simple(int(pb.get_width() * e), int(pb.get_height() * e), GdkPixbuf.InterpType.BILINEAR)
            _, b = pb.save_to_bufferv("jpeg", ["quality"], ["80"])
            self.moni(f"progreso({json.dumps('data:image/jpeg;base64,' + GLib.base64_encode(b))},{json.dumps(titulo)})")
            if self.ultimo.get("fase") == "entrega":
                self.muestra()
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
        elif t == "aula":
            self.moni(f"enAula({json.dumps(str(e.get('url') or '')[:500])})")
        elif t == "sitio":
            self.intento = bool(e.get("intento"))
            self.moni(f"sitio({json.dumps({k: str(e.get(k) or '')[:120] for k in ('sitio', 'titulo')})})")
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
