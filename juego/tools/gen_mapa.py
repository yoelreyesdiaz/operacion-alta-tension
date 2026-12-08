"""Arte y sonido del mapa de papel.
- Agrega a leo.png la fila 9 "mapa": Leo saca el plano doblado del bolsillo y lo despliega.
- Sintetiza assets/audio/papel.wav (papel que se desdobla).
Uso: python3 tools/gen_mapa.py   (requiere Pillow y numpy). Se puede correr varias veces."""
import os
import wave
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), "..")
FW, FH = 20, 24
ROWS = 9  # filas de leo.png antes del mapa (0-4 base, 5-8 acciones de Sofía)

OUT = (11, 13, 18, 255)
GLOVE = (242, 184, 28, 255)
PAPER = (226, 212, 172, 255)
PAPER_D = (186, 168, 124, 255)
INK = (58, 78, 112, 255)
RED = (208, 52, 44, 255)


def put(img, x, y, c):
    if 0 <= x < FW and 0 <= y < FH:
        img.putpixel((x, y), c)


def box(img, x0, y0, w, h, fill, edge=OUT):
    for y in range(y0, y0 + h):
        for x in range(x0, x0 + w):
            border = x in (x0, x0 + w - 1) or y in (y0, y0 + h - 1)
            put(img, x, y, edge if border else fill)


def hand(img, x, y):
    put(img, x, y, GLOVE)
    put(img, x + 1, y, GLOVE)


def frames(base):
    out = []
    # 0: la mano derecha va al bolsillo trasero; asoma una esquina de papel.
    f = base.copy()
    put(f, 15, 14, OUT)
    put(f, 16, 15, GLOVE)
    put(f, 15, 15, GLOVE)
    box(f, 16, 12, 3, 4, PAPER)
    out.append(f)
    # 1: el plano doblado sube al pecho con las dos manos.
    f = base.copy()
    box(f, 7, 10, 6, 5, PAPER)
    put(f, 9, 11, PAPER_D)
    put(f, 9, 12, PAPER_D)
    put(f, 9, 13, PAPER_D)
    hand(f, 5, 13)
    hand(f, 13, 13)
    out.append(f)
    # 2: medio desplegado (dos paneles).
    f = base.copy()
    box(f, 4, 10, 12, 6, PAPER)
    for y in range(11, 15):
        put(f, 9, y, PAPER_D)
        put(f, 10, y, PAPER_D)
    put(f, 6, 12, INK)
    put(f, 7, 12, INK)
    put(f, 13, 13, INK)
    hand(f, 3, 13)
    hand(f, 15, 13)
    out.append(f)
    # 3: abierto frente al pecho, con trazos del plano.
    f = base.copy()
    box(f, 1, 9, 18, 8, PAPER)
    for y in range(10, 16):
        put(f, 6, y, PAPER_D)
        put(f, 12, y, PAPER_D)
    for x in range(2, 18):
        if x not in (6, 12):
            put(f, x, 12, PAPER_D if x % 3 else PAPER)
    for x, y in ((3, 11), (4, 11), (8, 11), (9, 11), (10, 11), (14, 14), (15, 14), (8, 14), (9, 14)):
        put(f, x, y, INK)
    put(f, 15, 11, RED)
    put(f, 16, 11, RED)
    hand(f, 0, 14)
    hand(f, 18, 14)
    out.append(f)
    return out


def leo():
    path = os.path.join(ROOT, "assets", "sprites", "leo.png")
    sheet = Image.open(path).convert("RGBA").crop((0, 0, 4 * FW, ROWS * FH))
    base = sheet.crop((0, 0, FW, FH))
    new = Image.new("RGBA", (4 * FW, (ROWS + 1) * FH))
    new.paste(sheet, (0, 0))
    for i, f in enumerate(frames(base)):
        new.paste(f, (i * FW, ROWS * FH))
    new.save(path)


def papel():
    sr = 22050
    rng = np.random.default_rng(31)
    n = int(sr * 0.55)
    x = np.zeros(n)
    # Tres "crujidos" (un pliegue cada uno) de ruido con brillo de papel.
    for start, dur, amp in ((0.0, 0.12, 0.6), (0.17, 0.16, 1.0), (0.36, 0.17, 0.8)):
        a, m = int(sr * start), int(sr * dur)
        w = rng.standard_normal(m)
        w = w - np.convolve(w, np.ones(3) / 3, mode="same")  # quita graves
        grit = (rng.random(m) < 0.08) * rng.standard_normal(m) * 2.5  # chasquidos de fibra
        e = np.sin(np.linspace(0, np.pi, m)) ** 0.6
        x[a:a + m] += (w + grit) * e * amp
    x = x / (np.max(np.abs(x)) + 1e-9) * 0.55
    with wave.open(os.path.join(ROOT, "assets", "audio", "papel.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(sr)
        f.writeframes((x * 32767).astype(np.int16).tobytes())


leo()
papel()
print("mapa: leo.png fila 9 + papel.wav")
