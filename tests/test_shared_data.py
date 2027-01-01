"""What other players can send: attunement states (Attune.lua) and shared profiles (UI/Profiles.lua)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402


class AttuneTest(unittest.TestCase):
    def test_only_guild_members_are_kept(self):
        env = Env()
        env.run(r"""
          OneForAllDB = {}
          wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
          GetGuildInfo = function() return "Night Watch" end
          GetRealmName = function() return "Larriane" end
          ROSTER = {}
          GetNumGuildMembers = function() return #ROSTER end
          GetGuildRosterInfo = function(i) return ROSTER[i], "", 1, 60, "", "", "", "", true, 0, "MAGE" end
        """)
        env.load("Attune.lua")
        r = env.run(r"""
          local A = FLT.Attune
          local db = function(n) local t = OneForAllDB.attuneGuild; t = t and t["Night Watch-Larriane"]; return t and t[n] ~= nil or false end
          local S = "S\t1\t1/1\ta,b||"
          A.OnMessage(S, "WHISPER", "Early"); local early = db("Early")    -- the roster is not there yet
          ROSTER = { "Ann-Larriane" }
          A.OnMessage(S, "WHISPER", "Stranger-Larriane")
          A.OnMessage(S, "WHISPER", "Ann-Larriane")
          A.OnMessage(S, "GUILD", "New-Larriane")                          -- just joined: not in the roster yet
          return early, db("Stranger"), db("Ann"), db("New")
        """)
        self.assertEqual(r, (True, False, True, True))


class ProfileTest(unittest.TestCase):
    def receive(self, qol):
        """The Quality of Life part of a profile sent by another player, as it is saved."""
        env = Env()
        env.run(r"""
          OneForAllDB, OneForAllCharDB = { profileReceive = true }, {}
          FLT.SafeCall = function(_, fn, ...) return fn(...) end
          FLT.Msg = function() end
          FLT.QoL = { DEFAULTS = { mapFog = true, buffScale = 100 } }
          FLT.UI = { Confirm = function(_, yes) yes() end }
        """)
        env.load("UI/Profiles.lua")
        env.g.PROFILE = "OFAP1:{sn;sGift;sp;{sqol;{%s}}}" % qol
        return env.run("""
          local on
          for _, f in ipairs(CREATED) do on = f._scripts and f._scripts.OnEvent and f or on end
          local function got(m) on._scripts.OnEvent(on, "CHAT_MSG_ADDON", "OFAProfile", m, "WHISPER", "Ann") end
          got("Q:1"); got("1:1:1:" .. PROFILE)
          return OneForAllDB.profiles.Gift.qol
        """)

    def test_wrong_types_are_left_out(self):
        q = self.receive("smapFog;fsbuffScale;sbig;squickLoot;{}sbuffIDs;tsmmOrder;n1;schatFont;{}")
        self.assertEqual(dict(q), {"mapFog": False})

    def test_every_kind_of_setting_comes_through(self):
        q = self.receive("squickLoot;tsbuffIDs;{sFort;n1;}smmOrder;{n1;sA;}schatFont;n14;sthanksText;s~2Fbow;sinfoBarEdge;sBOTTOM;")
        self.assertEqual(sorted(q), ["buffIDs", "chatFont", "infoBarEdge", "mmOrder", "quickLoot", "thanksText"])
        self.assertEqual((q["quickLoot"], q["buffIDs"]["Fort"], q["chatFont"], q["thanksText"]), (True, 1, 14, "/bow"))


if __name__ == "__main__":
    unittest.main()
