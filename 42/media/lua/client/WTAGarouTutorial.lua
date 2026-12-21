--[[
    WTAGarou - Werewolf Guide / tutorial window (infrastructure, v0.4.18)

    A paged rich-text window that explains the Garou mechanics to a new
    player. The mechanics are still moving, so this file is the plumbing:

      * WTAGarou.Tutorial.PAGES     ordered pages { title = "...", body = "rich text" }
                                    (edit the text here; nothing else changes)
      * Back / Next / Close buttons, page counter in the title
      * "Don't show again" tick box, remembered per character (player mod
        data WTAGarou_TutorialSeen) AND per install (Lua/WTAGarou_tutorial.txt),
        so a fresh character does not re-trigger it once dismissed
      * opens automatically on the first Garou character (OnCreatePlayer,
        one frame later so the HUD exists), and on demand from the Garou
        panel's "Guide" button or WTAGarou.Tutorial.open()

    Body text uses ISRichTextPanel markup: <LINE>, <RGB:r,g,b>, <INDENT:n>,
    <SPACE> (0.4.22, around coloured keywords; 0.4.45: every tag stands
    alone between spaces, see WTAGarou.Rich). Never <SIZE>/<H1> (the same
    overflow rule as the tooltips).
]]

WTAGarou = WTAGarou or {}
WTAGarou.Tutorial = WTAGarou.Tutorial or {}
local T = WTAGarou.Tutorial

T.WIDTH        = 460
T.HEIGHT       = 380   -- 0.4.75: a little more room; page copy is capped at 1000 plain chars (tests)
T.SEEN_FILE    = "WTAGarou_tutorial.txt"      -- Zomboid/Lua/<file>
T.SEEN_KEY     = "WTAGarou_TutorialSeen"      -- player mod data
T.ENABLED      = true                         -- master switch for the auto-show

local function names()
    local D = WTAGarou.DisplayName or function(f) return f end
    return D("Homid"), D("Glabro"), D("Crinos"), D("Hispo"), D("Lupus")
end

-- 0.4.22: coloured keywords mid-sentence. ISRichTextPanel drops the plain
-- spaces on either side of a tag, which is why the 0.4.19 copy kept every
-- <RGB> at the start of a line. 0.4.45: the parser also cuts a token at the
-- first ">" and treats any token holding "<" and ">" as a command, so the
-- 0.4.22 shape "<SPACE><RGB:...>word<RGB:body><SPACE>" lost "word" (and the
-- word glued in front of the opening <SPACE>). Keywords now come from
-- WTAGarou.Rich.kw: " <SPACE> <RGB:...> word <SPACE> <RGB:body> ", every
-- tag alone between spaces. Punctuation that follows a keyword goes inside
-- it ("Berzerker.") or it would float.
T.BODY_RGB = "<RGB:1,1,1>"
T.COLORS = {
    form   = "<RGB:1,0.85,0.45>",     -- form names (gold, as the tooltips)
    war    = "<RGB:1,0.55,0.55>",     -- Berzerker
    rage   = "<RGB:1,0.8,0.35>",      -- Rage
    action = "<RGB:0.6,0.9,1>",       -- Strip / Dress / Howl / Resist / Guide
    wyrm   = "<RGB:0.75,0.35,0.95>",  -- Wyrm
    silver = "<RGB:0.7,0.8,0.9>",     -- Silver
}
function T.kw(text, kind)
    local rgb = T.COLORS[kind or "form"] or T.COLORS.form
    return " <SPACE> " .. rgb .. " " .. tostring(text) .. " <SPACE> " .. T.BODY_RGB .. " "
end
-- Plain reading of a body: tags gone, runs of spaces collapsed. Used by
-- tests and the copy checks.
function T.plain(body)
    return WTAGarou.Rich.plain(body)
end

-- Next update: minutes text for the purge ("5", "7.5"); the purge time is a
-- sandbox setting now, so it is rarely a whole number of minutes.
function T.purgeMinutes(seconds)
    local m = math.floor((seconds / 60) * 10 + 0.5) / 10
    if m == math.floor(m) then return tostring(math.floor(m)) end
    return tostring(m)
end
local function purgeOn()
    return not (WTAGarou.Settings and WTAGarou.Settings.PurgeEnabled) or WTAGarou.Settings.PurgeEnabled()
end

-- Pages are built lazily so display names and tuning constants are final.
function T.buildPages()
    local homid, glabro, crinos, hispo, lupus = names()
    local W = WTAGarou.WyrmInfection or {}
    local purge = (WTAGarou.PurgeSeconds and WTAGarou.PurgeSeconds("Crinos")) or (W.PURGE_SECONDS or {}).Crinos or 300
    local need = (WTAGarou.RageRequired and WTAGarou.RageRequired("Crinos")) or 55
    local kw = T.kw
    local B = T.BODY_RGB
    local function F(name) return kw(name, name == crinos and "war" or "form") end
    -- Two keywords in a row would double the <SPACE>; collapse after building.
    local pages = {
        { title = "You are a werewolf",
          body  = "<RGB:0.9,0.85,0.7> You are a werewolf of the Garou Nation, not a victim of the outbreak. "
               .. "The Knox virus is a" .. kw("Wyrm", "wyrm") .. "bioweapon; your blood fights it. <LINE> <LINE> "
               .. B .. " The Rage panel (top left) lists your five forms on the left and"
               .. kw("Strip,", "action") .. kw("Dress,", "action") .. kw("Howl,", "action") .. kw("Resist,", "action")
               .. "this" .. kw("Guide", "action") .. "and" .. kw("Startup", "action")
               .. "on the right. Hover any button for details." },
        { title = "Who you are",
          body  = B .. " The" .. kw("Startup", "action") .. "panel asks three things, then locks them for this character. <LINE> <LINE>"
               .. kw("Origin:", "lore") .. "Human-born starts as, and falls back to," .. F(homid .. ";") .. "Wolf-born to" .. F(lupus .. ";")
               .. "Metis to" .. F(glabro .. ".") .. "A Metis enters" .. F(crinos) .. "at any" .. kw("Rage", "rage")
               .. "(cost 10), burns it half as fast, and may leave it at 55" .. kw("Rage", "rage") .. "or below; everyone else needs 55 to enter and 75 or below to leave. <LINE>"
               .. kw("Coat:", "lore") .. "the fur colour of your beast forms. <LINE>"
               .. kw("Auspice:", "lore") .. "the moon you were born under sets your" .. kw("baseline", "rage") .. "(30 to 70), the Rage you drift back to when fed, watered and calm. <LINE> <LINE>"
               .. " Wolf Gear (black or camo harness and bags) and form cosmetics (tail, legs and Near-Human wolf head) can be changed any time." },
        { title = "Five forms",
          body  = B .. F(homid .. ":") .. "the human you were. Nothing marks you. <LINE>"
               .. F(glabro .. ":") .. "bigger, stronger, still passes at a distance. <LINE>"
               .. F(crinos .. ":") .. "the war form. Needs " .. need .. kw("Rage,", "rage") .. "burns 1"
               .. kw("Rage", "rage") .. "a second (one more each 90 seconds you hold it) and throws you back to human at 0. +1 melee damage per hit, "
               .. "shrugs off most flinches. With" .. kw("Resolve", "lore") .. "(see its page) a sprint knocks the first zombies down "
               .. "under you, the Q roar staggers the pack, and a sprint into a closed wooden door smashes it (12"
               .. kw("Rage,", "rage") .. "18 if locked, plus stamina). <LINE>"
               .. F(hispo .. ":") .. "the dire wolf. Fast, tough, wears its bags as saddlebags. <LINE>"
               .. F(lupus .. ":") .. "a true wolf. Quiet, quick, harmless-looking." },
        { title = "Paws, jaws and vehicles",
          body  = B .. F(hispo) .. "and" .. F(lupus) .. "have no hands. They carry one thing in their jaws, and any bag you wear rides as saddlebags on the harness. "
               .. "No firearms (you can carry a gun, not fire, reload or rack it), no crafting, building, mechanics or siphoning. Shift back for thumb work. <LINE> <LINE>"
               .. F(crinos) .. "keeps its thumbs: tools, doors and melee work, +1 damage per hit. <LINE> <LINE>"
               .. F(crinos) .. "and" .. F(hispo) .. "are too big for a car seat; shift into either while seated and you go out through the door, and the car pays for it. "
               .. F(lupus) .. "can drive, badly, as if drunk. <LINE> <LINE>"
               .. " Beast forms cannot wear shoes." .. F(homid) .. "and" .. F(glabro) .. "can, which matters once silver is on the floor. "
               .. F(glabro) .. "keeps its clothes through the shift; the other three tear out of them." },
        { title = "Rage",
          body  = B .. kw("Rage", "rage") .. "is situational. Fear, stress, pain and taking damage raise it. "
               .. "Dealing damage spends it. Being fed and watered, or howling, settles it toward your" .. kw("baseline", "rage")
               .. "(30 to 70, chosen once on the" .. kw("Startup", "action") .. "panel). Sadness, exhaustion and drowsiness drain it to 0. "
               .. "Bad moodles widen a band where settling runs at half speed. <LINE> <LINE> "
               .. "The yellow marker keeps your chosen baseline. Moon exposure raises the actual baseline by up to 15: "
               .. "the white marker and yellow bracket follow it. At zero exposure, yellow covers white. "
               .. "The moon moves the target, not your current Rage instantly. See Shifting time for channel rules. <LINE> <LINE> "
               .. "At 100" .. kw("Rage", "rage") .. "the beast takes over: after a countdown you are forced into"
               .. kw(crinos .. ".", "war")
               .. kw("Strip", "action") .. "before that if you want to keep your clothes. <LINE> <LINE>"
               .. kw("Resist", "action") .. "(panel button, radial slice next to Howl, or a key you bind) stops the countdown. "
               .. "Every" .. kw("Resist", "action") .. "makes the next countdown shorter, and the urge comes back after a while "
               .. "for as long as" .. kw("Rage", "rage") .. "stays over 95. Calm down or give in." },
        { title = "Shifting time",
          body  = B .. " How long a shift channels, in order: <LINE>"
               .. kw("Body:", "lore") .. "the same for every form and every" .. kw("Rage", "rage") .. "level: "
               .. string.format("%g", WTAGarou.ShiftBaseSeconds(0)) .. " seconds at Resolve 0, "
               .. string.format("%g", WTAGarou.ShiftBaseSeconds(6)) .. " at Resolve 6, "
               .. string.format("%g", WTAGarou.ShiftBaseSeconds(10)) .. " at Resolve 10. Forced changes use the same time. <LINE>"
               .. kw("Moon:", "lore") .. "cuts body time up to 25% at night, half that by day. Cloud and fog weaken it. "
               .. "Unroofed outside or beside an exterior open door, empty doorway or uncovered window counts. "
               .. "Roofed porches block it; so does being deeper indoors. <LINE>"
               .. kw("Buffer:", "lore") .. "only" .. kw(crinos, "war") .. "has one. You may start the change up to six"
               .. kw("Rage", "rage") .. "short of the 55 it needs, or up to six over the 75 that holds you in (55 for a Metis); "
               .. "every point of distance adds one second, after the moon has had its say. Beyond the window the Rage refuses. "
               .. "The change still costs its usual 10. <LINE>" .. kw("Resolve", "lore") .. "widens that window by one"
               .. kw("Rage", "rage") .. "per level; the added time never passes six seconds. <LINE>"
               .. F(glabro) .. "and" .. F(hispo) .. "cost 20 and simply wait for it. Everything is read when the shift starts, not during it." },
        { title = "Resolve",
          body  = B .. kw("Resolve", "lore") .. "is the Garou skill of holding the Rage. It appears on the skills panel under Garou. <LINE>"
               .. kw("Training:", "lore") .. "each" .. kw("Resist", "action") .. "that stops a forced-change countdown trains it most. "
               .. "A completed shift of your own choosing adds a little, at most once a minute. Forced changes and cancelled shifts teach nothing. <LINE>"
               .. kw("From the start:", "lore") .. "the" .. kw(crinos, "war") .. "sprint knocks down the first three zombies in its way (four at lvl5, five at lvl8). <LINE>"
               .. kw("Level 1:", "lore") .. "the Q roar staggers nearby zombies; it hits harder at lvl6 and lvl10. <LINE>"
               .. kw("Level 2:", "lore") .. "a sprint smashes closed wooden doors. <LINE>"
               .. kw("Every level:", "lore") .. "the" .. kw(crinos, "war") .. "Rage buffer widens by one point, and every shift channels a little faster. <LINE> <LINE> "
               .. "Characters from before this update start at 0 and earn these back." },
        { title = "Clothes, Strip and Dress",
          body  = B .. " Beast forms tear whatever you wear." .. kw("Strip", "action") .. "takes it all off first,"
               .. kw("Dress", "action") .. "puts the same items back on from your bags or the floor nearby. "
               .. "Any form can dress again; the beast forms just tear it on the next shift. <LINE> <LINE> "
               .. "Hats and masks are dropped, but never damaged. "
               .. "Bags, jewelry, watches and held items are never dropped or damaged." },
        { title = "Wounds, silver and the Wyrm",
          body  = B .. F(crinos) .. "closes ordinary wounds in about 100 seconds;" .. F(hispo) .. "and" .. F(glabro) .. "take about 3 minutes 45 seconds. <LINE>"
               .. " Completed regeneration clears embedded glass and ordinary bullets, stitches and wound pain; no suturing is required for those healed wounds. <LINE>"
               .. kw("Wyrm Infection", "wyrm") .. "(a zombie bite) shows in your health panel"
               .. (purgeOn() and (" and is purged only by time in" .. F(crinos .. ":") .. "about " .. T.purgeMinutes(purge) .. " minutes for the whole infection, "
               .. "three times that in" .. F(hispo) .. "or" .. F(glabro .. ".") .. "Bites close on the same clock.")
                   or ". This server has the purge turned off, so no form clears it.") .. " <LINE> <LINE>"
               .. kw("Silver", "silver") .. "burns wherever it touches bare skin and stops your healing there until the burn heals. "
               .. "The health panel lists the" .. kw("Silver Burn", "silver") .. "parts." },
        { title = "Silver: the hunters' edge",
          body  = B .. " Humans brave enough to hunt you have real tools. All of it is craftable from a counter or table, no skill needed unless noted. <LINE> <LINE>"
               .. kw("Silver Fragments", "silver") .. "come from four pieces of silver jewellery and pliers, or one piece of silverware. A file turns one fragment into Silver Filings (20 uses). <LINE>"
               .. kw("Silver rounds:", "silver") .. "queued in bulk: a shell takes three filings uses and pliers; a bullet two uses, file and pliers. "
               .. "Load from the gun's context menu or reload radial, gun in hand; a gun holds silver or ordinary rounds, never both. A silver round burns the wound it makes, and one that stays in burns until pulled (pliers, tweezers, forceps). <LINE> You smell worked silver before you see it. <LINE>"
               .. kw("Forged silver:", "silver") .. "a metal melee weapon, two fragments, charcoal, hammer and tongs at a forge. Permanent. "
               .. "Needs the Blacksmith level it takes to forge that weapon in the first place." },
        { title = "Silver nitrate",
          body  = B .. kw("Silver nitrate:", "silver") .. "a quarter bag of fertilizer (two uses) or one cold pack, a car battery (destroyed), fragments and any empty glass vessel (jar, beaker, bottle, glass; nothing plastic), opened with a knife, screwdriver or pliers. "
               .. "The vessel comes back full of raw silver nitrate. Set it inside a lit campfire, barbecue or stove like a pot of tainted water and it finishes on its own. <LINE>"
               .. " Silver nitrate is a fluid: pour it between containers, and never drink it (it is poison, like bleach). A litre coats five metal melee weapons anywhere, no table needed (hammers and kitchen steel included); the vessel stays, empty when the last coat is poured. "
               .. "A coat eats 10% of the weapon's condition, burns for twelve landed hits, then wears off; hover the weapon to see the hits left. Wear gloves: a charged coat burns a bare Garou hand too. <LINE>"
               .. " Silver in a vessel does not burn: anyone can carry it. Silver rounds inside a gun do not burn either. Held or worn silver still does." },
        { title = "Silver: traps",
          body  = B .. kw("Scattered silver:", "silver") .. "right-click a floor square, or the item itself, to scatter one unit of Silver Fragments or five uses of filings there. "
               .. "It burns bare feet and paws and the pieces work their way in, stopping healing until they are pulled; shoes save Homid and Glabro, and beast forms cannot wear shoes. Anyone can pick a tile up again: right-click its square, Pick up scattered silver (bare Garou hands burn). It is a floor mark, not loot: the ground window and the furniture pick-up tool never list it. <LINE> <LINE>"
               .. kw("Silver smoke bomb:", "silver") .. "pack ten filings uses into a vanilla Smoke Bomb. Throw it like the ordinary one. "
               .. "A Garou in the smoke takes a silver burn to the face, can barely see through the stinging silver haze, gains Rage and coughs; healing there waits until the burn heals. Only a gas mask with a filter keeps the dust out. Humans breathe it like plain smoke." },
    }
    for _, pg in ipairs(pages) do
        pg.body = WTAGarou.Rich.tidy(pg.body)
    end
    return pages
end

-- 0.5.4: the Cursed Werewolf guide. Same window, its own pages. The
-- clothes and silver pages are copied from the Garou guide.
function T.buildCursedPages()
    local homid, _, crinos, hispo, lupus = names()
    local kw = T.kw
    local B = T.BODY_RGB
    local function F(name) return kw(name, name == crinos and "war" or "form") end
    local C = WTAGarou.Cursed or {}
    local fill = math.floor(100 / (C.MOON_GAIN_PER_SECOND or (100 / 30)) + 0.5)
    local countdown = (WTAGarou.Rage and WTAGarou.Rage.FORCE_CRINOS_SECONDS) or 10
    local W = WTAGarou.WyrmInfection or {}
    local purge = (WTAGarou.PurgeSeconds and WTAGarou.PurgeSeconds("Crinos")) or (W.PURGE_SECONDS or {}).Crinos or 300
    local S = WTAGarou.Settings or {}
    local spreads = S.AllowTransmission and S.AllowTransmission()
    local pact = S.AllowPact and S.AllowPact()
    local water = S.AllowWaterCurse and S.AllowWaterCurse()
    local chance = S.BiteChance and S.BiteChance() or 25
    local cursedLoreLine = ""
    if pact and water then
        cursedLoreLine = " <LINE> <LINE> Humans can also catch the curse through Selene's pact under bright moonlight, or by drinking tainted natural water under the moon."
    elseif pact then
        cursedLoreLine = " <LINE> <LINE> Humans can also catch the curse through Selene's pact under bright moonlight."
    elseif water then
        cursedLoreLine = " <LINE> <LINE> Humans can also catch the curse by drinking tainted natural water under bright moonlight."
    end
    local biteBody
    if spreads then
        biteBody = B .. " In" .. F(crinos .. ",") .. F(hispo) .. "or" .. F(lupus) .. "an attack that wounds another player has a "
            .. tostring(chance) .. "% chance to be a bite (the host sets this). It works like a zombie bite, but it carries "
            .. "the curse instead of the Knox virus. <LINE> <LINE> "
            .. "The victim feels nothing at first. The curse grows over about as long as the Knox virus takes to kill: "
            .. "the moon's pull on their" .. kw("Rage", "rage") .. "starts at nothing and builds to full. "
            .. "It shows itself when it is complete, or at their first change, whichever comes first. <LINE> <LINE> "
            .. "Garou werewolves never catch it and never pass it on." .. cursedLoreLine
    else
        biteBody = B .. " On this server the curse does not spread through bites: your bite is only a wound. "
            .. "Garou werewolves never catch it and never pass it on." .. cursedLoreLine
    end
    -- 0.5.5: human-form descent and the static change time.
    local D = C.DESCENT or {}
    local shiftSeconds = WTAGarou.ShiftBaseSeconds(0)
    local descentText
    if C.DESCENT_MODE == "constant" then
        descentText = "In human form your" .. kw("Rage", "rage") .. "always falls a little (" .. tostring(D.CONSTANT_PER_SECOND or 0.05)
            .. " a second). Outside under the moon you hardly notice; a minute or two indoors takes it from 100 to 95."
    else
        descentText = "In human form your" .. kw("Rage", "rage") .. "falls once you have been out of the moon for "
            .. tostring(D.DELAY_SECONDS or 6) .. " seconds (indoors, in daylight, or in light too weak to count), slowly at first. "
            .. tostring(D.HALT_SECONDS or 2) .. " seconds back in the moon stop it, and the wait starts over."
    end
    local pages = {
        { title = "Thou art cursed",
          body  = "<RGB:0.9,0.85,0.7> You bear the curse of the werewolf. It is not a gift, and it does not obey you. <LINE> <LINE> "
               .. B .. " Moonlight fills you with" .. kw("Rage.", "rage") .. "At 100 the beast takes you. "
               .. "When the Rage runs out you revert to human. <LINE> <LINE> "
               .. "The Rage panel (top left) lists your forms on the left and"
               .. kw("Strip,", "action") .. kw("Dress,", "action") .. kw("Howl,", "action") .. kw("Resist,", "action")
               .. "this" .. kw("Guide", "action") .. "and" .. kw("Startup", "action")
               .. "on the right. Hover any button for details." },
        { title = "Who you are",
          body  = B .. " The" .. kw("Startup", "action") .. "panel asks for one thing: your" .. kw("coat,", "lore")
               .. "the fur colour of your beast forms. It locks once confirmed. <LINE> <LINE> "
               .. "You were born human and always return to" .. F(homid .. ".") .. "There is no baseline" .. kw("Rage", "rage")
               .. "to choose: the curse has none. <LINE> <LINE> "
               .. "Wolf Gear (black or camo harness and bags) and the" .. F(crinos) .. "tail and legs can be changed any time." },
        { title = "The moon",
          body  = B .. " Your" .. kw("Rage", "rage") .. "comes only from moonlight on your skin. Fear, pain, fighting and howling do nothing to it. <LINE> <LINE> "
               .. "Moonlight reaches you under open sky, or beside an exterior open door, empty doorway or uncovered window. "
               .. "Roofed porches block it; so does being deeper indoors. A fuller moon is stronger; cloud and fog weaken it; daylight gives nothing. <LINE> <LINE> "
               .. "Under a clear full moon in the dead of night,"
               .. kw("Rage", "rage") .. "goes from 0 to 100 in about " .. tostring(fill) .. " seconds. <LINE> <LINE> "
               .. descentText },
        { title = "The change",
          body  = B .. " At 100" .. kw("Rage", "rage") .. "a " .. tostring(countdown) .. "-second countdown starts, then you are forced into the form you picked. <LINE> <LINE> "
               .. "Pick it on the Rage panel or the radial:" .. F(crinos .. ",") .. F(hispo) .. "or" .. F(lupus .. ".")
               .. "A gold border marks your choice;" .. F(crinos) .. "until you pick. "
               .. "The buttons only choose. You cannot change at will. Every change, into the beast and back, takes " .. string.format("%g", shiftSeconds) .. " seconds, less as Resolve grows. <LINE> <LINE> "
               .. kw("Strip", "action") .. "before the countdown ends if you want to keep your clothes. <LINE> <LINE> "
               .. kw("Resist", "action") .. "(panel button, radial slice or a key you bind) stops the countdown. Every"
               .. kw("Resist", "action") .. "makes the next countdown shorter, and the urge comes back after a while "
               .. "for as long as" .. kw("Rage", "rage") .. "stays over 95. Resisting buys time; get out of the moon while you do, "
               .. "and the Rage falls under 95 and lets you go." },
        { title = "Getting your body back",
          body  = B .. " The beast burns" .. kw("Rage:", "rage") .. F(crinos) .. "1 a second, one more each 90 seconds you hold it;"
               .. F(hispo) .. "and" .. F(lupus) .. "1 a second. At 0 you return to" .. F(homid .. ".") .. "<LINE> <LINE> "
               .. "The moon keeps refilling it. Under a clear full moon it fills faster than the beast burns it, "
               .. "so you stay changed until you get under a roof, the clouds roll in, or the moon sets." },
        { title = "Three beasts",
          body  = B .. F(crinos .. ":") .. "the war form. +1 melee damage per hit, shrugs off most flinches, keeps its thumbs for tools, doors and melee. With"
               .. kw("Resolve", "lore") .. "its sprint knocks zombies down, its Q roar staggers them, and it smashes wooden doors. <LINE>"
               .. F(hispo .. ":") .. "the dire wolf. Fast, tough, wears its bags as saddlebags. <LINE>"
               .. F(lupus .. ":") .. "a true wolf. Quiet, quick, harmless-looking. <LINE> <LINE> "
               .. F(hispo) .. "and" .. F(lupus) .. "have no hands: one item in the jaws, no firearms, crafting, building or mechanics. "
               .. F(crinos) .. "and" .. F(hispo) .. "are too big for a car seat. Beast forms tear out of clothes and cannot wear shoes." },
        { title = "Resolve",
          body  = B .. kw("Resolve", "lore") .. "is the skill of holding the beast back. It appears on the skills panel under Garou. <LINE>"
               .. kw("Training:", "lore") .. "only" .. kw("Resist", "action") .. "trains it; every third resist in a row gives the most XP. "
               .. "Forced changes teach nothing. <LINE>"
               .. kw("Every level:", "lore") .. "each" .. kw("Resist", "action") .. "shortens the next countdown by less, "
               .. "and the beast forms burn" .. kw("Rage", "rage") .. "1% faster, so the curse lets go sooner. <LINE>"
               .. kw("From the start:", "lore") .. "the" .. kw(crinos, "war") .. "sprint knocks down the first three zombies in its way (four at lvl5, five at lvl8). <LINE>"
               .. kw("Level 1:", "lore") .. "the Q roar staggers nearby zombies; it hits harder at lvl6 and lvl10. <LINE>"
               .. kw("Level 2:", "lore") .. "a sprint smashes closed wooden doors (12" .. kw("Rage,", "rage") .. "18 if locked, plus stamina)." },
        { title = "The bite", body = biteBody },
        { title = "Wounds and silver",
          body  = B .. F(crinos) .. "closes ordinary wounds in about 100 seconds;" .. F(hispo) .. "takes about 3 minutes 45 seconds. "
               .. "Completed regeneration clears embedded glass and ordinary bullets, stitches and wound pain. <LINE> <LINE> "
               .. "A zombie bite shows as" .. kw("Wyrm Infection", "wyrm") .. "in your health panel."
               .. (purgeOn() and (" Time in" .. F(crinos) .. "purges it in about " .. T.purgeMinutes(purge) .. " minutes, three times that in" .. F(hispo .. "."))
                   or " This server has the purge turned off, so no form clears it.") .. " <LINE> <LINE> "
               .. kw("Silver", "silver") .. "burns wherever it touches bare skin and stops your healing there until the burn heals. "
               .. "The next pages are the hunters' silver, the same tools that hunt every werewolf." },
    }
    for _, pg in ipairs(pages) do pg.body = WTAGarou.Rich.tidy(pg.body) end
    -- Shared with the Garou guide: clothes and the three silver pages
    -- (the traps page drops its Glabro mention).
    local shared = { ["Clothes, Strip and Dress"] = 1, ["Silver: the hunters' edge"] = 2, ["Silver nitrate"] = 3, ["Silver: traps"] = 4 }
    local copies = {}
    for _, pg in ipairs(T.buildPages()) do
        if shared[pg.title] then
            -- No Glabro for the cursed: shoes only help the human form.
            local body = pg.body:gsub("shoes save Homid and Glabro,", "shoes save your human feet,")
            copies[shared[pg.title]] = { title = pg.title, body = body }
        end
    end
    table.insert(pages, 7, copies[1])
    for i = 2, 4 do if copies[i] then pages[#pages + 1] = copies[i] end end
    return pages
end

-- 0.5.5: the Hunter's Guide, for players without a werewolf trait. Each
-- part follows the sandbox settings: born werewolves if the Garou trait is
-- allowed, cursed werewolves and their bite if the cursed trait is, and the
-- silver pages whenever either is. No pages when both are off.
function T.buildHunterPages()
    local S = WTAGarou.Settings or {}
    local garou = S.AllowGarou == nil or S.AllowGarou()
    local cursed = S.AllowCursed == nil or S.AllowCursed()
    if not garou and not cursed then return {} end
    local spreads = cursed and S.AllowTransmission and S.AllowTransmission() or false
    local chance = S.BiteChance and S.BiteChance() or 25
    local homid, glabro, crinos, hispo, lupus = names()
    local kw = T.kw
    local B = T.BODY_RGB
    local function F(name) return kw(name, name == crinos and "war" or "form") end
    local kinds
    if garou and cursed then kinds = "two kinds of werewolf: born werewolves (Garou) and cursed werewolves"
    elseif garou then kinds = "one kind of werewolf: born werewolves (Garou)"
    else kinds = "one kind of werewolf: cursed werewolves" end
    local pages = {
        { title = "Werewolves",
          body  = "<RGB:0.9,0.85,0.7> Some survivors are not what they seem. <LINE> <LINE> "
               .. B .. " This world has " .. kinds .. ". They look human until they change. "
               .. "In beast form they hit hard, run fast and heal ordinary wounds in minutes. <LINE> <LINE> "
               .. kw("Silver", "silver") .. "is what hurts them: it burns their skin and stops their healing where it lands. "
               .. "The last pages show how to make it." },
    }
    if garou then
        pages[#pages + 1] = { title = "Born werewolves",
          body  = B .. " Garou are born werewolves. They change when they choose, in any of five forms:"
               .. F(homid .. ",") .. F(glabro .. ",") .. F(crinos .. ",") .. F(hispo) .. "and" .. F(lupus .. ".") .. "<LINE> <LINE> "
               .. F(glabro) .. "is a big, hairy human that keeps its clothes on. " .. F(crinos) .. "is the towering war form. "
               .. F(hispo) .. "is a dire wolf; " .. F(lupus) .. "passes for an ordinary wolf. <LINE> <LINE> "
               .. "Their" .. kw("Rage", "rage") .. "rises with fear, pain and the moon; when it peaks they can be forced into "
               .. F(crinos .. ".") .. "A Garou never passes the curse on." }
    end
    if cursed then
        pages[#pages + 1] = { title = "Cursed werewolves",
          body  = B .. " Cursed werewolves were human once. They cannot change at will: moonlight fills their"
               .. kw("Rage,", "rage") .. "and at 100 the beast takes them, as" .. F(crinos .. ",") .. F(hispo) .. "or" .. F(lupus .. ".") .. "<LINE> <LINE> "
               .. "Under a roof, in daylight or under heavy cloud, the Rage runs out and they return to human. "
               .. "A cursed werewolf you meet at night may be fighting it as hard as you are. <LINE> <LINE> "
               .. "The moon is their warning sign: a clear full moon in the dead of night is the worst time to be near one." }
        local pact = S.AllowPact and S.AllowPact()
        local water = S.AllowWaterCurse and S.AllowWaterCurse()
        local loreLine = ""
        if pact and water then
            loreLine = " <LINE> <LINE> Old stories also warn against drinking foul ground water under a bright moon, and speak of Selene's pact, offered to the dying."
        elseif pact then
            loreLine = " <LINE> <LINE> Old stories also speak of Selene's pact, offered under bright moonlight to the dying."
        elseif water then
            loreLine = " <LINE> <LINE> Old stories also warn against drinking foul ground water under a bright moon."
        end
        local biteBody
        if spreads then
            biteBody = B .. " A cursed werewolf in beast form can pass the curse on. Each attack that wounds you has a "
                .. tostring(chance) .. " percent chance to be a bite (the host sets this). It is treated like a zombie bite, "
                .. "but it carries the curse instead of the Knox virus. <LINE> <LINE> "
                .. "You feel nothing at first. The curse grows over about as long as the Knox virus takes to kill, "
                .. "and shows itself when it is complete or at your first change. Then you are a cursed werewolf. <LINE> <LINE> "
                .. "Born werewolves (Garou) never pass it on." .. loreLine
        else
            biteBody = B .. " On this server the curse does not spread through bites: a cursed werewolf's bite is only a wound." .. loreLine
        end
        pages[#pages + 1] = { title = "The bite", body = biteBody }
    end
    for _, pg in ipairs(pages) do pg.body = WTAGarou.Rich.tidy(pg.body) end
    -- The three silver pages from the Garou guide, told to the hunter.
    local swaps = {
        ["Silver: the hunters' edge"] = {
            { "Humans brave enough to hunt you have real tools.", "These are the hunter's tools." },
            { "You smell worked silver before you see it.", "A werewolf smells worked silver before it sees it." },
        },
        ["Silver nitrate"] = {
            { "Wear gloves: a charged coat burns a bare Garou hand too.", "A charged coat burns a werewolf's bare hand." },
        },
        ["Silver: traps"] = {
            { "shoes save Homid and Glabro, and beast forms cannot wear shoes.", "shoes protect a werewolf in human form, and beast forms cannot wear shoes." },
            { "(bare Garou hands burn)", "(bare werewolf hands burn)" },
            { "A Garou in the smoke", "A werewolf in the smoke" },
        },
    }
    local order = { "Silver: the hunters' edge", "Silver nitrate", "Silver: traps" }
    local found = {}
    for _, pg in ipairs(T.buildPages()) do
        if swaps[pg.title] then
            local body = pg.body
            for _, sw in ipairs(swaps[pg.title]) do
                local a, b = string.find(body, sw[1], 1, true)
                if a then body = string.sub(body, 1, a - 1) .. sw[2] .. string.sub(body, b + 1) end
            end
            found[pg.title] = { title = pg.title, body = body }
        end
    end
    for _, title in ipairs(order) do if found[title] then pages[#pages + 1] = found[title] end end
    return pages
end

-- kind: "cursed", "human" (0.5.5: the Hunter's Guide, also for a hidden
-- cursed bite) or nil (Garou). A player picks the kind from the character.
function T.kindFor(player)
    if not player then return nil end
    local ok, kind = pcall(function()
        if WTAGarou.IsCursed and WTAGarou.IsCursed(player) then return "cursed" end
        if WTAGarou.ShowWerewolfUI and WTAGarou.ShowWerewolfUI(player) then return nil end
        return "human"
    end)
    if ok then return kind end
    return nil
end
function T.pages(kind)
    if kind == "cursed" then
        T.CURSED_PAGES = T.CURSED_PAGES or T.buildCursedPages()
        return T.CURSED_PAGES
    end
    -- Built every time: it follows the live sandbox settings.
    if kind == "human" then return T.buildHunterPages() end
    T.PAGES = T.PAGES or T.buildPages()
    return T.PAGES
end
T.CURSED_SEEN_FILE = "WTAGarou_cursed_tutorial.txt"
T.CURSED_SEEN_KEY  = "WTAGarou_CursedTutorialSeen"
T.HUNTER_SEEN_FILE = "WTAGarou_hunter_tutorial.txt"
T.HUNTER_SEEN_KEY  = "WTAGarou_HunterTutorialSeen"
local function seenFile(kind)
    if kind == "cursed" then return T.CURSED_SEEN_FILE end
    if kind == "human" then return T.HUNTER_SEEN_FILE end
    return T.SEEN_FILE
end
local function seenKey(kind)
    if kind == "cursed" then return T.CURSED_SEEN_KEY end
    if kind == "human" then return T.HUNTER_SEEN_KEY end
    return T.SEEN_KEY
end

-- ---------------------------------------------------------------------------
-- "Don't show again" persistence.
function T.fileSeen(kind)
    if not getFileReader then return false end
    local ok, seen = pcall(function()
        local r = getFileReader(seenFile(kind), false)
        if not r then return false end
        local line, found = r:readLine(), false
        while line do
            if tostring(line):find("seen=1", 1, true) then found = true end
            line = r:readLine()
        end
        r:close()
        return found
    end)
    return ok and seen or false
end

function T.setSeen(player, seen, kind)
    kind = kind or T.kindFor(player)
    if player and player.getModData then
        pcall(function() player:getModData()[seenKey(kind)] = seen and true or nil end)
    end
    if getFileWriter then
        pcall(function()
            local w = getFileWriter(seenFile(kind), true, false)
            if w then w:write(seen and "seen=1" or "seen=0"); w:close() end
        end)
    end
end

function T.hasSeen(player, kind)
    kind = kind or T.kindFor(player)
    if player and player.getModData then
        local ok, v = pcall(function() return player:getModData()[seenKey(kind)] end)
        if ok and v then return true end
    end
    return T.fileSeen(kind)
end

function T.shouldAutoShow(player)
    if not T.ENABLED or not player then return false end
    local kind = T.kindFor(player)
    -- 0.5.5: humans (and a hidden cursed bite) get the Hunter's Guide once,
    -- when the sandbox allows any werewolf at all.
    if kind == "human" then return #T.pages("human") > 0 and not T.hasSeen(player, "human") end
    if WTAGarou.HasGarouTrait and not WTAGarou.HasGarouTrait(player) then return false end
    if WTAGarou.ShowWerewolfUI and not WTAGarou.ShowWerewolfUI(player) then return false end   -- hidden curse
    return not T.hasSeen(player, kind)
end

-- ---------------------------------------------------------------------------
-- Window.
WTAGarouTutorial = ISCollapsableWindow and ISCollapsableWindow:derive("WTAGarouTutorial") or nil

function T.guideName(kind)
    if kind == "cursed" then return "Cursed Werewolf Guide" end
    if kind == "human" then return "Hunter's Guide" end
    return "Werewolf Guide"
end
function T.pageTitle(index, total, title, kind)
    return string.format("%s  %d/%d  -  %s", T.guideName(kind), index, total, title)
end

if WTAGarouTutorial then
    function WTAGarouTutorial:new(x, y, player)
        local o = ISCollapsableWindow.new(self, x, y, T.WIDTH, T.HEIGHT)
        o.player          = player
        o.kind            = T.kindFor(player)
        o.page            = 1
        o.backgroundColor = { r = 0, g = 0, b = 0, a = 0.8 }
        o.borderColor     = { r = 0.45, g = 0.35, b = 0.2, a = 1 }
        o.resizable       = false
        o.drawFrame       = true
        o:setTitle("Werewolf Guide")
        return o
    end

    function WTAGarouTutorial:createChildren()
        ISCollapsableWindow.createChildren(self)
        local top, pad = self:titleBarHeight(), 10
        local btnH, btnW = 22, 80
        local textH = self.height - top - pad * 3 - btnH
        self.text = ISRichTextPanel:new(pad, top + pad, self.width - pad * 2, textH)
        self.text:initialise()
        self.text.autosetheight = false
        self.text.clip = true
        self.text.background = false
        self:addChild(self.text)

        local y = self.height - pad - btnH
        self.backBtn = ISButton:new(pad, y, btnW, btnH, "< Back", self, WTAGarouTutorial.onBack)
        self.backBtn:initialise(); self:addChild(self.backBtn)
        self.nextBtn = ISButton:new(pad + btnW + 6, y, btnW, btnH, "Next >", self, WTAGarouTutorial.onNext)
        self.nextBtn:initialise(); self:addChild(self.nextBtn)
        self.closeBtn = ISButton:new(self.width - pad - btnW, y, btnW, btnH, "Close", self, WTAGarouTutorial.onClose)
        self.closeBtn:initialise(); self:addChild(self.closeBtn)

        self.tick = ISTickBox:new(pad + (btnW + 6) * 2 + 8, y + 2, 160, btnH - 4, "", self, WTAGarouTutorial.onTick)
        self.tick:initialise()
        self.tick:addOption("Don't show again")
        self.tick:setSelected(1, T.hasSeen(self.player, self.kind))
        self:addChild(self.tick)
        self:showPage(1)
    end

    function WTAGarouTutorial:showPage(index)
        local pages = T.pages(self.kind)
        self.page = math.max(1, math.min(#pages, index))
        local p = pages[self.page]
        self:setTitle(T.pageTitle(self.page, #pages, p.title, self.kind))
        self.text:setText(p.body)
        self.text:paginate()
        if self.backBtn then self.backBtn:setEnable(self.page > 1) end
        if self.nextBtn then self.nextBtn:setEnable(self.page < #pages) end
    end

    function WTAGarouTutorial:onBack() self:showPage(self.page - 1) end
    function WTAGarouTutorial:onNext() self:showPage(self.page + 1) end
    function WTAGarouTutorial:onTick(index, selected) T.setSeen(self.player, selected and true or false, self.kind) end
    function WTAGarouTutorial:onClose() T.close() end
end

function T.open(player)
    player = player or (getSpecificPlayer and getSpecificPlayer(0)) or nil
    if not WTAGarouTutorial then return nil end
    -- 0.5.4: reopen as the other guide if the character's kind changed.
    if T.instance and T.instance.kind ~= T.kindFor(player) then T.close() end
    -- 0.5.5: nothing to show (a human on a server with no werewolves).
    if #T.pages(T.kindFor(player)) == 0 then return nil end
    if T.instance then T.instance:showPage(1); T.instance:setVisible(true); T.instance:addToUIManager(); return T.instance end
    local sw = getCore and getCore():getScreenWidth() or 1280
    local sh = getCore and getCore():getScreenHeight() or 720
    local win = WTAGarouTutorial:new(math.floor((sw - T.WIDTH) / 2), math.floor((sh - T.HEIGHT) / 2), player)
    win:initialise()
    win:addToUIManager()
    T.instance = win
    return win
end

function T.close()
    if T.instance then
        T.instance:setVisible(false)
        T.instance:removeFromUIManager()
        T.instance = nil
    end
end

function T.maybeShow(player)
    if T.shouldAutoShow(player) then return T.open(player) ~= nil end
    return false
end

if Events and Events.OnCreatePlayer then
    Events.OnCreatePlayer.Add(function(_index, player)
        if not T.shouldAutoShow(player) then return end
        -- One tick later: the Garou panel and UI manager are up by then.
        local function once()
            Events.OnTick.Remove(once)
            T.maybeShow(player)
        end
        Events.OnTick.Add(once)
    end)
end
