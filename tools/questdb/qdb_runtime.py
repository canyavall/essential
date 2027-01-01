"""Run QuestieDB's own Lua (baked mode) offline under Lua 5.1 so its Forever corrections apply.

Mocks only what QuestieDB needs: C_AddOns.GetAddOnMetadata (read from its TOC) and
C_EncodingUtil (base64, zlib/deflate, CBOR).
"""
import base64
import os
import re
import zlib

import cbor2
from lupa import lua51


def _inflate(data):
    for wbits in (15, -15, 31):
        try:
            return zlib.decompress(data, wbits)
        except zlib.error:
            pass
    raise ValueError("QuestieDB: cannot inflate payload")


class QuestieRuntime:
    def __init__(self, qdb_dir):
        self.dir = qdb_dir
        toc = next(f for f in os.listdir(qdb_dir) if f.endswith("_Forever.toc"))
        self.meta, self.files = {}, []
        with open(os.path.join(qdb_dir, toc), encoding="utf-8") as fh:
            for line in fh:
                line = line.rstrip("\r\n")
                m = re.match(r"^## ([^:]+): ?(.*)$", line)
                if m:
                    self.meta[m.group(1).lower()] = m.group(2)
                elif line and not line.startswith("#"):
                    self.files.append(line.replace("\\", "/"))
        self.lua = lua51.LuaRuntime(unpack_returned_tuples=True)
        self._install_mocks()
        self.ns = self.lua.table()
        for rel in self.files:
            self._run(rel)

    def _to_lua(self, v):
        if isinstance(v, dict):
            t = self.lua.table()
            for k, x in v.items():
                t[k] = self._to_lua(x)
            return t
        if isinstance(v, (list, tuple)):
            t = self.lua.table()
            for i, x in enumerate(v, 1):
                t[i] = self._to_lua(x)
            return t
        if isinstance(v, (bytes, bytearray)):
            return v.decode("latin-1")
        if isinstance(v, cbor2.CBORTag):
            return self._to_lua(v.value)
        return v

    def _install_mocks(self):
        g = self.lua.globals()
        meta = self.meta

        def get_meta(_addon, key):
            return meta.get(str(key).lower())

        def b64(s):
            return base64.b64decode(s).decode("latin-1")

        def decompress(s, _method=None):
            return _inflate(s.encode("latin-1")).decode("latin-1")

        def cbor(s):
            return self._to_lua(cbor2.loads(s.encode("latin-1")))

        self.lua.execute("C_AddOns = {}; C_EncodingUtil = {}")
        g.C_AddOns.GetAddOnMetadata = get_meta
        g.GetAddOnMetadata = get_meta
        g.C_EncodingUtil.DecodeBase64 = b64
        g.C_EncodingUtil.DecompressString = decompress
        g.C_EncodingUtil.DeserializeCBOR = cbor
        self.lua.execute("""
          GetLocale = function() return "enUS" end
          GetBuildInfo = function() return "1.60.1", "71427", "Dec 1 2026", 16001 end
          WOW_PROJECT_ID = 1; WOW_PROJECT_CLASSIC = 2; WOW_PROJECT_MAINLINE = 1
          C_Timer = { After = function() end, NewTicker = function() return {Cancel=function() end} end }
          CreateFrame = function()
            local f = {}
            return setmetatable(f, { __index = function() return function() end end })
          end
          UnitFactionGroup = function() return "Alliance" end
          UnitClass = function() return "Warrior", "WARRIOR", 1 end
          UnitRace = function() return "Human", "Human", 1 end
          UnitClassBase = function() return "WARRIOR", 1 end
          UnitLevel = function() return 60 end
          UnitName = function() return "Offline" end
          GetRealmName = function() return "Offline" end
          IsInInstance = function() return false end
          C_Map = { GetBestMapForUnit = function() return nil end }
          GetTime = function() return 0 end
          time = os.time; date = os.date
          print = function() end
          geterrorhandler = function() return function(e) error(e, 0) end end
          strsplit = function(d, s) local t = {} for p in (s..d):gmatch("(.-)"..d:gsub("%p","%%%0")) do t[#t+1]=p end return unpack(t) end
          wipe = function(t) for k in pairs(t) do t[k]=nil end return t end
          tinsert = table.insert; tremove = table.remove
        """)

    def _run(self, rel):
        path = os.path.join(self.dir, rel)
        with open(path, encoding="utf-8") as fh:
            src = fh.read()
        if src.startswith("﻿"):
            src = src[1:]
        chunk = self.lua.globals().loadstring(src, "@" + rel)
        if chunk is None:
            raise SyntaxError(rel)
        chunk("QuestieDB", self.ns)

    def entity(self, name):
        return self.lua.globals()[name + "DB"]
