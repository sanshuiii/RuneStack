"""背景（1920×1080）。

空气透视：越远的东西越淡、越接近天空色、对比越低；越近越暗、越清楚。
这样只用几层剪影就有纵深。背景整体压暗、降饱和，把最亮最艳的颜色留给角色和卡牌，
玩家的视线自然落在能互动的东西上。
"""
import random
from lib import *


def _noise_layer(s, freq, opacity, color="#000", seed=3):
    fid = s.id("n")
    s.defs.append(f'<filter id="{fid}"><feTurbulence type="fractalNoise" baseFrequency="{freq}" numOctaves="4" seed="{seed}"/>'
                  f'<feColorMatrix type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 -1.4 1.0"/></filter>')
    s.add(f'<rect width="100%" height="100%" filter="url(#{fid})" opacity="{opacity}"/>')


def _vignette(s, strength=0.75):
    vid = s.id("v")
    s.defs.append(f'<radialGradient id="{vid}" cx="50%" cy="45%" r="75%"><stop offset="0.5" stop-color="#000" stop-opacity="0"/>'
                  f'<stop offset="1" stop-color="#000" stop-opacity="{strength}"/></radialGradient>')
    s.add(f'<rect width="100%" height="100%" fill="url(#{vid})"/>')


def battle():
    s = Svg(1920, 1080, wobble=6, seed=201, grain=0.05)
    s.use_wobble = False
    gid = s.id("g")
    s.defs.append(f'<linearGradient id="{gid}" x1="0" y1="0" x2="0" y2="1">'
                  f'<stop offset="0" stop-color="#0d111c"/><stop offset="0.45" stop-color="#1e2538"/>'
                  f'<stop offset="0.62" stop-color="#3a3654"/><stop offset="0.64" stop-color="#2a2636"/>'
                  f'<stop offset="1" stop-color="#121018"/></linearGradient>')
    s.add(f'<rect width="1920" height="1080" fill="url(#{gid})"/>')
    _noise_layer(s, 0.004, 0.35, seed=5)
    # 远处的光
    s.add('<ellipse cx="980" cy="620" rx="700" ry="160" fill="#7a6aa0" opacity="0.28" filter="url(#soft)"/>')
    inner = []
    s2 = Svg(1920, 1080, wobble=8, seed=202)
    s2.uid = 500
    # 最远层：拱门和柱子（淡）
    far = "#262a40"
    for i, x in enumerate(range(-80, 2000, 330)):
        top = 300 + (i * 37) % 90
        s2.flat(rrect(x, top, 70, 690 - top, 6), far, outline=False)
        if i % 3 != 1:
            s2.flat(f"M{x - 10},300 A170,150 0 0,1 {x + 340},300 L{x + 320},320 A150,130 0 0,0 {x + 10},320 Z", far, outline=False)
        else:
            s2.flat(f"M{x - 10},300 A170,150 0 0,1 {x + 120},170 L{x + 110},196 A150,130 0 0,0 {x + 10},320 Z", far, outline=False)
    # 中层：断柱（更暗、有描边）
    mid = "#1c1e2e"
    rnd = random.Random(4)
    for x, top in [(120, 160), (430, 300), (1480, 240), (1780, 120)]:
        s2.shape(poly([(x, 690), (x, top + rnd.randint(0, 40)), (x + 40, top), (x + 70, top + 30), (x + 110, top + 10), (x + 110, 690)]),
                 mid, s=10, h=0, lw=6, hl=False)
        for y in range(top + 80, 680, 110):
            s2.line(f"M{x + 8},{y} L{x + 102},{y + 6}", "#0e0e18", 4, 0.8)
    # 藤蔓
    for x in (180, 470, 1520, 1820):
        s2.line(f"M{x},{150 + rnd.randint(0, 100)} C{x + 30},300 {x - 30},420 {x + 10},520", "#1e3026", 7, 0.8)
    s.add(f'<g filter="url(#wob)">{"".join(s2.body)}</g>')
    s.defs += s2.defs[1:]
    # 光柱
    for x, w in [(700, 120), (900, 80), (1180, 140)]:
        s.add(f'<polygon points="{x},0 {x + w},0 {x + w + 260},700 {x + 200},700" fill="#c8d0ff" opacity="0.05" filter="url(#soft)"/>')
    # 地面
    s.add('<path d="M0,680 Q960,640 1920,680 L1920,1080 L0,1080 Z" fill="#1d1b26"/>')
    s.add('<path d="M0,680 Q960,640 1920,680" fill="none" stroke="#3e3a52" stroke-width="6" opacity="0.8"/>')
    # 地砖
    for i in range(14):
        y = 700 + i * i * 2.6
        s.add(f'<path d="M0,{y} Q960,{y - 34 + i * 2} 1920,{y}" fill="none" stroke="#0e0d14" stroke-width="3" opacity="0.6"/>')
    for k in range(-12, 13):
        s.add(f'<path d="M{960 + k * 60},662 L{960 + k * 220},1080" stroke="#0e0d14" stroke-width="3" opacity="0.45"/>')
    # 雾
    s.add('<ellipse cx="960" cy="690" rx="1100" ry="60" fill="#8a84b0" opacity="0.12" filter="url(#soft)"/>')
    # 前景碎石
    s3 = Svg(1920, 1080, wobble=6, seed=203)
    s3.uid = 1000
    s3.shape(blob(80, 1060, 220, 120, seed=3), "#0c0b12", s=10, h=0, hl=False)
    s3.shape(blob(1860, 1070, 240, 110, seed=6), "#0c0b12", s=10, h=0, hl=False)
    s.add(f'<g filter="url(#wob)">{"".join(s3.body)}</g>')
    s.defs += s3.defs[1:]
    _noise_layer(s, 0.6, 0.12, seed=9)
    _vignette(s, 0.7)
    return s


def map_bg():
    s = Svg(1920, 1080, wobble=5, seed=211, grain=0.05)
    s.use_wobble = False
    s.add('<rect width="1920" height="1080" fill="#9c8058"/>')
    # 羊皮纸斑驳
    fid = s.id("p")
    s.defs.append(f'<filter id="{fid}"><feTurbulence type="fractalNoise" baseFrequency="0.006" numOctaves="5" seed="12"/>'
                  f'<feColorMatrix type="matrix" values="0 0 0 0 0.78  0 0 0 0 0.66  0 0 0 0 0.48  0 0 0 -1.1 0.9"/></filter>')
    s.add(f'<rect width="100%" height="100%" filter="url(#{fid})" opacity="0.45"/>')
    _noise_layer(s, 0.02, 0.12, seed=13)
    _noise_layer(s, 0.5, 0.08, seed=14)
    # 淡淡的墨线装饰：山、树、罗盘
    s2 = Svg(1920, 1080, wobble=5, seed=212)
    s2.uid = 500
    ink = "#1e1610"
    rnd = random.Random(7)
    for _ in range(14):
        x, y = rnd.randint(60, 1860), rnd.randint(60, 1020)
        k = rnd.uniform(0.6, 1.3)
        s2.line(f"M{x - 60 * k},{y} L{x - 20 * k},{y - 50 * k} L{x},{y - 30 * k} L{x + 30 * k},{y - 70 * k} L{x + 70 * k},{y}", ink, 4, 0.3)
    for _ in range(22):
        x, y = rnd.randint(40, 1880), rnd.randint(40, 1040)
        s2.line(f"M{x},{y} L{x},{y - 18} M{x - 12},{y - 6} L{x},{y - 30} L{x + 12},{y - 6}", ink, 3, 0.25)
    cx, cy = 1760, 920
    s2.add(f'<circle cx="{cx}" cy="{cy}" r="90" fill="none" stroke="{ink}" stroke-width="4" opacity="0.3"/>')
    s2.flat(star(cx, cy, 110, 18, 4), ink, outline=False, opacity=0.25)
    s.add(f'<g filter="url(#wob)">{"".join(s2.body)}</g>')
    s.defs += s2.defs[1:]
    # 焦边
    vid = s.id("v")
    s.defs.append(f'<radialGradient id="{vid}" cx="50%" cy="50%" r="72%"><stop offset="0.5" stop-color="#120a06" stop-opacity="0"/>'
                  f'<stop offset="1" stop-color="#1a0e06" stop-opacity="0.95"/></radialGradient>')
    s.add(f'<rect width="100%" height="100%" fill="url(#{vid})"/>')
    return s


ALL = {"battle": battle, "map": map_bg}
