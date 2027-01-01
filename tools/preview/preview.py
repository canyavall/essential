"""Essential preview: the addon's real Lua UI running outside the game, drawn in your browser.

  python tools/preview/preview.py            # then open http://127.0.0.1:8765
  python tools/preview/preview.py --port 9000 --char Xenita --no-saved

Loads every addon in addons/ in the game's file order (like tools/bench.py) into Lua 5.1 with a made-up game around it
(tools/preview/frames.lua: the frames; game.lua: the world). Your SavedVariables are read (never written), so the window
shows your characters, runs and settings. Clicks, the mouse wheel and typing go into the frames' scripts; when a .lua file
under addons/ changes the page reloads the code, keeping what you changed (like /reload in the game).

Pictures: the addon's own textures are read from addons/; game icons come from the wowhead icon CDN (cached in
tools/preview/.cache); other Blizzard textures are not on disk (the game keeps them packed) and show as faint boxes.
"""
import argparse
import io
import json
import os
import re
import sys
import threading
import time
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, HTTPServer

from lupa import lua51

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
ADDONS = os.path.join(ROOT, "addons")
CACHE = os.path.join(HERE, ".cache")
sys.path.insert(0, os.path.join(ROOT, "tools"))
from bench import toc_files, addon_order, allow_on_demand, find_saved, DEFAULT_WTF  # noqa: E402

try:
    from PIL import Image, ImageDraw, ImageFont
except ImportError:  # pictures and exact text widths need Pillow
    Image = ImageDraw = ImageFont = None

WINFONTS = os.path.join(os.environ.get("WINDIR", r"C:\Windows"), "Fonts")
FONT_FILES = {"serif": "pala.ttf", "num": "ARIALN.TTF", "deco": "georgia.ttf"}
_fonts = {}


def measure(fk, size, text):
    size = max(1, int(round(size)))
    if ImageFont is None:
        return len(text) * size * 0.5
    key = (fk, size)
    f = _fonts.get(key)
    if f is None:
        try:
            f = ImageFont.truetype(os.path.join(WINFONTS, FONT_FILES.get(fk, "pala.ttf")), size)
        except OSError:
            f = ImageFont.load_default()
        _fonts[key] = f
    return f.getlength(text)


def saved_names():
    """Every SavedVariables global the addons declare."""
    names = []
    for addon in addon_order():
        toc = os.path.join(ADDONS, addon, addon + ".toc")
        for line in open(toc, encoding="utf-8-sig"):
            m = re.match(r"##\s*SavedVariables(?:PerCharacter)?\s*:\s*(.+)", line)
            if m:
                names += [n.strip() for n in m.group(1).split(",") if n.strip()]
    return names


def code_stamp():
    newest = 0
    for root, _, fs in os.walk(ADDONS):
        for f in fs:
            if f.endswith((".lua", ".toc", ".xml")):
                newest = max(newest, os.path.getmtime(os.path.join(root, f)))
    return newest


def screen_size(wtf):
    """The game's UI size (UIParent) from WTF/Config.wtf: the screen's pixels, or 768 / uiScale high when a UI scale is set."""
    w, h, scale, use = 1920, 1080, 1.0, False
    cfg = os.path.join(os.path.dirname(wtf or ""), "Config.wtf")
    if os.path.exists(cfg):
        txt = open(cfg, encoding="utf-8", errors="replace").read()
        m = re.search(r'SET Gx(?:Windowed|Fullscreen)Resolution "(\d+)x(\d+)"', txt)
        if m:
            w, h = int(m.group(1)), int(m.group(2))
        m = re.search(r'SET uiScale "([\d.]+)"', txt)
        if m:
            scale = float(m.group(1))
        use = re.search(r'SET useUiScale "1"', txt) is not None
    if not use:
        return w, h
    uh = 768 / scale
    return round(uh * w / h, 2), uh


class Game:
    def __init__(self, saved_files, char, carry=None, size=(1365.33, 768)):
        self.lua = lua51.LuaRuntime(unpack_returned_tuples=True)
        g = self.lua.globals()
        g.MEASURE = measure
        self.run_file(os.path.join(HERE, "frames.lua"), "@preview/frames.lua")
        g.PV.W, g.PV.H = size
        for f in ("game.lua", "bridge.lua"):
            self.run_file(os.path.join(HERE, f), "@preview/" + f)
        # the client's own texts and tooltip types that the tooltip panels read (tests/pretty)
        for rel, into in (("strings/enUS.lua", "function(s) for k, v in pairs(loadstring(s)()) do if _G[k] == nil then _G[k] = v end end end"),
                          ("enums.lua", "function(s) for k, v in pairs(loadstring(s)()) do Enum[k] = v end end")):
            with open(os.path.join(ROOT, "tests", "pretty", rel), encoding="utf-8") as fh:
                self.lua.eval(into)(fh.read())
        self.g = g
        self.pv = g.PV
        self.log = []
        order = addon_order()
        g.PV.addonList = self.lua.table_from(order)
        g.PV.loaded = self.lua.table_from({a: True for a in order})
        loader = self.lua.eval("""function(src, chunk, addon, ns)
          local fn, err = loadstring(src, chunk)
          if not fn then PV.Report(err); return false end
          return PV.Try(fn, addon, ns)
        end""")
        # the languages, page data and drop list: read when the code asks, as in the game
        def later(addon, rel, src):
            loader(src, "@" + addon + "/" + rel, addon, self.lua.table())
            g.PV.loaded[addon] = True
        self.on_demand, _ = allow_on_demand(self.lua, later)
        self.char = char
        self.saved_files = saved_files
        # the character first (a peek at the saved data, then put away again): the addon's files read UnitClass("player") and
        # the like while they load, and in the game the character is known by then
        before = set(self.lua.eval("function() local t = {} for k in pairs(_G) do t[#t + 1] = k end return t end")().values())
        peek = [carry] if carry is not None else [open(p, encoding="utf-8-sig", errors="replace").read() for p in saved_files]
        for src in peek:
            fn = self.lua.globals().loadstring(src, "@peek")
            if not isinstance(fn, tuple):
                try:
                    fn()
                except Exception:
                    pass
        self.use_character()
        for k in list(self.lua.eval("function() local t = {} for k in pairs(_G) do t[#t + 1] = k end return t end")().values()):
            if k not in before:
                self.lua.globals()[k] = None
        for addon in order:
            d = os.path.join(ADDONS, addon)
            ns = self.lua.table()
            for rel in toc_files(d):
                path = os.path.join(d, rel)
                if path.endswith(".lua") and os.path.exists(path):
                    loader(open(path, encoding="utf-8-sig").read(), "@" + addon + "/" + rel, addon, ns)
            if addon == "Essential":
                if carry is not None:
                    loader(carry, "@saved (kept from before the reload)", addon, ns)
                else:
                    for p in saved_files:
                        loader(open(p, encoding="utf-8-sig", errors="replace").read(), "@" + os.path.basename(p), addon, ns)
                self.use_character()
            g.PV.FireEvent("ADDON_LOADED", addon)
        g.PV.FireEvent("SPELLS_CHANGED")
        g.PV.FireEvent("PLAYER_LOGIN")
        g.PV.FireEvent("PLAYER_ENTERING_WORLD", True, False)
        g.PV.FireEvent("UPDATE_INSTANCE_INFO")
        for _ in range(40):
            g.PV.Tick(0.1)
        self.lua.execute("""
          local FLT = rawget(_G, 'Essential')
          if FLT and FLT.ToggleUI then PV.Try(FLT.ToggleUI, FLT) end
        """)
        for _ in range(10):
            g.PV.Tick(0.05)
        g.PV.SizeEvents()

    def run_file(self, path, chunk):
        fn = self.lua.globals().loadstring(open(path, encoding="utf-8").read(), chunk)
        if isinstance(fn, tuple):
            raise SyntaxError(fn[1])
        fn()

    def use_character(self):
        """Your character from the saved data (OneForAllDB.chars), so the window is the one you know."""
        for p in self.saved_files:
            folder = os.path.basename(os.path.dirname(os.path.dirname(p)))
            if "-" in folder and folder != "SavedVariables":
                self.pv.folderRealm = folder.split("-", 1)[1]
                if not self.char:
                    self.char = folder.split("-", 1)[0]
        self.lua.execute("""
          local want = ...
          local db = rawget(_G, 'OneForAllDB')
          local chars = type(db) == 'table' and db.chars
          if type(chars) ~= 'table' then return end
          local best, k
          for key, c in pairs(chars) do
            if type(c) == 'table' and c.name and (want == nil or c.name == want) then
              if not best or (c.seen or c.t or 0) > (best.seen or best.t or 0) then best, k = c, key end
            end
          end
          if not best then return end
          ME.name, ME.realm = best.name, best.realm or ME.realm
          ME.class = best.class or ME.class
          ME.level = best.lv or best.level or ME.level
          ME.money = best.gold or best.money or ME.money
          ME.race = best.race or ME.race
          ME.faction = best.faction or ME.faction
          if type(best.full) == 'string' then ME.surname = best.full:match('^%S+%s+(.+)$') end
          if (ME.realm or '') == '' and PV.folderRealm then ME.realm = PV.folderRealm end
          ME.raceFile, ME.sex = best.raceFile, best.sex or ME.sex
          ME.zone = best.zone or ME.zone
          ME.xp, ME.xpMax = best.xp, best.xpMax
          ME.guid = (type(k) == 'string' and k:match('^Player%-')) and k or ME.guid
          for _, id in ipairs(type(best.done) == 'table' and best.done or {}) do PV.done[id] = true end
          PV.qlog = {}
          for id, ready in pairs(type(best.qlog) == 'table' and best.qlog or {}) do PV.qlog[#PV.qlog + 1] = { id = id, ready = ready == true } end
          table.sort(PV.qlog, function(a, b) return a.id < b.id end)
          PV.gear = type(best.gear) == 'table' and best.gear or {}
          PV.profs = type(best.profs) == 'table' and best.profs or {}
        """.replace("local want = ...", "local want = " + (json.dumps(self.char) if self.char else "nil")))

    def state(self, draw=True):
        return self.pv.StateJSON(draw)

    def saved_lua(self, names):
        return self.pv.SaveLua(self.lua.table_from(names))


class App:
    def __init__(self, args):
        self.args = args
        self.lock = threading.Lock()
        self.saved = [] if args.no_saved else find_saved(args.wtf)
        if args.char and not args.no_saved:
            # that character's own file instead of the newest one
            acc = [p for p in self.saved if len(os.path.relpath(p, args.wtf).split(os.sep)) == 3]
            mine = [os.path.join(r, "Essential.lua") for r, _, fs in os.walk(args.wtf)
                    if os.path.basename(r) == "SavedVariables" and os.path.basename(os.path.dirname(r)).startswith(args.char + "-")
                    and "Essential.lua" in fs]
            self.saved = acc + mine[:1]
        self.names = saved_names()
        self.stamp = code_stamp()
        self.build()

    def build(self, carry=None):
        t0 = time.time()
        self.game = Game(self.saved, self.args.char, carry, screen_size(self.args.wtf))
        print(f"loaded in {time.time() - t0:.1f} s  ({len(self.saved)} saved files)", flush=True)

    def reload(self):
        carry = self.game.saved_lua(self.names)
        self.stamp = code_stamp()
        self.build(carry)


# --------------------------------------------------------------------------------------------------
# pictures
# --------------------------------------------------------------------------------------------------
_png = {}


def png_bytes(img):
    b = io.BytesIO()
    img.save(b, "PNG")
    return b.getvalue()


def solid(rgba=(255, 255, 255, 255), size=(8, 8)):
    return png_bytes(Image.new("RGBA", size, rgba))


def coin(color):
    img = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse((3, 3, 29, 29), fill=color, outline=(40, 30, 10, 255), width=2)
    return png_bytes(img)


def checkbox(checked):
    img = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if checked:
        d.line((7, 16, 14, 24, 26, 7), fill=(255, 210, 0, 255), width=4)
    else:
        d.rounded_rectangle((5, 5, 27, 27), 4, fill=(20, 20, 20, 230), outline=(150, 130, 90, 255), width=2)
    return png_bytes(img)


def roles():
    """Stand-in for the game's role icons sheet (64x64; tank, healer, damage where the game has them)."""
    k = 4
    img = Image.new("RGBA", (64 * k, 64 * k), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for (x0, y0), col, mark in (((0, 22), (60, 120, 220, 255), "T"), ((20, 1), (50, 170, 70, 255), "H"), ((20, 22), (200, 60, 50, 255), "D")):
        box = (x0 * k + 4, y0 * k + 4, (x0 + 19) * k - 4, (y0 + 19) * k - 4)
        d.ellipse(box, fill=col, outline=(20, 20, 20, 255), width=4)
        cx, cy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
        if mark == "H":
            d.rectangle((cx - 6, cy - 22, cx + 6, cy + 22), fill="white"); d.rectangle((cx - 22, cy - 6, cx + 22, cy + 6), fill="white")
        elif mark == "T":
            d.polygon([(cx - 18, cy - 20), (cx + 18, cy - 20), (cx + 18, cy), (cx, cy + 22), (cx - 18, cy)], fill="white")
        else:
            d.polygon([(cx - 4, cy - 24), (cx + 4, cy - 24), (cx + 4, cy + 10), (cx - 4, cy + 10)], fill="white")
            d.rectangle((cx - 14, cy + 8, cx + 14, cy + 13), fill="white")
    return png_bytes(img)


BLIZZ = {
    r"interface\lfgframe\ui-lfg-icon-portraitroles": roles,
    r"interface\buttons\white8x8": lambda: solid(),
    r"interface\chatframe\chatframebackground": lambda: solid(),
    r"interface\tooltips\ui-tooltip-background": lambda: solid(),
    r"interface\buttons\ui-checkbox-up": lambda: checkbox(False),
    r"interface\buttons\ui-checkbox-check": lambda: checkbox(True),
    r"interface\moneyframe\ui-goldicon": lambda: coin((240, 190, 40, 255)),
    r"interface\moneyframe\ui-silvericon": lambda: coin((200, 200, 210, 255)),
    r"interface\moneyframe\ui-coppericon": lambda: coin((200, 110, 50, 255)),
    r"interface\targetingframe\ui-statusbar": lambda: solid(),
}


def addon_file(path):
    p = path.replace("/", "\\")
    m = re.match(r"(?i)interface\\addons\\([^\\]+)\\(.+)$", p)
    if not m:
        return None
    base = os.path.join(ADDONS, m.group(1), *m.group(2).split("\\"))
    root, ext = os.path.splitext(base)
    cands = [base] if ext.lower() in (".tga", ".blp", ".png", ".jpg") else []
    cands += [root + e for e in (".tga", ".blp", ".png", ".jpg")] + [base + e for e in (".tga", ".blp", ".png")]
    for c in cands:
        if os.path.exists(c):
            return c
    return None


def icon_name(path):
    m = re.match(r"(?i)interface\\icons\\(.+?)(\.blp)?$", path.replace("/", "\\"))
    if m:
        return m.group(1).lower()
    if re.fullmatch(r"\d+", path):
        return "inv_misc_questionmark"
    return None


def fetch_icon(name):
    os.makedirs(os.path.join(CACHE, "icons"), exist_ok=True)
    f = os.path.join(CACHE, "icons", re.sub(r"[^a-z0-9_\-]", "_", name) + ".jpg")
    if not os.path.exists(f):
        url = "https://wow.zamimg.com/images/wow/icons/large/" + urllib.parse.quote(name) + ".jpg"
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "essential-preview"}), timeout=6) as r:
                data = r.read()
        except Exception:
            data = b""
        open(f, "wb").write(data)
    data = open(f, "rb").read()
    if not data:
        return None
    return png_bytes(Image.open(io.BytesIO(data)).convert("RGBA"))


# the game's own pictures the Classic look draws with (file ids of the WoW Forever client), fetched once like the icons
GAME_ART = {
    r"interface\dialogframe\ui-dialogbox-background": 131071, r"interface\dialogframe\ui-dialogbox-border": 131072,
    r"interface\tooltips\ui-tooltip-border": 137057, r"interface\framegeneral\ui-background-rock": 374155,
    r"interface\framegeneral\ui-background-marble": 374154, r"interface\buttons\ui-panel-button-up": 130828,
    r"interface\buttons\ui-panel-button-disabled": 130824, r"interface\buttons\ui-panel-button-highlight": 130826,
    r"interface\buttons\ui-scrollbar-knob": 130849, r"interface\questframe\ui-questtitlehighlight": 136810,
    r"interface\minimap\minimap-trackingborder": 136430, r"interface\buttons\ui-checkbox-up": 130755,
    r"interface\buttons\ui-checkbox-check": 130751, r"interface\buttons\ui-sliderbar-button-horizontal": 130860,
}


def fetch_art(fdid):
    os.makedirs(os.path.join(CACHE, "art"), exist_ok=True)
    f = os.path.join(CACHE, "art", "%d.blp" % fdid)
    if not os.path.exists(f):
        try:
            url = "https://wago.tools/api/casc/%d" % fdid
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "essential-preview"}), timeout=8) as r:
                data = r.read()
        except Exception:
            data = b""
        if not data.startswith(b"BLP"):
            return None  # (no network: the hand-drawn stand-in or a faint box; asked again next time)
        open(f, "wb").write(data)
    return png_bytes(Image.open(f).convert("RGBA"))


def texture(path):
    if path in _png:
        return _png[path]
    data = None
    if Image is not None:
        low = path.replace("/", "\\").lower()
        low = re.sub(r"\.(blp|tga)$", "", low)
        try:
            if low in GAME_ART:
                data = fetch_art(GAME_ART[low])
            if data:
                pass
            elif low in BLIZZ:
                data = BLIZZ[low]()
            else:
                f = addon_file(path)
                if f:
                    data = png_bytes(Image.open(f).convert("RGBA"))
                else:
                    n = icon_name(path)
                    if n:
                        data = fetch_icon(n)
        except Exception as e:  # a picture Pillow can not read
            print("texture", path, e, flush=True)
            data = None
    _png[path] = data
    return data


# --------------------------------------------------------------------------------------------------
# the web page and its calls
# --------------------------------------------------------------------------------------------------
APP = None


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def send(self, code, body, ctype="application/json", cache=False):
        if isinstance(body, str):
            body = body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "max-age=3600" if cache else "no-store")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        q = urllib.parse.parse_qs(u.query)
        if u.path == "/":
            return self.send(200, open(os.path.join(HERE, "index.html"), encoding="utf-8").read(), "text/html; charset=utf-8")
        if u.path.startswith("/font/"):
            f = os.path.join(WINFONTS, FONT_FILES.get(u.path[6:], "pala.ttf"))
            return self.send(200, open(f, "rb").read(), "font/ttf", cache=True)
        if u.path == "/tex":
            data = texture(q.get("p", [""])[0])
            if not data:
                return self.send(404, b"", "image/png")
            return self.send(200, data, "image/png", cache=True)
        if u.path == "/state":
            with APP.lock:
                return self.send(200, APP.game.state(True))
        return self.send(404, b"{}")

    def do_POST(self):
        n = int(self.headers.get("Content-Length") or 0)
        body = json.loads(self.rfile.read(n) or b"{}")
        u = urllib.parse.urlparse(self.path)
        with APP.lock:
            g = APP.game
            pv = g.pv
            if u.path == "/input":
                ev = body.get("ev")
                x, y = body.get("x", 0), body.get("y", 0)
                pv.mx, pv.my = x, y
                mods = body.get("mods") or {}
                pv.mods = g.lua.table_from(mods)
                if ev == "move":
                    pv.MouseMove(x, y)
                elif ev == "down":
                    pv.MouseDown(x, y, body.get("button", "LeftButton"))
                elif ev == "up":
                    pv.MouseUp(x, y, body.get("button", "LeftButton"))
                elif ev == "wheel":
                    pv.Wheel(x, y, body.get("delta", 0))
                elif ev == "key":
                    pv.Key(body.get("key"), body.get("text"))
                elif ev == "slash":
                    g.lua.globals().PV.Slash(body.get("text", ""))
                pv.SizeEvents()
                gen = pv.gen
                return self.send(200, g.state(gen != body.get("gen")))
            if u.path == "/tick":
                before = pv.gen
                pv.Tick(min(0.5, float(body.get("dt", 0.1))))
                pv.SizeEvents()
                changed = pv.gen != body.get("gen")
                stamp = code_stamp() if APP.args.watch else APP.stamp
                if stamp > APP.stamp:
                    print("code changed: reloading", flush=True)
                    APP.reload()
                    return self.send(200, APP.game.state(True))
                return self.send(200, g.state(changed))
            if u.path == "/reload":
                APP.reload()
                return self.send(200, APP.game.state(True))
            if u.path == "/fresh":
                APP.build()
                return self.send(200, APP.game.state(True))
        return self.send(404, b"{}")


def main():
    global APP
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8765)
    ap.add_argument("--wtf", default=DEFAULT_WTF, help="the WTF/Account folder (your SavedVariables)")
    ap.add_argument("--no-saved", action="store_true", help="start like a new install, without your saved data")
    ap.add_argument("--char", help="the character to be (its name); default: the one played last")
    ap.add_argument("--no-watch", dest="watch", action="store_false", help="do not reload when the code changes")
    args = ap.parse_args()
    APP = App(args)
    srv = HTTPServer(("127.0.0.1", args.port), Handler)
    print(f"Essential preview: http://127.0.0.1:{args.port}", flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
