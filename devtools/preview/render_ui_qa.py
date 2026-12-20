#!/usr/bin/env python3
"""Dual-screen (390x844 & 360x667) Visual QA renderer for 《海上求生》.

Runs the real Lua game (WorldRender + Hud + UIKit + Widgets + Icons) against a
flexbox layout solver + PIL NanoVG/UI renderer that composites the real PNGs
from assets/image/ui/*.png and assets/image/icons/*.png.
"""
import math
import os
from pathlib import Path
import sys
import lupa.lua54 as lua54
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(r"c:/Users/Administrator/Desktop/海上求生")
ASSETS_DIR = ROOT / "assets"
OUT_DIR = Path(r"C:/Users/Administrator/.gemini/antigravity/brain/359c48a7-ca4a-495f-97c5-f6373d515922/qa_shots")
OUT_DIR.mkdir(parents=True, exist_ok=True)

FONT_REG = r"C:\Windows\Fonts\msyh.ttc"
FONT_BOLD = r"C:\Windows\Fonts\msyhbd.ttc"
_FONT_CACHE = {}


def get_font(size: float, bold: bool = False):
    px = max(8, int(round(size)))
    key = (px, bool(bold))
    if key not in _FONT_CACHE:
        path = FONT_BOLD if (bold and os.path.exists(FONT_BOLD)) else FONT_REG
        try:
            _FONT_CACHE[key] = ImageFont.truetype(path, px)
        except Exception:
            _FONT_CACHE[key] = ImageFont.load_default()
    return _FONT_CACHE[key]


def measure_text(text: str, size: float, bold: bool = False):
    if not text:
        return 0.0, size * 1.2
    font = get_font(size, bold)
    bbox = font.getbbox(text)
    return float(bbox[2] - bbox[0]), float(max(size * 1.15, bbox[3] - bbox[1]))


def wrap_text(text: str, max_w: float, size: float, bold: bool = False):
    if not text:
        return [""]
    lines = []
    for para in text.split("\n"):
        cur = ""
        for ch in para:
            cand = cur + ch
            w, _ = measure_text(cand, size, bold)
            if cur and w > max_w:
                lines.append(cur)
                cur = ch
            else:
                cur = cand
        lines.append(cur)
    return lines


def parse_color(c):
    if c is None:
        return (255, 255, 255, 255)
    if isinstance(c, dict):
        return (int(c.get(1, 255)), int(c.get(2, 255)), int(c.get(3, 255)), int(c.get(4, 255)))
    try:
        return (int(c[1]), int(c[2]), int(c[3]), int(c[4]))
    except Exception:
        return (255, 255, 255, 255)


def mat_mul(m1, m2):
    # [a, b, c, d, e, f] where x' = a*x + c*y + e, y' = b*x + d*y + f
    a1, b1, c1, d1, e1, f1 = m1
    a2, b2, c2, d2, e2, f2 = m2
    return [
        a1 * a2 + c1 * b2,
        b1 * a2 + d1 * b2,
        a1 * c2 + c1 * d2,
        b1 * c2 + d1 * d2,
        a1 * e2 + c1 * f2 + e1,
        b1 * e2 + d1 * f2 + f1,
    ]


class PILNvgRenderer:
    def __init__(self, width: int, height: int, scale: int = 2):
        self.w = width
        self.h = height
        self.s = scale
        self.img = Image.new("RGB", (width * scale, height * scale), (40, 138, 196))
        self.draw = ImageDraw.Draw(self.img, "RGBA")
        self.textures = {}
        self.next_tex = 1
        self.stack = []
        self.reset_state()

    def reset_state(self):
        self.path = []
        self.subpaths = []
        self.cur_pt = (0.0, 0.0)
        self.fill_color = (0, 0, 0, 255)
        self.stroke_color = (0, 0, 0, 255)
        self.fill_paint = None
        self.stroke_paint = None
        self.stroke_w = 1.0
        self.alpha = 1.0
        self.mat = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0]
        self.font_size = 16.0
        self.font_bold = False
        self.text_align = 1 | 64
        self.scissor = None

    def xform(self, x, y):
        a, b, c, d, e, f = self.mat
        return (a * x + c * y + e) * self.s, (b * x + d * y + f) * self.s

    def xform_len(self, v):
        a, b, c, d, _, _ = self.mat
        sx = math.hypot(a, b)
        sy = math.hypot(c, d)
        return v * (sx + sy) * 0.5 * self.s

    def translate(self, x, y):
        self.mat = mat_mul(self.mat, [1.0, 0.0, 0.0, 1.0, float(x), float(y)])

    def scale(self, sx, sy):
        self.mat = mat_mul(self.mat, [float(sx), 0.0, 0.0, float(sy), 0.0, 0.0])

    def rotate(self, ang):
        cs, sn = math.cos(float(ang)), math.sin(float(ang))
        self.mat = mat_mul(self.mat, [cs, sn, -sn, cs, 0.0, 0.0])

    def load_image(self, rel_path: str):
        p = ASSETS_DIR / str(rel_path)
        if not p.is_file():
            return 0
        im = Image.open(p).convert("RGBA")
        tid = self.next_tex
        self.next_tex += 1
        self.textures[tid] = im
        return tid

    def begin_path(self):
        self.subpaths = []
        self.path = []

    def close_path(self):
        if self.path:
            self.subpaths.append(("poly", self.path, True))
            self.path = []

    def move_to(self, x, y):
        if self.path:
            self.subpaths.append(("poly", self.path, False))
        self.cur_pt = (x, y)
        self.path = [self.xform(x, y)]

    def line_to(self, x, y):
        self.cur_pt = (x, y)
        self.path.append(self.xform(x, y))

    def quad_to(self, cx, cy, x, y):
        x0, y0 = self.cur_pt
        for i in range(1, 7):
            t = i / 6.0
            u = 1.0 - t
            px = u * u * x0 + 2 * u * t * cx + t * t * x
            py = u * u * y0 + 2 * u * t * cy + t * t * y
            self.path.append(self.xform(px, py))
        self.cur_pt = (x, y)

    def bezier_to(self, c1x, c1y, c2x, c2y, x, y):
        x0, y0 = self.cur_pt
        for i in range(1, 9):
            t = i / 8.0
            u = 1.0 - t
            px = u**3 * x0 + 3 * u**2 * t * c1x + 3 * u * t**2 * c2x + t**3 * x
            py = u**3 * y0 + 3 * u**2 * t * c1y + 3 * u * t**2 * c2y + t**3 * y
            self.path.append(self.xform(px, py))
        self.cur_pt = (x, y)

    def arc(self, cx, cy, r, a0, a1, winding):
        if winding == 2:
            while a1 < a0:
                a1 += math.tau
        else:
            while a1 > a0:
                a1 -= math.tau
        steps = 16
        for i in range(steps + 1):
            a = a0 + (a1 - a0) * (i / steps)
            pt = (cx + math.cos(a) * r, cy + math.sin(a) * r)
            self.cur_pt = pt
            self.path.append(self.xform(pt[0], pt[1]))

    def rect(self, x, y, w, h):
        p0 = self.xform(x, y)
        p1 = self.xform(x + w, y)
        p2 = self.xform(x + w, y + h)
        p3 = self.xform(x, y + h)
        self.subpaths.append(("rect", (x, y, w, h, [p0, p1, p2, p3]), True))

    def rounded_rect(self, x, y, w, h, r):
        self.subpaths.append(("rrect", (x, y, w, h, r), True))

    def circle(self, cx, cy, r):
        self.subpaths.append(("ellipse", (cx, cy, r, r), True))

    def ellipse(self, cx, cy, rx, ry):
        self.subpaths.append(("ellipse", (cx, cy, rx, ry), True))

    def _effective_color(self, c):
        return (c[0], c[1], c[2], max(0, min(255, int(round(c[3] * self.alpha)))))

    def _blit_image_paint(self, paint, rx, ry, rw, rh):
        ox, oy, ex, ey, _ang, img_id, pa = paint["args"]
        src = self.textures.get(int(img_id))
        if src is None or rw <= 0 or rh <= 0 or ex <= 0 or ey <= 0:
            return
        u0 = (rx - ox) / ex
        v0 = (ry - oy) / ey
        u1 = (rx + rw - ox) / ex
        v1 = (ry + rh - oy) / ey
        sx0 = max(0, min(src.width, int(round(u0 * src.width))))
        sy0 = max(0, min(src.height, int(round(v0 * src.height))))
        sx1 = max(sx0 + 1, min(src.width, int(round(u1 * src.width))))
        sy1 = max(sy0 + 1, min(src.height, int(round(v1 * src.height))))
        crop = src.crop((sx0, sy0, sx1, sy1))
        dx, dy = self.xform(rx, ry)
        dx2, dy2 = self.xform(rx + rw, ry + rh)
        pw = max(1, int(round(abs(dx2 - dx))))
        ph = max(1, int(round(abs(dy2 - dy))))
        resample = Image.Resampling.NEAREST if (pw >= crop.width or crop.width <= 400) else Image.Resampling.BILINEAR
        scaled = crop.resize((pw, ph), resample)
        if dx2 < dx:
            scaled = scaled.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        if dy2 < dy:
            scaled = scaled.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        a_mul = float(pa) * self.alpha
        if a_mul < 0.999:
            r_, g_, b_, a_ = scaled.split()
            a_ = a_.point(lambda v: int(v * a_mul))
            scaled = Image.merge("RGBA", (r_, g_, b_, a_))
        px = int(round(min(dx, dx2)))
        py = int(round(min(dy, dy2)))
        # Clip to target image bounds so alpha_composite never rejects negative offsets
        if px >= self.img.width or py >= self.img.height or px + pw <= 0 or py + ph <= 0:
            return
        cx0 = max(0, -px)
        cy0 = max(0, -py)
        cx1 = min(pw, self.img.width - px)
        cy1 = min(ph, self.img.height - py)
        if cx1 <= cx0 or cy1 <= cy0:
            return
        if cx0 > 0 or cy0 > 0 or cx1 < pw or cy1 < ph:
            scaled = scaled.crop((cx0, cy0, cx1, cy1))
            px += cx0
            py += cy0
        self.img.paste(scaled, (px, py), scaled)

    def fill(self):
        shapes = list(self.subpaths)
        if self.path:
            shapes.append(("poly", self.path, True))
        if self.fill_paint is not None:
            kind = self.fill_paint["kind"]
            if kind == "nvgImagePattern":
                for skind, data, _ in shapes:
                    if skind == "rect":
                        rx, ry, rw, rh, _ = data
                        self._blit_image_paint(self.fill_paint, rx, ry, rw, rh)
                return
            if kind == "nvgRadialGradient":
                a = self.fill_paint["args"]
                cx, cy, r0, r1 = a[0], a[1], a[2], a[3]
                c_in = parse_color(a[4])
                c_out = parse_color(a[5])
                if c_in[3] > c_out[3] and c_in[3] > 2:
                    steps = 5
                    for step in range(steps, 0, -1):
                        t = step / steps
                        rr = r0 + (r1 - r0) * t
                        k = 1.0 - t
                        col = (
                            int(c_out[0] + (c_in[0] - c_out[0]) * k),
                            int(c_out[1] + (c_in[1] - c_out[1]) * k),
                            int(c_out[2] + (c_in[2] - c_out[2]) * k),
                            int((c_out[3] + (c_in[3] - c_out[3]) * k) * self.alpha / steps),
                        )
                        sx0, sy0 = self.xform(cx - rr, cy - rr)
                        sx1, sy1 = self.xform(cx + rr, cy + rr)
                        self.draw.ellipse([min(sx0, sx1), min(sy0, sy1), max(sx0, sx1), max(sy0, sy1)], fill=col)
                return
            if kind == "nvgBoxGradient":
                a = self.fill_paint["args"]
                bx, by, bw, bh, br, feather = a[0], a[1], a[2], a[3], a[4], a[5]
                c_in = parse_color(a[6])
                c_out = parse_color(a[7])
                if c_out[3] > 2 and c_in[3] <= 2:
                    # Outer feathered vignette (e.g. low-HP screen danger halo)
                    for skind, data, _ in shapes:
                        if skind == "rect":
                            rx, ry, rw, rh, _ = data
                            band = max(4.0, feather * 0.55)
                            steps = 10
                            sw_px = max(1, int(round((band / steps) * self.s * 1.45)))
                            for i in range(steps):
                                t = i / max(1, steps - 1)
                                inset_i = t * band
                                a_i = int(c_out[3] * self.alpha * ((1.0 - t) ** 1.75) * 0.78)
                                if a_i <= 1:
                                    continue
                                col = (c_out[0], c_out[1], c_out[2], a_i)
                                p0 = self.xform(rx + inset_i, ry + inset_i)
                                p1 = self.xform(rx + rw - inset_i, ry + rh - inset_i)
                                rr = max(0, int(round(max(0.0, br * (0.4 + 0.6 * t)) * self.s)))
                                self.draw.rounded_rectangle(
                                    [min(p0[0], p1[0]), min(p0[1], p1[1]), max(p0[0], p1[0]), max(p0[1], p1[1])],
                                    radius=rr,
                                    outline=col,
                                    width=sw_px,
                                )
                    return
                if c_in[3] > 2:
                    p0 = self.xform(bx - feather * 0.35, by - feather * 0.35)
                    p1 = self.xform(bx + bw + feather * 0.35, by + bh + feather * 0.35)
                    col = self._effective_color((c_in[0], c_in[1], c_in[2], int(c_in[3] * 0.30)))
                    self.draw.rounded_rectangle(
                        [min(p0[0], p1[0]), min(p0[1], p1[1]), max(p0[0], p1[0]), max(p0[1], p1[1])],
                        radius=max(2, int((br + feather * 0.25) * self.s)),
                        fill=col,
                    )
                return
            if kind == "nvgLinearGradient":
                a = self.fill_paint["args"]
                c0 = parse_color(a[4])
                c1 = parse_color(a[5])
                col = self._effective_color(((c0[0] + c1[0]) // 2, (c0[1] + c1[1]) // 2, (c0[2] + c1[2]) // 2, (c0[3] + c1[3]) // 2))
            else:
                col = self._effective_color(self.fill_color)
        else:
            col = self._effective_color(self.fill_color)

        if col[3] <= 0:
            return
        for kind, data, _ in shapes:
            if kind == "rect":
                _, _, _, _, pts = data
                self.draw.polygon(pts, fill=col)
            elif kind == "rrect":
                x, y, w, h, r = data
                p0 = self.xform(x, y)
                p1 = self.xform(x + w, y + h)
                rr = max(0, int(round(self.xform_len(r))))
                self.draw.rounded_rectangle([min(p0[0], p1[0]), min(p0[1], p1[1]), max(p0[0], p1[0]), max(p0[1], p1[1])], radius=rr, fill=col)
            elif kind == "ellipse":
                cx, cy, rx, ry = data
                p0 = self.xform(cx - rx, cy - ry)
                p1 = self.xform(cx + rx, cy + ry)
                self.draw.ellipse([min(p0[0], p1[0]), min(p0[1], p1[1]), max(p0[0], p1[0]), max(p0[1], p1[1])], fill=col)
            elif kind == "poly" and len(data) >= 3:
                self.draw.polygon(data, fill=col)

    def stroke(self):
        shapes = list(self.subpaths)
        if self.path:
            shapes.append(("poly", self.path, False))
        col = self._effective_color(self.stroke_color)
        if col[3] <= 0:
            return
        sw = max(1, int(round(self.xform_len(self.stroke_w))))
        for kind, data, closed in shapes:
            if kind == "rect":
                _, _, _, _, pts = data
                self.draw.line(pts + [pts[0]], fill=col, width=sw)
            elif kind == "rrect":
                x, y, w, h, r = data
                p0 = self.xform(x, y)
                p1 = self.xform(x + w, y + h)
                rr = max(0, int(round(self.xform_len(r))))
                self.draw.rounded_rectangle([min(p0[0], p1[0]), min(p0[1], p1[1]), max(p0[0], p1[0]), max(p0[1], p1[1])], radius=rr, outline=col, width=sw)
            elif kind == "ellipse":
                cx, cy, rx, ry = data
                p0 = self.xform(cx - rx, cy - ry)
                p1 = self.xform(cx + rx, cy + ry)
                self.draw.ellipse([min(p0[0], p1[0]), min(p0[1], p1[1]), max(p0[0], p1[0]), max(p0[1], p1[1])], outline=col, width=sw)
            elif kind == "poly" and len(data) >= 2:
                pts = data + ([data[0]] if closed else [])
                self.draw.line(pts, fill=col, width=sw)

    def draw_text(self, x, y, txt: str):
        if not txt:
            return
        px, py = self.xform(x, y)
        font = get_font(self.xform_len(self.font_size), self.font_bold)
        col = self._effective_color(self.fill_color)
        anc_h = "m" if (self.text_align & 2) else ("r" if (self.text_align & 4) else "l")
        anc_v = "m" if (self.text_align & 16) else ("t" if (self.text_align & 8) else ("b" if (self.text_align & 32) else "s"))
        try:
            self.draw.text((px, py), txt, font=font, fill=col, anchor=anc_h + anc_v)
        except Exception:
            self.draw.text((px, py), txt, font=font, fill=col)

    def save(self):
        self.stack.append((self.fill_color, self.stroke_color, self.fill_paint, self.stroke_paint,
                           self.stroke_w, self.alpha, list(self.mat),
                           self.font_size, self.font_bold, self.text_align, self.scissor))

    def restore(self):
        if self.stack:
            (self.fill_color, self.stroke_color, self.fill_paint, self.stroke_paint,
             self.stroke_w, self.alpha, self.mat,
             self.font_size, self.font_bold, self.text_align, self.scissor) = self.stack.pop()


def prop(w, k, default=None):
    try:
        v = w.props[k]
        return default if v is None else v
    except Exception:
        return default


def resolve_len(val, parent, default=None):
    if val is None:
        return default
    if isinstance(val, (int, float)):
        return float(val)
    if isinstance(val, str) and val.endswith("%"):
        try:
            return parent * float(val[:-1]) / 100.0
        except Exception:
            return default
    return default


def layout_node(w, x: float, y: float, pw: float, ph: float, parent_w_hint=None, parent_h_hint=None):
    if not w.IsVisible(w):
        w.layout = {"x": x, "y": y, "w": 0.0, "h": 0.0}
        return

    name = w.__name
    pad_l = float(prop(w, "paddingLeft") or prop(w, "paddingHorizontal") or prop(w, "padding") or 0)
    pad_r = float(prop(w, "paddingRight") or prop(w, "paddingHorizontal") or prop(w, "padding") or 0)
    pad_t = float(prop(w, "paddingTop") or prop(w, "paddingVertical") or prop(w, "padding") or 0)
    pad_b = float(prop(w, "paddingBottom") or prop(w, "paddingVertical") or prop(w, "padding") or 0)
    gap = float(prop(w, "gap") or 0)

    lw = resolve_len(prop(w, "width"), pw, None)
    lh = resolve_len(prop(w, "height"), ph, None)
    if prop(w, "size") is not None and isinstance(prop(w, "size"), (int, float)):
        s = float(prop(w, "size"))
        lw = lw if lw is not None else s
        lh = lh if lh is not None else s

    if name == "Label":
        txt = str(prop(w, "text") or "")
        fs = float(prop(w, "fontSize") or 14) * (96.0 / 72.0)
        bold = (prop(w, "fontWeight") == "bold")
        ws = prop(w, "whiteSpace")
        if lw is None:
            tw, th = measure_text(txt, fs, bold)
            lw = min(pw, tw + 4)
        if lh is None:
            if ws == "normal":
                lines = wrap_text(txt, max(20, lw), fs, bold)
                lh_k = float(prop(w, "lineHeight") or 1.3)
                lh = len(lines) * fs * lh_k + 4
            else:
                _, th = measure_text(txt, fs, bold)
                lh = th + 2

    kids = list(w.GetChildren(w).values())
    flex_dir = prop(w, "flexDirection") or "column"
    in_flow = [c for c in kids if c.IsVisible(c) and prop(c, "position") != "absolute"]
    abs_kids = [c for c in kids if c.IsVisible(c) and prop(c, "position") == "absolute"]

    # Shrink-wrap width when width is omitted on auto containers / absolute HUD panels
    if lw is None:
        if parent_w_hint is not None:
            lw = parent_w_hint
        elif in_flow:
            if flex_dir == "row":
                sw = pad_l + pad_r + max(0, len(in_flow) - 1) * gap
                for c in in_flow:
                    layout_node(c, 0, 0, pw, ph)
                    sw += float(c.layout["w"])
                lw = min(pw, sw)
            else:
                mw = 0.0
                for c in in_flow:
                    layout_node(c, 0, 0, pw, ph)
                    mw = max(mw, float(c.layout["w"]))
                lw = min(pw, pad_l + pad_r + mw)
        else:
            lw = pw

    max_w = resolve_len(prop(w, "maxWidth"), pw, None)
    if max_w is not None:
        lw = min(lw, max_w)
    min_w = resolve_len(prop(w, "minWidth"), pw, None)
    if min_w is not None:
        lw = max(lw, min_w)

    ar = prop(w, "aspectRatio")
    if isinstance(ar, (int, float)) and ar > 0 and lh is None and lw is not None:
        lh = lw / float(ar)

    inner_w = max(0.0, lw - pad_l - pad_r)
    if lh is None and parent_h_hint is not None:
        lh = parent_h_hint
    if lh is None:
        if flex_dir == "row" and any(float(prop(c, "flexGrow") or 0) > 0 for c in in_flow):
            fixed_row = max(0, len(in_flow) - 1) * gap
            grow_sum = 0.0
            r_specs = []
            for c in in_flow:
                fg = float(prop(c, "flexGrow") or 0)
                fb = prop(c, "flexBasis")
                if fg > 0:
                    grow_sum += fg
                    base = float(fb) if isinstance(fb, (int, float)) else 0.0
                    fixed_row += base
                    r_specs.append((c, fg, base))
                else:
                    layout_node(c, 0, 0, inner_w, ph)
                    kw = float(c.layout["w"])
                    fixed_row += kw
                    r_specs.append((c, 0.0, kw))
            extra_row = max(0.0, inner_w - fixed_row)
            max_kid_h = 0.0
            for c, fg, base in r_specs:
                cw = base + (extra_row * fg / grow_sum if (fg > 0 and grow_sum > 0) else 0.0)
                layout_node(c, 0, 0, cw, ph, parent_w_hint=(cw if fg > 0 else None))
                max_kid_h = max(max_kid_h, float(c.layout["h"]))
            lh = pad_t + pad_b + max_kid_h
        else:
            total_h = 0.0
            max_kid_h = 0.0
            for c in in_flow:
                layout_node(c, 0, 0, inner_w, ph)
                kh = float(c.layout["h"])
                if flex_dir == "column":
                    total_h += kh
                else:
                    max_kid_h = max(max_kid_h, kh)
            if flex_dir == "column":
                lh = pad_t + pad_b + total_h + max(0, len(in_flow) - 1) * gap
            else:
                lh = pad_t + pad_b + max_kid_h
    min_h = resolve_len(prop(w, "minHeight"), ph, None)
    if min_h is not None:
        lh = max(lh, min_h)

    inner_h = max(0.0, lh - pad_t - pad_b)

    lx, ly = x, y
    if prop(w, "position") == "absolute":
        if prop(w, "left") is not None:
            lx = x + resolve_len(prop(w, "left"), pw, 0)
        elif prop(w, "right") is not None:
            lx = x + pw - resolve_len(prop(w, "right"), pw, 0) - lw
        if prop(w, "top") is not None:
            ly = y + resolve_len(prop(w, "top"), ph, 0)
        elif prop(w, "bottom") is not None:
            ly = y + ph - resolve_len(prop(w, "bottom"), ph, 0) - lh

    w.layout = {"x": lx, "y": ly, "w": lw, "h": lh}

    align_items = prop(w, "alignItems") or "stretch"
    justify = prop(w, "justifyContent") or "flex-start"

    fixed_main = max(0, len(in_flow) - 1) * gap
    grow_total = 0.0
    kid_sizes = []
    for c in in_flow:
        fg = float(prop(c, "flexGrow") or 0)
        fb = prop(c, "flexBasis")
        if fg > 0:
            grow_total += fg
            base = float(fb) if isinstance(fb, (int, float)) else 0.0
            fixed_main += base
            kid_sizes.append((c, fg, base))
        else:
            layout_node(c, 0, 0, inner_w, inner_h)
            kw, kh = float(c.layout["w"]), float(c.layout["h"])
            sz = kw if flex_dir == "row" else kh
            fixed_main += sz
            kid_sizes.append((c, 0.0, sz))

    avail_main = inner_w if flex_dir == "row" else inner_h
    extra = max(0.0, avail_main - fixed_main)
    main_sizes = []
    for c, fg, base in kid_sizes:
        sz = base + (extra * fg / grow_total if (fg > 0 and grow_total > 0) else 0.0)
        main_sizes.append(sz)

    total_used = sum(main_sizes) + max(0, len(in_flow) - 1) * gap
    cur_main = 0.0
    extra_gap = 0.0
    if grow_total == 0:
        if justify == "center":
            cur_main = max(0.0, (avail_main - total_used) * 0.5)
        elif justify == "flex-end":
            cur_main = max(0.0, avail_main - total_used)
        elif justify == "space-between" and len(in_flow) > 1:
            extra_gap = max(0.0, (avail_main - sum(main_sizes)) / (len(in_flow) - 1)) - gap

    for idx, c in enumerate(in_flow):
        msz = main_sizes[idx]
        if flex_dir == "row":
            layout_node(c, lx + pad_l + cur_main, ly + pad_t, msz, inner_h, parent_w_hint=msz)
            kw, kh = float(c.layout["w"]), float(c.layout["h"])
            cx = lx + pad_l + cur_main
            cy = ly + pad_t
            al = prop(c, "alignSelf") or align_items
            if al == "center":
                cy = ly + pad_t + (inner_h - kh) * 0.5
            elif al == "flex-end":
                cy = ly + pad_t + inner_h - kh
            layout_node(c, cx, cy, msz, inner_h, parent_w_hint=msz)
            cur_main += msz + gap + extra_gap
        else:
            fg = float(prop(c, "flexGrow") or 0)
            mt = float(prop(c, "marginTop") or 0)
            mb = float(prop(c, "marginBottom") or 0)
            al = prop(c, "alignSelf") or align_items
            stretch_w = (al == "stretch" and prop(c, "width") is None and c.__name != "Label")
            h_hint = msz if fg > 0 else None
            layout_node(c, lx + pad_l, ly + pad_t + cur_main + mt, inner_w, msz, parent_w_hint=inner_w if stretch_w else None, parent_h_hint=h_hint)
            kw, kh = float(c.layout["w"]), float(c.layout["h"])
            cx = lx + pad_l
            if al == "center":
                cx = lx + pad_l + (inner_w - kw) * 0.5
            elif al == "flex-end":
                cx = lx + pad_l + inner_w - kw
            layout_node(c, cx, ly + pad_t + cur_main + mt, inner_w if stretch_w else kw, msz, parent_w_hint=inner_w if stretch_w else None, parent_h_hint=h_hint)
            cur_main += msz + mt + mb + gap + extra_gap

    for c in abs_kids:
        layout_node(c, lx, ly, lw, lh)


def render_tree(w, r: PILNvgRenderer, lua_vg, clips: list, card_check: list):
    if not w.IsVisible(w):
        return
    lay = w.layout
    x, y, ww, hh = float(lay["x"]), float(lay["y"]), float(lay["w"]), float(lay["h"])
    name = w.__name

    if name in ("Panel", "TextField", "ScrollView"):
        bg = prop(w, "backgroundColor")
        bg_grad = prop(w, "backgroundGradient")
        bw = float(prop(w, "borderWidth") or 0)
        bc = prop(w, "borderColor")
        br = float(prop(w, "borderRadius") or 0)
        if bg is not None:
            col = parse_color(bg)
            if col[3] > 0:
                r.begin_path()
                if br > 0:
                    r.rounded_rect(x, y, ww, hh, br)
                else:
                    r.rect(x, y, ww, hh)
                r.fill_color = col
                r.fill_paint = None
                r.fill()
        elif bg_grad is not None:
            c_from = parse_color(bg_grad["from"])
            c_to = parse_color(bg_grad["to"])
            steps = 8
            for i in range(steps):
                t = i / (steps - 1)
                col = (
                    int(c_from[0] + (c_to[0] - c_from[0]) * t),
                    int(c_from[1] + (c_to[1] - c_from[1]) * t),
                    int(c_from[2] + (c_to[2] - c_from[2]) * t),
                    int(c_from[3] + (c_to[3] - c_from[3]) * t),
                )
                sh = hh / steps
                r.begin_path()
                r.rect(x, y + i * sh, ww, sh + 1)
                r.fill_color = col
                r.fill_paint = None
                r.fill()
        if bw > 0 and bc is not None:
            r.begin_path()
            r.rounded_rect(x, y, ww, hh, br)
            r.stroke_color = parse_color(bc)
            r.stroke_w = bw
            r.stroke()
        if w.Render and name in ("Panel", "SafeAreaView"):
            w.Render(w, lua_vg)
    elif name == "Label":
        txt = str(prop(w, "text") or "")
        if txt:
            fs = float(prop(w, "fontSize") or 14) * (96.0 / 72.0)
            bold = (prop(w, "fontWeight") == "bold")
            col = parse_color(prop(w, "fontColor") or {1: 255, 2: 255, 3: 255, 4: 255})
            ta = prop(w, "textAlign") or "left"
            ws = prop(w, "whiteSpace")
            stroke = prop(w, "textStroke")
            lh_k = float(prop(w, "lineHeight") or 1.25)
            lines = wrap_text(txt, max(20, ww), fs, bold) if ws == "normal" else [txt]
            stroke_pad = 4.0 if stroke is not None else 0.0
            for ln in lines:
                tw, _ = measure_text(ln, fs, bold)
                if tw + stroke_pad > ww + 3 and ww > 12 and ws != "normal":
                    clips.append(f"Label overflow: '{ln}' tw={tw + stroke_pad:.1f} > w={ww:.1f}")
            if hh > 0 and len(lines) * fs * lh_k > hh + 4:
                clips.append(f"Label vertical clip: '{txt[:18]}' need={len(lines)*fs*lh_k:.1f} > h={hh:.1f}")
            for li, ln in enumerate(lines):
                ly = y + li * fs * lh_k + fs * 0.5
                if ta == "center":
                    tx = x + ww * 0.5
                    align = 2 | 16
                elif ta == "right":
                    tx = x + ww
                    align = 4 | 16
                else:
                    tx = x
                    align = 1 | 16
                r.font_size = fs
                r.font_bold = bold
                r.text_align = align
                if stroke is not None:
                    sc = parse_color(stroke["color"])
                    r.fill_color = sc
                    for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                        r.draw_text(tx + dx, ly + dy, ln)
                r.fill_color = col
                r.draw_text(tx, ly, ln)
    elif w.Render:
        w.Render(w, lua_vg)

    if prop(w, "maxWidth") == 420:
        card_check.append((x, y, ww, hh))

    for c in w.GetChildren(w).values():
        render_tree(c, r, lua_vg, clips, card_check)


def bind_nvg(rt, r: PILNvgRenderer):
    g = rt.globals()

    def set_fill_color(vg, c):
        r.fill_color = parse_color(c)
        r.fill_paint = None

    def set_stroke_color(vg, c):
        r.stroke_color = parse_color(c)
        r.stroke_paint = None

    def set_fill_paint(vg, p):
        r.fill_paint = p

    def set_stroke_paint(vg, p):
        r.stroke_paint = p

    def make_img_pat(vg, ox, oy, ex, ey, ang, img, alpha):
        return rt.table_from({"kind": "nvgImagePattern", "args": rt.table_from([ox, oy, ex, ey, ang, img, alpha])})

    def make_lin_grad(vg, x0, y0, x1, y1, c0, c1):
        return rt.table_from({"kind": "nvgLinearGradient", "args": rt.table_from([x0, y0, x1, y1, c0, c1])})

    def make_rad_grad(vg, cx, cy, r0, r1, c0, c1):
        return rt.table_from({"kind": "nvgRadialGradient", "args": rt.table_from([cx, cy, r0, r1, c0, c1])})

    def make_box_grad(vg, x, y, w, h, r, f, c0, c1):
        return rt.table_from({"kind": "nvgBoxGradient", "args": rt.table_from([x, y, w, h, r, f, c0, c1])})

    def to_py_paint(p):
        if p is None:
            return None
        return {"kind": p["kind"], "args": [p["args"][i] for i in range(1, len(p["args"]) + 1)]}

    g._py_create_image = lambda path: r.load_image(path)
    rt.execute("function nvgCreateImage(vg, path, flags) return _py_create_image(path) end")
    g.nvgImagePattern = make_img_pat
    g.nvgLinearGradient = make_lin_grad
    g.nvgRadialGradient = make_rad_grad
    g.nvgBoxGradient = make_box_grad
    g.nvgBeginPath = lambda vg: r.begin_path()
    g.nvgClosePath = lambda vg: r.close_path()
    g.nvgMoveTo = lambda vg, x, y: r.move_to(x, y)
    g.nvgLineTo = lambda vg, x, y: r.line_to(x, y)
    g.nvgQuadTo = lambda vg, cx, cy, x, y: r.quad_to(cx, cy, x, y)
    g.nvgBezierTo = lambda vg, c1x, c1y, c2x, c2y, x, y: r.bezier_to(c1x, c1y, c2x, c2y, x, y)
    g.nvgArc = lambda vg, cx, cy, rad, a0, a1, w: r.arc(cx, cy, rad, a0, a1, w)
    g.nvgRect = lambda vg, x, y, w, h: r.rect(x, y, w, h)
    g.nvgRoundedRect = lambda vg, x, y, w, h, rad: r.rounded_rect(x, y, w, h, rad)
    g.nvgCircle = lambda vg, cx, cy, rad: r.circle(cx, cy, rad)
    g.nvgEllipse = lambda vg, cx, cy, rx, ry: r.ellipse(cx, cy, rx, ry)
    g.nvgFillColor = set_fill_color
    g.nvgStrokeColor = set_stroke_color
    g.nvgFillPaint = lambda vg, p: set_fill_paint(vg, to_py_paint(p))
    g.nvgStrokePaint = lambda vg, p: set_stroke_paint(vg, to_py_paint(p))
    g.nvgFill = lambda vg: r.fill()
    g.nvgStroke = lambda vg: r.stroke()
    g.nvgStrokeWidth = lambda vg, w: setattr(r, "stroke_w", float(w))
    g.nvgGlobalAlpha = lambda vg, a: setattr(r, "alpha", float(a))
    g.nvgSave = lambda vg: r.save()
    g.nvgRestore = lambda vg: r.restore()
    g.nvgTranslate = lambda vg, x, y: r.translate(x, y)
    g.nvgScale = lambda vg, sx, sy: r.scale(sx, sy)
    g.nvgRotate = lambda vg, ang: r.rotate(ang)
    g.nvgResetTransform = lambda vg: setattr(r, "mat", [1.0, 0.0, 0.0, 1.0, 0.0, 0.0])
    g.nvgShapeAntiAlias = lambda vg, en: None
    g.nvgScissor = lambda vg, *a: None
    g.nvgFontSize = lambda vg, sz: setattr(r, "font_size", float(sz))
    g.nvgFontFace = lambda vg, f: setattr(r, "font_bold", "bold" in str(f).lower())
    g.nvgTextAlign = lambda vg, al: setattr(r, "text_align", int(al))
    g.nvgText = lambda vg, x, y, txt: r.draw_text(x, y, str(txt))


def capture_shot(rt, Stub, root, w: int, h: int, fname: str):
    Stub.SetScreen(w * 2, h * 2)
    # Use a fresh Lua vg handle each frame so UIKit ctxCache_ reloads textures into this PILNvgRenderer
    vg = rt.table_from({})
    r = PILNvgRenderer(w, h, scale=2)
    bind_nvg(rt, r)
    layout_node(root, 0, 0, float(w), float(h))
    clips = []
    cards = []
    render_tree(root, r, vg, clips, cards)
    out_path = OUT_DIR / fname
    r.img.save(out_path, "PNG")
    print(f"[QA_SHOT] {fname} ({w}x{h}) textures={len(r.textures)} cards={len(cards)} clips={len(clips)}")
    for c in clips:
        print("  CLIP:", c)
    return out_path, clips, cards


def main():
    os.chdir(ROOT)
    rt = lua54.LuaRuntime(unpack_returned_tuples=True)
    rt.execute("""
    package.path = "scripts/?.lua;tests/?.lua;" .. package.path
    local Stub = require("stubs/engine_stub")
    local UIStub = require("stubs/ui_stub")
    package.preload["urhox-libs/UI"] = function() return UIStub end
    dofile("scripts/main.lua")
    Start()
    """)
    g = rt.globals()
    Stub = rt.eval("require('stubs/engine_stub')")
    Hud = rt.eval("require('Game/Hud')")

    rt.execute("""
    local UIStub = require('stubs/ui_stub')
    local Config = require('Game/Config')
    local State = require('Game/State')
    local Build = require('Game/Build')
    local startBtn = UIStub.Find(function(w) return w.props.text == Config.Text.start and w.props.onClick ~= nil end)
    UIStub.Click(startBtn)
    State.AddItem("wood", 99)
    State.AddItem("scrap", 40)
    State.AddItem("coin", 250)
    State.AddItem("coconut", 5)
    State.AddItem("fish_cooked", 3)
    State.AddItem("rope", 30)
    State.AddItem("rod", 1)
    State.AddItem("cup_freshwater", 2)
    State.AddItem("potato", 4)
    State.AddItem("seed_potato", 3)
    State.AddItem("metal", 20)
    State.AddItem("cloth", 20)
    State.AddItem("plastic", 20)
    State.AddItem("straw", 20)
    State.AddItem("glass", 20)
    State.AddItem("leaf", 30)
    State.AddItem("plank", 30)
    State.AddItem("nail", 20)
    State.AddXP(6000)
    for _, b in ipairs(Config.Builds) do State.data.blueprints[b.id] = true end
    Build.Place("foundation", 2, 0)
    Build.Place("foundation", 2, 1)
    Build.Place("foundation", 2, -1)
    Build.Place("foundation", -1, 2)
    Build.Place("foundation", 0, 2)
    Build.Place("foundation", 1, 2)
    Build.Place("purifier", 2, 0)
    Build.Place("stew_pot", 2, 1)
    Build.Place("loom", 2, -1)
    Build.Place("hammock", -1, 2)
    Build.Place("parasol", 0, 2)
    Build.Place("beehive", 1, 2)
    Build.Place("planter", -1, 1)
    Build.Place("lantern", 0, -1)
    Build.Place("sprinkler", -1, -1)
    local Island = require("Game/Island")
    local World = require("Game/World")
    Island.SpawnMerchant()
    World.merchantPos.x = World.raft.x + 3.2
    World.merchantPos.y = World.raft.y + 1.8
    local fn = _G["HandleUpdate"]
    for i = 1, 25 do fn("Update", require("stubs/engine_stub").EventData(0.016)) end
    """)

    root = Hud._GetRoot()
    shots = [
        ("hud", None, [(390, 844, "qa_hud_390x844.png"), (360, 667, "qa_hud_360x667.png")]),
        ("status", "status", [(390, 844, "qa_status_390x844.png"), (360, 667, "qa_status_360x667.png")]),
        ("goals", "journal", [(390, 844, "qa_goals_390x844.png"), (360, 667, "qa_goals_360x667.png")]),
        ("merchant", "merchant", [(390, 844, "qa_merchant_390x844.png"), (360, 667, "qa_merchant_360x667.png")]),
        ("settings", "settings", [(390, 844, "qa_settings_390x844.png"), (360, 667, "qa_settings_360x667.png")]),
        ("bag", "bag", [(390, 844, "qa_bag_390x844.png"), (360, 667, "qa_bag_360x667.png")]),
        ("build", "build", [(390, 844, "qa_build_390x844.png"), (360, 667, "qa_build_360x667.png")]),
        ("reset", "reset1", [(390, 844, "qa_reset_confirm_390x844.png")]),
    ]

    all_clips = []
    # Assert normal player HUD does NOT instantiate admin entry
    admin_entry_normal = rt.eval('require("stubs/ui_stub").Find(function(w) return w.props.id == "adminConsoleEntry" end)')
    if admin_entry_normal is not None:
        raise RuntimeError("SECURITY REGRESSION: adminConsoleEntry created for non-admin user!")

    for tag, popup_name, targets in shots:
        if popup_name == "journal":
            rt.execute("require('Game/State').data.quest = 4; require('Game/State').Emit('quest')")
        if popup_name:
            Hud.OpenPopup(popup_name)
            rt.execute('HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))')
        for w, h, fname in targets:
            _, clips, _ = capture_shot(rt, Stub, root, w, h, fname)
            all_clips.extend(clips)
        if popup_name:
            rt.execute("require('Game/Hud').ClosePopup()")
            rt.execute('HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))')

    rt.execute("""
    local State = require('Game/State')
    local World = require('Game/World')
    local Fishing = require('Game/Fishing')
    State.data.dayNight.time = 0.78
    State.AddItem("rod_2", 1, true)
    World.SpawnGoldTide(World.raft.x + 2.0, World.raft.y + 1.0, 60)
    World.StartFishing()
    Fishing.state = "bite"
    Fishing.pullChance = Fishing.GetPullChance(Fishing.targetFish, State.RodLevel(), true)
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    local bar = require("stubs/ui_stub").Find(function(w) return w.props.id == "fishingActionBar" end)
    if bar then bar:Show() end
    """)
    for w, h, fname in [(390, 844, "qa_fishing_night_390x844.png"), (360, 667, "qa_fishing_night_360x667.png")]:
        _, clips, _ = capture_shot(rt, Stub, root, w, h, fname)
        all_clips.extend(clips)

    # Custom warm-wood toast banner (dual-screen)
    rt.execute("""
    require('Game/Fishing').Cancel()
    require('Game/State').data.dayNight.time = 0.25
    local Hud = require('Game/Hud')
    Hud.Toast("附近没有漂流物", "info")
    for i = 1, 14 do HandleUpdate("Update", require("stubs/engine_stub").EventData(0.02)) end
    """)
    for w, h, fname in [(390, 844, "qa_toast_banner_390x844.png"), (360, 667, "qa_toast_banner_360x667.png")]:
        _, clips, _ = capture_shot(rt, Stub, root, w, h, fname)
        all_clips.extend(clips)

    # Frameless treasure reveal showcase (《挖到大宝藏了2》 LootReveal style, dual-screen)
    rt.execute("""
    local Hud = require('Game/Hud')
    Hud.ShowCardReveal({
        tier = 4,
        stars = 5,
        ribbon = "传说遗珍",
        name = "黄金帆船像",
        note = "估值 320 金 · 赶海挖沙",
        iconKind = "relic_gold_galleon",
        rgb = { 255, 198, 72 },
    })
    for i = 1, 36 do HandleUpdate("Update", require("stubs/engine_stub").EventData(0.05)) end
    """)
    for w, h, fname in [(390, 844, "qa_card_reveal_390x844.png"), (360, 667, "qa_card_reveal_360x667.png")]:
        rt.execute(f'''
        local es = require("stubs/engine_stub")
        es.screenW, es.screenH = {w}, {h}
        require("stubs/ui_stub").Layout(require("Game/Hud")._GetRoot(), 0, 0, {w}, {h})
        HandleUpdate("Update", es.EventData(0.016))
        ''')
        _, clips, _ = capture_shot(rt, Stub, root, w, h, fname)
        all_clips.extend(clips)
    rt.execute("require('Game/Hud').CloseCardReveal(); HandleUpdate('Update', require('stubs/engine_stub').EventData(0.016))")

    # Ocean Golden Fish Tide + Injured Giant Whale Rescue showcase
    rt.execute("""
    local World = require('Game/World')
    World.SpawnGoldTide(World.raft.x + 3.2, World.raft.y + 4.8, 60)
    World.SpawnRescue("giant", World.raft.x - 4.0, World.raft.y + 3.4, 60)
    World.cam.x, World.cam.y = World.raft.x, World.raft.y + 1.5
    for i = 1, 4 do HandleUpdate("Update", require("stubs/engine_stub").EventData(0.03)) end
    """)
    _, clips, _ = capture_shot(rt, Stub, root, 390, 844, "qa_ocean_goldtide_rescue_390x844.png")
    all_clips.extend(clips)
    rt.execute("""
    local World = require('Game/World')
    World.encounters.goldTide.active = false
    World.encounters.rescue.active = false
    World.cam.x, World.cam.y = World.raft.x, World.raft.y
    """)

    rt.execute("""
    require('Game/Fishing').Cancel()
    require('Game/State').data.dayNight.time = 0.25
    require('Game/Hud').OpenBuildTarget("craft", "rod")
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    """)
    _, clips, _ = capture_shot(rt, Stub, root, 390, 844, "qa_build_craft_390x844.png")
    all_clips.extend(clips)
    rt.execute("require('Game/Hud').ClosePopup(); HandleUpdate('Update', require('stubs/engine_stub').EventData(0.016))")

    # Large multi-zone explorable island + beach-combing dig clues (dual-screen)
    rt.execute("""
    local Island = require('Game/Island')
    local World = require('Game/World')
    World.EnterIsland("near_1")
    Island.player.x = -2.8
    Island.player.y = -6.2
    World.cam.x = -0.6
    World.cam.y = -1.6
    for i = 1, 3 do HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016)) end
    """)
    for w, h, fname in [(390, 844, "qa_island_390x844.png"), (360, 667, "qa_island_360x667.png"), (390, 844, "qa_island_beachcombing_390x844.png")]:
        _, clips, _ = capture_shot(rt, Stub, root, w, h, fname)
        all_clips.extend(clips)
    rt.execute("require('Game/World').LeaveIsland()")

    # Side-scrolling underwater shipwreck diving (dual-screen: active harpoon + fish + clam states + hull pry)
    rt.execute("""
    local Dive = require('Game/Dive')
    local World = require('Game/World')
    World.EnterDive(1, true)
    for i = 1, 12 do
        Dive.diver.x = -3.4
        Dive.diver.y = -9.9
        Dive.diver.face = 1
        Dive.diver.invuln = 0
        Dive.ox = 74
        World.cam.x = -0.2
        World.cam.y = -10.8
        HandleUpdate("Update", require("stubs/engine_stub").EventData(0.08))
    end
    Dive.time = 3.6
    Dive.diver.x = -3.6
    Dive.diver.y = -9.9
    Dive.diver.face = 1
    Dive.diver.invuln = 0
    Dive.ox = 74
    Dive.fishCaught = 2
    Dive.collectedCount = 1
    Dive.fish[4].x = -0.3
    Dive.fish[4].y = -9.7
    Dive.fish[4].dir = -1
    Dive.fish[5].x = -4.2
    Dive.fish[5].y = -7.6
    Dive.treasures[3].work = 2
    Dive.harpoon.state = "out"
    Dive.harpoon.dx = 0.99
    Dive.harpoon.dy = 0.06
    Dive.harpoon.x = -1.2
    Dive.harpoon.y = -9.75
    Dive.harpoon.dist = 2.4
    World.cam.x = -0.4
    World.cam.y = -10.8
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.001))
    """)
    for w, h, fname in [(390, 844, "qa_dive_390x844.png"), (360, 667, "qa_dive_360x667.png")]:
        _, clips, _ = capture_shot(rt, Stub, root, w, h, fname)
        all_clips.extend(clips)
    rt.execute("require('Game/World').LeaveDive('manual')")

    # Vehicle visual progression showcases (Tier 6 Twin Yacht & Tier 8 Colossal 4-Deck Cruise Liner)
    rt.execute("""
    local State = require('Game/State')
    local World = require('Game/World')
    local Build = require('Game/Build')
    World.mode = "ocean"
    State.data.dayNight.time = 0.25
    State.data.raft.vehicle = 6
    State.EnsureVesselHullTiles(6)
    State.SetActiveDeck(2)
    World.cam.x = World.raft.x
    World.cam.y = World.raft.y
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    """)
    for w, h, fname in [(390, 844, "qa_vehicle_t6_390x844.png"), (360, 667, "qa_vehicle_t6_360x667.png")]:
        _, clips, _ = capture_shot(rt, Stub, root, w, h, fname)
        all_clips.extend(clips)

    rt.execute("""
    local State = require('Game/State')
    local World = require('Game/World')
    State.data.raft.vehicle = 7
    State.EnsureVesselHullTiles(7)
    State.SetActiveDeck(3)
    World.cam.x = World.raft.x
    World.cam.y = World.raft.y
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    """)
    for w, h, fname in [(390, 844, "qa_vehicle_t7_3f_390x844.png"), (360, 667, "qa_vehicle_t7_3f_360x667.png")]:
        _, clips, _ = capture_shot(rt, Stub, root, w, h, fname)
        all_clips.extend(clips)

    rt.execute("""
    require('Game/State').SetActiveDeck(2)
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    """)
    _, clips, _ = capture_shot(rt, Stub, root, 390, 844, "qa_vehicle_t7_2f_390x844.png")
    all_clips.extend(clips)

    rt.execute("""
    local State = require('Game/State')
    local World = require('Game/World')
    local Build = require('Game/Build')
    State.AddXP(80000)
    State.AddItem("wood", 120); State.AddItem("plank", 80); State.AddItem("metal", 80)
    State.AddItem("cloth", 80); State.AddItem("leaf", 80); State.AddItem("rope", 80)
    State.AddItem("stone", 40); State.AddItem("nail", 40); State.AddItem("clay", 40)
    State.data.raft.vehicle = 8
    State.EnsureVesselHullTiles(8)
    Build.Place("bed", -1, -1, 0, 2)
    Build.Place("stew_pot", 1, -1, 0, 2)
    Build.Place("lantern", -1, 1, 0, 2)
    Build.Place("parasol", -2, 1, 0, 3)
    Build.Place("hammock", 2, 1, 0, 3)
    Build.Place("planter", 0, -2, 0, 3)
    Build.Place("chest", -2, 0, 0, 1)
    Build.Place("lantern", 0, 1, 0, 4)
    State.SetActiveDeck(4)
    World.AnchorMerchantNearRaft(true)
    World.cam.x = World.raft.x
    World.cam.y = World.raft.y
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    """)
    for w, h, fname in [(390, 844, "qa_vehicle_t8_4f_390x844.png"), (360, 667, "qa_vehicle_t8_4f_360x667.png")]:
        _, clips, _ = capture_shot(rt, Stub, root, w, h, fname)
        all_clips.extend(clips)

    rt.execute("""
    require('Game/State').SetActiveDeck(3)
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    """)
    for w, h, fname in [(390, 844, "qa_vehicle_t8_3f_390x844.png"), (360, 667, "qa_vehicle_t8_3f_360x667.png")]:
        _, clips, _ = capture_shot(rt, Stub, root, w, h, fname)
        all_clips.extend(clips)

    rt.execute("""
    require('Game/State').SetActiveDeck(2)
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    """)
    _, clips, _ = capture_shot(rt, Stub, root, 390, 844, "qa_vehicle_t8_2f_390x844.png")
    all_clips.extend(clips)

    rt.execute("""
    require('Game/State').SetActiveDeck(1)
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    """)
    _, clips, _ = capture_shot(rt, Stub, root, 390, 844, "qa_vehicle_t8_1f_390x844.png")
    all_clips.extend(clips)

    rt.execute("""
    require('Game/Hud').OpenBuildTarget("vehicle", 8)
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    """)
    for w, h, fname in [(390, 844, "qa_build_vehicle_390x844.png"), (360, 667, "qa_build_vehicle_360x667.png")]:
        _, clips, _ = capture_shot(rt, Stub, root, w, h, fname)
        all_clips.extend(clips)
    rt.execute("require('Game/Hud').ClosePopup(); HandleUpdate('Update', require('stubs/engine_stub').EventData(0.016))")

    # Rain & Storm Weather Visual Overhaul Showcases (6 shots: ocean rain/storm, Tier 8 rain, island rain)
    rt.execute("""
    local State = require('Game/State')
    local World = require('Game/World')
    local DayNight = require('Game/DayNight')
    World.mode = "ocean"
    State.data.raft.vehicle = 1
    State.SetActiveDeck(1)
    World.cam.x = World.raft.x
    World.cam.y = World.raft.y
    State.data.dayNight.time = 0.25
    State.data.dayNight.weather = "rain"
    DayNight.SnapWeather()
    local fn = _G["HandleUpdate"]
    for i = 1, 22 do fn("Update", require("stubs/engine_stub").EventData(0.025)) end
    """)
    for w, h, fname in [(390, 844, "qa_weather_rain_390x844.png"), (360, 667, "qa_weather_rain_360x667.png")]:
        _, clips, _ = capture_shot(rt, Stub, root, w, h, fname)
        all_clips.extend(clips)

    rt.execute("""
    local State = require('Game/State')
    local DayNight = require('Game/DayNight')
    State.data.dayNight.weather = "storm"
    DayNight.SnapWeather()
    local fn = _G["HandleUpdate"]
    for i = 1, 14 do fn("Update", require("stubs/engine_stub").EventData(0.025)) end
    DayNight.TriggerLightning()
    for i = 1, 3 do fn("Update", require("stubs/engine_stub").EventData(0.022)) end
    """)
    for w, h, fname in [(390, 844, "qa_weather_storm_390x844.png"), (360, 667, "qa_weather_storm_360x667.png")]:
        _, clips, _ = capture_shot(rt, Stub, root, w, h, fname)
        all_clips.extend(clips)

    rt.execute("""
    local State = require('Game/State')
    local World = require('Game/World')
    local DayNight = require('Game/DayNight')
    State.data.dayNight.weather = "rain"
    DayNight.SnapWeather()
    State.data.raft.vehicle = 8
    State.EnsureVesselHullTiles(8)
    State.SetActiveDeck(4)
    World.AnchorMerchantNearRaft(true)
    World.cam.x = World.raft.x
    World.cam.y = World.raft.y
    local fn = _G["HandleUpdate"]
    for i = 1, 12 do fn("Update", require("stubs/engine_stub").EventData(0.025)) end
    """)
    _, clips, _ = capture_shot(rt, Stub, root, 390, 844, "qa_weather_rain_t8_390x844.png")
    all_clips.extend(clips)

    rt.execute("""
    local Island = require('Game/Island')
    local World = require('Game/World')
    local DayNight = require('Game/DayNight')
    World.EnterIsland("near_1")
    Island.player.x = 0
    Island.player.y = -4.5
    World.cam.x = 0
    World.cam.y = -0.8
    DayNight.SnapWeather()
    local fn = _G["HandleUpdate"]
    for i = 1, 12 do fn("Update", require("stubs/engine_stub").EventData(0.025)) end
    """)
    _, clips, _ = capture_shot(rt, Stub, root, 390, 844, "qa_weather_island_rain_390x844.png")
    all_clips.extend(clips)
    rt.execute("""
    require('Game/World').LeaveIsland()
    require('Game/State').data.dayNight.weather = "sunny"
    require('Game/DayNight').SnapWeather()
    """)

    # Admin user runtime (authorized developer UID 366429660): persistent HUD entry + opened DevConsole
    art = lua54.LuaRuntime(unpack_returned_tuples=True)
    art.execute("""
    package.path = "scripts/?.lua;tests/?.lua;" .. package.path
    local Stub = require("stubs/engine_stub")
    local UIStub = require("stubs/ui_stub")
    package.preload["urhox-libs/UI"] = function() return UIStub end
    _G.GetUserId = function() return 366429660 end
    dofile("scripts/main.lua")
    Start()
    local Config = require('Game/Config')
    local State = require('Game/State')
    local startBtn = UIStub.Find(function(w) return w.props.text == Config.Text.start and w.props.onClick ~= nil end)
    UIStub.Click(startBtn)
    State.AddItem("coin", 150)
    local fn = _G["HandleUpdate"]
    for i = 1, 15 do fn("Update", Stub.EventData(0.016)) end
    """)
    AStub = art.eval("require('stubs/engine_stub')")
    AHud = art.eval("require('Game/Hud')")
    aroot = AHud._GetRoot()
    for w, h, fname in [(390, 844, "qa_admin_hud_390x844.png"), (360, 667, "qa_admin_hud_360x667.png")]:
        _, clips, _ = capture_shot(art, AStub, aroot, w, h, fname)
        all_clips.extend(clips)
    AHud.OpenPopup("devConsole")
    art.execute('HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))')
    for w, h, fname in [(390, 844, "qa_admin_console_390x844.png"), (360, 667, "qa_admin_console_360x667.png")]:
        _, clips, _ = capture_shot(art, AStub, aroot, w, h, fname)
        all_clips.extend(clips)

    # P1 Cozy Ocean Don't Starve dual-screen showcase (8 scenarios x 2 resolutions = 16 shots)
    p1rt = lua54.LuaRuntime(unpack_returned_tuples=True)
    p1rt.execute("""
    package.path = "scripts/?.lua;tests/?.lua;" .. package.path
    local Stub = require("stubs/engine_stub")
    local UIStub = require("stubs/ui_stub")
    package.preload["urhox-libs/UI"] = function() return UIStub end
    _G.GetUserId = function() return 366429660 end
    dofile("scripts/main.lua")
    Start()
    local Config = require('Game/Config')
    local State = require('Game/State')
    local World = require('Game/World')
    local Build = require('Game/Build')
    local Facilities = require('Game/Facilities')
    local WorldRender = require('Game/WorldRender')
    local startBtn = UIStub.Find(function(w) return w.props.text == Config.Text.start and w.props.onClick ~= nil end)
    UIStub.Click(startBtn)
    State.data.level = 10
    State.data.dayNight.day = 2
    State.data.dayNight.time = 0.42
    State.data.dayNight.weather = "sunny"
    State.AddItem("wood", 50); State.AddItem("plank", 20); State.AddItem("metal", 10); State.AddItem("coin", 180)
    State.AddItem("leaf", 20); State.AddItem("scrap", 10)
    State.AddItem("fish_lobster", 2); State.AddItem("herb", 4); State.AddItem("cup_freshwater", 3); State.AddItem("potato", 3)
    State.AddItem("seed_potato", 4); State.AddItem("seed_carrot", 3); State.AddItem("seed_pumpkin", 2)
    State.AddItem("equip_straw_hat", 1, true); State.AddItem("equip_raincoat", 1, true); State.AddItem("equip_coral_charm", 1, true)
    State.EquipItem("equip_straw_hat"); State.EquipItem("equip_raincoat"); State.EquipItem("equip_coral_charm")
    World.raft.x, World.raft.y = 8, 60
    World.cam.x, World.cam.y = 8, 63
    State.data.world.trail = { {0, 0}, {4, 18}, {8, 38}, {10, 52}, {8, 60} }
    State.data.island.discovered = { near_1 = true, near_2 = true, mid_1 = true }
    World.UseTelescope()
    World.SpawnBottleTreasure()
    State.data.world.treasures[1] = { x = 14, y = 65, found = false, day = 2 }
    World.ToggleCustomPin(-40, 20)
    Build.Place("grill", 0, 1, 0, 1)
    local gr = Build.GetFacility(0, 1, 1)
    if gr then gr.state = "working"; gr.timer = 4; gr.duration = 12 end
    Build.Place("planter", -1, 1, 0, 1)
    Build.Place("stew_pot", 1, -1, 0, 1)
    State.data.temp = 37.5
    State.data.wet = 45
    WorldRender.TriggerCatBubble("fish_cooked")
    require('Game/Hud').RefreshAll()
    local fn = _G["HandleUpdate"]
    for i = 1, 10 do fn("Update", Stub.EventData(0.02)) end
    """)
    P1Stub = p1rt.eval("require('stubs/engine_stub')")
    P1Hud = p1rt.eval("require('Game/Hud')")
    p1root = P1Hud._GetRoot()

    # 1. HUD + VFX + Island sprite + Treasure X + Status Strip
    for w, h, fname in [(390, 844, "qa_hud_vfx_islands_390x844.png"), (360, 667, "qa_hud_vfx_islands_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 2. Sea Map Tab
    p1rt.execute("""
    require('Game/Hud').OpenJournalTab(2)
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    """)
    for w, h, fname in [(390, 844, "qa_seamap_390x844.png"), (360, 667, "qa_seamap_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 3. Status + 3-Slot Equipment + TempMeter
    p1rt.execute("""
    local Hud = require('Game/Hud')
    Hud.OpenPopup("status")
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    """)
    for w, h, fname in [(390, 844, "qa_status_equip_390x844.png"), (360, 667, "qa_status_equip_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 4. Status Solution Card
    p1rt.execute("""
    require('Game/Hud').OpenStatusGuide("hot")
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    """)
    for w, h, fname in [(390, 844, "qa_status_guide_390x844.png"), (360, 667, "qa_status_guide_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 5. Planter 7-Seed Grid
    p1rt.execute("""
    local Stub = require('stubs/engine_stub')
    local World = require('Game/World')
    local Build = require('Game/Build')
    local Hud = require('Game/Hud')
    local Config = require('Game/Config')
    Stub.keysPress[KEY_ESCAPE] = true
    HandleUpdate("Update", Stub.EventData(0.016))
    local pl = Build.GetFacility(-1, 1, 1)
    local ux, uy = World.ToUI(World.raft.x + pl.gx * Config.Raft.gridSize, World.raft.y + pl.gy * Config.Raft.gridSize)
    Hud.HandleWorldTap(ux, uy)
    HandleUpdate("Update", Stub.EventData(0.016))
    """)
    for w, h, fname in [(390, 844, "qa_planter_seeds_390x844.png"), (360, 667, "qa_planter_seeds_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 6. Stew Pot Recipe Picker
    p1rt.execute("""
    local Stub = require('stubs/engine_stub')
    local World = require('Game/World')
    local Build = require('Game/Build')
    local Hud = require('Game/Hud')
    local Config = require('Game/Config')
    Stub.keysPress[KEY_ESCAPE] = true
    HandleUpdate("Update", Stub.EventData(0.016))
    local pot = Build.GetFacility(1, -1, 1)
    local ux, uy = World.ToUI(World.raft.x + pot.gx * Config.Raft.gridSize, World.raft.y + pot.gy * Config.Raft.gridSize)
    Hud.HandleWorldTap(ux, uy)
    HandleUpdate("Update", Stub.EventData(0.016))
    """)
    for w, h, fname in [(390, 844, "qa_stew_pot_390x844.png"), (360, 667, "qa_stew_pot_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 6b. Purifier Compact Bottom-Docked Popup + Disabled Button Warning Toast
    p1rt.execute("""
    local Stub = require('stubs/engine_stub')
    local UIStub = require('stubs/ui_stub')
    local State = require('Game/State')
    local World = require('Game/World')
    local Build = require('Game/Build')
    local Hud = require('Game/Hud')
    local Config = require('Game/Config')
    Stub.keysPress[KEY_ESCAPE] = true
    HandleUpdate("Update", Stub.EventData(0.016))
    State.data.blueprints["purifier"] = true
    State.AddItem("wood", 10); State.AddItem("plastic", 10); State.AddItem("scrap", 10)
    Build.Place("purifier", 1, 1, 0, 1)
    local pf = Build.GetFacility(1, 1, 1)
    State.data.inv["cup_seawater"] = 1
    State.data.inv["wood"] = 0
    State.data.inv["cup_empty"] = 0
    Hud.RefreshAll()
    if pf then
        pf.state = "idle"; pf.damaged = false
        local ux, uy = World.ToUI(World.raft.x + pf.gx * Config.Raft.gridSize, World.raft.y + pf.gy * Config.Raft.gridSize)
        Hud.HandleWorldTap(ux, uy)
        HandleUpdate("Update", Stub.EventData(0.016))
        local distillBtn = UIStub.Find(function(w) return w.props.text == "蒸馏" end)
        if distillBtn then UIStub.Click(distillBtn) end
        for _ = 1, 5 do HandleUpdate("Update", Stub.EventData(0.05)) end
    end
    """)
    for w, h, fname in [(390, 844, "qa_facility_purifier_390x844.png"), (360, 667, "qa_facility_purifier_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)
    p1rt.execute("""
    local Stub = require('stubs/engine_stub')
    local State = require('Game/State')
    State.data.inv["wood"] = 20
    State.data.inv["cup_empty"] = 2
    for _ = 1, 45 do HandleUpdate("Update", Stub.EventData(0.05)) end
    Stub.keysPress[KEY_ESCAPE] = true
    HandleUpdate("Update", Stub.EventData(0.016))
    """)

    # 7. Merchant Sell Pagination (>8 sellable items)
    p1rt.execute("""
    local UIStub = require('stubs/ui_stub')
    local State = require('Game/State')
    local Island = require('Game/Island')
    local Hud = require('Game/Hud')
    for _, id in ipairs({"scrap","leaf","plastic","plank","nail","rope","cloth","metal","glass","coconut"}) do
        State.AddItem(id, 5, true)
    end
    Island.SpawnMerchant()
    Hud.OpenPopup("merchant")
    local tab = UIStub.Find(function(w)
        if not w.props.onClick then return false end
        for _, ch in ipairs(w:GetChildren()) do
            if ch.props.text == "出售物资" then return true end
        end
        return false
    end)
    if tab then UIStub.Click(tab) end
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    """)
    for w, h, fname in [(390, 844, "qa_merchant_sell_390x844.png"), (360, 667, "qa_merchant_sell_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 8. Vessel Upgrade Showcase Card
    p1rt.execute("""
    local Config = require('Game/Config')
    require('Game/Hud').ShowVesselShowcase(Config.Vehicles[2])
    HandleUpdate("Update", require("stubs/engine_stub").EventData(0.016))
    """)
    for w, h, fname in [(390, 844, "qa_vessel_showcase_390x844.png"), (360, 667, "qa_vessel_showcase_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 9. Grand World Full SeaMap (all 9 islands, 4 lighthouses, zoom 0.22)
    p1rt.execute("""
    local State = require('Game/State')
    local Config = require('Game/Config')
    local World = require('Game/World')
    local Hud = require('Game/Hud')
    local Stub = require('stubs/engine_stub')
    World.TowHome()
    local d = State.data
    d.island = d.island or {}
    d.island.discovered = d.island.discovered or {}
    d.world = d.world or {}
    d.world.lighthouses = d.world.lighthouses or {}
    d.visitedChunks = d.visitedChunks or {}
    local function reveal(wx, wy, span)
        local cx, cy = math.floor(wx / 32 + 0.5), math.floor(wy / 32 + 0.5)
        for ox = -span, span do
            for oy = -span, span do
                d.visitedChunks[(cx + ox) .. "," .. (cy + oy)] = true
            end
        end
    end
    for _, isl in ipairs(Config.World.islands or {}) do
        d.island.discovered[isl.id] = true
        reveal(isl.x, isl.y, 4)
    end
    for i = 1, 4 do
        local lh = Config.World.lighthouses[i]
        if lh then
            d.world.lighthouses[lh.id] = true
            reveal(lh.x, lh.y, 5)
        end
    end
    Hud.OpenJournalTab(2)
    local sm = Hud.GetSeaMap()
    if sm then
        sm:SetZoom(0.22)
        sm:ResetPan()
    end
    for i = 1, 3 do HandleUpdate("Update", Stub.EventData(0.016)) end
    """)
    for w, h, fname in [(390, 844, "qa_world_seamap_full_390x844.png"), (360, 667, "qa_world_seamap_full_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 10. Volcano Ocean Biome
    p1rt.execute("""
    local Stub = require('stubs/engine_stub')
    local State = require('Game/State')
    local World = require('Game/World')
    Stub.keysPress[KEY_ESCAPE] = true
    HandleUpdate("Update", Stub.EventData(0.016))
    State.data.dayNight.day = 1
    State.data.dayNight.time = 0.35
    State.data.dayNight.weather = "sunny"
    World.raft.x, World.raft.y = 740, -554
    World.cam.x, World.cam.y = 740, -554
    for i = 1, 6 do HandleUpdate("Update", Stub.EventData(0.016)) end
    """)
    for w, h, fname in [(390, 844, "qa_ocean_volcano_390x844.png"), (360, 667, "qa_ocean_volcano_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 11. Glacier Ocean Biome (Winter Aurora Night)
    p1rt.execute("""
    local Stub = require('stubs/engine_stub')
    local State = require('Game/State')
    local World = require('Game/World')
    State.data.dayNight.day = 16
    State.data.dayNight.time = 0.86
    State.data.dayNight.weather = "sunny"
    World.raft.x, World.raft.y = -640, 566
    World.cam.x, World.cam.y = -640, 566
    for i = 1, 6 do HandleUpdate("Update", Stub.EventData(0.016)) end
    """)
    for w, h, fname in [(390, 844, "qa_ocean_glacier_390x844.png"), (360, 667, "qa_ocean_glacier_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 12. Volcano Island Scene
    p1rt.execute("""
    local Stub = require('stubs/engine_stub')
    local State = require('Game/State')
    local World = require('Game/World')
    State.data.dayNight.day = 1
    State.data.dayNight.time = 0.35
    State.data.dayNight.weather = "sunny"
    World.EnterIsland("volcano_1")
    for i = 1, 6 do HandleUpdate("Update", Stub.EventData(0.016)) end
    """)
    for w, h, fname in [(390, 844, "qa_island_volcano_390x844.png"), (360, 667, "qa_island_volcano_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 13. Glacier Island Scene
    p1rt.execute("""
    local Stub = require('stubs/engine_stub')
    local State = require('Game/State')
    local World = require('Game/World')
    State.data.dayNight.day = 16
    State.data.dayNight.time = 0.86
    State.data.dayNight.weather = "sunny"
    World.EnterIsland("glacier_1")
    for i = 1, 6 do HandleUpdate("Update", Stub.EventData(0.016)) end
    """)
    for w, h, fname in [(390, 844, "qa_island_glacier_390x844.png"), (360, 667, "qa_island_glacier_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 14. Floating Bazaar Island Scene
    p1rt.execute("""
    local Stub = require('stubs/engine_stub')
    local State = require('Game/State')
    local World = require('Game/World')
    State.data.dayNight.day = 6
    State.data.dayNight.time = 0.35
    State.data.dayNight.weather = "sunny"
    World.EnterIsland("deep_bazaar")
    for i = 1, 6 do HandleUpdate("Update", Stub.EventData(0.016)) end
    """)
    for w, h, fname in [(390, 844, "qa_island_bazaar_390x844.png"), (360, 667, "qa_island_bazaar_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 15. Coral Reef Island Scene
    p1rt.execute("""
    local Stub = require('stubs/engine_stub')
    local State = require('Game/State')
    local World = require('Game/World')
    State.data.dayNight.day = 1
    State.data.dayNight.time = 0.35
    State.data.dayNight.weather = "sunny"
    World.EnterIsland("near_2")
    for i = 1, 6 do HandleUpdate("Update", Stub.EventData(0.016)) end
    """)
    for w, h, fname in [(390, 844, "qa_island_coral_390x844.png"), (360, 667, "qa_island_coral_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 16. Storm Ruins Island Scene
    p1rt.execute("""
    local Stub = require('stubs/engine_stub')
    local State = require('Game/State')
    local World = require('Game/World')
    State.data.dayNight.day = 11
    State.data.dayNight.time = 0.72
    State.data.dayNight.weather = "storm"
    World.EnterIsland("storm_1")
    for i = 1, 6 do HandleUpdate("Update", Stub.EventData(0.016)) end
    """)
    for w, h, fname in [(390, 844, "qa_island_ruins_390x844.png"), (360, 667, "qa_island_ruins_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 17. Volcano Dive Biome
    p1rt.execute("""
    local Stub = require('stubs/engine_stub')
    local State = require('Game/State')
    local World = require('Game/World')
    local Dive = require('Game/Dive')
    World.LeaveIsland()
    State.data.dayNight.day = 1
    State.data.dayNight.time = 0.35
    State.data.dayNight.weather = "sunny"
    World.EnterDive(7, true)
    Dive.diver.y = -8.5
    for i = 1, 6 do HandleUpdate("Update", Stub.EventData(0.016)) end
    """)
    for w, h, fname in [(390, 844, "qa_dive_volcano_390x844.png"), (360, 667, "qa_dive_volcano_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 18. Abyss Dive Biome
    p1rt.execute("""
    local Stub = require('stubs/engine_stub')
    local World = require('Game/World')
    local Dive = require('Game/Dive')
    World.LeaveDive("qa")
    World.EnterDive(10, true)
    Dive.diver.y = -9.5
    for i = 1, 6 do HandleUpdate("Update", Stub.EventData(0.016)) end
    """)
    for w, h, fname in [(390, 844, "qa_dive_abyss_390x844.png"), (360, 667, "qa_dive_abyss_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    # 19. Avatar Multi-Status Alert Badges
    p1rt.execute("""
    local Stub = require('stubs/engine_stub')
    local World = require('Game/World')
    local State = require('Game/State')
    World.LeaveDive("qa")
    World.TowHome()
    State.data.dayNight.day = 3
    State.data.dayNight.time = 0.35
    State.data.dayNight.weather = "sunny"
    State.data.hp = 24
    State.data.water = 20
    State.data.food = 20
    State.data.temp = 38
    State.data.wet = 78
    State.data.sickTimer = 30
    State.data.guideDismissed = false
    for i = 1, 45 do HandleUpdate("Update", Stub.EventData(0.016)) end
    """)
    for w, h, fname in [(390, 844, "qa_hud_status_alerts_390x844.png"), (360, 667, "qa_hud_status_alerts_360x667.png")]:
        _, clips, _ = capture_shot(p1rt, P1Stub, p1root, w, h, fname)
        all_clips.extend(clips)

    print(f"QA_DONE total_clips={len(all_clips)}")


if __name__ == "__main__":
    main()
