#!/usr/bin/env python3
"""Genera los íconos de Cuota (principal + alternativos) y sus vistas previas.

Uso: python3 scripts/make_icons.py
Requiere Pillow. Crea/actualiza App/Resources/Assets.xcassets.
"""
import json
import os
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "App", "Resources", "Assets.xcassets")
S = 2048  # se dibuja al doble y se reduce para suavizar bordes


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def gradient(c1, c2, size=S):
    a, b = hex_rgb(c1), hex_rgb(c2)
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(0, size):
            t = (x + y) / (2 * (size - 1))
            px[x, y] = tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))
    return img


def fast_gradient(c1, c2, size=S):
    # Degradado diagonal rápido: se genera pequeño y se escala.
    small = gradient(c1, c2, 64)
    return small.resize((size, size), Image.BICUBIC)


def rounded(draw, box, r, fill=None, outline=None, width=0):
    draw.rounded_rectangle(box, radius=r, fill=fill, outline=outline, width=width)


THEMES = {
    "AppIcon": dict(bg=("#8B6BFF", "#4527D9"), back=["#FFFFFF", "#FFFFFF"], back_alpha=[70, 130],
                    front="#FFFFFF", coin="#7C5CFF", lines="#D9D2FF", dot="#FF4F7B"),
    "AppIcon-Noche": dict(bg=("#1B1F4B", "#05060F"), back=["#4B4FA8", "#6C63FF"], back_alpha=[150, 200],
                          front="#ECEBFF", coin="#6C63FF", lines="#C9C6F5", dot="#FFD166"),
    "AppIcon-Aurora": dict(bg=("#3FA796", "#0F2027"), back=["#A7F3D0", "#FFFFFF"], back_alpha=[90, 140],
                           front="#FFFFFF", coin="#10B981", lines="#C8F1E4", dot="#F59E0B"),
    "AppIcon-Atardecer": dict(bg=("#FFAF7B", "#B0306A"), back=["#FFFFFF", "#FFFFFF"], back_alpha=[70, 130],
                              front="#FFFFFF", coin="#E4572E", lines="#FFD9C7", dot="#7C3AED"),
    "AppIcon-Claro": dict(bg=("#FFFFFF", "#E7E2FF"), back=["#B9A8FF", "#8E74FF"], back_alpha=[200, 230],
                          front="#7C5CFF", coin="#FFFFFF", lines="#B7A6FF", dot="#FF4F7B"),
    "AppIcon-Oro": dict(bg=("#2B2B2B", "#0A0A0A"), back=["#8A6A1F", "#B88A2C"], back_alpha=[180, 220],
                        front="#F2CF73", coin="#1A1A1A", lines="#C9A24A", dot="#FFFFFF"),
    "AppIcon-Neon": dict(bg=("#101826", "#020204"), back=["#FF00E5", "#7CFF00"], back_alpha=[200, 220],
                         front="#00E5FF", coin="#020204", lines="#7FF2FF", dot="#FF00E5", glow=True),
    "AppIcon-Cristal": dict(bg=("#A5B4FC", "#F0ABFC"), back=["#FFFFFF", "#FFFFFF"], back_alpha=[60, 95],
                            front="#FFFFFF", front_alpha=150, coin="#8B5CF6", lines="#FFFFFF", dot="#EC4899", outline=True),
}

PREVIEW_NAMES = {
    "AppIcon": "IconPreview-Clasico",
    "AppIcon-Noche": "IconPreview-Noche",
    "AppIcon-Aurora": "IconPreview-Aurora",
    "AppIcon-Atardecer": "IconPreview-Atardecer",
    "AppIcon-Claro": "IconPreview-Claro",
    "AppIcon-Oro": "IconPreview-Oro",
    "AppIcon-Neon": "IconPreview-Neon",
    "AppIcon-Cristal": "IconPreview-Cristal",
}


def draw_icon(t):
    base = fast_gradient(*t["bg"]).convert("RGBA")
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)

    w, h = int(S * 0.62), int(S * 0.38)
    x0 = (S - w) // 2
    r = int(S * 0.07)
    # tarjetas traseras (efecto cartera)
    for i, (col, alpha) in enumerate(zip(t["back"], t["back_alpha"])):
        off = int(S * (0.20 - i * 0.075))
        y0 = int(S * 0.31) - off + int(S * 0.08)
        inset = int(S * (0.06 - i * 0.03))
        rgb = hex_rgb(col)
        rounded(d, (x0 + inset, y0, x0 + w - inset, y0 + h), r, fill=rgb + (alpha,))

    # tarjeta frontal
    fy0 = int(S * 0.40)
    front_alpha = t.get("front_alpha", 255)
    rounded(d, (x0, fy0, x0 + w, fy0 + h), r, fill=hex_rgb(t["front"]) + (front_alpha,))
    if t.get("outline"):
        rounded(d, (x0, fy0, x0 + w, fy0 + h), r, outline=(255, 255, 255, 230), width=int(S * 0.008))

    # moneda / ícono del servicio
    cr = int(S * 0.075)
    cx, cy = x0 + int(S * 0.13), fy0 + int(h * 0.36)
    d.ellipse((cx - cr, cy - cr, cx + cr, cy + cr), fill=hex_rgb(t["coin"]) + (255,))
    # líneas de texto
    lx = cx + cr + int(S * 0.05)
    lh = int(S * 0.035)
    rounded(d, (lx, cy - lh - int(S * 0.012), x0 + w - int(S * 0.08), cy - int(S * 0.012)), lh // 2,
            fill=hex_rgb(t["lines"]) + (255,))
    rounded(d, (lx, cy + int(S * 0.02), lx + int(w * 0.32), cy + int(S * 0.02) + lh), lh // 2,
            fill=hex_rgb(t["lines"]) + (200,))
    # barra inferior (monto)
    by = fy0 + int(h * 0.72)
    rounded(d, (x0 + int(S * 0.06), by, x0 + int(w * 0.55), by + int(S * 0.045)), int(S * 0.0225),
            fill=hex_rgb(t["coin"]) + (255,))

    # punto de notificación
    dr = int(S * 0.062)
    dx, dy = x0 + w - int(S * 0.01), fy0 + int(S * 0.005)
    d.ellipse((dx - dr, dy - dr, dx + dr, dy + dr), fill=hex_rgb(t["dot"]) + (255,))

    if t.get("glow"):
        glow = layer.filter(ImageFilter.GaussianBlur(S * 0.02))
        base = Image.alpha_composite(base, glow)

    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    rounded(sd, (x0, fy0 + int(S * 0.03), x0 + w, fy0 + h + int(S * 0.03)), r, fill=(0, 0, 0, 70))
    shadow = shadow.filter(ImageFilter.GaussianBlur(S * 0.025))
    out = Image.alpha_composite(base, shadow)
    out = Image.alpha_composite(out, layer)
    return out.convert("RGB").resize((1024, 1024), Image.LANCZOS)


def write_json(path, data):
    with open(path, "w") as f:
        json.dump(data, f, indent=2)


def main():
    os.makedirs(ASSETS, exist_ok=True)
    write_json(os.path.join(ASSETS, "Contents.json"), {"info": {"author": "xcode", "version": 1}})

    accent = os.path.join(ASSETS, "AccentColor.colorset")
    os.makedirs(accent, exist_ok=True)
    write_json(os.path.join(accent, "Contents.json"), {
        "colors": [{"idiom": "universal", "color": {"color-space": "srgb", "components": {
            "red": "0.486", "green": "0.361", "blue": "1.000", "alpha": "1.000"}}}],
        "info": {"author": "xcode", "version": 1}})

    for name, theme in THEMES.items():
        icon = draw_icon(theme)
        folder = os.path.join(ASSETS, f"{name}.appiconset")
        os.makedirs(folder, exist_ok=True)
        icon.save(os.path.join(folder, "icon.png"))
        write_json(os.path.join(folder, "Contents.json"), {
            "images": [{"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
            "info": {"author": "xcode", "version": 1}})

        prev = PREVIEW_NAMES[name]
        pfolder = os.path.join(ASSETS, f"{prev}.imageset")
        os.makedirs(pfolder, exist_ok=True)
        icon.resize((240, 240), Image.LANCZOS).save(os.path.join(pfolder, "preview.png"))
        write_json(os.path.join(pfolder, "Contents.json"), {
            "images": [{"filename": "preview.png", "idiom": "universal", "scale": "1x"}],
            "info": {"author": "xcode", "version": 1}})
        print("ok", name)


if __name__ == "__main__":
    main()
