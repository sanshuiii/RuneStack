"""图标（128×128）和卡面插画（320×200）。

图标原则：小尺寸下靠「形状 + 颜色」两条信息就能认出来，不靠文字。
颜色有固定含义，全游戏统一：红 = 伤害/攻击，蓝 = 格挡/防御，橙 = 燃烧，
紫 = 诅咒/负面，金 = 能量/奖励，青 = 符文/负荷。
"""
import math
from lib import *

RED, BLUE, ORANGE, PURPLE, GOLD, CYAN, GREEN = "#d0473a", "#4a8fd8", "#f08a2c", "#8e52c0", "#e8b23a", "#4fd0e0", "#5db85a"
STEEL = "#b9bccb"


def I(seed=5):
    s = Svg(128, 128, wobble=2.0, seed=seed, grain=0.08)
    return s


# ------------------------------------------------------------------ 可复用的小部件（画在任意坐标、任意大小）

def sword(s, cx, cy, k=1.0, rot=-45, blade=STEEL):
    g = Svg(1, 1)
    d_blade = poly([(-9, 10), (-9, -62), (0, -78), (9, -62), (9, 10)])
    d_guard = rrect(-28, 8, 56, 12, 5)
    d_grip = rrect(-6, 20, 12, 26, 4)
    d_pommel = circle(0, 52, 9)
    tr = f'transform="translate({cx},{cy}) rotate({rot}) scale({k})"'
    s.add(f'<g {tr}>')
    s.shape(d_blade, blade, s=6, h=2, lw=5)
    s.line("M0,4 L0,-66", "#ffffff", 3, 0.6)
    s.shape(d_grip, "#6b4a32", s=3, h=1, lw=5)
    s.shape(d_guard, GOLD, s=4, h=2, lw=5)
    s.shape(d_pommel, GOLD, s=4, h=2, lw=5)
    s.add("</g>")


def shield(s, cx, cy, k=1.0, col=BLUE):
    d = smooth([(-44, -46), (0, -56), (44, -46), (40, 6), (0, 54), (-40, 6)])
    s.add(f'<g transform="translate({cx},{cy}) scale({k})">')
    s.shape(d, col, s=10, h=4, lw=6)
    s.line(smooth([(-30, -34), (0, -42), (30, -34), (27, 4), (0, 38), (-27, 4)]), light(col, 0.4), 4, 0.7)
    s.add("</g>")


def flame(s, cx, cy, k=1.0, col=ORANGE):
    outer = smooth([(0, -60), (22, -24), (40, 4), (34, 36), (0, 52), (-34, 36), (-40, 4), (-26, -14), (-16, 4), (-8, -30)])
    inner = smooth([(2, -20), (16, 8), (16, 30), (0, 40), (-16, 30), (-14, 10)])
    s.add(f'<g transform="translate({cx},{cy}) scale({k})">')
    s.glow(circle(0, 8, 44), col, 0.5)
    s.shape(outer, col, s=10, h=4, lw=6)
    s.flat(inner, "#ffe08a", outline=False)
    s.add("</g>")


def skull(s, cx, cy, k=1.0, col="#e2d7bc", eyes=None):
    d = smooth([(-40, -6), (-34, -40), (0, -54), (34, -40), (40, -6), (26, 16), (22, 36), (-22, 36), (-26, 16)])
    s.add(f'<g transform="translate({cx},{cy}) scale({k})">')
    s.shape(d, col, s=8, h=3, lw=6)
    s.flat(ellipse(-16, -6, 11, 13), OUTLINE, outline=False)
    s.flat(ellipse(16, -6, 11, 13), OUTLINE, outline=False)
    if eyes:
        s.glow(circle(-16, -6, 8), eyes, 0.9, big=False)
        s.glow(circle(16, -6, 8), eyes, 0.9, big=False)
    s.flat(poly([(0, 8), (-6, 18), (6, 18)]), OUTLINE, outline=False)
    s.line("M-14,30 L-14,40 M0,30 L0,40 M14,30 L14,40", OUTLINE, 4)
    s.add("</g>")


def gem(s, cx, cy, r, col, sides=6):
    pts = [(cx + math.cos(math.radians(-90 + i * 360 / sides)) * r, cy + math.sin(math.radians(-90 + i * 360 / sides)) * r) for i in range(sides)]
    s.shape(poly(pts), col, s=r * 0.25, h=r * 0.1, lw=max(4, r * 0.09))
    inner = [(cx + (x - cx) * 0.55, cy + (y - cy) * 0.55) for x, y in pts]
    s.flat(poly(inner), light(col, 0.25), outline=False, opacity=0.55)


def card_shape(s, cx, cy, k=1.0, col="#c8b08a", rot=0):
    s.add(f'<g transform="translate({cx},{cy}) rotate({rot}) scale({k})">')
    s.shape(rrect(-26, -36, 52, 72, 6), col, s=6, h=2, lw=5)
    s.flat(rrect(-17, -26, 34, 26, 3), dark(col, 0.3), outline=False)
    s.line("M-16,10 L16,10 M-16,20 L10,20", dark(col, 0.5), 3)
    s.add("</g>")


# ------------------------------------------------------------------ 图标

def icon_attack():
    s = I(1); sword(s, 64, 70, 0.8, 45, STEEL); return s

def icon_block():
    s = I(2); shield(s, 64, 66, 0.95); return s

def icon_buff():
    s = I(3)
    s.glow(circle(64, 64, 40), RED, 0.4)
    s.shape(poly([(64, 12), (106, 60), (82, 60), (82, 112), (46, 112), (46, 60), (22, 60)]), RED, s=10, h=4)
    return s

def icon_curse():
    s = I(4)
    s.glow(circle(64, 64, 44), PURPLE, 0.6)
    skull(s, 64, 66, 0.95, "#c9b6dc", eyes="#e070ff")
    return s

def icon_unknown():
    s = I(5)
    s.shape(circle(64, 64, 44), "#5a5a70", s=8, h=3)
    s.line("M48,50 Q48,32 64,32 Q82,32 80,50 Q78,62 64,68 L64,78", OUTLINE, 14)
    s.line("M48,50 Q48,32 64,32 Q82,32 80,50 Q78,62 64,68 L64,78", "#ffffff", 7)
    s.flat(circle(64, 96, 7), "#ffffff", lw=4)
    return s

def icon_heart():
    s = I(6)
    d = "M64,110 C20,80 8,56 14,38 C22,14 52,12 64,34 C76,12 106,14 114,38 C120,56 108,80 64,110 Z"
    s.shape(d, RED, s=12, h=5)
    return s

def icon_burn():
    s = I(7); flame(s, 64, 70, 0.95); return s

def icon_mark():
    s = I(8)
    s.flat(circle(64, 64, 44), "none", lw=14)
    s.flat(circle(64, 64, 44), "none", lw=0)
    s.add(f'<circle cx="64" cy="64" r="44" fill="none" stroke="#e85a8a" stroke-width="7"/>')
    s.add(f'<circle cx="64" cy="64" r="22" fill="none" stroke="{OUTLINE}" stroke-width="12"/>')
    s.add(f'<circle cx="64" cy="64" r="22" fill="none" stroke="#e85a8a" stroke-width="6"/>')
    s.line("M64,8 L64,36 M64,92 L64,120 M8,64 L36,64 M92,64 L120,64", OUTLINE, 12)
    s.line("M64,8 L64,36 M64,92 L64,120 M8,64 L36,64 M92,64 L120,64", "#ffd0e0", 5)
    return s

def icon_strength():
    s = I(9)
    d = smooth([(30, 110), (24, 70), (40, 40), (60, 22), (80, 28), (76, 50), (96, 52), (104, 74), (92, 110)])
    s.shape(d, "#e0866a", s=12, h=4)
    s.line("M56,64 Q70,56 84,66", OUTLINE, 5)
    return s

def icon_thorns():
    s = I(10)
    for i in range(7):
        a = math.radians(-90 + i * 360 / 7)
        x1, y1 = 64 + math.cos(a) * 56, 64 + math.sin(a) * 56
        n = (-math.sin(a) * 12, math.cos(a) * 12)
        s.shape(poly([(64 + n[0], 64 + n[1]), (x1, y1), (64 - n[0], 64 - n[1])]), "#9a6a48", s=4, h=1, lw=5)
    s.shape(circle(64, 64, 24), "#6e4a34", s=6, h=2)
    return s

def icon_passive():
    s = I(11)
    gem(s, 64, 64, 46, "#7a6ab0", 4)
    s.line("M64,40 L64,88 M40,64 L88,64", OUTLINE, 6)
    return s

def icon_energy():
    s = Svg(160, 160, wobble=2.5, seed=12, grain=0.08)
    s.glow(circle(80, 80, 66), GOLD, 0.55)
    s.shape(circle(80, 80, 62), "#c9822a", s=14, h=5, lw=7)
    s.shape(circle(80, 80, 46), "#f2c45a", s=10, h=4, lw=5)
    s.flat(circle(66, 64, 12), "#fff2c0", outline=False, opacity=0.7)
    return s

def icon_cost():
    s = Svg(96, 96, wobble=2.0, seed=13, grain=0.06)
    s.shape(circle(48, 48, 40), "#c9822a", s=10, h=4, lw=6)
    s.shape(circle(48, 48, 29), "#f2c45a", s=7, h=3, lw=4)
    return s

def icon_load():
    s = I(14)
    s.glow(circle(64, 64, 40), CYAN, 0.5)
    s.shape(poly([(64, 8), (96, 52), (82, 116), (46, 116), (32, 52)]), CYAN, s=10, h=4)
    s.line("M64,8 L64,116 M32,52 L96,52", OUTLINE, 3, 0.5)
    return s

def icon_draw():
    s = I(15)
    card_shape(s, 54, 66, 1.05, "#6a7cb0", -10)
    card_shape(s, 72, 62, 1.05, "#7d90c8", 6)
    return s

def icon_discard():
    s = I(16)
    card_shape(s, 56, 66, 1.05, "#8a6a5a", 14)
    card_shape(s, 72, 62, 1.05, "#a88070", -8)
    return s

def icon_exhaust():
    s = I(17)
    card_shape(s, 64, 70, 1.05, "#5a4a5a", 0)
    flame(s, 64, 54, 0.6, "#a060e0")
    return s

def icon_gift():
    s = I(18)
    gem(s, 64, 64, 48, GOLD, 6)
    return s

def icon_deck():
    s = I(19)
    card_shape(s, 48, 66, 1.0, "#8a7a6a", -14)
    card_shape(s, 64, 62, 1.0, "#a8907a", 0)
    card_shape(s, 80, 66, 1.0, "#c8b08a", 14)
    return s

def icon_workshop():
    s = I(20)
    # 锤子 + 符文
    gem(s, 44, 82, 30, CYAN, 6)
    s.add('<g transform="translate(76,52) rotate(35)">')
    s.shape(rrect(-6, -8, 12, 64, 4), "#6b4a32", s=3, h=1, lw=5)
    s.shape(rrect(-26, -30, 52, 26, 5), STEEL, s=6, h=2, lw=5)
    s.add("</g>")
    return s

def icon_target():
    s = I(21)
    for a in (0, 90, 180, 270):
        s.add(f'<g transform="translate(64,64) rotate({a})">')
        s.shape(poly([(-40, -54), (-54, -54), (-54, -40), (-46, -40), (-46, -46), (-40, -46)]), "#ffd36a", s=2, h=1, lw=4)
        s.add("</g>")
    return s


# 地图节点图标（160×160）
def N(seed):
    return Svg(160, 160, wobble=2.5, seed=seed, grain=0.08)

def node_combat():
    s = N(31)
    sword(s, 80, 84, 0.85, -40)
    sword(s, 80, 84, 0.85, 40)
    return s

def node_elite():
    s = N(32)
    s.shape(smooth([(46, 66), (24, 30), (16, 12), (40, 34), (60, 56)]), "#e8d6b0", s=6, h=2)
    s.shape(smooth([(114, 66), (136, 30), (144, 12), (120, 34), (100, 56)]), "#e8d6b0", s=6, h=2)
    skull(s, 80, 86, 1.15, "#e2d7bc", eyes="#ff5a3c")
    return s

def node_rest():
    s = N(33)
    for (x1, y1, x2, y2) in [(36, 130, 124, 104), (36, 104, 124, 130)]:
        s.line(f"M{x1},{y1} L{x2},{y2}", OUTLINE, 18)
        s.line(f"M{x1},{y1} L{x2},{y2}", "#7a5236", 10)
    flame(s, 80, 74, 1.0)
    return s

def node_treasure():
    s = N(34)
    s.glow(circle(80, 80, 56), GOLD, 0.4)
    s.shape(rrect(28, 74, 104, 60, 8), "#8a5a32", s=10, h=4)
    s.shape(smooth([(28, 78), (34, 40), (80, 28), (126, 40), (132, 78)]), "#a06a3a", s=10, h=4)
    s.line("M28,78 L132,78 M58,30 L58,134 M102,30 L102,134", OUTLINE, 5)
    s.line("M28,78 L132,78", GOLD, 3)
    s.shape(rrect(70, 70, 20, 26, 4), GOLD, s=4, h=2, lw=5)
    return s

def node_boss():
    s = Svg(200, 200, wobble=3, seed=35, grain=0.08)
    s.glow(circle(100, 104, 80), "#ff6a20", 0.45)
    iron = "#4c4a58"
    s.shape(rrect(44, 30, 30, 50, 5), iron, s=6, h=2)
    s.shape(rrect(126, 30, 30, 50, 5), iron, s=6, h=2)
    s.shape(smooth([(36, 70), (100, 52), (164, 70), (170, 140), (100, 176), (30, 140)]), iron, s=14, h=5, lw=7)
    s.flat(rrect(66, 104, 68, 50, 10), "#2a1008", lw=6)
    s.glow(ellipse(100, 130, 30, 20), "#ff8a2a", 0.95, big=False)
    for x in (82, 100, 118):
        s.line(f"M{x},106 L{x},152", OUTLINE, 6)
    s.flat(rrect(70, 78, 60, 14, 6), "#1a0e08", lw=4)
    s.glow(ellipse(100, 85, 24, 5), "#ffb03a", 0.95, big=False)
    return s

# 休息三选一
def rest_heal():
    s = N(36); node = node_rest(); s.body = node.body; s.defs = node.defs; return s

def rest_upgrade():
    s = N(37)
    s.glow(circle(80, 80, 60), GOLD, 0.3)
    s.shape(smooth([(26, 96), (134, 96), (120, 112), (104, 114), (108, 140), (52, 140), (56, 114), (40, 112)]), "#5a5a68", s=10, h=4)
    s.shape(rrect(20, 84, 120, 16, 6), "#7a7a8a", s=6, h=2)
    s.add('<g transform="translate(96,44) rotate(-35)">')
    s.shape(rrect(-6, -4, 12, 60, 4), "#6b4a32", s=3, h=1, lw=5)
    s.shape(rrect(-28, -28, 56, 28, 5), STEEL, s=6, h=2, lw=5)
    s.add("</g>")
    for (x, y) in [(60, 70), (50, 56), (72, 52)]:
        s.glow(circle(x, y, 6), GOLD, 0.9, big=False)
        s.flat(circle(x, y, 3), "#fff2c0", outline=False)
    return s

def rest_burn():
    s = N(38)
    card_shape(s, 80, 92, 1.5, "#6a5a6a", -8)
    flame(s, 80, 70, 0.9, "#a060e0")
    return s


def coin(s, cx, cy, r):
    """金币：外圈深金、内圈亮金，中间刻一个菱形符文。"""
    s.shape(circle(cx, cy, r), "#c9822a", s=r * 0.22, h=r * 0.09, lw=max(4, r * 0.12))
    s.shape(circle(cx, cy, r * 0.72), "#f2c45a", s=r * 0.16, h=r * 0.07, lw=max(3, r * 0.08))
    k = r * 0.34
    s.flat(f"M{cx},{cy - k} L{cx + k * 0.75},{cy} L{cx},{cy + k} L{cx - k * 0.75},{cy} Z", "#b86e1e", lw=max(2, r * 0.06))

def icon_gold():
    s = I(15)
    s.glow(circle(64, 64, 46), GOLD, 0.35)
    coin(s, 64, 64, 44)
    s.flat(circle(48, 46, 7), "#fff2c0", outline=False, opacity=0.75)
    return s

def node_shop():
    s = N(39)
    s.glow(circle(80, 84, 58), GOLD, 0.35)
    # 钱袋：鼓鼓的布袋 + 扎口绳
    s.shape(smooth([(80, 50), (118, 74), (132, 116), (112, 140), (48, 140), (28, 116), (42, 74)]), "#9a6a3e", s=12, h=4, lw=6)
    s.shape(smooth([(60, 52), (66, 30), (80, 38), (94, 30), (100, 52), (80, 58)]), "#b07c48", s=6, h=2, lw=5)
    s.line("M58,56 Q80,64 102,56", OUTLINE, 9)
    s.line("M58,56 Q80,64 102,56", "#d8443a", 4)
    coin(s, 108, 118, 22)
    coin(s, 54, 124, 17)
    return s

def node_event():
    s = N(40)
    s.glow(circle(80, 80, 58), "#8e52c0", 0.55)
    s.shape(circle(80, 80, 50), "#3e3058", s=12, h=4, lw=6)
    q = "M60,66 Q60,40 80,40 Q102,40 100,62 Q98,76 80,82 L80,96"
    s.line(q, OUTLINE, 20)
    s.line(q, "#d9c6ff", 10)
    s.flat(circle(80, 116, 9), "#d9c6ff", lw=5)
    for (x, y, r) in [(38, 44, 5), (124, 54, 4), (118, 120, 5)]:
        s.glow(circle(x, y, r + 3), CYAN, 0.9, big=False)
        s.flat(circle(x, y, r), "#c8f6ff", outline=False)
    return s


ALL = {
    "intent_attack": icon_attack, "intent_block": icon_block, "intent_buff": icon_buff, "intent_curse": icon_curse,
    "intent_unknown": icon_unknown, "heart": icon_heart, "block": icon_block, "burn": icon_burn, "mark": icon_mark,
    "strength": icon_strength, "thorns": icon_thorns, "passive": icon_passive, "energy": icon_energy, "cost": icon_cost,
    "load": icon_load, "draw_pile": icon_draw, "discard_pile": icon_discard, "exhaust_pile": icon_exhaust,
    "gift": icon_gift, "deck": icon_deck, "workshop": icon_workshop, "target": icon_target,
    "node_combat": node_combat, "node_elite": node_elite, "node_rest": node_rest, "node_treasure": node_treasure,
    "node_boss": node_boss, "rest_heal": rest_heal, "rest_upgrade": rest_upgrade, "rest_burn": rest_burn,
    "node_shop": node_shop, "node_event": node_event, "gold": icon_gold,
}


# ------------------------------------------------------------------ 卡面插画（按卡上第一个效果符文选）

def A(bg, seed):
    s = Svg(320, 200, wobble=3.0, seed=seed, grain=0.12)
    rid = s.id("rg")
    s.defs.append(f'<radialGradient id="{rid}" cx="50%" cy="45%" r="70%"><stop offset="0" stop-color="{light(bg, 0.25)}"/>'
                  f'<stop offset="0.6" stop-color="{bg}"/><stop offset="1" stop-color="{dark(bg, 0.6)}"/></radialGradient>')
    s.add(f'<rect width="320" height="200" fill="url(#{rid})"/>')
    # 背景里淡淡的符文圈
    s.add(f'<circle cx="160" cy="100" r="80" fill="none" stroke="{light(bg, 0.4)}" stroke-width="3" opacity="0.25"/>')
    s.add(f'<circle cx="160" cy="100" r="62" fill="none" stroke="{light(bg, 0.4)}" stroke-width="2" stroke-dasharray="6 10" opacity="0.3"/>')
    return s

ATK, DEF, SKL, CUR = "#7a2e2a", "#2a4a72", "#2e5a44", "#3e2a4e"

def art_slash():
    s = A(ATK, 41)
    s.line("M60,170 Q160,20 280,40", "#fff2d0", 18, 0.35)
    sword(s, 160, 112, 1.25, 50)
    s.line("M70,160 Q170,40 270,46", "#ffffff", 6, 0.8)
    return s

def art_heavy():
    s = A(ATK, 42)
    s.add('<g transform="translate(160,104) rotate(-30)">')
    s.shape(rrect(-9, -10, 18, 110, 5), "#6b4a32", s=4, h=1, lw=6)
    s.shape(rrect(-52, -60, 104, 56, 8), STEEL, s=10, h=4, lw=6)
    s.add("</g>")
    for a in range(0, 360, 40):
        x, y = 100 + math.cos(math.radians(a)) * 54, 150 + math.sin(math.radians(a)) * 20
        s.line(f"M100,150 L{x},{y}", "#ffe08a", 5, 0.7)
    return s

def art_jab():
    s = A(ATK, 43)
    sword(s, 130, 110, 0.95, 60)
    sword(s, 190, 96, 0.95, 70)
    return s

def art_guard():
    s = A(DEF, 44); shield(s, 160, 104, 1.45); return s

def art_insight():
    s = A(SKL, 45)
    s.glow(ellipse(160, 100, 90, 44), CYAN, 0.4)
    s.shape(smooth([(70, 100), (160, 46), (250, 100), (160, 154)]), "#efe6d0", s=8, h=3, lw=6)
    s.shape(circle(160, 100, 32), CYAN, s=8, h=3, lw=5)
    s.flat(circle(160, 100, 14), OUTLINE, outline=False)
    s.flat(circle(150, 90, 6), "#ffffff", outline=False)
    return s

def art_charge():
    s = A(SKL, 46)
    s.glow(circle(160, 100, 60), GOLD, 0.6)
    s.shape(poly([(176, 18), (112, 112), (154, 112), (138, 184), (210, 84), (166, 84)]), GOLD, s=10, h=4)
    return s

def art_cool():
    s = A(SKL, 47)
    for a in range(0, 180, 60):
        s.add(f'<g transform="translate(160,100) rotate({a})">')
        s.line("M0,-74 L0,74 M0,-50 L-16,-66 M0,-50 L16,-66 M0,50 L-16,66 M0,50 L16,66", OUTLINE, 14)
        s.line("M0,-74 L0,74 M0,-50 L-16,-66 M0,-50 L16,-66 M0,50 L-16,66 M0,50 L16,66", "#bfeaff", 7)
        s.add("</g>")
    gem(s, 160, 100, 20, CYAN, 6)
    return s

def art_scorch():
    s = A(ATK, 48); flame(s, 160, 108, 1.5); return s

def art_mark():
    s = A(SKL, 49)
    m = icon_mark()
    s.add(f'<g transform="translate(96,36)">{"".join(m.body)}</g>')
    return s

def art_echo():
    s = A(ATK, 50)
    for i, op in enumerate((0.25, 0.45, 1.0)):
        s.add(f'<g opacity="{op}">')
        sword(s, 110 + i * 34, 104, 1.0, 45)
        s.add("</g>")
    return s

def art_detonate():
    s = A(ATK, 51)
    s.glow(circle(160, 100, 70), ORANGE, 0.7)
    s.shape(star(160, 100, 84, 40, 9), ORANGE, s=12, h=4)
    s.shape(star(160, 100, 48, 24, 9, 0.3), "#ffe08a", s=6, h=2, lw=5)
    return s

def art_counter():
    s = A(DEF, 52)
    shield(s, 130, 108, 1.15)
    sword(s, 190, 100, 1.0, 60)
    return s

def art_sacrifice():
    s = A(CUR, 53)
    flame(s, 160, 112, 1.2, "#a060e0")
    sword(s, 160, 90, 0.8, 180, "#d0c0e0")
    return s

def art_recover():
    s = A(SKL, 54)
    card_shape(s, 160, 100, 1.6, "#c8b08a", 0)
    s.line("M96,60 A70,70 0 1,0 120,40", OUTLINE, 14)
    s.line("M96,60 A70,70 0 1,0 120,40", "#8affc8", 7)
    s.shape(poly([(108, 22), (136, 44), (104, 60)]), "#8affc8", s=4, h=1, lw=5)
    return s

def art_curse():
    s = A(CUR, 55); skull(s, 160, 104, 1.6, "#c9b6dc", eyes="#e070ff"); return s

def art_empty():
    s = A("#3a3a48", 56)
    gem(s, 160, 100, 40, "#5a5a70", 6)
    return s


CARD_ART = {
    "slash": art_slash, "heavy": art_heavy, "jab": art_jab, "guard": art_guard, "insight": art_insight,
    "charge": art_charge, "cool": art_cool, "scorch": art_scorch, "mark": art_mark, "echo": art_echo,
    "detonate": art_detonate, "counter": art_counter, "sacrifice": art_sacrifice, "recover": art_recover,
    "curse": art_curse, "empty": art_empty,
}
