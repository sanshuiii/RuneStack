"""界面零件：卡框、面板、按钮、横幅、符文宝石。

面板和按钮都按「九宫格」(9-slice) 来画：四个角固定不拉伸，边和中间拉伸，
这样同一张小图可以铺成任意大小的面板而角上的花纹不变形。
"""
from lib import *
from icons import gem, GOLD

CARD_TYPES = {"attack": "#8a3a30", "block": "#2f5a8a", "skill": "#3a6a4a", "curse": "#4a3458"}


def card_frame(col):
    def f():
        s = Svg(360, 504, wobble=2.5, seed=61, grain=0.1)
        s.shape(rrect(10, 10, 340, 484, 24), col, s=16, h=6, lw=9)
        s.line(rrect(24, 24, 312, 456, 16), light(col, 0.35), 4, 0.6)
        # 名字横幅
        s.shape(smooth([(26, 34), (180, 26), (334, 34), (338, 74), (180, 82), (22, 74)]), "#3a2c26", s=6, h=2, lw=6)
        s.line("M40,40 Q180,32 320,40", GOLD, 3, 0.7)
        # 插画窗
        s.flat(rrect(32, 88, 296, 186, 10), "#120c18", lw=7)
        # 类型小牌
        s.shape(smooth([(126, 270), (234, 270), (246, 286), (234, 302), (126, 302), (114, 286)]), "#3a2c26", s=4, h=1, lw=5)
        # 文字区
        s.flat(rrect(30, 308, 300, 170, 14), "#1c1622", lw=6, opacity=0.94)
        # 角饰
        for (x, y, r) in [(22, 482, 0), (338, 482, 90)]:
            s.flat(circle(x, y, 9), GOLD, lw=4)
        return s
    return f


def nine(fill, edge=None, accent=GOLD, w=96, h=96, r=18, lw=7, rivets=True, seed=71, bevel=True):
    def f():
        s = Svg(w, h, wobble=1.5, seed=seed, grain=0.1)
        s.shape(rrect(5, 5, w - 10, h - 10, r), fill, s=8, h=3, lw=lw, hl=bevel)
        if edge:
            s.line(rrect(13, 13, w - 26, h - 26, max(4, r - 8)), edge, 3, 0.55)
        if rivets:
            for (x, y) in [(16, 16), (w - 16, 16), (16, h - 16), (w - 16, h - 16)]:
                s.flat(circle(x, y, 4.5), accent, lw=2.5)
        return s
    return f


def end_turn(col):
    def f():
        s = Svg(280, 112, wobble=2, seed=81, grain=0.1)
        s.shape(smooth([(20, 56), (50, 14), (140, 6), (230, 14), (260, 56), (230, 98), (140, 106), (50, 98)]), col, s=12, h=5, lw=8)
        s.line(smooth([(38, 56), (62, 26), (140, 20), (218, 26), (242, 56), (218, 86), (140, 92), (62, 86)]), light(col, 0.4), 3, 0.6)
        return s
    return f


def banner(col):
    def f():
        s = Svg(720, 150, wobble=2.5, seed=91, grain=0.1)
        # 两端折回去的尾巴
        s.shape(poly([(10, 50), (110, 50), (110, 128), (10, 128), (44, 89)]), dark(col, 0.25), s=6, h=2, lw=7)
        s.shape(poly([(710, 50), (610, 50), (610, 128), (710, 128), (676, 89)]), dark(col, 0.25), s=6, h=2, lw=7)
        s.shape(smooth([(70, 30), (360, 18), (650, 30), (650, 112), (360, 124), (70, 112)]), col, s=12, h=5, lw=8)
        s.line("M92,40 Q360,28 628,40 M92,102 Q360,114 628,102", GOLD, 3, 0.7)
        return s
    return f


def rune_gem(col, sides=6):
    def f():
        s = Svg(96, 96, wobble=1.5, seed=101, grain=0.06)
        gem(s, 48, 48, 40, col, sides)
        return s
    return f


def socket():
    s = Svg(96, 96, wobble=1.5, seed=102, grain=0.06)
    import math
    pts = [(48 + math.cos(math.radians(-90 + i * 60)) * 38, 48 + math.sin(math.radians(-90 + i * 60)) * 38) for i in range(6)]
    s.flat(poly(pts), "#120c18", lw=5)
    s.line(poly([(48 + (x - 48) * 0.7, 48 + (y - 48) * 0.7) for x, y in pts]), "#3a3448", 3, 0.8)
    return s


def frame_card():
    """奖励里「空卡框」用的小图：一张没镶符文的卡。"""
    s = Svg(160, 200, wobble=2, seed=103, grain=0.08)
    s.shape(rrect(14, 10, 132, 180, 14), "#7a6a5a", s=10, h=4, lw=7)
    s.flat(rrect(28, 30, 104, 64, 6), "#120c18", lw=5)
    for i in range(3):
        import math
        x = 44 + i * 36
        pts = [(x + math.cos(math.radians(-90 + k * 60)) * 13, 140 + math.sin(math.radians(-90 + k * 60)) * 13) for k in range(6)]
        s.flat(poly(pts), "#120c18", lw=4)
    return s


ALL = {
    **{f"card_{k}": card_frame(v) for k, v in CARD_TYPES.items()},
    "panel": nine("#262434", edge="#8a7a9a"),
    "panel_dark": nine("#16141e", edge="#5a5070", rivets=False),
    "tooltip": nine("#1d1a26", edge=GOLD, w=64, h=64, r=12, lw=5, rivets=False, bevel=False),
    "btn_normal": nine("#7a5232", edge="#e8b23a", w=96, h=64, r=14, lw=6, rivets=False),
    "btn_hover": nine("#9a6a3a", edge="#ffd36a", w=96, h=64, r=14, lw=6, rivets=False),
    "btn_pressed": nine("#5a3a24", edge="#c8922a", w=96, h=64, r=14, lw=6, rivets=False, bevel=False),
    "btn_disabled": nine("#46424e", edge="#6a6672", w=96, h=64, r=14, lw=6, rivets=False),
    "choice": nine("#2a2636", edge="#8a7a9a", w=96, h=96, r=16, lw=6, rivets=False),
    "choice_hover": nine("#3a3450", edge="#ffd36a", w=96, h=96, r=16, lw=6, rivets=False),
    "end_turn": end_turn("#c98a2a"),
    "end_turn_hover": end_turn("#e8a83a"),
    "end_turn_disabled": end_turn("#55505c"),
    "banner_red": banner("#8a2e2a"),
    "banner_blue": banner("#2e4a7a"),
    "banner_gray": banner("#4a4452"),
    "gem_trigger": rune_gem("#e0a93a"),
    "gem_flow": rune_gem("#9a5ac8"),
    "gem_modifier": rune_gem("#4a8fd8"),
    "gem_effect": rune_gem("#d0473a"),
    "socket": socket,
    "frame_card": frame_card,
}
