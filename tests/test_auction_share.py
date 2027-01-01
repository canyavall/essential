"""Auction prices shared with the guild (Essential_Auction/Ess/AuctionShare.lua): several clients, one guild channel."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_auction import make_env  # noqa: E402

SETUP = r"""
CLOCK, SENT, TIMERS, GUILD, RESULT = 100, {}, {}, true, 0
GetTime = function() return CLOCK end
C_ChatInfo = { SendAddonMessage = function(p, t, c) SENT[#SENT + 1] = { p, t, c }; return RESULT end, RegisterAddonMessagePrefix = function() end }
C_Timer = { After = function(s, f) TIMERS[#TIMERS + 1] = { CLOCK + s, f } end }
IsInGuild = function() return GUILD end
IsInInstance = function() return false end
InCombatLockdown = function() return FIGHT or false end
function PASS(secs)
  local stop = CLOCK + secs
  while true do
    local best
    for i, t in ipairs(TIMERS) do if t[1] <= stop and (not best or t[1] < TIMERS[best][1]) then best = i end end
    if not best then break end
    local t = table.remove(TIMERS, best)
    CLOCK = math.max(CLOCK, t[1]); t[2]()
  end
  CLOCK = stop
end
"""


def client():
    env = make_env()
    env.run(SETUP)
    env.load("Ess/AuctionShare.lua")
    env.run("TIMERS = {}")
    return env


def sent(env):
    n = env.run("return #SENT")
    n = n[0] if isinstance(n, tuple) else n
    out = [tuple(env.run("return SENT[%d][1], SENT[%d][2], SENT[%d][3]" % (i, i, i))) for i in range(1, n + 1)]
    env.run("SENT = {}")
    return out


def give(env, messages, who="Ann"):
    for p, t, c in messages:
        env.run('FLT.Ess.AuctionShare.OnMessage("%s", "%s", "%s", "%s")' % (p, t.replace("\t", "\\t"), c, who))


class AuctionShareTest(unittest.TestCase):
    def test_scan_goes_to_the_guild_and_only_newer_prices_are_taken(self):
        ann, bob = client(), client()
        # Ann scanned 300 items an hour ago; Bob has one price of his own, newer than her scan, and one older
        ann.run("""
          local seen = {}
          for i = 1, 300 do seen[1000 + i] = { 100 * i, i } end
          FLT.Ess.Auction.Record(seen, NOW - 3600)
          FLT.Ess.Auction.DB().lastScan[FLT.Ess.Auction.RealmKey()] = NOW - 3600
        """)
        bob.run("""
          FLT.Ess.Auction.Record({ [1001] = { 5, 1 } }, NOW - 60)
          FLT.Ess.Auction.Record({ [1002] = { 7, 1 } }, NOW - 86400)
        """)
        bob.run("FLT.Ess.AuctionShare.Check(3600)")  # login: his newest is older than an hour -> asks
        q = sent(bob)
        self.assertEqual(len(q), 1)
        self.assertTrue(q[0][1].startswith("1\tQ\t"))
        give(ann, q, "Bob")
        ann.run("PASS(600)")
        msgs = sent(ann)
        self.assertTrue(msgs[0][1].startswith("1\tH\t"))
        self.assertTrue(all(len(m[1]) <= 255 and m[0] == "EssPrice" and m[2] == "GUILD" for m in msgs))
        give(bob, msgs)
        bob.run("PASS(10)")
        r = bob.run("""
          local A = FLT.Ess.Auction
          local n = 0
          for _ in A.Each() do n = n + 1 end
          return n, A.Price(1001), A.Price(1002), A.Price(1300), A.Get(1300).t == NOW - 3600,
                 FLT.Ess.AuctionShare.Newest() == NOW - 3600, select(2, FLT.Ess.AuctionShare.Newest()), MSGS[#MSGS]
        """)
        self.assertEqual(tuple(r)[:7], (300, 5, 200, 30000, True, True, "Ann"))
        self.assertIn("299 items updated", r[7])
        # Bob now has that scan: he does not answer a question from somebody as fresh, and asks no more for an hour
        bob.run("FLT.Ess.AuctionShare.Check(3600)")
        self.assertEqual(sent(bob), [])

    def test_own_scan_is_sent_and_junk_is_dropped(self):
        ann, bob = client(), client()
        ann.run("""
          FLT.Ess.Auction.Record({ [2589] = { 90, 20 } }, NOW)
          FLT.Ess.Auction.OnScan(NOW); PASS(30)
        """)
        msgs = sent(ann)
        self.assertEqual(len(msgs), 2)
        give(bob, msgs)
        self.assertEqual(bob.run("return FLT.Ess.Auction.Price(2589)"), 90)
        S = bob.flt.Ess.AuctionShare
        for junk in ["1\tD\tabc\tzzzzzzzzz\t1.1.1", "1\tD\tabc\t" + "x" * 300, "1\tD\tab c\t1\t1.1.1", "1\tD\tabc\t1\t1.-1.1", "2\tQ\tabc\t0"]:
            self.assertIsNone(S.Decode(junk))
        give(bob, [("EssPrice", msgs[1][1], "WHISPER")])  # only the guild channel counts
        bob.run("FLT.Ess.AuctionShare.Settings().on = false")
        self.assertIsNone(bob.run("FLT.Ess.AuctionShare.Send(NOW); return FLT.Ess.AuctionShare._stream()"))

    def test_sync_button_shows_the_scan(self):
        env = client()
        env.load("AHScan.lua")
        r = env.run("""
          AuctionHouseFrame = CreateFrame("Frame")
          C_AuctionHouse = { ReplicateItems = function() end, GetNumReplicateItems = function() return 0 end }
          local b = FLT.Ess.Auction.SyncButton()
          local idle = b:GetText()
          FLT.AHScan.Start()
          local busy = b:GetText()
          PASS(61)                                   -- no answer from the server: idle again
          return idle, busy, b:GetText()
        """)
        self.assertEqual(r[0], "Sync prices")
        self.assertTrue(r[1].startswith("Waiting for server"))
        self.assertEqual(r[2], "Sync prices")


if __name__ == "__main__":
    unittest.main()
