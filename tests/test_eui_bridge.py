"""Essential <-> EllesmereUI bridge: Ellesmere's duplicates of Essential features are switched off, nothing else."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402
from test_ess_ui import STUBS  # noqa: E402


class EUIBridgeTest(unittest.TestCase):
    def test_dedupe(self):
        env = Env()
        env.run(STUBS)
        env.load("Ess/QuestCore.lua")
        env.load("Ess/EUI.lua")
        r = env.run("""
          local db = { lootFeed = { enabled = true, pos = {} }, zoneLevels = { enabled = false }, quickLoot = true,
            autoGossip = true, macroManager = { enabled = true } }
          local changed = FLT.Ess.EUI.Dedupe(db)
          local again = FLT.Ess.EUI.Dedupe(db)
          return table.concat(changed, ","), #again, db.lootFeed.enabled, db.quickLoot, db.autoGossip, db.macroManager.enabled,
            #FLT.Ess.EUI.Dedupe(nil)
        """)
        self.assertEqual(r, ("lootFeed,quickLoot", 0, False, False, True, True, 0))

    def test_hide_ids(self):
        env = Env()
        env.run(STUBS)
        env.load("Ess/QuestCore.lua")
        env.load("Ess/EUI.lua")
        r = env.run("""
          local db, own = {}, { showItemID = true }
          FLT.Ess.EUI.HideIDs(db); FLT.Ess.EUI.HideIDs(own); FLT.Ess.EUI.HideIDs(nil)
          return db.showItemID, db.showIconID, db.showSpellID, own.showItemID
        """)
        self.assertEqual(r, (False, False, False, True))  # (turned on by the player: stays)

    def test_yield_once(self):
        env = Env()
        env.run(STUBS)
        env.load("Ess/QuestCore.lua")
        env.load("Ess/EUI.lua")
        r = env.run("""
          C_AddOns = { IsAddOnLoaded = function(n) return n ~= "EllesmereUIChat" end }
          OneForAllDB = { qol = { autoRepair = true, sellJunk = true, autoTurnIn = true, autoAccept = true, lmFlight = true,
            copyChat = true, mmCollect = true, durability = true, gossipVendor = true } }
          local q = OneForAllDB.qol
          FLT.QoL = { Get = function(k) return q[k] end, Set = function(k, v) q[k] = v end }
          local mm = {}
          local db = { autoSellJunk = false, autoGossip = true, mapTravel = { enabled = true }, activeProfile = "P", profiles = { P = { addons = {
            EllesmereUIQuestTracker = { questTracker = { autoTurnIn = true } }, EllesmereUIMinimap = { minimap = mm } } } } }
          local off = table.concat(FLT.Ess.EUI.Yield(db), ",")
          q.autoRepair = true                               -- turned on again by hand: stays
          return off, #FLT.Ess.EUI.Yield(db), q.autoRepair, q.sellJunk, q.autoAccept, q.copyChat, q.mmCollect, mm.hideExtraBtns.groupButton
        """)
        self.assertEqual(r, ("autoRepair,gossipVendor,durability,autoTurnIn,lmFlight", 0, True, True, True, True, True, True))

    def test_only_when_the_player_lets_it(self):
        """2026-12-31, user: "I use Ellesmere but other players not" - a new profile never touches EllesmereUI, an old one keeps it,
        the switch turns it on and off."""
        env = Env()
        env.run(STUBS)
        env.load("Ess/QuestCore.lua")
        env.load("Ess/EUI.lua")
        r = env.run("""
          local B, disabled = FLT.Ess.EUI, 0
          C_AddOns = { IsAddOnLoaded = function() return true end, GetAddOnEnableState = function() return 2 end,
            DisableAddOn = function() disabled = disabled + 1 end }
          FLT.QoL = { Get = function(k) return OneForAllDB.qol[k] end, Set = function(k, v) OneForAllDB.qol[k] = v end }
          local function run(qol)
            disabled = 0; OneForAllDB = { qol = qol }
            EllesmereUIDB = { lootFeed = { enabled = true }, quickLoot = true }
            B.Run()
            return tostring(EllesmereUIDB.lootFeed.enabled) .. " " .. tostring(EllesmereUIDB.showItemID) .. " " .. disabled
              .. " " .. tostring(OneForAllDB.qol.euiManage)
          end
          local out = {}
          out[1] = run({})                                          -- new profile: nothing
          out[2] = run({ euiMain = true })                          -- old profile: on, kept on
          out[3] = run({ euiMain = true, euiManage = false })       -- turned off
          C_AddOns.IsAddOnLoaded = function(n) return n ~= "EllesmereUI" end
          out[4] = run({ euiManage = true })                        -- no EllesmereUI: nothing
          return table.concat(out, " | ")
        """)
        self.assertEqual(r, "true nil 0 nil | false false 6 true | true nil 0 false | true nil 0 true")


if __name__ == "__main__":
    unittest.main()
