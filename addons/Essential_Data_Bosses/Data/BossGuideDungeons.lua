local _, FLT = ..., Essential

-- Boss guide, dungeons: short tactics per boss (the raids are in their own file). Written by hand, in our own words, 24 December 2026.
-- Forever sources, read 24 December 2026:
--   Method          https://www.method.gg/wow-forever/dungeons (new dungeons and the old ones up to Maraudon)
--   Warcraft Tavern https://www.warcrafttavern.com/forever/guides/type/dungeons/ (all dungeons)
--   wow.gg          https://wow.gg/guides/scholomance (also blackmaw-hold, the-shapers-terrace, the-drowned-city, blackrock-depths,
--                   lower-blackrock-spire, upper-blackrock-spire, stratholme-live, stratholme-undead)
--   Warcraft Wiki   https://warcraft.wiki.gg/wiki/King_Op , https://warcraft.wiki.gg/wiki/Kroog and https://warcraft.wiki.gg/wiki/%22Pyromancer%22_Braxton
-- Classic check (which spells a boss casts, what can be interrupted or dispelled): CMaNGOS classic database, https://github.com/cmangos/classic-db
-- FLT.BOSS_GUIDE_DUNGEONS[dungeon][boss] = { { role, text }, ... }; role: all, tank, healer, dps. Keys as in FLT.DUNGEON_REGISTRY.
FLT.BOSS_GUIDE_DUNGEONS = {
    ---------------------------------------------------------------- new in Forever, level 48-60
    ["Shaper's Terrace"] = {
        ["Titanosaur"] = {
            { "all", "Clear the road around him first: his roar fears the group and Mighty Blow knocks you into other packs." },
            { "healer", "Have Tremor Totem or Fear Ward ready for Terrifying Roar." },
        },
        ["Venomridge"] = {
            { "healer", "Remove the poison from Poison Bolt Volley at once; it hits the whole group." },
            { "all", "Shamans: keep Poison Cleansing Totem down for the whole fight." },
        },
        ["Thunderhoof"] = {
            { "all", "Spread out so Chain Lightning cannot jump between melee and ranged." },
            { "tank", "Move him out of the Lightning Cloud as soon as it appears above you." },
            { "healer", "Keep the tank above half health; Lightning Bolt and Shock can land back to back." },
            { "dps", "Interrupt his lightning casts when you can." },
        },
        ["Direhorn Matriarch"] = {
            { "all", "Stand at her sides and close to her: her tail hits behind, and she charges players who are far away." },
            { "tank", "Puncture stacks and hurts more each time, so save your cooldowns for the end." },
            { "dps", "Kill her fast, before the Puncture stacks get too high." },
        },
        ["Cinder"] = {
            { "dps", "Ranged: stay at maximum range, because he runs to the second on threat while the tank is disabled." },
            { "tank", "Conflagration takes you out of the fight; pick him up again the moment it ends." },
            { "all", "Clear the fire elementals around the panel before you use the 15 Red Power Crystals." },
        },
        ["Bolt"] = {
            { "all", "Ranged and healer spread out so Chain Lightning does not jump." },
            { "healer", "Dispel the Thunderclap slow from the tank and melee." },
        },
        ["Snowtalon"] = {
            { "all", "Ranged and healer stay out of melee: Frost Nova roots and his frost blast hits everyone near him." },
            { "dps", "Melee: step out when your health gets low and come back after a heal." },
            { "healer", "The tank comes first; you cannot heal every melee through the frost damage." },
        },
        ["Vitrix"] = {
            { "healer", "Keep the tank close to full health: Poison Shock takes a huge part of it at once." },
            { "tank", "Face him away from the group." },
        },
        ["Izha'Rel and Tor'Rel"] = {
            { "dps", "Kill Tor'Rel, the fire raptor, first and do not split damage; then Izha'Rel." },
            { "healer", "Dispel Fiery Talons before it stacks; ignore Chilled, it comes back with every hit." },
            { "all", "They always come together, so pull with full health and mana." },
        },
        ["Nanaya"] = {
            { "tank", "Face her away from the group: Sonic Screech hits everyone in front of her." },
            { "all", "Her crystal colour tells you what comes next: move out of green poison pools and the blue Blizzard." },
            { "all", "Yellow: spread out for Chain Lightning. Red: melee are hit by Blast Wave." },
            { "healer", "Powerful Slam stuns for 2 seconds; keep the tank high." },
        },
        ["King Op"] = {
            { "healer", "Keep the tank topped up; his only known ability is Shock, an instant nature hit." },
        },
    },
    ["Blackmaw Hold"] = {
        ["Impaan the Imprisoner"] = {
            { "dps", "Switch to the three imps every time he yells \"Imps!!\"; he takes almost no damage while they live." },
            { "all", "Interrupt his Shadowbolts on the tank." },
            { "all", "Clear the area first, because he may fear the group." },
        },
        ["Bonesnout the Unbroken"] = {
            { "all", "Kill the four Legashi Ritualists before the pull; each one gives him 25% damage reduction." },
            { "all", "Stay away from his patrol while you clear the ritualists." },
            { "healer", "Stand far out with the ranged: Trample and the Stomp stun only reach melee range." },
        },
        ["Moontouched Wanderer"] = {
            { "healer", "Dispel Moonfire and watch the tank while he is enraged." },
            { "dps", "Stun him during Enrage if you can." },
        },
        ["Gortek the Apprentice"] = {
            { "all", "Interrupt Lightning Bolt." },
            { "healer", "Keep your distance; Earth Shock interrupts casting." },
        },
        ["Tunnelweb Matriarch"] = {
            { "all", "She is stealthed, so look out for a sudden attack in rooms that seem empty." },
            { "healer", "Remove her 30 second poison and dispel Web if you can." },
        },
        ["Sabella No-Eyes"] = {
            { "all", "Just kill her: she has no abilities and misses most of her attacks." },
        },
        ["Mopes"] = {
            { "all", "Interrupt Shadow Bolt; the imp does nothing else." },
        },
        ["Withermaw"] = {
            { "all", "Fight in a cleared area: Intimidating Roar fears the whole group for 8 seconds." },
            { "healer", "Keep Fear Ward or Tremor Totem for yourself, so the tank is not left without heals." },
            { "tank", "Pick up the Flesh Maggots and use a cooldown for Maul." },
            { "dps", "Kill the maggots with area damage before too many are up." },
        },
        ["Elder Shaman Bloodmane"] = {
            { "all", "Kill the Blackmaw Devotees in the room before you pull him." },
            { "tank", "Pick up his two Feral Spirits at once; they hit hard." },
            { "dps", "Wait with area damage until the tank has the wolves, and interrupt Chain Lightning." },
            { "all", "Spread out to limit Chain Lightning." },
        },
        ["Blackmaw Behemoth"] = {
            { "dps", "Kill Clawbert first; he can heal the Behemoth back to full." },
            { "all", "Interrupt Bestial Roar, and later Thunder Roar, which stuns the group for 3 seconds." },
            { "all", "Leave melee range during Whirlwind; it gets stronger after he has eaten Clawbert." },
        },
        ["Unbound Spirit"] = {
            { "all", "Talk to Elder Bramblesnap to start; only the totem he is channeling on can be damaged." },
            { "dps", "Stay on that totem and help with the spirit beasts only if the tank is in trouble." },
            { "tank", "Pick up the beasts that spawn; they go for Bramblesnap first." },
            { "healer", "Phase 1 is the hard part: Fire Nova keeps hitting everyone until all three totems are down." },
            { "all", "Interrupt Fireball once the totems are dead and the boss can be attacked." },
        },
        ["Varrox Bleakhoof"] = {
            { "all", "When a player is dragged to the boss by Crimson Wrest, everyone else moves away from them." },
            { "all", "If it was you: run out at once, because you explode about 1.5 seconds after the pull ends." },
            { "tank", "Hold him near the edge of the room and move him away from the pools the explosions leave." },
            { "dps", "Interrupt Shadow Bolt Volley and Fear." },
            { "healer", "Keep the group topped up for Shadow Bolt Volley." },
        },
    },
    ["Alcaz Prison"] = {
        ["Overseer Wrex"] = {
            { "all", "Clear all side rooms and the central area first: he brings every enemy left alive with him." },
            { "all", "Pull that trash back into the entry corridor while he is in another room, and stop runners." },
            { "healer", "Mortal Strike hits hard and cuts the healing on the tank; keep the tank high." },
        },
        ["The Questioner"] = {
            { "all", "For the quest The Man in the Iron Chains, leave him alive until you have the quest from after Blazeroar." },
            { "all", "Pull the other enemies in his room first." },
            { "dps", "Interrupt or dispel Drain Life." },
            { "healer", "Heal the tank through Rend." },
        },
        ["Tidemistress Ca'zass"] = {
            { "all", "Interrupt Frostbolt Volley, and take turns so none gets through." },
            { "dps", "Kill the two Strashaz Enchantresses first; they cast it too and use Polymorph." },
            { "all", "Stay out of melee if you can: Frost Nova roots you inside her Blizzard." },
            { "healer", "Dispel or heal players who are rooted in the Blizzard first." },
        },
        ["Katerina the Cleaner"] = {
            { "dps", "Control or kill the two Alcaz Chaplains first and interrupt their heals." },
            { "healer", "Heal the target of Grievous Garrote above 90%, that ends the bleed." },
            { "healer", "Cleanse Deadly Poison from the tank." },
        },
        ["Blazeroar"] = {
            { "dps", "Save cooldowns for the dragon form that starts at 30%; it burns the whole group until she is dead." },
            { "tank", "Turn the dragon away from the group: Flame Breath hits everyone in front." },
            { "tank", "In human form, pull her out of her Flamestrike by going behind a pillar." },
            { "healer", "Use Tremor Totem or Fear Ward for the dragon's fear, and expect big hits on the tank from Thrash." },
        },
    },
    ---------------------------------------------------------------- old dungeons, level 50-60
    ["Scholomance"] = {
        ["Kirtonos the Herald"] = {
            { "tank", "Keep your back to a wall and take him back quickly after each change of form." },
            { "dps", "Stay out of his front in gargoyle form: Wing Flap knocks back and Swoop stuns." },
            { "all", "Interrupt Dominate Mind and remove Curse of Tongues in his human form." },
        },
        ["Jandice Barov"] = {
            { "all", "Mark her with a raid icon, so you find the real one among her illusions." },
            { "dps", "Stop attacking when the illusions appear until you see which one is real." },
            { "healer", "Remove Curse of Blood and the disease Dark Plague." },
        },
        ["Rattlegore"] = {
            { "tank", "Pull him out of his room and tank with your back to a wall because of Knock Away." },
            { "dps", "Kill his add first and watch your threat; he hits very hard." },
            { "healer", "Stand far away to avoid War Stomp." },
            { "all", "Loot the Viewing Room Key." },
        },
        ["Marduk Blackpool"] = {
            { "dps", "Melee: stop attacking while Shadow Shield is up, it hurts attackers." },
            { "tank", "Turn him away from the group because of Cleave." },
            { "all", "Ranged and healer stay out of his Defiling Aura." },
        },
        ["Vectus"] = {
            { "all", "Spread out, interrupt Flamestrike and move out of the fire." },
            { "healer", "Stay out of range of Blast Wave with the ranged." },
        },
        ["Ras Frostwhisper"] = {
            { "all", "Clear the whole room first, because Fear can run you into other packs." },
            { "dps", "Set an interrupt order for Frostbolt Volley, Freeze and Fear." },
            { "healer", "Stay at maximum range out of Chill Nova and dispel Fear." },
        },
        ["Instructor Malicia"] = {
            { "all", "Interrupt her heals first, then Corruption." },
            { "healer", "Remove the curse Call of the Grave before it runs out." },
        },
        ["Doctor Theolen Krastinov"] = {
            { "tank", "Save your cooldowns for below 50%, when he enrages and attacks much faster." },
            { "dps", "Do not pull threat; he can kill cloth and leather in a hit or two." },
            { "healer", "Keep your distance and heal the tank through Rend." },
        },
        ["Lorekeeper Polkelt"] = {
            { "all", "Expect zombies from the room to join, and step away from them as they die: they explode." },
            { "healer", "Cure his diseases Volatile Infection and Noxious Catalyst." },
            { "dps", "He has little health, so he dies fast once the adds are under control." },
        },
        ["The Ravenian"] = {
            { "all", "Clear the room first, so Knock Away does not throw you into other packs." },
            { "tank", "Back to a wall and his face away from the group; he cleaves." },
        },
        ["Lord Alexei Barov"] = {
            { "all", "Control the two skeletons, for example with Shackle Undead, before you start on him." },
            { "dps", "Kill him before the adds: his Unholy Aura hurts everyone close to him the whole time." },
            { "healer", "Get Veil of Shadow, a curse, off the tank at once; it cuts healing." },
        },
        ["Lady Illucia Barov"] = {
            { "all", "Control a player under Dominate Mind, do not kill them." },
            { "dps", "Interrupt Dominate Mind, Fear and Silence." },
            { "healer", "Remove Curse of Agony." },
        },
        ["Darkmaster Gandling"] = {
            { "all", "If he teleports you into a side room, kill the enemies there fast and come back." },
            { "all", "Pull with full mana: he appears soon after the sixth boss of the side rooms dies." },
            { "dps", "Interrupt Arcane Missiles, and slow down while the tank is away." },
            { "healer", "Remove Curse of the Darkmaster." },
        },
        ["Death Knight Darkreaver"] = {
            { "all", "This is the paladin mount event: the paladin's judgements weaken and stun the waves of spirits." },
            { "dps", "Use Wisdom on Banal, Justice on Malicious, Righteousness on Corrupted and Light on Shadowed Spirits." },
            { "all", "Interrupt Dominate Mind and Shadow Bolt on Darkreaver himself." },
        },
        ["Kormok"] = {
            { "dps", "Kill the bone minions and mages with area damage each time he summons them." },
            { "dps", "Melee: hold back while Bone Shield is up; it hurts attackers." },
            { "tank", "Stay in the middle of the room, so you can pick up the skeletons." },
        },
    },
    ["Stratholme: Living"] = {
        ["Skul"] = {
            { "all", "Interrupt Frostbolt and Arcane Bolt, and pull him away from patrols." },
        },
        ["Hearthsinger Forresten"] = {
            { "all", "Spread out to limit Multi-Shot." },
            { "healer", "Dispel Enchanting Lullaby; it puts players to sleep." },
            { "tank", "Get him back at once when you wake up." },
        },
        ["Ezra Grimm"] = {
            { "all", "Clear around the tobacco crate before you open it; he comes with more enemies." },
            { "tank", "Turn him away from the group because of Flame Breath." },
        },
        ["The Unforgiven"] = {
            { "dps", "Kill the weak adds first, then the boss." },
            { "healer", "Dispel Frost Nova." },
        },
        ["Timmy the Cruel"] = {
            { "healer", "Watch the tank when he enrages at low health." },
        },
        ["Malor the Zealous"] = {
            { "all", "Interrupt Holy Light; he can also heal himself fully once with Lay on Hands." },
            { "healer", "Stay out of melee range, Ground Smash stuns for 3 seconds." },
        },
        ["Postmaster Malown"] = {
            { "dps", "Kill the Undead Postmen first; only Shackle Undead and Turn Undead work on them." },
            { "all", "Clear around the third mailbox before you open it, because he uses Fear." },
            { "healer", "Remove his curses and dispel Fear, the tank first." },
        },
        ["Crimson Hammersmith"] = {
            { "all", "Do not click the plans on the floor in the middle of a pull; that is what summons him." },
            { "tank", "Use a cooldown for Bone Smelt: big fire damage and half your armor gone for 20 seconds." },
        },
        ["Cannon Master Willey"] = {
            { "dps", "Shoot the riflemen with the cannons, using the cannonballs in the room, or kill them yourself." },
            { "tank", "Hold him in place with your back to a wall; he uses Knock Away." },
            { "healer", "Stand well away from him, so the riflemen do not run straight to you." },
        },
        ["Archivist Galford"] = {
            { "all", "Spread out, because his fire hits several players." },
            { "healer", "Dispel Burning Winds." },
            { "dps", "Interrupt Pyroblast." },
        },
        ["Balnazzar"] = {
            { "all", "Clear the room before the fight, because his Psychic Scream fears everyone near him." },
            { "healer", "Stay at maximum range out of the scream, and dispel Deep Sleep if you can." },
            { "tank", "Hold him in the middle, so the group has room to spread out." },
            { "dps", "Save cooldowns for the demon; the first form, Dathrohan, is easy." },
        },
        ["Jarien and Sothos"] = {
            { "tank", "Hold both and turn them away from the group; they use Cleave." },
            { "healer", "Mortal Strike cuts the healing on the tank, so heal early." },
        },
    },
    ["Stratholme: Undead"] = {
        ["Stonespine"] = {
            { "healer", "Heal the tank through the bleed Vicious Rend." },
        },
        ["Nerub'enkan"] = {
            { "dps", "Kill his scarabs with area damage while you stay on the boss." },
            { "tank", "Pull him where he stands and keep in sight of your healer on the ramp." },
            { "all", "Kill the acolytes inside the ziggurat afterwards; the gate stays shut without that." },
        },
        ["Baroness Anastari"] = {
            { "dps", "Bring a possessed player down to 50% health to free them, then stop at once." },
            { "healer", "Heal the freed player straight away, and expect to be silenced." },
            { "all", "Remove Banshee Curse; kill the acolytes inside the ziggurat afterwards." },
        },
        ["Black Guard Swordsmith"] = {
            { "all", "Do not click the plans on the floor in the middle of a pull; that is what summons him." },
        },
        ["Maleki the Pallid"] = {
            { "all", "Interrupt Drain Life and Frostbolt." },
            { "tank", "Ice Tomb takes you out for a few seconds; taunt him back the moment you are free." },
            { "healer", "While the tank is frozen, heal the player he turns to." },
            { "all", "Kill the acolytes inside the ziggurat afterwards." },
        },
        ["Magistrate Barthilas"] = {
            { "tank", "Back to a wall, because Mighty Blow knocks you away." },
            { "all", "Do not chase him through packs when he runs; loot the Key to the City." },
        },
        ["Ramstein the Gorger"] = {
            { "tank", "Keep a taunt ready: Knockout takes you out and he turns to the next on threat." },
            { "dps", "Watch your threat; the second place should be a plate wearer or someone who can kite." },
            { "all", "Do not relax when he dies, waves of undead follow." },
        },
        ["Baron Rivendare"] = {
            { "all", "Run in together; the door closes when the fight starts." },
            { "tank", "Take him to the far right with your back to a wall and do not turn him; he cleaves." },
            { "healer", "Stand on the left side with the ranged, outside Unholy Aura." },
            { "dps", "Kill the skeletons as soon as he raises them." },
            { "healer", "Mortal Strike cuts the healing on the tank, so heal early." },
        },
    },
    ["Upper Blackrock Spire"] = {
        ["Pyroguard Emberseer"] = {
            { "all", "Several players click the altar to start; then kill all Blackhand Incarcerators with area damage." },
            { "all", "Ranged and healers stay away from him, he keeps casting Fire Nova." },
            { "tank", "Pick him up as soon as he is free, and hold him away from the ranged." },
        },
        ["Solakar Flamewreath"] = {
            { "dps", "In the waves, first kill the dragonkin that open eggs." },
            { "tank", "Pull him to a wall and keep the adds off the healers." },
            { "healer", "Stay out of War Stomp range." },
        },
        ["Jed Runewatcher"] = {
            { "tank", "Pull him away from other orcs and tank him against a wall." },
            { "all", "Stay fairly close to him: he uses Shield Charge." },
        },
        ["Goraluk Anvilcrack"] = {
            { "tank", "The second tank taunts while the first is stunned by Backhand." },
            { "healer", "Give the stunned tank extra heals." },
        },
        ["Gyth"] = {
            { "tank", "Turn him away from the group: both of his breaths hit everyone in front." },
            { "dps", "Stand behind him and kill him before you switch to Rend." },
        },
        ["Warchief Rend Blackhand"] = {
            { "tank", "The second tank takes Rend when he dismounts; the first stays on Gyth." },
            { "dps", "Finish Gyth, then switch to Rend; melee get out when he uses Whirlwind." },
            { "healer", "Give each tank a healer and stay at maximum range." },
            { "all", "Wear the Seal of Ascension if you have it and use it to call a dragon that helps the raid." },
        },
        ["The Beast"] = {
            { "tank", "Back to a wall, and keep a high threat lead, so he comes back to you after a charge." },
            { "all", "Ranged and healers stand at maximum range, outside the fear and Flamebreak." },
            { "healer", "Heal the player he charges." },
            { "all", "Clear every pack nearby, or feared players will pull them." },
        },
        ["Lord Valthalak"] = {
            { "dps", "Switch to the Spectral Assassins at once, every time they appear." },
            { "all", "Save all cooldowns for the last 20%, when he hits much harder." },
            { "healer", "Below 40% there are no more adds, but Shadow Bolt Volley hits everyone." },
        },
        ["General Drakkisath"] = {
            { "all", "Let a hunter or mage kite him away on a cleared path while the raid kills his two guards." },
            { "tank", "Turn him away from the raid, he cleaves; the second tank taunts when Conflagration hits the first." },
            { "healer", "Do not heal the kiter, or he runs back to you." },
            { "dps", "Stay behind him, ranged at maximum range." },
        },
    },
    ["Lower Blackrock Spire"] = {
        ["Spirestone Butcher"] = {
            { "dps", "Control the other ogres in his pack and kill him first." },
        },
        ["Spirestone Battle Lord"] = {
            { "dps", "Control one of his casters and kill the other quickly, then him." },
        },
        ["Spirestone Lord Magus"] = {
            { "all", "Interrupt Polymorph and Arcane Bolt, and dispel players who are sheeped." },
        },
        ["Highlord Omokk"] = {
            { "all", "Control one or both of his ogres before the pull." },
            { "tank", "Back to a wall because of Knock Away, with his face away from the group." },
            { "healer", "Watch the tank when he enrages." },
            { "all", "Loot his head if you want to summon Urok Doomhowl." },
        },
        ["Shadow Hunter Vosh'gajin"] = {
            { "all", "Control or kill the two Smolderthorn Shadow Priests first." },
            { "tank", "Pull her away from the group, so Hex does not hit several players." },
            { "healer", "Dispel Hex and remove Curse of Blood, the tank first." },
        },
        ["War Master Voone"] = {
            { "tank", "Turn him away from the group and use cooldowns; he hits very hard and cleaves." },
            { "dps", "Stay behind him and do not pull threat." },
        },
        ["Mor Grayhoof"] = {
            { "dps", "Interrupt Healing Touch and purge Rejuvenation." },
            { "all", "Stay out of Hurricane, and stop casting at him in faerie dragon form: he reflects spells." },
            { "tank", "Take him back after every change of form." },
        },
        ["Mother Smolderweb"] = {
            { "tank", "Turn her away from the group: Crystallize stuns everyone in front." },
            { "healer", "Stay at maximum range and cleanse Mother's Milk, unless you need it for the quest." },
            { "dps", "Stand behind her, spread out." },
        },
        ["Crystal Fang"] = {
            { "all", "Clear the spiders around first; small spiders join the fight." },
        },
        ["Urok Doomhowl"] = {
            { "all", "Omokk's Head and a Roughshod Pike start waves of ogres; use the pike to kill one of them at once." },
            { "dps", "Control as many ogres as you can and finish them before you start on Urok." },
            { "all", "Clear extra space, because his Intimidating Roar fears the group." },
        },
        ["Bannok Grimaxe"] = {
            { "all", "Control the orcs around him and kill him first." },
            { "healer", "Mortal Strike cuts the healing on the tank." },
        },
        ["Burning Felguard"] = {
            { "tank", "Pick him up when he comes out of the warlocks' portal, and turn him away from casters." },
        },
        ["Quartermaster Zigris"] = {
            { "all", "Spread out because of Stun Bomb, and interrupt it when you can." },
            { "all", "Clear the room and wait for its patrol before you pull." },
        },
        ["Halycon"] = {
            { "dps", "Kill the worg pups first." },
            { "all", "Save some mana and stay together: Gizrul runs in soon after she dies." },
        },
        ["Gizrul the Slavener"] = {
            { "tank", "Pick him up as he runs in, and use a cooldown when he enrages." },
            { "healer", "Cure the disease Infected Bite." },
        },
        ["Ghok Bashguud"] = {
            { "dps", "Control his two adds and kill him first." },
        },
        ["Overlord Wyrmthalak"] = {
            { "tank", "Tank him against the wall behind his spot, turned away from the group; he cleaves." },
            { "all", "At 50% two adds join: control them, or the tank picks them up." },
            { "dps", "If he is low, kill him before the adds." },
        },
    },
    ["Dire Maul: East"] = {
        ["Pusillin"] = {
            { "dps", "Kill his four imps first; interrupt Fireball." },
            { "all", "Casters: watch out for his spirit buff, it can reflect your spells." },
            { "all", "Loot the Crescent Key; it opens the doors in Dire Maul." },
        },
        ["Zevrim Thornhoof"] = {
            { "healer", "Heal the player he teleports to the altar for Sacrifice with everything you have." },
            { "all", "Interrupt Sacrifice if you can; paladins and mages can use their immunity." },
            { "healer", "Dispel Intense Pain; ranged stay at maximum range from him." },
        },
        ["Hydrospawn"] = {
            { "all", "Clear the elementals around the pool before you pull." },
            { "dps", "Kill the Hydrolings with area damage as they appear; without it, burn the boss." },
            { "all", "Interrupt Massive Geyser." },
        },
        ["Lethtendris"] = {
            { "dps", "Kill her imp Pimgib first." },
            { "all", "Interrupt Void Bolt first, then Shadow Bolt Volley." },
            { "healer", "Remove her curses and dispel Immolate." },
        },
        ["Alzzin the Wildshaper"] = {
            { "all", "Kill all Warpwood Crushers on the ramp first, or they join the fight." },
            { "dps", "Stop for a moment at each change of form; it resets his threat." },
            { "all", "Near 35% many small adds come: kill them with area damage." },
            { "healer", "The tank takes the most damage in Dire Wolf form." },
        },
        ["Isalien"] = {
            { "all", "Interrupt Regrowth." },
            { "dps", "Kill her hippogryph first when it appears." },
        },
    },
    ["Dire Maul: North"] = {
        ["Guard Mol'dar"] = {
            { "all", "Tribute run: leave him alive. Open the inner door with a charge or lockpick, or pick his pocket for the key." },
            { "tank", "If you kill him: back to a wall because of Knock Away, and save a cooldown for Enrage." },
        },
        ["Stomper Kreeg"] = {
            { "all", "Tribute run: leave him alive and walk past while he sleeps." },
            { "all", "Ranged and healer stay at maximum range from his Whirlwind and War Stomp." },
        },
        ["Guard Fengus"] = {
            { "all", "Tribute run: leave him alive and take the key from his chest while he walks away." },
            { "tank", "If you kill him: back to a wall because of Knock Away, and save a cooldown for Enrage." },
        },
        ["Guard Slip'kik"] = {
            { "all", "Tribute run: repair the broken trap on his path with a Thorium Widget and Frost Oil to freeze him." },
            { "tank", "If you kill him: back to a wall because of Knock Away, and save a cooldown for Enrage." },
        },
        ["Captain Kromcrush"] = {
            { "all", "Tribute run: leave him alive, put on the Gordok Ogre Suit and talk to him." },
            { "tank", "Pick up the two Reavers he calls near 50%, or have them controlled." },
            { "dps", "Stay behind him because of Mortal Cleave." },
            { "all", "Clear nearby packs; Intimidating Shout fears the group." },
        },
        ["Cho'Rush the Observer"] = {
            { "all", "Tribute run: do not kill him; give one player the job to interrupt him." },
            { "dps", "In a normal run kill him before King Gordok, and interrupt Healing Wave first." },
            { "healer", "Stay far from him because of Psychic Scream; use Fear Ward or Tremor Totem for the tank." },
        },
        ["King Gordok"] = {
            { "all", "Tribute run: kill only the king and keep Cho'Rush alive." },
            { "dps", "Kill him fast; he costs the healer a lot of mana. Stay out of War Stomp if you are ranged." },
            { "healer", "Mortal Strike and Sunder Armor make the tank take more and get healed for less." },
        },
        ["Gordok Tribute"] = {
            { "all", "The chest gets better with every guard you leave alive; Cho'Rush must survive for it to appear." },
        },
    },
    ["Dire Maul: West"] = {
        ["Tendris Warpwood"] = {
            { "all", "Kill all the Ancients in the courtyard first; he calls every one that is still alive." },
            { "tank", "Hold him away from the ranged and healer, because Trample hits everyone in melee range." },
        },
        ["Tsu'zee"] = {
            { "tank", "Taunt her back after Gouge." },
            { "dps", "Go easy on threat; when the tank is gouged she turns to you." },
        },
        ["Magister Kalendris"] = {
            { "all", "Interrupt Dominate Mind, Mind Flay and Mind Blast." },
            { "dps", "Control a mind-controlled player, do not kill them." },
            { "healer", "Dispel Shadow Word: Pain; use shadow protection if you have it." },
        },
        ["Illyanna Ravenoak"] = {
            { "all", "Everybody stands in melee range, so she cannot use her ranged shots." },
            { "dps", "Kill her first, then the bear Ferra; druids can put Ferra to sleep." },
            { "healer", "Immolation Trap and Volley can hit the whole group." },
        },
        ["Immol'thar"] = {
            { "dps", "One ranged player kills the eyes that appear around the room." },
            { "tank", "If he teleports you, get him back at once; everybody else waits with damage." },
            { "healer", "Save cooldowns for the enrage at 50%, and cure Infected Bite." },
        },
        ["Lord Hel'nurath"] = {
            { "all", "This is the warlock mount event: protect the warlock, who has to use the ritual items on time." },
            { "dps", "Kill the demon waves with area damage; warlocks can enslave a Dread Guard." },
            { "dps", "When he appears, kill him before the Dreadsteed." },
        },
        ["Prince Tortheldrin"] = {
            { "dps", "Stop after Arcane Blast; it knocks everyone back and resets his threat." },
            { "tank", "Hold him in a corner, so the knockback does not move you." },
            { "healer", "Watch out for Counterspell, and heal the melee after Whirlwind." },
        },
    },
    ["Blackrock Depths"] = {
        ["High Interrogator Gerstahn"] = {
            { "all", "Interrupt Mana Burn." },
            { "all", "Clear the hallway before the pull, because Psychic Scream fears the group." },
            { "healer", "Dispel Shadow Word: Pain." },
        },
        ["Lord Roccor"] = {
            { "healer", "Stay at a distance, Ground Tremor stuns players near him." },
        },
        ["Houndmaster Grebmar"] = {
            { "all", "Kill both dog packs first and pull him alone when he walks away from them." },
            { "healer", "Watch the tank when he uses Bloodlust; purge it if you can." },
        },
        ["Gorosh the Dervish"] = {
            { "dps", "Melee: step out during Whirlwind." },
            { "tank", "Use cooldowns when Mortal Strike and Bloodlust come together." },
        },
        ["Grizzle"] = {
            { "all", "Ranged and healer stay far away, Ground Tremor stuns." },
            { "healer", "He hits faster once he is enraged." },
        },
        ["Eviscerator"] = {
            { "all", "Interrupt Shadow Bolt Volley." },
            { "dps", "Casters: stop while Anti-Magic Shield is up." },
        },
        ["Ok'thor the Breaker"] = {
            { "all", "Ranged and healer stay away from him because of Arcane Explosion." },
            { "healer", "Dispel Polymorph." },
        },
        ["Anub'shiah"] = {
            { "healer", "Remove Curse of Tongues from casters." },
            { "all", "Spread out and interrupt Shadow Bolt." },
        },
        ["Hedrum the Creeper"] = {
            { "healer", "Cleanse his poisons, one of them paralyses." },
        },
        ["Theldren"] = {
            { "all", "He brings four fighters: mark a kill order, control one, and leave Theldren for last." },
            { "tank", "Keep a cooldown for Mortal Strike at the start." },
        },
        ["Pyromancer Loregrain"] = {
            { "dps", "Kill the Scorching Totem as soon as he drops it." },
            { "dps", "Do not use fire spells while Fire Ward is up." },
            { "tank", "Turn him away from the group." },
        },
        ["Fineous Darkvire"] = {
            { "all", "Interrupt Holy Light every time." },
            { "all", "Clear his patrol path first and fight him there." },
        },
        ["Warder Stilgiss"] = {
            { "dps", "Kill Stilgiss first, then his hound Verek; interrupt Frostbolt." },
            { "dps", "Do not use frost spells while Frost Ward is up." },
        },
        ["Lord Incendius"] = {
            { "tank", "Hold him in the middle of the platform; Mighty Blow can throw you into the lava." },
            { "all", "Stay away from the edges and move out of Fire Storm." },
            { "healer", "Remove Curse of the Elemental Lord before it stacks, the tank first." },
        },
        ["Bael'Gar"] = {
            { "tank", "Turn him to the wall, away from the group." },
            { "dps", "Stay behind him and kill the fire spawns first." },
        },
        ["General Angerforge"] = {
            { "tank", "Pull him with a ranged attack up to the platform you came from, so his helpers arrive late." },
            { "dps", "At low health he calls many weak adds: use area damage, or finish him if he is almost dead." },
        },
        ["Golem Lord Argelmach"] = {
            { "dps", "Kill his two golems first, then him." },
            { "all", "Spread out and interrupt Chain Lightning." },
        },
        ["Hurley Blackbreath"] = {
            { "all", "Fight in a corner away from the door and avoid area damage: the other guests are neutral." },
            { "dps", "Control his helpers and kill Hurley first." },
        },
        ["Phalanx"] = {
            { "all", "Keep the fight near his door and off the neutral guests." },
            { "healer", "Mighty Blow hits the tank hard, and Fireball Volley the whole group." },
        },
        ["Ribbly Screwspigot"] = {
            { "tank", "Pick up his cronies as well." },
            { "dps", "Kill Ribbly first, then the cronies, without hitting neutral guests." },
        },
        ["Plugger Spazzring"] = {
            { "all", "Attacking him turns the whole bar hostile, so clear the guests around him first or leave him." },
            { "healer", "Remove Curse of Tongues and dispel Immolate." },
        },
        ["Ambassador Flamelash"] = {
            { "dps", "Kill the spirits before they reach him; each one that does makes him stronger." },
            { "tank", "Save your cooldowns for the end of the fight." },
        },
        ["Panzor the Invincible"] = {
            { "dps", "Casters: stop while his spell reflection is up." },
            { "tank", "Pull him away from the other golems in the room." },
        },
        ["The Seven"] = {
            { "all", "The seven dwarves come one after another on a timer, so start with full mana and kill each one fast." },
            { "healer", "Save mana and drink between two dwarves if you get out of combat." },
            { "dps", "Doom'rel comes last and summons voidwalkers: kill him first, then them." },
        },
        ["Magmus"] = {
            { "tank", "Pull him into a corner beside the hall, out of the jets of fire." },
            { "all", "Stand next to the lines of fire from the statues, never in them." },
            { "healer", "Stay out of War Stomp range." },
        },
        ["Princess Moira Bronzebeard"] = {
            { "all", "Interrupt her Heal all the time." },
            { "all", "For the rescue quests she must live: one player holds and interrupts her while you kill the Emperor." },
        },
        ["Emperor Dagran Thaurissan"] = {
            { "dps", "If you do not need the princess alive, kill her first; otherwise all damage on the Emperor." },
            { "healer", "The tank takes the most damage at the start, while the princess is still up." },
            { "tank", "Pull him away from the group and the princess." },
        },
    },
    ["The Temple of Atal'Hakkar"] = {
        ["Gasher"] = {
            { "all", "Kill all six trolls on the balconies to reach Jammal'an; Gasher only attacks fast." },
        },
        ["Hukku"] = {
            { "all", "Interrupt Shadow Bolt Volley and Shadow Bolt; the tank picks up his demons." },
        },
        ["Loro"] = {
            { "all", "Just kill him; he only uses his shield." },
        },
        ["Mijan"] = {
            { "dps", "Destroy the Healing Ward and interrupt his heals." },
        },
        ["Zolo"] = {
            { "dps", "Interrupt Chain Lightning and destroy the totem that summons skeletons." },
        },
        ["Zul'Lor"] = {
            { "tank", "Turn him away from the group because of Cleave." },
        },
        ["Atal'alarion"] = {
            { "all", "Click the six statues in this order: south, north, southwest, southeast, northwest, northeast." },
            { "tank", "Turn him to a wall: Sweeping Slam hits everyone in front and throws them into the air." },
            { "dps", "Wait for the tank when his threat is gone." },
        },
        ["Morphaz and Hazzas"] = {
            { "all", "They come together, so pull both into the hallway with full mana." },
            { "tank", "Back to a wall, and turn both away from the group: breath and knockback hit in front." },
        },
        ["Dreamscythe and Weaver"] = {
            { "all", "Pull them one at a time with a ranged attack, into the hallway." },
            { "tank", "Back to a wall, and turn the drake away from the group." },
        },
        ["Jammal'an the Prophet"] = {
            { "dps", "Kill Ogom first, then Jammal'an, and interrupt Healing Wave." },
            { "all", "Spread out because of Flamestrike and players turned against you by his Hex." },
            { "all", "Clear the rest of the room before the pull." },
        },
        ["Ogom the Wretched"] = {
            { "dps", "Kill him before Jammal'an; interrupt Shadow Bolt." },
            { "healer", "Dispel Shadow Word: Pain and remove Curse of Weakness from tank and melee." },
        },
        ["Shade of Eranikus"] = {
            { "all", "Kill all dragonkin in the temple first, or they all run to help him." },
            { "tank", "Turn him away from the group because of his acid breath." },
            { "healer", "Deep Slumber takes the tank out: dispel it, or catch it with Grounding Totem." },
            { "dps", "A second tank or a pet should take over while the tank sleeps; ranged stay out of War Stomp." },
        },
        ["Avatar of Hakkar"] = {
            { "all", "Kill the Hakkari Bloodkeepers and use their blood to put out the four flames." },
            { "all", "Rest before the last flame: stand at the wall and leave combat." },
            { "all", "Stun or control the player hit by Cause Insanity." },
            { "healer", "Dispel Shadow Word: Pain and remove Curse of Tongues." },
        },
    },
    ---------------------------------------------------------------- level 40-55
    ["Maraudon"] = {
        ["Noxxion"] = {
            { "healer", "Remove the poison from Toxic Volley at once." },
            { "tank", "Pull him out of the water with your back to a wall, and pick up his spawns." },
            { "dps", "Wait with area damage until the tank has the spawns." },
        },
        ["Razorlash"] = {
            { "tank", "Turn him away from the group." },
            { "healer", "Stay at maximum range and heal the bleed from Puncture." },
            { "dps", "Stun him when you can." },
        },
        ["Lord Vyletongue"] = {
            { "all", "Stay close together near him, he only uses Multi-Shot on players out of melee range." },
            { "all", "Move back onto him after each Blink." },
            { "dps", "Control or kill his two adds first." },
        },
        ["Meshlok the Harvester"] = {
            { "tank", "Back to a wall." },
            { "all", "Ranged and healer stay out of War Stomp, it stuns for a long time; go easy on threat then." },
        },
        ["Celebras the Cursed"] = {
            { "dps", "Stay on the boss, he replaces the treants you kill; interrupt Wrath." },
            { "healer", "Dispel Entangling Roots, above all from players standing in Twisted Tranquility." },
        },
        ["Landslide"] = {
            { "dps", "Stay on the boss; his shardlings vanish when he dies." },
            { "tank", "Back to a wall because of Knock Away, and pick up the shardlings." },
            { "all", "Make sure the patrolling Primordial Behemoth is dead or far away." },
        },
        ["Tinkerer Gizlock"] = {
            { "tank", "Turn him away from the group because of Goblin Dragon Gun." },
            { "all", "Everyone else stands close behind him." },
            { "dps", "Hunters: put the pet away or clear around first, Flash Bomb fears beasts." },
        },
        ["Rotgrip"] = {
            { "tank", "Use your cooldowns, Fatal Bite takes a huge part of your health." },
            { "healer", "Never stop healing the tank." },
            { "all", "Pull him up to the surface, or use water breathing." },
        },
        ["Princess Theradras"] = {
            { "healer", "Stay at maximum range out of Dust Field; keep the tank up during her fear." },
            { "all", "Use Tremor Totem or Fear Ward for Repulsive Gaze; it stuns the tank and fears the rest." },
            { "tank", "Hold her at the back of the platform, so the group has room." },
            { "dps", "Melee: run out of Dust Field and come back when it ends." },
        },
    },
    ["Krol'dok Stronghold"] = {
        ["Slavecrusher Grox"] = {
            { "all", "Clear prisoners around the spot where you fight; he forces the nearest ones to help him." },
            { "dps", "Kill the prisoners he calls first." },
            { "healer", "Keep the tank high, Knockdown stuns the tank for 2 seconds." },
        },
        ["Twilight Commander Zarmok"] = {
            { "all", "Clear the grunts around him while he patrols away." },
            { "healer", "Rending Whirl hits all melee; heal hard when he enrages at 30%." },
            { "dps", "Save cooldowns for the last 30%." },
        },
        ["War Handler Ashka"] = {
            { "dps", "Kill the two wolves first and stun them; Command: Kill! sends them at a random player." },
            { "all", "Clear the peons around her, because she can fear the group." },
            { "healer", "Watch the player the wolves run to; paladins can use Blessing of Protection." },
        },
        ["Nar'gurk"] = {
            { "all", "Pull or control the gnolls and cultists around him first." },
            { "dps", "Bring a converted player down to 50% health to free them, without big hits." },
            { "healer", "Shadow Bolt Volley hits the whole group." },
        },
        ["Bossman Toof"] = {
            { "all", "Killing the two Centurions starts it: brutes keep coming on the bridge, so keep moving." },
            { "dps", "Kill his two shamans first, then him; ignore later brutes if he is low." },
            { "healer", "Save mana on the bridge for the boss." },
        },
        ["Overlord Mugg"] = {
            { "dps", "Control or kill the two Centurions first." },
            { "all", "Spread out: he jumps on a ranged player and hits everyone around." },
            { "tank", "Use Demoralizing Shout and Thunder Clap; he hits harder with every change of weapon." },
        },
        ["Kroog"] = {
            { "tank", "Turn him away from the group because of Cleave." },
        },
    },
    ["Zul'Farrak"] = {
        ["Theka the Martyr"] = {
            { "dps", "Below about 30% he turns immune to physical and shadow damage for 30 seconds; use other spells or wait." },
            { "healer", "Cure Fevered Plague." },
        },
        ["Antu'sul"] = {
            { "tank", "Clear the patrols and pull him out of his cave." },
            { "all", "Interrupt his healing spells every time." },
            { "dps", "Kill totems and basilisk adds at once, then go back to him." },
        },
        ["Witch Doctor Zum'rah"] = {
            { "dps", "Kill his totems and the zombies first." },
            { "all", "Interrupt Healing Wave and Shadow Bolt Volley." },
            { "healer", "Stand at the top of the stairs, away from the graves." },
        },
        ["Nekrum Gutchewer"] = {
            { "dps", "Kill him before Sezz'ziz." },
            { "healer", "Cure Fevered Plague." },
        },
        ["Shadowpriest Sezz'ziz"] = {
            { "all", "Interrupt his heals, also those on Nekrum." },
            { "healer", "Stay at maximum range out of Psychic Scream." },
        },
        ["Sergeant Bly"] = {
            { "all", "Talk to Weegli first, so he blows up the door to the last boss." },
            { "dps", "Kill the healer Murta first, then Oro, then Raven, and Bly last." },
        },
        ["Hydromancer Velratha"] = {
            { "all", "Clear around her first; interrupt Healing Wave and Shadow Bolt Volley." },
            { "dps", "Kill her totems." },
        },
        ["Gahz'rilla"] = {
            { "all", "Fight in the pool, so the landing after Gahz'rilla Slam hurts less." },
            { "healer", "Keep everyone topped up, and dispel Freeze Solid." },
            { "all", "Clear the trolls near the pool before you ring the gong." },
        },
        ["Zerillis"] = {
            { "tank", "Pull him around a corner to bring him into melee; he prefers to shoot." },
        },
        ["Sandarr Dunereaver"] = {
            { "all", "Pull him without other trolls; he has no dangerous ability." },
        },
        ["Dustwraith"] = {
            { "dps", "Control his adds and kill him first." },
        },
        ["Ruuzlu"] = {
            { "dps", "Kill him before Chief Ukorz." },
            { "tank", "Turn both away from the group because of Cleave." },
        },
        ["Chief Ukorz Sandscalp"] = {
            { "tank", "Turn him to a wall, he hits everyone in front; build threat on Ruuzlu too." },
            { "dps", "Kill Ruuzlu first, then the chief from behind." },
            { "healer", "Watch the tank when he enrages." },
        },
    },
    ["Uldaman"] = {
        ["Revelosh"] = {
            { "all", "Interrupt Chain Lightning and spread out." },
            { "dps", "Control the two Rockchewers and kill Revelosh first; they enrage at low health." },
        },
        ["The Lost Dwarves"] = {
            { "all", "Only the Horde fights them; stand close together so Eric cannot charge anyone." },
            { "dps", "Kill Eric first, then Olaf; control Baelog, the archer." },
            { "tank", "Olaf's Shield Slam stuns you, so build threat early." },
        },
        ["Ironaya"] = {
            { "tank", "Back to a wall and turn her away; be ready to taunt, because a knockback lowers your threat." },
            { "all", "Ranged and healer stay out of War Stomp." },
            { "dps", "Do not use damage over time spells; she is immune." },
        },
        ["Obsidian Sentinel"] = {
            { "dps", "Kill the shards he summons first, then go back to him." },
            { "dps", "Do not use damage over time spells; he is immune." },
        },
        ["Ancient Stone Keeper"] = {
            { "all", "Clear his room first and stay away from Sand Storms, they silence and slow." },
            { "dps", "Do not use damage over time spells; he is immune." },
        },
        ["Galgann Firehammer"] = {
            { "dps", "Control or kill the two Geologists first." },
            { "healer", "Dispel Amplify Flames at once; it makes his fire far more dangerous." },
            { "all", "Ranged and healer stay out of Fire Nova." },
        },
        ["Grimlok"] = {
            { "dps", "Control the adds; if you cannot, kill the Jadespine Basilisk first, it stuns for a long time." },
            { "dps", "Then all damage on Grimlok; interrupt Lightning Bolt." },
            { "healer", "Remove Shrink, and purge Bloodlust if you can." },
        },
        ["Archaedas"] = {
            { "tank", "Pull him up to the previous room, so his guardians need longer to reach you." },
            { "dps", "Burn him from 20%: he wakes strong adds then, and they die with him." },
            { "all", "Ranged and healer stay away from him; Ground Tremor stuns." },
        },
    },
    ["The Drowned City"] = {
        ["Zul'Alai"] = {
            { "all", "Leave melee range when he casts Monstrous Slam, it stuns for 3 seconds." },
            { "tank", "Save cooldowns for the last 30%: he attacks faster and heals himself." },
            { "healer", "Dispel the slow from Rotted Strike." },
            { "dps", "Save cooldowns for the last 30%." },
        },
        ["Var'Taka"] = {
            { "dps", "Control or kill the two priestesses first; they heal." },
            { "tank", "Turn him away from the group because of Cleave, and pull behind a pillar to gather them." },
            { "all", "If Harpoon pulls you in, run out of his front; click the Glowing Pearl afterwards." },
        },
        ["Captain Dreadrise"] = {
            { "dps", "Break the Abyssal Bubble at once, or the player inside drowns." },
            { "all", "Interrupt Waterbolt Volley." },
            { "all", "Clear his patrol path before the pull, and click the Glowing Pearl afterwards." },
        },
        ["Deathless Marrow"] = {
            { "dps", "Kill the first wave, the Guardians first because they stun, then put everything into the boss." },
            { "all", "The waves never stop: control or fear adds when it gets too much." },
            { "healer", "Bloodbolt hits the group all the time, so save mana." },
        },
        ["Primeval Elemental"] = {
            { "all", "The fight is under water: use water breathing, or swim up to the air above." },
            { "all", "Kill all Undying Offerings to make him appear." },
        },
        ["Gill"] = {
            { "all", "Spread out and move away from the dynamite he throws." },
        },
        ["Umbra"] = {
            { "dps", "Kill the murlocs around him with area damage, then him." },
            { "healer", "All of them make players bleed." },
        },
        ["\"Pyromancer\" Braxton"] = {
            { "healer", "Keep the tank high: Head Smash stuns for 2 seconds, and nothing more is known of him." },
        },
        ["Min'loth the Serpent"] = {
            { "healer", "Phase 1: fill the tank up after each Drench, and save mana for Deluge on the whole group." },
            { "healer", "Phase 2: remove the poison from Poison Bolt Volley before anything else." },
            { "all", "In serpent form he starts at full health again and uses Fear: keep Tremor Totem down." },
            { "dps", "Keep your cooldowns for the serpent." },
        },
    },
    ["Scarlet Monastery: Cathedral"] = {
        ["High Inquisitor Fairbanks"] = {
            { "all", "Interrupt Heal, then Sleep and Fear." },
            { "healer", "Remove Curse of Blood." },
        },
        ["Scarlet Commander Mograine"] = {
            { "all", "Clear the whole church first; everything left alive joins the fight." },
            { "healer", "Dispel Hammer of Justice from the tank." },
            { "dps", "Save your mana and cooldowns while Divine Shield is up." },
        },
        ["High Inquisitor Whitemane"] = {
            { "all", "At low health she puts everyone to sleep, revives Mograine and heals both to full." },
            { "dps", "Kill her first after that, and interrupt Heal and Holy Smite." },
            { "tank", "Pick both up as soon as you wake." },
        },
    },
    ["Scarlet Monastery: Armory"] = {
        ["Herod"] = {
            { "all", "Leave melee range when he yells \"Blades of Light!\" and starts to spin." },
            { "dps", "Do not waste mana during the Whirlwind; he is immune. Melee stay apart from the tank because of Cleave." },
            { "tank", "When he is dead, many weak trainees rush in: gather them for area damage." },
        },
    },
    ["Scarlet Monastery: Library"] = {
        ["Houndmaster Loksey"] = {
            { "dps", "Control or kill his three hounds first." },
            { "healer", "Purge or dispel Bloodlust from him and the hounds." },
        },
        ["Arcanist Doan"] = {
            { "all", "When he casts Detonation, run to the far edge or out of the door, out of his sight." },
            { "dps", "Stop while Arcane Bubble is up; you cannot hurt him." },
            { "healer", "Keep the group topped up; Silence stops you for 10 seconds." },
            { "all", "Loot The Scarlet Key from the chest behind him." },
        },
    },
    ["Scarlet Monastery: Graveyard"] = {
        ["Interrogator Vishas"] = {
            { "dps", "Kill his add first, and clear the packs nearby." },
            { "healer", "Dispel Shadow Word: Pain and heal the tank through Immolate." },
        },
        ["Azshir the Sleepless"] = {
            { "all", "Clear around him, because he fears players." },
            { "healer", "Remove the curse Call of the Grave; it deals its damage when it runs out." },
            { "dps", "Interrupt Soul Siphon." },
        },
        ["Fallen Champion"] = {
            { "dps", "Melee: stand opposite the tank, away from Cleave." },
        },
        ["Ironspine"] = {
            { "all", "Ranged and healer stay far from him because of Poison Cloud." },
            { "healer", "Remove Curse of Weakness from melee." },
        },
        ["Bloodmage Thalnos"] = {
            { "all", "Move out of Flame Spike." },
            { "dps", "Interrupt Shadow Bolt and Flame Spike." },
            { "healer", "Stand far away with the ranged, out of Fire Nova." },
        },
    },
    ["Razorfen Downs"] = {
        ["Tuten'kash"] = {
            { "all", "Ring the gong three times: two waves of spiders come first, then the boss." },
            { "tank", "Turn him away from the group because of Web Spray." },
            { "healer", "Remove his curse from healer and casters; it lasts 15 minutes." },
        },
        ["Plaguemaw the Rotting"] = {
            { "all", "Protect Belnistrasz during the waves; he cannot be healed." },
            { "healer", "Cure Putrid Stench quickly." },
        },
        ["Mordresh Fire Eye"] = {
            { "dps", "Kill the skeletons around him with area damage first; interrupt Fireball." },
            { "healer", "Wait with heals until the tank has the skeletons, and stay out of Fire Nova." },
        },
        ["Glutton"] = {
            { "all", "Ranged and healer stay out of his Disease Cloud." },
            { "healer", "Watch the tank when he enrages at 30%." },
        },
        ["Ragglesnout"] = {
            { "all", "Interrupt Dominate Mind and Heal." },
            { "dps", "Control a mind-controlled player, do not kill them." },
        },
        ["Amnennar the Coldbringer"] = {
            { "dps", "Kill the Frost Spectres when he summons them, then go back to him; interrupt Frostbolt." },
            { "tank", "Turn him away from the group and stand with your back to something; his Wrath knocks you back." },
            { "healer", "Stay out of melee range, and dispel Frost Nova from the tank." },
        },
    },
    ---------------------------------------------------------------- level 13-40
    ["Razorfen Kraul"] = {
        ["Roogug"] = {
            { "dps", "Kill or control his adds first, then him; interrupt Lightning Bolt." },
        },
        ["Aggem Thorncurse"] = {
            { "dps", "Kill the boar spirits quickly and interrupt Chain Heal." },
        },
        ["Death Speaker Jargba"] = {
            { "all", "Interrupt or stun Dominate Mind, and control a player who has been taken over." },
            { "dps", "Kill his adds first, and do not use area damage near a controlled player." },
            { "healer", "Stay far away from him and the Groundshaker, which stuns." },
        },
        ["Overlord Ramtusk"] = {
            { "dps", "Control the two Spearhides and kill him first; without control kill them one by one." },
            { "all", "Step away from the Spearhides when they start to spin." },
        },
        ["Agathelos the Raging"] = {
            { "healer", "Keep the tank very high; he hits hard and enrages near the end." },
            { "all", "Stay in melee range so he does not charge, and keep hitting him if he seems dead: he may be faking." },
        },
        ["Charlga Razorflank"] = {
            { "tank", "Pull her out of her hut by breaking line of sight, and take her back when she teleports there." },
            { "all", "Spread out to limit Chain Bolt." },
            { "dps", "Do not bother with damage over time spells: Purity removes them and makes her immune for 2 seconds." },
        },
        ["Blind Hunter"] = {
            { "all", "Casters and healer stay away from it because of the silence from Sonic Burst." },
            { "tank", "Taunt it back after its stun." },
        },
        ["Earthcaller Halmgar"] = {
            { "dps", "Interrupt Lightning Bolt and destroy her totems; kill the Rumbler." },
        },
    },
    ["Gnomeregan"] = {
        ["Grubbis"] = {
            { "all", "Protect Blastmaster Emi through the waves of troggs; then he comes." },
            { "dps", "Kill his pet Chomper first; both can be stunned and feared." },
        },
        ["Viscous Fallout"] = {
            { "all", "Pull it alone; it patrols through other packs." },
            { "tank", "Armor does not help against its nature hits; use Demoralizing Shout or Roar." },
            { "dps", "Do not use frost spells, it is immune." },
        },
        ["Electrocutioner 6000"] = {
            { "all", "Spread out because of Chain Bolt." },
            { "tank", "Turn it away from the group because of Megavolt." },
            { "all", "Loot the Workshop Key." },
        },
        ["Crowd Pummeler 9-60"] = {
            { "tank", "Pull it to a wall in the hallway, turned away from the group." },
            { "all", "Never stand with your back to the edge: Crowd Pummel knocks you off." },
        },
        ["Dark Iron Ambassador"] = {
            { "all", "Pull him away from other packs and interrupt Fireball." },
            { "dps", "Kill his Burning Servants; melee are hurt by Fire Shield." },
        },
        ["Mekgineer Thermaplugg"] = {
            { "dps", "One ranged player kills the Walking Bombs and presses the buttons on the pillars that drop them." },
            { "tank", "Hold him in the middle, and taunt him back after Knock Away; it lowers your threat." },
            { "dps", "Stop for a moment after each Knock Away." },
        },
    },
    ["City of Dalaran"] = {
        ["Atrexis the Grave Knight"] = {
            { "all", "Clear some of the necromancers and undead around him first." },
            { "dps", "Kill the first skeletons he raises, then stay on him." },
            { "healer", "The tank takes a lot of damage during Unholy Frenzy; purge it if you can." },
        },
        ["Arcane Anomaly"] = {
            { "all", "Stand close behind it and run around with the turn of the Focal Blast beam." },
            { "healer", "Arcane Bolt hits the tank hard." },
        },
        ["Fel Ancient"] = {
            { "all", "Leave the green pools at once; they come together with a 10 second root." },
            { "healer", "Free or heal rooted players in a pool first; Blessing of Freedom works." },
            { "all", "Talk to Grindle Firespark to open the barrier around it." },
        },
        ["Unstable Sentinel"] = {
            { "all", "Get away when it casts Malfunction, it hits everyone within 25 yards; a stun can stop it." },
            { "tank", "Turn it away from the group because of Arcing Smash." },
        },
        ["Mana Devourer"] = {
            { "all", "Clear the whole room first; everything left alive joins." },
            { "healer", "Debilitate hits everyone and drains mana, and the tank has Drain Vitality on top." },
            { "dps", "Kill it fast, before the group runs out of mana." },
        },
        ["Arcanic Enigma"] = {
            { "dps", "Stun and kill the two Mana Phantoms first, and interrupt Mana Burn." },
            { "all", "Ranged and healer stay away from it because of its silence." },
            { "healer", "Dispel Manamorph, a polymorph." },
        },
        ["Lyn the Ignored"] = {
            { "all", "Needs the Tome of Dalaran to summon." },
            { "tank", "Pick up the skeletons he keeps raising." },
            { "healer", "Remove Curse of Thorns from the tank; Shadow Bolt Volley hits everyone." },
        },
        ["Shade of the Archmage"] = {
            { "all", "Move out of the way of the mana sphere: it flies out and comes back." },
            { "tank", "Move him away from the spot where the sphere started." },
            { "all", "Stay 20 yards away from him for the Arcane Explosion after it, if you can." },
            { "healer", "At 0 mana he polymorphs everyone and refills his mana, so top the group up before that." },
        },
    },
    ["Excavation Site: Wetlands"] = {
        ["Saltspine"] = {
            { "all", "Clear a dry spot first; ranged and healer stay away from Dust Storm." },
            { "dps", "Go easy at the start, Dust Storm makes it hard for the tank to hold threat." },
        },
        ["Shadetooth"] = {
            { "all", "Clear the raptors hidden in the grass first; his fear sends you into them." },
            { "healer", "Use Tremor Totem or Fear Ward; heal the tank through Rend." },
            { "tank", "Save a cooldown for the enrage at 20%." },
        },
        ["Relic Guardian"] = {
            { "tank", "Turn it away from the group, and take it back after Knock Away, which lowers your threat." },
            { "all", "Ranged and healer stay out of War Stomp." },
            { "dps", "It can be stunned and slowed; kite it if the tank gets in trouble." },
        },
    },
    ["Blackfathom Deeps"] = {
        ["Ghamoo-ra"] = {
            { "dps", "Lower its high armor with Sunder Armor or Faerie Fire." },
            { "healer", "Stay out of melee range because of Trample." },
        },
        ["Lady Sarevess"] = {
            { "dps", "Control one of her two guards and kill the other first." },
            { "tank", "Turn her away from the group because of Forked Lightning." },
            { "healer", "Dispel Frost Nova from the tank; she walks off and shoots." },
        },
        ["Gelihast"] = {
            { "all", "Pull the murlocs around him in small groups first; he only uses a net." },
        },
        ["Lorgus Jett"] = {
            { "all", "Interrupt Lightning Bolt." },
        },
        ["Old Serra'kis"] = {
            { "all", "The fight is under water, so watch your breath." },
        },
        ["Twilight Lord Kelris"] = {
            { "healer", "Dispel Sleep at once, the tank first." },
            { "tank", "Clear the room before the pull, and taunt him back when you wake up." },
            { "dps", "Watch your threat while the tank sleeps." },
        },
        ["Aku'mai"] = {
            { "all", "Light the four braziers one at a time; each brings a wave, and all together open the door." },
            { "all", "Move out of Poison Cloud." },
            { "healer", "Save mana for Frenzied Rage; the tank takes much more damage then." },
            { "dps", "Keep stuns for Frenzied Rage." },
        },
    },
    ["The Stockade"] = {
        ["Targorr the Dread"] = {
            { "all", "Kill the prisoners in his cell first; he enrages near the end." },
        },
        ["Kam Deepfury"] = {
            { "healer", "Keep the tank high, Shield Slam stuns for 2 seconds." },
        },
        ["Hamhock"] = {
            { "all", "Interrupt Chain Lightning." },
            { "healer", "Purge Bloodlust." },
            { "dps", "Kill his two adds first." },
        },
        ["Dextren Ward"] = {
            { "all", "Clear the cells nearby, because Intimidating Shout fears the group." },
        },
        ["Bazil Thredd"] = {
            { "all", "Clear the room first; ranged and healer stay out of Smoke Bomb, a 4 second stun." },
            { "dps", "Go easy on threat: he turns to the next player while the tank is stunned." },
        },
        ["Bruegal Ironknuckle"] = {
            { "all", "He has no special abilities; kill the prisoners around him first." },
        },
    },
    ["Shadowfang Keep"] = {
        ["Rethilgore"] = {
            { "all", "Interrupt Soul Drain, it stuns and drains its target." },
            { "dps", "Kill his adds first." },
        },
        ["Fel Steed / Shadow Charger"] = {
            { "healer", "Stay out of melee range, Fel Stomp stuns." },
        },
        ["Razorclaw the Butcher"] = {
            { "dps", "Kill the servants in the kitchen first, then him." },
        },
        ["Baron Silverlaine"] = {
            { "all", "Interrupt Veil of Shadow, or remove it as a curse: it cuts healing by 75%." },
            { "all", "Clear the dining room first." },
        },
        ["Commander Springvale"] = {
            { "all", "Clear the room in small pulls; kill the Wailing Guardsman beside him first, he silences." },
            { "dps", "Interrupt Holy Light, and wait while Divine Shield is up." },
        },
        ["Odo the Blindwatcher"] = {
            { "all", "Interrupt Howling Rage; every cast makes him hit harder." },
            { "dps", "Kill his two bats first." },
        },
        ["Deathsworn Captain"] = {
            { "tank", "Turn him away from the group because of Cleave." },
        },
        ["Arugal's Voidwalker"] = {
            { "all", "They appear right after Fenrus dies: keep mana, the tank gathers them, then area damage." },
        },
        ["Fenrus the Devourer"] = {
            { "healer", "Cleanse Toxic Saliva." },
            { "all", "Do not relax when he dies: Arugal's Voidwalkers appear." },
        },
        ["Wolf Master Nandos"] = {
            { "all", "Pull his wolves one by one; he joins when the last one dies." },
            { "dps", "Kill or interrupt the wolves he calls during the fight." },
        },
        ["Archmage Arugal"] = {
            { "tank", "Hide behind a corner when he casts Void Bolt, and catch him again after each teleport." },
            { "all", "Control players under Arugal's Curse for its 10 seconds, do not hurt them." },
            { "healer", "Thundershock hits the group, so save mana for the whole fight." },
        },
    },
    ["The Deadmines"] = {
        ["Rhahk'Zor"] = {
            { "dps", "Kill or control the two Watchmen first." },
            { "healer", "Keep the tank high, his slam stuns for 3 seconds." },
        },
        ["Miner Johnson"] = {
            { "all", "Kill him before the miners around him; he only lowers the tank's armor." },
        },
        ["Sneed's Shredder"] = {
            { "all", "Clear the room first, because Terrify makes players run." },
            { "tank", "When the shredder falls, Sneed jumps out: pick him up." },
        },
        ["Sneed"] = {
            { "tank", "He disarms you, so use abilities that need no weapon." },
        },
        ["Gilnid"] = {
            { "all", "Clear at least one side of the room first." },
            { "tank", "Molten Metal slows you; Blessing of Freedom removes it." },
        },
        ["Mr. Smite"] = {
            { "dps", "Kill the two stealthed Blackguards before you bring him down." },
            { "tank", "He stuns everyone twice and then changes weapon; save cooldowns for after the first stun." },
        },
        ["Captain Greenskin"] = {
            { "dps", "Kill the weak Companion first, then him, then the other two." },
            { "tank", "Turn him away from the group because of Cleave." },
            { "healer", "Cleanse Poisoned Harpoon." },
        },
        ["Edwin VanCleef"] = {
            { "dps", "Kill the first two Blackguards quickly." },
            { "all", "At 50% he calls two more: control or ignore them and burn him down." },
            { "all", "A stun while he passes 50% can stop him from calling them." },
        },
        ["Cookie"] = {
            { "all", "Interrupt Cookie's Cooking, it heals him." },
        },
    },
    ["Ruins of Lordaeron"] = {
        ["The Baron"] = {
            { "tank", "Back to a wall: Knockout throws you back, stuns you and takes a lot of health." },
            { "healer", "Keep the tank close to full health." },
            { "dps", "He turns to the next on threat while the tank is stunned: spread out, and stun him." },
        },
        ["Witherfang"] = {
            { "all", "Clear her patrol path and pull her alone from range if you can." },
            { "healer", "Cleanse Leech Poison from the tank." },
        },
        ["Viktor the Vile"] = {
            { "all", "Full mana before you click the fireplace: five waves come before him, with little rest between." },
            { "healer", "Save mana in the waves; cleanse Leech Poison." },
        },
        ["The Abandoned"] = {
            { "all", "Full mana before you go to the statue: three waves come first." },
            { "all", "Keep an interrupt or stun for his life drain on the tank." },
        },
        ["Bjork"] = {
            { "dps", "Casters: stop for the 3 seconds of his Anti-Magic Shield." },
            { "all", "Pull him away from the ghouls around him." },
        },
        ["Rath'mael"] = {
            { "all", "Do not stand near the tank, and move out of Flamestrike; a stun stops the cast." },
        },
        ["Lordaeron Captain"] = {
            { "all", "Pull him without the enemies nearby; he does nothing special. Alliance cannot kill him." },
        },
    },
    ["Wailing Caverns"] = {
        ["Lord Cobrahn"] = {
            { "all", "Interrupt Druid's Slumber first, then Healing Touch." },
            { "dps", "Kill his snakes first." },
            { "healer", "He turns into a serpent at half health and poisons the tank." },
        },
        ["Lady Anacondra"] = {
            { "all", "Interrupt Sleep first, then Healing Touch." },
            { "all", "Pull her away from the packs she walks past." },
        },
        ["Kresh"] = {
            { "dps", "He has high armor, so spells do more than weapons." },
        },
        ["Lord Pythas"] = {
            { "all", "Interrupt Sleep first, then Healing Touch." },
            { "dps", "Kill his adds first." },
        },
        ["Skum"] = {
            { "all", "Spread out and interrupt Chained Bolt." },
            { "dps", "Do not use nature spells, he is immune." },
        },
        ["Lord Serpentis"] = {
            { "all", "Interrupt Sleep first, then Healing Touch." },
            { "dps", "Kill his adds first." },
        },
        ["Verdan the Everliving"] = {
            { "healer", "Stay more than 10 yards away from Grasping Vines, and heal the tank all the time." },
            { "dps", "Ranged stay more than 10 yards away as well." },
        },
        ["Mutanus the Devourer"] = {
            { "all", "Interrupt Naralex's Nightmare, it puts a player to sleep." },
            { "all", "Kill the waves first, then hold him away from the Disciple of Naralex." },
            { "healer", "Stay at maximum range, Thundercrack stuns; Terrify can be dispelled." },
        },
        ["Deviate Faerie Dragon"] = {
            { "dps", "Kill the druids beside it first; the dragon itself is harmless." },
        },
    },
    ["Hall of Thanes"] = {
        ["Faldrim Anvilmar"] = {
            { "all", "Clear the undead on his way round the tomb first." },
            { "healer", "Remove Anvilmar's Curse if you can: it slows attacks and casts by 20% for 10 minutes." },
            { "dps", "Interrupt Mind Blast." },
        },
        ["Magmatus"] = {
            { "dps", "Kill the Dark Iron Summoner first." },
            { "tank", "Pull him away from the group: Fire Nova hits everyone near him." },
            { "healer", "Stay away with the ranged and watch the melee as well." },
        },
        ["Plunder"] = {
            { "tank", "Back to a wall or corner: he knocks you away." },
            { "all", "Clear the hallway first, so nobody lands in another pack." },
        },
        ["Durgen Dirgehammer"] = {
            { "all", "Clear all looters first, because he fears players for 8 seconds." },
            { "tank", "Pick up his two stone golems as well." },
            { "healer", "Heal the tank through Rend and the golems' hits." },
        },
    },
    ["Ragefire Chasm"] = {
        ["Oggleflint"] = {
            { "tank", "Turn him away from the group because of Cleave." },
            { "dps", "Kill the two troggs beside him first." },
        },
        ["Taragaman the Hungerer"] = {
            { "tank", "Hold him in the middle of the platform, Uppercut can throw you into the lava." },
            { "all", "Ranged and healer stay out of Fire Nova." },
        },
        ["Jergosh the Invoker"] = {
            { "all", "Interrupt Immolate." },
            { "healer", "Dispel Immolate, and remove Curse of Weakness." },
        },
        ["Bazzalan"] = {
            { "healer", "Cleanse his poison from the tank." },
            { "tank", "Pick up his two adds as well." },
        },
    },
}
