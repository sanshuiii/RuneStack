# 素材来源与许可

上 Steam 前每一项素材都要能说清楚「从哪来、能不能商用」。新增素材时在这里加一行。

## 图像（assets/ 下全部文件）

| 文件 | 来源 | 许可 |
|---|---|---|
| `assets/chars/*` 角色立绘 | 本项目自己生成：`art_src/characters.py` 用代码画 SVG，再渲染成 PNG | 本项目原创，归本项目所有，可商用 |
| `assets/icons/*` 图标 | 本项目自己生成：`art_src/icons.py` | 同上 |
| `assets/cardart/*` 卡面插画 | 本项目自己生成：`art_src/icons.py`（CARD_ART） | 同上 |
| `assets/ui/*` 卡框、按钮、面板、横幅 | 本项目自己生成：`art_src/ui_art.py` | 同上 |
| `assets/bg/*` 背景 | 本项目自己生成：`art_src/backgrounds.py` | 同上 |
| `assets/icon.png` 程序图标 | 由 `assets/chars/player.png` 合成 | 同上 |

没有使用任何第三方图片、图标包或其他游戏的素材。渲染用的 Chromium / Playwright 只是工具，不提供任何素材内容。

## 字体（fonts/）

| 文件 | 用途 | 作者 / 来源 | 许可 |
|---|---|---|---|
| `NotoSansSC.ttf` | 正文、卡牌文字 | Google / Adobe（思源黑体），github.com/google/fonts `ofl/notosanssc` | SIL Open Font License 1.1，见 `fonts/OFL.txt` |
| `MaShanZheng-Regular.ttf` | 标题（毛笔字） | The Ma Shan Zheng Project Authors，github.com/google/fonts `ofl/mashanzheng` | SIL OFL 1.1，见 `fonts/OFL-MaShanZheng.txt` |
| `LilitaOne-Regular.ttf` | 数字（费用、血量、伤害飘字） | Juan Montoreano，github.com/google/fonts `ofl/lilitaone` | SIL OFL 1.1，见 `fonts/OFL-LilitaOne.txt` |

OFL 字体可以免费打包进商业游戏。要求：随游戏附上许可文本（已放在 fonts/），不能单独售卖字体文件，改过的字体不能用原名。
