# Borra desde fuera el dibujo de la ventana flotante, como si la pantalla lo perdiera
import ctypes, sys
X = ctypes.CDLL("libX11.so.6"); X.XOpenDisplay.restype = ctypes.c_void_p
d = X.XOpenDisplay(b":7")
E = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_void_p, ctypes.c_void_p)(lambda *_: 0); X.XSetErrorHandler(E)  # las ventanas sin dibujo no se limpian
def hijos(w):
    r, p, h, n = ctypes.c_ulong(), ctypes.c_ulong(), ctypes.POINTER(ctypes.c_ulong)(), ctypes.c_uint()
    X.XQueryTree(ctypes.c_void_p(d), ctypes.c_ulong(w), ctypes.byref(r), ctypes.byref(p), ctypes.byref(h), ctypes.byref(n))
    return [h[i] for i in range(n.value)]
def limpia(w):
    X.XCreateGC.restype = ctypes.c_void_p
    g = X.XCreateGC(ctypes.c_void_p(d), ctypes.c_ulong(w), 0, None)
    X.XSetForeground(ctypes.c_void_p(d), ctypes.c_void_p(g), ctypes.c_ulong(0))
    X.XFillRectangle(ctypes.c_void_p(d), ctypes.c_ulong(w), ctypes.c_void_p(g), 0, 0, 300, 560)
    for k in hijos(w): limpia(k)
limpia(int(sys.argv[1])); X.XSync(ctypes.c_void_p(d), 0)
