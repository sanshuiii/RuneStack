"""生成全部美术资源：python3 build.py [分组...]，然后自动调用 render.js 渲染成 PNG。
输出到 ../assets/。改了任何形状或颜色，重跑这个脚本即可。"""
import json, os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
OUT = os.path.join(HERE, "..", "assets")
BUILD = os.path.join(HERE, "build")

def groups():
    import characters, icons, ui_art, backgrounds
    g = {}
    g["chars"] = [(f"chars/{k}.png", f) for k, f in characters.ALL.items()]
    g["icons"] = [(f"icons/{k}.png", f) for k, f in icons.ALL.items()]
    g["cardart"] = [(f"cardart/{k}.png", f) for k, f in icons.CARD_ART.items()]
    g["ui"] = [(f"ui/{k}.png", f) for k, f in ui_art.ALL.items()]
    g["bg"] = [(f"bg/{k}.jpg", f) for k, f in backgrounds.ALL.items()]
    return g

def main():
    want = sys.argv[1:]
    items = []
    for name, lst in groups().items():
        if want and name not in want:
            continue
        for rel, fn in lst:
            s = fn()
            svg_path = os.path.join(BUILD, rel.rsplit(".", 1)[0] + ".svg")
            png_path = os.path.join(OUT, rel)
            os.makedirs(os.path.dirname(svg_path), exist_ok=True)
            os.makedirs(os.path.dirname(png_path), exist_ok=True)
            opaque = rel.endswith(".jpg")
            with open(svg_path, "w") as f:
                f.write(s.svg(wobble=getattr(s, "use_wobble", True)))
            items.append({"svg": svg_path, "png": png_path, "w": s.w, "h": s.h, "opaque": opaque})
    man = os.path.join(BUILD, "manifest.json")
    json.dump(items, open(man, "w"))
    subprocess.run(["node", os.path.join(HERE, "render.js"), man], check=True)

if __name__ == "__main__":
    main()
