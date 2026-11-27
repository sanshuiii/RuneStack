"""美术生成的公共工具：形状、上色、描边、手绘抖动。

原则（也是整套美术统一的关键）：
- 所有东西用同一种描边颜色和相近的线宽 → 看起来是「一个画师」画的。
- 明暗用「赛璐璐」两阶：底色 + 右下阴影 + 左上高光，光源统一在左上。
- 最后套一层轻微的位移滤镜，让线条有一点手绘的抖动，不那么像矢量图。
"""
import math
import random

OUTLINE = "#1a1220"


def mix(c1, c2, t):
    a = [int(c1[i:i + 2], 16) for i in (1, 3, 5)]
    b = [int(c2[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join("%02x" % round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def dark(c, t=0.38):
    return mix(c, "#120a1c", t)


def light(c, t=0.35):
    return mix(c, "#fff4dc", t)


# ------------------------------------------------------------------ 形状（都返回 SVG path 的 d）

def ellipse(cx, cy, rx, ry):
    return (f"M{cx - rx},{cy} a{rx},{ry} 0 1,0 {2 * rx},0 a{rx},{ry} 0 1,0 {-2 * rx},0 Z")


def circle(cx, cy, r):
    return ellipse(cx, cy, r, r)


def smooth(points, closed=True, tension=1.0):
    """Catmull-Rom 曲线穿过所有点，做有机形状最方便。"""
    pts = list(points)
    n = len(pts)
    if n < 3:
        return poly(pts, closed)
    d = f"M{pts[0][0]:.1f},{pts[0][1]:.1f}"
    rng = range(n) if closed else range(n - 1)
    for i in rng:
        p0 = pts[(i - 1) % n] if (closed or i > 0) else pts[i]
        p1 = pts[i]
        p2 = pts[(i + 1) % n]
        p3 = pts[(i + 2) % n] if (closed or i + 2 < n) else p2
        c1 = (p1[0] + (p2[0] - p0[0]) / 6 * tension, p1[1] + (p2[1] - p0[1]) / 6 * tension)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6 * tension, p2[1] - (p3[1] - p1[1]) / 6 * tension)
        d += f" C{c1[0]:.1f},{c1[1]:.1f} {c2[0]:.1f},{c2[1]:.1f} {p2[0]:.1f},{p2[1]:.1f}"
    return d + (" Z" if closed else "")


def poly(points, closed=True):
    d = "M" + " L".join(f"{x:.1f},{y:.1f}" for x, y in points)
    return d + (" Z" if closed else "")


def blob(cx, cy, rx, ry, n=10, jitter=0.12, seed=1, rot=0.0):
    rnd = random.Random(seed)
    pts = []
    for i in range(n):
        a = rot + i / n * math.tau
        k = 1 + rnd.uniform(-jitter, jitter)
        pts.append((cx + math.cos(a) * rx * k, cy + math.sin(a) * ry * k))
    return smooth(pts)


def star(cx, cy, r1, r2, n, rot=-math.pi / 2):
    pts = []
    for i in range(n * 2):
        r = r1 if i % 2 == 0 else r2
        a = rot + i * math.pi / n
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return poly(pts)


def rrect(x, y, w, h, r):
    return (f"M{x + r},{y} H{x + w - r} Q{x + w},{y} {x + w},{y + r} V{y + h - r} Q{x + w},{y + h} {x + w - r},{y + h}"
            f" H{x + r} Q{x},{y + h} {x},{y + h - r} V{y + r} Q{x},{y} {x + r},{y} Z")


# ------------------------------------------------------------------ 上色

class Svg:
    """收集 defs 和图层，最后拼成一个 SVG 文件。"""

    def __init__(self, w, h, wobble=4.0, seed=3, grain=0.16):
        self.w, self.h = w, h
        self.defs = []
        self.body = []
        self.uid = 0
        self.wobble = wobble
        self.grain = grain
        self.defs.append(f"""
<filter id="wob" x="-10%" y="-10%" width="120%" height="120%">
  <feTurbulence type="fractalNoise" baseFrequency="0.03" numOctaves="2" seed="{seed}" result="n"/>
  <feDisplacementMap in="SourceGraphic" in2="n" scale="{wobble}" xChannelSelector="R" yChannelSelector="G" result="d"/>
  <feTurbulence type="fractalNoise" baseFrequency="0.85" numOctaves="2" seed="{seed + 7}" result="g"/>
  <feColorMatrix in="g" type="matrix" values="0 0 0 0 0.05  0 0 0 0 0.02  0 0 0 0 0.08  0 0 0 {grain * 3} -{grain}" result="ga"/>
  <feComposite in="ga" in2="d" operator="atop"/>
</filter>
<filter id="glow" x="-60%" y="-60%" width="220%" height="220%"><feGaussianBlur stdDeviation="8"/></filter>
<filter id="glowS" x="-60%" y="-60%" width="220%" height="220%"><feGaussianBlur stdDeviation="3.5"/></filter>
<filter id="soft" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="14"/></filter>
""")

    def id(self, p="i"):
        self.uid += 1
        return f"{p}{self.uid}"

    def add(self, s):
        self.body.append(s)

    def shape(self, d, base, s=14, h=5, lw=6, hl=True, shadow=True, outline=True, extra=""):
        """赛璐璐上色：整块暗色 → 往左上平移的高光 → 再往左上平移的底色，最后描边。"""
        cid = self.id("c")
        self.defs.append(f'<clipPath id="{cid}"><path d="{d}"/></clipPath>')
        g = f'<path d="{d}" fill="{dark(base) if shadow else base}"/>'
        g += f'<g clip-path="url(#{cid})">'
        if hl:
            g += f'<path d="{d}" fill="{light(base)}" transform="translate({-s},{-s})"/>'
            g += f'<path d="{d}" fill="{base}" transform="translate({-s + h},{-s + h})"/>'
        else:
            g += f'<path d="{d}" fill="{base}" transform="translate({-s},{-s})"/>'
        g += extra.replace("CLIP", cid)
        g += "</g>"
        if outline:
            g += f'<path d="{d}" fill="none" stroke="{OUTLINE}" stroke-width="{lw}" stroke-linejoin="round" stroke-linecap="round"/>'
        self.add(g)

    def flat(self, d, fill, lw=6, outline=True, opacity=1.0):
        st = f' stroke="{OUTLINE}" stroke-width="{lw}" stroke-linejoin="round" stroke-linecap="round"' if outline else ""
        self.add(f'<path d="{d}" fill="{fill}" opacity="{opacity}"{st}/>')

    def line(self, d, color=OUTLINE, w=6, opacity=1.0, cap="round"):
        self.add(f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{w}" stroke-linecap="{cap}" stroke-linejoin="round" opacity="{opacity}"/>')

    def glow(self, d, color, opacity=0.8, big=True):
        self.add(f'<path d="{d}" fill="{color}" opacity="{opacity}" filter="url(#{"glow" if big else "glowS"})"/>')

    def eye(self, cx, cy, r, iris="#f2e6c8", pupil=OUTLINE, glow=None, look=(2, 1)):
        if glow:
            self.glow(circle(cx, cy, r * 1.6), glow, 0.7, big=False)
        self.flat(circle(cx, cy, r), iris, lw=max(3, r * 0.35))
        self.flat(circle(cx + look[0] * r * 0.25, cy + look[1] * r * 0.2, r * 0.48), pupil, outline=False)
        self.flat(circle(cx - r * 0.3, cy - r * 0.35, r * 0.2), "#ffffff", outline=False)

    def shadow_floor(self, cx, cy, rx, ry=None):
        ry = ry or rx * 0.18
        self.add(f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="#000" opacity="0.38" filter="url(#glowS)"/>')

    def svg(self, wobble=True, bg=None):
        inner = "".join(self.body)
        if wobble:
            inner = f'<g filter="url(#wob)">{inner}</g>'
        bgr = f'<rect width="100%" height="100%" fill="{bg}"/>' if bg else ""
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{self.w}" height="{self.h}" viewBox="0 0 {self.w} {self.h}">'
                f'<defs>{"".join(self.defs)}</defs>{bgr}{inner}</svg>')
