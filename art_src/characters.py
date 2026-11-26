"""角色立绘：玩家 + 9 种敌人。画布 512×512，脚踩在 y≈480。玩家朝右，敌人朝左。

剪影原则：每个敌人先保证「涂黑之后也认得出来」——苔藓怪是矮胖的土包，
骨甲兵是竖长的持盾人形，棘背兽是带刺的半圆，灰烬蛾是展开的翅膀……
剪影不同，玩家扫一眼就知道面对的是谁。
"""
import math
import random
from lib import *


def player():
    s = Svg(512, 512, seed=11)
    s.shadow_floor(250, 482, 120)
    # 法杖（在身后）
    s.line("M330,478 L372,150", OUTLINE, 18)
    s.line("M330,478 L372,150", "#6b4a32", 10)
    s.glow(circle(376, 128, 46), "#5fe0ff", 0.55)
    s.shape(poly([(376, 82), (402, 128), (376, 176), (350, 128)]), "#7fe7ff", s=10, h=4, lw=5)
    s.line("M376,100 L376,156 M362,128 L390,128", "#e9fdff", 3, 0.8)
    # 披风
    s.shape(smooth([(190, 170), (150, 300), (120, 470), (250, 486), (360, 470), (318, 300), (300, 180)]), "#2f3d6e")
    # 长袍
    s.shape(smooth([(205, 190), (178, 330), (165, 470), (250, 482), (330, 470), (310, 330), (292, 190)]), "#43599a")
    # 袍子中线和符文花纹
    s.line("M250,250 C252,330 250,400 252,478", OUTLINE, 4, 0.7)
    s.line("M215,430 L235,410 L255,430 L275,410 L295,430", "#e8c25a", 5, 0.9)
    # 腰带
    s.shape(smooth([(200, 300), (300, 296), (304, 322), (198, 326)]), "#8c3b2e", s=6, h=2, lw=5)
    s.shape(circle(252, 312, 13), "#e8c25a", s=5, h=2, lw=4)
    # 围巾
    s.shape(smooth([(196, 196), (300, 190), (312, 226), (262, 240), (190, 230)]), "#b5493a", s=8, h=3)
    s.shape(smooth([(206, 226), (232, 236), (222, 300), (196, 296)]), "#9a3a2f", s=6, h=2, lw=5)
    # 握杖的手臂
    s.shape(smooth([(280, 220), (340, 250), (362, 278), (344, 296), (300, 262), (270, 250)]), "#3a4c88", s=8, h=3)
    s.shape(circle(356, 280, 17), "#e0b898", s=6, h=2, lw=5)
    # 兜帽
    s.shape(smooth([(250, 60), (312, 110), (318, 180), (290, 214), (212, 214), (186, 172), (194, 108)]), "#33447a")
    s.flat(smooth([(258, 112), (296, 140), (296, 192), (262, 206), (226, 196), (222, 146)]), "#120c1a", lw=5)
    # 发光的眼睛
    s.glow(ellipse(272, 160, 26, 14), "#5fe0ff", 0.8, big=False)
    s.flat(ellipse(260, 160, 6, 4), "#c9f6ff", outline=False)
    s.flat(ellipse(284, 160, 6, 4), "#c9f6ff", outline=False)
    # 漂浮的符文
    for (x, y, r) in [(120, 210, 14), (150, 120, 10), (410, 250, 11)]:
        s.glow(circle(x, y, r * 1.8), "#5fe0ff", 0.45, big=False)
        s.flat(circle(x, y, r), "#9ff0ff", lw=4)
        s.line(f"M{x - r * 0.5},{y} L{x + r * 0.5},{y} M{x},{y - r * 0.5} L{x},{y + r * 0.5}", OUTLINE, 3)
    return s


def moss():
    s = Svg(512, 512, seed=21)
    s.shadow_floor(256, 480, 170)
    body = blob(256, 360, 175, 125, n=12, jitter=0.07, seed=4)
    s.shape(body, "#4f7a3a", s=20, h=6, lw=7)
    # 身上的石头
    for (x, y, rx, ry, sd) in [(170, 330, 40, 30, 1), (330, 400, 46, 30, 2), (300, 300, 26, 20, 3)]:
        s.shape(blob(x, y, rx, ry, n=7, jitter=0.15, seed=sd), "#6d6a7a", s=8, h=3, lw=5)
    # 苔藓点
    rnd = random.Random(5)
    for _ in range(22):
        x, y = rnd.uniform(120, 390), rnd.uniform(270, 450)
        s.flat(circle(x, y, rnd.uniform(4, 9)), "#7fae4f", outline=False, opacity=0.85)
    # 头顶的芽
    s.line("M250,245 C245,210 255,190 262,170", OUTLINE, 10)
    s.line("M250,245 C245,210 255,190 262,170", "#5d8f3f", 5)
    s.shape(smooth([(262, 172), (300, 150), (320, 168), (290, 190)]), "#8cc65a", s=6, h=2, lw=5)
    s.shape(smooth([(258, 180), (222, 158), (206, 178), (236, 196)]), "#7ab84c", s=6, h=2, lw=5)
    # 脸
    s.eye(205, 330, 24, look=(-2, 1))
    s.eye(268, 322, 19, look=(-2, 1))
    s.flat(smooth([(200, 392), (240, 404), (280, 392), (262, 410), (220, 412)]), "#1d1420", lw=5)
    s.flat(poly([(214, 396), (222, 410), (230, 398)]), "#efe4c4", outline=False)
    return s


def bone():
    s = Svg(512, 512, seed=31)
    s.shadow_floor(256, 482, 130)
    bonec = "#d8ccaa"
    # 长矛
    s.line("M330,480 L372,70", OUTLINE, 16)
    s.line("M330,480 L372,70", "#6a5038", 8)
    s.shape(poly([(372, 30), (392, 90), (370, 104), (352, 84)]), "#a7a9b5", s=8, h=3, lw=5)
    # 腿
    for x in (220, 290):
        s.shape(rrect(x - 13, 380, 26, 96, 10), bonec, s=8, h=3, lw=5)
        s.shape(ellipse(x - 6, 476, 26, 12), "#8a8270", s=5, h=2, lw=5)
    # 盆骨 + 脊柱
    s.shape(smooth([(206, 370), (306, 370), (296, 400), (216, 400)]), bonec, s=6, h=2, lw=5)
    s.shape(rrect(244, 250, 24, 130, 10), bonec, s=6, h=2, lw=5)
    # 肋骨
    for i, y in enumerate((260, 288, 316)):
        w = 80 - i * 10
        s.line(f"M256,{y} C{256 - w},{y - 10} {256 - w},{y + 30} {256 - 20},{y + 26}", OUTLINE, 12)
        s.line(f"M256,{y} C{256 - w},{y - 10} {256 - w},{y + 30} {256 - 20},{y + 26}", bonec, 6)
        s.line(f"M256,{y} C{256 + w},{y - 10} {256 + w},{y + 30} {256 + 20},{y + 26}", OUTLINE, 12)
        s.line(f"M256,{y} C{256 + w},{y - 10} {256 + w},{y + 30} {256 + 20},{y + 26}", bonec, 6)
    # 右臂握矛
    s.line("M300,250 L342,300 L356,262", OUTLINE, 22)
    s.line("M300,250 L342,300 L356,262", bonec, 12)
    # 头骨
    s.shape(smooth([(212, 170), (220, 120), (256, 100), (300, 116), (306, 170), (290, 200), (284, 226), (230, 226), (222, 200)]), bonec, s=14, h=5)
    s.flat(ellipse(236, 168, 17, 20), "#1a1220", lw=4)
    s.flat(ellipse(280, 168, 15, 18), "#1a1220", lw=4)
    s.glow(circle(236, 170, 9), "#ff5a3c", 0.9, big=False)
    s.flat(circle(236, 170, 5), "#ffb38a", outline=False)
    s.flat(circle(280, 170, 4), "#ffb38a", outline=False)
    s.line("M236,208 L280,208 M244,200 L244,218 M256,200 L256,218 M268,200 L268,218", OUTLINE, 4)
    # 生锈的头盔
    s.shape(smooth([(206, 150), (214, 100), (256, 80), (304, 98), (312, 150), (284, 132), (230, 132)]), "#7d6a5a", s=10, h=4)
    s.shape(poly([(250, 82), (262, 82), (258, 40)]), "#b04a35", s=5, h=2, lw=5)
    # 大圆盾（在最前面）
    s.shape(circle(186, 330, 92), "#6f5a48", s=18, h=6, lw=7)
    s.flat(circle(186, 330, 70), "none", lw=5)
    s.shape(circle(186, 330, 24), "#a7a9b5", s=6, h=3, lw=5)
    for a in range(0, 360, 45):
        x = 186 + math.cos(math.radians(a)) * 82
        y = 330 + math.sin(math.radians(a)) * 82
        s.flat(circle(x, y, 5), "#c8c4b6", lw=3)
    s.line("M130,290 L160,320 M220,360 L240,390", "#3a2a22", 4, 0.8)
    return s


def hedgehog():
    s = Svg(512, 512, seed=41)
    s.shadow_floor(256, 482, 175)
    # 背刺（先画在身体后面）
    rnd = random.Random(8)
    for i in range(17):
        a = math.radians(-180 + i * 11.5)
        cx, cy = 270 + math.cos(a) * 140, 380 + math.sin(a) * 120
        tx, ty = 270 + math.cos(a) * 225, 380 + math.sin(a) * 200
        nx, ny = -math.sin(a) * 22, math.cos(a) * 22
        s.shape(poly([(cx - nx, cy - ny), (tx + rnd.uniform(-8, 8), ty), (cx + nx, cy + ny)]), "#5a3a2a" if i % 2 else "#6e4a34", s=6, h=2, lw=5)
    # 身体
    s.shape(smooth([(110, 420), (130, 330), (210, 270), (330, 260), (420, 330), (430, 430), (300, 470), (160, 468)]), "#7c5a40", s=18, h=6, lw=7)
    # 毛发笔触
    for (x, y) in [(260, 300), (320, 320), (370, 360), (220, 330)]:
        s.line(f"M{x},{y} q14,-10 26,0", OUTLINE, 4, 0.6)
    # 脸（朝左）
    s.shape(smooth([(80, 420), (100, 360), (170, 340), (210, 390), (190, 450), (120, 458)]), "#c9a27a", s=10, h=4)
    s.shape(circle(78, 408, 16), "#2a1a1a", s=5, h=2, lw=5)
    s.eye(148, 382, 15, iris="#ffcf6a", pupil="#7a1010", look=(-2, 0))
    s.line("M128,362 L168,372", OUTLINE, 6)
    s.line("M96,440 Q120,452 146,440", OUTLINE, 5)
    # 脚
    for x in (150, 230, 330, 390):
        s.shape(ellipse(x, 470, 26, 14), "#5a3a2a", s=5, h=2, lw=5)
    return s


def moth():
    s = Svg(512, 512, seed=51)
    s.shadow_floor(256, 486, 110)
    # 余烬光
    s.glow(circle(256, 250, 170), "#ff7a2a", 0.22)
    # 后翅
    s.shape(smooth([(250, 260), (130, 300), (70, 390), (120, 430), (230, 330)]), "#6f6268", s=14, h=5)
    s.shape(smooth([(262, 260), (382, 300), (442, 390), (392, 430), (282, 330)]), "#6f6268", s=14, h=5)
    # 前翅
    s.shape(smooth([(248, 230), (150, 110), (50, 120), (40, 230), (120, 300), (240, 280)]), "#8a7a78", s=18, h=6, lw=7)
    s.shape(smooth([(264, 230), (362, 110), (462, 120), (472, 230), (392, 300), (272, 280)]), "#8a7a78", s=18, h=6, lw=7)
    # 翅膀上的余烬斑
    for (x, y, r) in [(120, 190, 30), (392, 190, 30), (180, 250, 16), (332, 250, 16), (110, 380, 14), (402, 380, 14)]:
        s.glow(circle(x, y, r * 1.2), "#ff8a3a", 0.8, big=False)
        s.flat(circle(x, y, r), "#ffb35c", lw=5)
        s.flat(circle(x, y, r * 0.5), "#3a1a14", outline=False)
    s.line("M248,240 L120,140 M264,240 L392,140", OUTLINE, 3, 0.5)
    # 身体
    s.shape(ellipse(256, 300, 34, 110), "#4a3a3c", s=10, h=4)
    for y in (250, 290, 330, 370):
        s.line(f"M228,{y} Q256,{y + 10} 284,{y}", OUTLINE, 4, 0.7)
    # 毛茸茸的头
    s.shape(blob(256, 190, 46, 42, n=12, jitter=0.12, seed=3), "#c9b8a8", s=10, h=4)
    s.eye(236, 192, 13, iris="#ff9a4a", pupil="#2a0e08", glow="#ff7a2a", look=(-1, 0))
    s.eye(276, 192, 13, iris="#ff9a4a", pupil="#2a0e08", glow="#ff7a2a", look=(-1, 0))
    # 触角
    s.line("M240,156 C220,110 190,100 170,110", OUTLINE, 6)
    s.line("M272,156 C292,110 322,100 342,110", OUTLINE, 6)
    s.flat(circle(170, 110, 8), "#ffb35c", lw=4)
    s.flat(circle(342, 110, 8), "#ffb35c", lw=4)
    # 飘落的火星
    for (x, y) in [(160, 440), (350, 460), (300, 420), (200, 470)]:
        s.glow(circle(x, y, 7), "#ff8a3a", 0.9, big=False)
        s.flat(circle(x, y, 3), "#ffe2a8", outline=False)
    return s


def imp():
    s = Svg(512, 512, seed=61)
    s.shadow_floor(256, 482, 110)
    purple = "#7d4a9a"
    # 尾巴
    s.line("M300,420 C380,440 420,380 400,330", OUTLINE, 14)
    s.line("M300,420 C380,440 420,380 400,330", dark(purple, 0.2), 7)
    s.shape(poly([(400, 300), (420, 338), (384, 334)]), "#c0405a", s=5, h=2, lw=5)
    # 小翅膀
    s.shape(smooth([(300, 270), (390, 200), (420, 240), (380, 260), (400, 290), (330, 300)]), "#4a2a5a", s=10, h=3)
    # 腿和身体
    for x in (220, 290):
        s.shape(smooth([(x - 18, 400), (x + 18, 400), (x + 14, 466), (x - 26, 476), (x - 22, 456)]), purple, s=8, h=3, lw=5)
    s.shape(blob(256, 350, 82, 78, n=10, jitter=0.06, seed=2), purple, s=16, h=5)
    s.shape(ellipse(250, 370, 44, 40), light(purple, 0.25), s=8, h=3, lw=4, outline=False)
    # 举着符文碎片的手
    s.line("M190,330 L130,290", OUTLINE, 24)
    s.line("M190,330 L130,290", purple, 14)
    s.glow(circle(112, 262, 36), "#7affc0", 0.7)
    s.shape(poly([(112, 226), (134, 262), (112, 300), (92, 262)]), "#8affc8", s=8, h=3, lw=5)
    s.shape(circle(130, 290, 16), purple, s=5, h=2, lw=5)
    # 头
    s.shape(blob(250, 215, 92, 80, n=10, jitter=0.05, seed=9), purple, s=16, h=5)
    s.shape(smooth([(190, 160), (160, 90), (150, 60), (184, 104), (214, 150)]), "#e8d6b0", s=8, h=3, lw=5)
    s.shape(smooth([(300, 150), (330, 96), (352, 64), (346, 110), (318, 164)]), "#e8d6b0", s=8, h=3, lw=5)
    s.shape(poly([(160, 210), (110, 190), (166, 238)]), purple, s=5, h=2, lw=5)
    s.eye(212, 210, 20, iris="#ffe36a", pupil="#3a0a0a", look=(-2, 0))
    s.eye(270, 204, 16, iris="#ffe36a", pupil="#3a0a0a", look=(-2, 0))
    # 大嘴笑
    s.flat(smooth([(180, 250), (240, 262), (300, 246), (280, 284), (214, 288)]), "#2a0e1a", lw=5)
    for x in range(196, 290, 16):
        s.flat(poly([(x, 254), (x + 8, 268), (x + 14, 254)]), "#f6ecd2", outline=False)
    return s


def rat():
    s = Svg(512, 512, seed=71)
    s.shadow_floor(256, 482, 150)
    fur = "#6e6670"
    s.line("M370,440 C450,450 480,380 440,330 C420,300 450,280 470,290", OUTLINE, 14)
    s.line("M370,440 C450,450 480,380 440,330 C420,300 450,280 470,290", "#c79a9a", 6)
    s.shape(smooth([(130, 420), (170, 330), (270, 300), (380, 340), (400, 430), (300, 470), (170, 470)]), fur, s=18, h=6)
    # 毛刺
    for (x, y) in [(250, 302), (290, 304), (330, 316), (360, 330)]:
        s.shape(poly([(x - 12, y + 10), (x, y - 16), (x + 12, y + 10)]), fur, s=4, h=1, lw=4)
    # 头（朝左）
    s.shape(smooth([(60, 400), (110, 350), (190, 340), (220, 400), (180, 440), (100, 432)]), light(fur, 0.12), s=12, h=4)
    s.shape(circle(170, 330, 40), fur, s=8, h=3)
    s.shape(circle(170, 330, 22), "#d39a9a", s=5, h=2, lw=0, outline=False)
    s.shape(circle(58, 402, 12), "#d36a7a", s=4, h=1, lw=5)
    s.eye(122, 378, 12, iris="#ff4a4a", pupil="#2a0000", glow="#ff3030", look=(-2, 0))
    s.line("M70,400 L30,388 M70,408 L28,412", OUTLINE, 3, 0.8)
    s.flat(poly([(94, 424), (102, 440), (110, 426)]), "#f2e6c8", lw=3)
    for x in (150, 250, 330):
        s.shape(ellipse(x, 472, 24, 12), "#d39a9a", s=4, h=1, lw=5)
    return s


def devourer():
    s = Svg(512, 512, seed=81)
    s.shadow_floor(256, 488, 200)
    base = "#3e2a5a"
    s.glow(circle(256, 280, 200), "#9a4aff", 0.18)
    s.shape(blob(256, 290, 215, 190, n=14, jitter=0.08, seed=12), base, s=22, h=7, lw=8)
    # 触手
    for (x0, x1, y1) in [(80, 30, 470), (432, 490, 470), (160, 120, 490), (350, 400, 492)]:
        s.line(f"M{x0},380 C{x0},440 {x1},430 {x1},{y1}", OUTLINE, 24)
        s.line(f"M{x0},380 C{x0},440 {x1},430 {x1},{y1}", dark(base, 0.1), 14)
    # 大嘴
    mouth = smooth([(110, 300), (256, 250), (400, 300), (360, 410), (256, 440), (150, 410)])
    s.flat(mouth, "#14081c", lw=8)
    s.glow(ellipse(256, 350, 90, 40), "#c070ff", 0.6)
    # 牙
    for i in range(9):
        x = 130 + i * 31
        y = 290 - math.sin(i / 8 * math.pi) * 34
        s.shape(poly([(x - 13, y), (x + 13, y + 2), (x + 2, y + 44)]), "#efe4c4", s=5, h=2, lw=4)
    for i in range(7):
        x = 170 + i * 29
        y = 410 + math.sin(i / 6 * math.pi) * 22
        s.shape(poly([(x - 12, y), (x + 12, y), (x, y - 38)]), "#efe4c4", s=5, h=2, lw=4)
    # 被吸进去的符文
    for (x, y, r) in [(256, 360, 14), (210, 340, 10), (300, 348, 9)]:
        s.flat(circle(x, y, r), "#e6b8ff", lw=3)
        s.line(f"M{x - r / 2},{y} L{x + r / 2},{y} M{x},{y - r / 2} L{x},{y + r / 2}", OUTLINE, 3)
    # 很多眼睛
    for (x, y, r) in [(170, 170, 26), (256, 130, 32), (340, 168, 24), (120, 230, 15), (395, 226, 16), (215, 210, 12), (300, 205, 13)]:
        s.eye(x, y, r, iris="#ffe36a", pupil="#3a0a3a", look=(-1, 1))
    return s


def sentinel(tint="#7b8798", glowc="#5fe0ff", seed=91):
    s = Svg(512, 512, seed=seed)
    s.shadow_floor(256, 486, 120)
    s.glow(circle(256, 220, 140), glowc, 0.14)
    # 浮动的石臂
    s.shape(smooth([(80, 220), (130, 200), (150, 300), (120, 360), (80, 330)]), tint, s=12, h=4)
    s.shape(smooth([(432, 220), (382, 200), (362, 300), (392, 360), (432, 330)]), tint, s=12, h=4)
    # 主体方尖碑
    s.shape(poly([(256, 40), (340, 140), (330, 430), (256, 470), (182, 430), (172, 140)]), tint, s=22, h=7, lw=8)
    s.line("M256,44 L256,468", OUTLINE, 4, 0.5)
    # 裂纹
    s.line("M200,300 L222,330 L210,370 M320,250 L300,280", OUTLINE, 4, 0.8)
    # 符文刻线（发光）
    for d in ["M210,170 L240,190 L210,210", "M302,170 L272,190 L302,210", "M216,380 L256,410 L296,380", "M120,260 L132,300", "M392,260 L380,300"]:
        s.line(d, glowc, 10, 0.5)
        s.line(d, light(glowc, 0.5), 4)
    # 独眼
    s.flat(ellipse(256, 270, 46, 34), "#14101c", lw=6)
    s.glow(circle(256, 270, 30), glowc, 0.9, big=False)
    s.flat(circle(256, 270, 16), light(glowc, 0.6), outline=False)
    s.flat(circle(256, 270, 7), "#ffffff", outline=False)
    # 底座
    s.shape(rrect(196, 440, 120, 34, 8), dark(tint, 0.15), s=6, h=2, lw=6)
    return s


def forge():
    s = Svg(512, 512, seed=101)
    s.shadow_floor(256, 490, 210)
    iron = "#4c4a58"
    s.glow(circle(256, 300, 200), "#ff6a20", 0.22)
    # 烟
    for (x, y, r) in [(150, 60, 30), (180, 30, 22), (362, 60, 30), (334, 28, 22)]:
        s.flat(circle(x, y, r), "#3a3440", outline=False, opacity=0.6)
    # 烟囱角
    s.shape(rrect(126, 70, 50, 120, 8), iron, s=10, h=3)
    s.shape(rrect(336, 70, 50, 120, 8), iron, s=10, h=3)
    s.flat(rrect(120, 66, 62, 18, 4), dark(iron, 0.1), lw=5)
    s.flat(rrect(330, 66, 62, 18, 4), dark(iron, 0.1), lw=5)
    # 腿
    for x in (180, 332):
        s.shape(rrect(x - 36, 390, 72, 90, 12), dark(iron, 0.1), s=10, h=3)
    # 身体（熔炉）
    s.shape(smooth([(110, 180), (256, 140), (402, 180), (420, 330), (380, 420), (256, 440), (132, 420), (92, 330)]), iron, s=24, h=8, lw=8)
    # 铆钉
    for (x, y) in [(130, 200), (382, 200), (112, 320), (400, 320), (150, 400), (362, 400)]:
        s.flat(circle(x, y, 7), "#8a8898", lw=3)
    # 炉门格栅（发光）
    grate = rrect(176, 260, 160, 120, 20)
    s.flat(grate, "#2a1008", lw=7)
    s.glow(ellipse(256, 320, 70, 50), "#ff8a2a", 0.95)
    s.flat(ellipse(256, 330, 50, 30), "#ffd26a", outline=False, opacity=0.9)
    for x in (206, 236, 266, 296):
        s.line(f"M{x + 10},262 L{x + 10},378", OUTLINE, 9)
    # 眼缝
    s.flat(rrect(196, 196, 120, 26, 10), "#1a0e08", lw=5)
    s.glow(ellipse(256, 209, 52, 9), "#ffb03a", 0.95, big=False)
    s.flat(ellipse(226, 209, 14, 5), "#fff0b0", outline=False)
    s.flat(ellipse(286, 209, 14, 5), "#fff0b0", outline=False)
    # 大手臂
    s.shape(smooth([(96, 220), (40, 300), (36, 380), (80, 400), (110, 330), (122, 260)]), dark(iron, 0.05), s=12, h=4)
    s.shape(smooth([(416, 220), (472, 300), (476, 380), (432, 400), (402, 330), (390, 260)]), dark(iron, 0.05), s=12, h=4)
    s.shape(circle(58, 400, 34), "#6a6878", s=10, h=3)
    s.shape(circle(454, 400, 34), "#6a6878", s=10, h=3)
    return s


ALL = {
    "player": player, "moss": moss, "bone": bone, "hedgehog": hedgehog, "moth": moth, "imp": imp, "rat": rat,
    "devourer": devourer, "sentinel": sentinel,
    "sentinel2": lambda: sentinel("#8f7f6f", "#ffb14a", 92),
    "forge": forge,
}
