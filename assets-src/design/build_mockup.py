"""Build docs/design/shelf-mockup.html: the mockup with every key image and sound inlined,
so the file opens anywhere on its own.  Usage: python3 assets-src/design/build_mockup.py"""
import base64, os, re

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "assets-src/design/shelf-src.html")
OUT = os.path.join(ROOT, "docs/design/shelf-mockup.html")
RES = os.path.join(ROOT, "Clack/ClackKit/Resources")


def uri(name):
    mime = "audio/wav" if name.endswith(".wav") else "image/png"
    with open(os.path.join(RES, name), "rb") as f:
        return f"data:{mime};base64," + base64.b64encode(f.read()).decode()


html = open(SRC).read()
html = re.sub(r"url\(\.\./\.\./Clack/ClackKit/Resources/([\w.]+)\)", lambda m: f'url("{uri(m.group(1))}")', html)
sounds = sorted(n for n in os.listdir(RES) if n.endswith(".wav"))
html = html.replace('const R = "../../Clack/ClackKit/Resources/";',
                    "const SND = {" + ",".join(f'"{n}":"{uri(n)}"' for n in sounds) + "};")
html = html.replace("new Audio(R+p[", "new Audio(SND[p[").replace("p.length)]);a.volume", "p.length)]]);a.volume")
assert "../../" not in html, "unresolved asset path"
open(OUT, "w").write(html)
print(f"wrote {OUT} ({len(html) // 1024} KB)")
