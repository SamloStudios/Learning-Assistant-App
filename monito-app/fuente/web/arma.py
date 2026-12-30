"""Une src/ en index.html (navegador) y en opt/web/ (escritorio: letra local, sin red)."""
import base64, os, re
os.chdir(os.path.dirname(os.path.abspath(__file__)))
APP = os.environ.get("MONITO_APP", "/home/user/app")
lee = lambda n: open(n, encoding="utf-8").read()
def pon(s, marca, valor):
    assert s.count(marca) == 1, marca
    return s.replace(marca, valor)
css, moni = lee("src/estilo.css"), lee("src/moni.svg")
s = pon(pon(pon(lee("src/pagina.html"), "<!--MONI-->", moni), "/*APP*/", "\n" + lee("src/app.js")), "/*ESTILO*/", "\n" + css)
open("index.html", "w", encoding="utf-8").write(s)
f = "\n".join(f'@font-face{{font-family:{n};src:url({a}) format("woff2");font-weight:300 900}}' for n, a in [("Figtree", "figtree.woff2"), ('"Atkinson Hyperlegible Next"', "atkinson.woff2"), ("Lexend", "lexend.woff2"), ("Nunito", "nunito.woff2"), ("Lora", "lora.woff2"), ('"Jersey 20"', "jersey.woff2")])
w = re.sub(r'<link rel="stylesheet" href="https://fonts[^>]*>\n', "", s).replace("<style>", "<style>\n" + f, 1)
open(APP + "/opt/web/index.html", "w", encoding="utf-8").write(w)
svg = re.sub(r"base64,[A-Za-z0-9+/=]+", "base64," + base64.b64encode(open("arte/solo.webp", "rb").read()).decode(), moni)
per = css[css.index("/* personaje:"):css.index("@media(prefers-reduced-motion")]
t = pon(pon(pon(lee(APP + "/flota.fuente.html"), "/*FUENTE*/", f), "/*PERSONAJE*/", per), "<!--MONI-->", svg)
open(APP + "/opt/web/flota.html", "w", encoding="utf-8").write(t)
