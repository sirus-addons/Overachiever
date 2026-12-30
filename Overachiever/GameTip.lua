local L = OVERACHIEVER_STRINGS
local OVERACHIEVER_ACHID = OVERACHIEVER_ACHID
local GetStatistic = GetStatistic

local AchievementIcon = "Interface\\AddOns\\Overachiever\\AchShield"
local tooltip_complete = { r = 0.2, g = 0.5, b = 0.2 }
local tooltip_incomplete = { r = 1, g = 0.1, b = 0.1 }

local CriteriaIndex = {}

local function isCriteria(achID, name)
  local index = CriteriaIndex[achID]
  if (not index) then
    index = {}
    for i=1,GetAchievementNumCriteria(achID) do
      local n = GetAchievementCriteriaInfo(achID, i)
      if (n and not index[n]) then  index[n] = i;  end
    end
    CriteriaIndex[achID] = index
  end
  local i = index[name]
  if (i) then
    local _, _, complete = GetAchievementCriteriaInfo(achID, i)
    return true, complete
  end
end

Overachiever.IsCriteria = isCriteria

local lastreminder = 0
local SharedMedia = LibStub:GetLibrary("LibSharedMedia-3.0")

local function PlayReminder()
  if (Overachiever_Settings.SoundAchIncomplete ~= 0 and time() >= lastreminder + 15) then
    local sound = SharedMedia:Fetch("sound", Overachiever_Settings.SoundAchIncomplete)
    if (sound) then
      PlaySoundFile(sound)
      lastreminder = time()
    end
  end
end


Overachiever.RecentReminders = {}  -- Used by Tabs module
local RecentReminders = Overachiever.RecentReminders

function Overachiever.RecentReminders_Check()
  local earliest = time() - 120  -- Allow reminders from up to 2 minutes ago
  for id,t in pairs(RecentReminders) do
    if (t < earliest) then
      RecentReminders[id] = nil
    end
  end
end

function Overachiever.GetDifficulty()
  local inInstance = IsInInstance()
  if (inInstance) then
  -- Returns: <instance type ("pvp"/"arena"/"party"/"raid")>, <Heroic?>, <25-player Raid?>, <Heroic Raid?>
  --   If in a raid, the "Heroic Raid?" return will match the "Heroic?" return. Otherwise, it will be nil (actually
  --   no return). Matching is done in order to simplify handling return values so special logic in determining
  --   which return means what is less likely: If in an instance, the "Heroic Raid?" return will always say whether
  --   you're in a heroic raid and the "Heroic?" return will always say whether you're in a heroic instance (raid or
  --   or otherwise).
    local _, itype, diff, _, maxPlayers = GetInstanceInfo()
    if (itype == "raid") then
      local heroic = diff == 5 or diff == 6
      return itype, heroic, (maxPlayers == 25 or diff == 4 or diff == 6), heroic
    end
    return itype, diff == 2, false
  else
  -- Returns: false, <Dungeon set as Heroic?>, <Raid set for 25 players?>, <Raid set as Heroic?>
    local d = GetDungeonDifficultyID()
    local r = GetRaidDifficultyID()
    return false, d == 2, (r == 4 or r == 6), (r == 5 or r == 6)
  end
end


-- UNIT TOOLTIP HOOK
----------------------

local CritterAch = {
  LoveCritters = { "CritterTip_loved", L.ACH_LOVECRITTERS_COMPLETE, L.ACH_LOVECRITTERS_INCOMPLETE },
  LoveCritters2 = { "CritterTip_loved", L.ACH_LOVECRITTERS_COMPLETE, L.ACH_LOVECRITTERS_INCOMPLETE },
  PestControl = { "CritterTip_killed", L.KILL_COMPLETE, L.KILL_INCOMPLETE },
};

local function CritterCheck(ach, name)
  local id = OVERACHIEVER_ACHID[ach]
  if (select(4, GetAchievementInfo(id))) then
    CritterAch[ach] = nil;
    return;
  end
  local isCrit, complete = isCriteria(id, name)
  if (isCrit) then
    return id, complete and CritterAch[ach][2] or CritterAch[ach][3], complete
  end
end

local RaceClassAch = {
  FistfulOfLove = { "FistfulOfLove_petals", L.ACH_FISTFULOFLOVE_COMPLETE, L.ACH_FISTFULOFLOVE_INCOMPLETE,
    { "Gnome WARLOCK", "Orc DEATHKNIGHT", "Human DEATHKNIGHT", "NightElf PRIEST", "Orc SHAMAN", "Tauren DRUID",
      "Scourge WARRIOR", "Troll ROGUE", "BloodElf MAGE", "Draenei PALADIN", "Dwarf HUNTER" }
  },
  LetItSnow = { "LetItSnow_flaked", L.ACH_LETITSNOW_COMPLETE, L.ACH_LETITSNOW_INCOMPLETE,
    { "Orc DEATHKNIGHT", "Human WARRIOR", "Tauren SHAMAN", "NightElf DRUID", "Scourge ROGUE", "Troll HUNTER",
      "Gnome MAGE", "Dwarf PALADIN", "BloodElf WARLOCK", "Draenei PRIEST" }
  },
  CheckYourHead = { "CheckYourHead_pumpkin", L.ACH_CHECKYOURHEAD_COMPLETE, L.ACH_CHECKYOURHEAD_INCOMPLETE,
    { "Gnome", "BloodElf", "Draenei", "Dwarf", "Human", "NightElf", "Orc", "Tauren", "Troll", "Scourge" }, true
  },
  TurkeyLurkey = { "TurkeyLurkey_feathered", L.ACH_TURKEYLURKEY_COMPLETE, L.ACH_TURKEYLURKEY_INCOMPLETE,
    { "BloodElf ROGUE", "Dwarf ROGUE", "Gnome ROGUE", "Human ROGUE", "NightElf ROGUE", "Orc ROGUE", "Troll ROGUE",
      "Scourge ROGUE" }
  },
  BunnyMaker = { "BunnyMaker_eared", L.ACH_BUNNYMAKER_COMPLETE, L.ACH_BUNNYMAKER_INCOMPLETE,
    { "BloodElf", "Draenei", "Dwarf", "Gnome", "Human", "NightElf", "Orc", "Tauren", "Troll", "Scourge" }, true,
    function(unit)
      if (UnitSex(unit) == 3) then
        local level = UnitLevel(unit)
        if (level >= 18 or level == -1) then  return true;  end
        -- Assumes that players 10 or more levels higher than you are at least level 18. (Though that's not necessarily
        -- the case, they generally would be.)
      end
    end
  },
};

local function RaceClassCheck(ach, tab, raceclass, race, unit)
  local id = OVERACHIEVER_ACHID[ach]
  if (select(4, GetAchievementInfo(id))) then
    RaceClassAch[ach] = nil;
    return;
  end
  local func = tab[6]
  if (func and not func(unit)) then  return;  end
  local text = tab[5] and race or raceclass
  for i,c in ipairs(tab[4]) do
    if (c == text and i <= GetAchievementNumCriteria(id)) then
      local _, _, complete = GetAchievementCriteriaInfo(id, i)
      return id, complete and tab[2] or tab[3], complete
    end
  end
end

function Overachiever.ExamineSetUnit(tooltip)
  tooltip = tooltip or GameTooltip  -- Workaround since another addon is known to break this
  local name, unit = tooltip:GetUnit()
  if (not unit) then  return;  end
  local id, text, complete, needtipshow

  if (UnitIsPlayer(unit)) then
    local _, r, c = UnitRace(unit)
    _, c = UnitClass(unit)
    if (r and c) then
      local raceclass = r.." "..c
      for key,tab in pairs(RaceClassAch) do
        if (Overachiever_Settings[ tab[1] ]) then
          id, text, complete = RaceClassCheck(key, tab, raceclass, r, unit)
          if (text) then
            local r, g, b
            if (complete) then
              r, g, b = tooltip_complete.r, tooltip_complete.g, tooltip_complete.b
            else
              r, g, b = tooltip_incomplete.r, tooltip_incomplete.g, tooltip_incomplete.b
              PlayReminder()
              RecentReminders[id] = time()
            end
            tooltip:AddLine(text, r, g, b)
            tooltip:AddTexture(AchievementIcon)
            needtipshow = true
          end
        end
      end
    end

  elseif (name) then
    if (UnitCreatureType(unit) == L.CRITTER) then
      local added = {}
      for key,tab in pairs(CritterAch) do
        if (Overachiever_Settings[ tab[1] ]) then
          id, text, complete = CritterCheck(key, name)
          if (text) then
            local r, g, b
            if (complete) then
              r, g, b = tooltip_complete.r, tooltip_complete.g, tooltip_complete.b
            else
              r, g, b = tooltip_incomplete.r, tooltip_incomplete.g, tooltip_incomplete.b
              PlayReminder()
              RecentReminders[id] = time()
            end
            if (not added[text]) then
              added[text] = true
              tooltip:AddLine(text, r, g, b)
              tooltip:AddTexture(AchievementIcon)
              needtipshow = true
            end
          end
        end
      end

    elseif (Overachiever_Settings.CreatureTip_killed and UnitCanAttack("player", unit)) then
      local unitID = UnitGUID(unit)
      local npc = unitID and (C_GUID.IsCreature(unitID) or C_GUID.IsVehicle(unitID)) and C_GUID.GetObjectID(unitID)
      local tab = npc and Overachiever.AchLookup_kill and Overachiever.AchLookup_kill[npc]
      if (tab) then
        local num, numincomplete, potential, _, achcom, c, t = 0, 0
        for i = 1, #tab, 2 do
          id = tab[i]
          _, _, _, achcom = GetAchievementInfo(id)
          if (not achcom) then
            num = num + 1
            _, _, c = GetAchievementCriteriaInfo(id, tab[i+1])
            if (not c) then
              numincomplete = numincomplete + 1
              potential = potential or {}
              potential[id] = tab[i+1]
            end
          end
        end

        if (num > 0) then
          if (numincomplete > 0) then
            local instype, heroic, twentyfive = Overachiever.GetDifficulty()
            if (instype) then
              local cat, t
              for id, crit in pairs(potential) do
                cat = GetAchievementCategory(id)
                if ((not heroic and (OVERACHIEVER_CATEGORY_HEROIC[cat] or (OVERACHIEVER_HEROIC_CRITERIA[id] and OVERACHIEVER_HEROIC_CRITERIA[id][crit])))
		    or (not twentyfive and OVERACHIEVER_CATEGORY_25[cat])) then
                  numincomplete = numincomplete - 1
                else
                  t = t or time()
                  RecentReminders[id] = t
                end
              end
            end
          end

          local r, g, b
          if (numincomplete <= 0) then
            text = L.KILL_COMPLETE
            r, g, b = tooltip_complete.r, tooltip_complete.g, tooltip_complete.b
          else
            text = L.KILL_INCOMPLETE
            r, g, b = tooltip_incomplete.r, tooltip_incomplete.g, tooltip_incomplete.b
            PlayReminder()
          end
          tooltip:AddLine(text, r, g, b)
          tooltip:AddTexture(AchievementIcon)
          needtipshow = true
        end
      end
    end
  end

  if (needtipshow) then  tooltip:Show();  end
end


-- WORLD OBJECT TOOLTIP HOOK
------------------------------

local WorldObjAch = {
  WellRead = { "WellReadTip_read", L.ACH_WELLREAD_COMPLETE, L.ACH_WELLREAD_INCOMPLETE },
  HigherLearning = { "WellReadTip_read", L.ACH_WELLREAD_COMPLETE, L.ACH_WELLREAD_INCOMPLETE },
  Scavenger = { "AnglerTip_fished", L.ACH_ANGLER_COMPLETE, L.ACH_ANGLER_INCOMPLETE, true },
  OutlandAngler = { "AnglerTip_fished", L.ACH_ANGLER_COMPLETE, L.ACH_ANGLER_INCOMPLETE, true },
  NorthrendAngler = { "AnglerTip_fished", L.ACH_ANGLER_COMPLETE, L.ACH_ANGLER_INCOMPLETE, true },
};

local function WorldObjCheck(ach, text)
  local id = OVERACHIEVER_ACHID[ach]
  if (select(4, GetAchievementInfo(id))) then
    WorldObjAch[ach] = nil;
    return;
  end
  local isCrit, complete = isCriteria(id, text)
  if (isCrit) then
    return id, complete and WorldObjAch[ach][2] or WorldObjAch[ach][3], complete, WorldObjAch[ach][4]
  end
end

function Overachiever.ExamineOneLiner(tooltip)
-- Unfortunately, we couldn't find a "GameTooltip:SetWorldObject" or similar type of thing, so we have to check for
-- these sorts of tooltips in a less direct way.
  tooltip = tooltip or GameTooltip  -- Workaround since another addon is known to break this
  if (tooltip:NumLines() == 1) then
    local n = tooltip:GetName()
    if (_G[n.."TextRight1"]:GetText()) then  return;  end
    local tiptext = _G[n.."TextLeft1"]:GetText()
    local id, text, complete, angler
    for key,tab in pairs(WorldObjAch) do
      if (Overachiever_Settings[ tab[1] ]) then
        id, text, complete, angler = WorldObjCheck(key, tiptext)
        if (text) then  break;  end
      end
    end
    if (text) then
      local r, g, b
      if (complete) then
        r, g, b = tooltip_complete.r, tooltip_complete.g, tooltip_complete.b
      else
        r, g, b = tooltip_incomplete.r, tooltip_incomplete.g, tooltip_incomplete.b
        RecentReminders[id] = time()
        if (not angler or not Overachiever_Settings.SoundAchIncomplete_AnglerCheckPole or
            not IsEquippedItemType(select(17, GetAuctionItemSubClasses(1)))) then
          PlayReminder()
        end
      end
      tooltip:AddLine(text, r, g, b)
      tooltip:AddTexture(AchievementIcon)
      tooltip:Show()
    end
  end
end


-- ITEM TOOLTIP HOOK
-----------------------

local FoodCriteria, DrinkCriteria = {}, {}
local numDrinksConsumed, numFoodConsumed

local function GetStatNum(id)
  local quantity = GetStatistic(id)
  if (type(quantity) == "string") then
    quantity = quantity:gsub("\194\160", ""):gsub("\226\128\175", ""):gsub(" ", "")
    if (not quantity:match("^%d+$")) then  return;  end
  end
  return tonumber(quantity)
end

function Overachiever.BuildItemLookupTab()
  numDrinksConsumed = GetStatNum(OVERACHIEVER_ACHID.Stat_ConsumeDrinks)
  Overachiever.YieldIfBusy()
  numFoodConsumed = GetStatNum(OVERACHIEVER_ACHID.Stat_ConsumeFood)
  Overachiever.YieldIfBusy()

-- Build lookup tables (since examining the criteria each time is time-consuming)
  local foodID, drinkID = OVERACHIEVER_ACHID.TastesLikeChicken, OVERACHIEVER_ACHID.HappyHour

  Overachiever_CharVars_Consumed = Overachiever_CharVars_Consumed or {}
  Overachiever_CharVars_Consumed.Food = Overachiever_CharVars_Consumed.Food or {}
  Overachiever_CharVars_Consumed.Drink = Overachiever_CharVars_Consumed.Drink or {}
  local function populate(criteria, saved, id, items)
    if (not GetAchievementInfo(id)) then  return;  end
    for _,item in ipairs(items) do
      criteria[item] = saved[item] or 0
    end
    for item,value in pairs(saved) do
      criteria[item] = value
    end
    if (GetAchievementNumCriteria(id) > 1) then
      for i=1,GetAchievementNumCriteria(id) do
        local item = select(8, GetAchievementCriteriaInfo(id, i))
        if (item and item > 0) then  criteria[item] = saved[item] or 0;  end
        Overachiever.YieldIfBusy()
      end
    end
  end
  populate(FoodCriteria, Overachiever_CharVars_Consumed.Food, foodID, {
    117, 414, 422, 724, 733, 787, 961, 1017, 1082, 1113, 1114, 1326, 1487, 1707, 2070,
    2287, 2679, 2680, 2681, 2682, 2683, 2684, 2685, 2687, 2888, 3220, 3448, 3662, 3663, 3664,
    3665, 3666, 3726, 3727, 3728, 3729, 3770, 3771, 3927, 4457, 4536, 4537, 4538, 4539, 4540,
    4541, 4542, 4544, 4592, 4593, 4594, 4599, 4601, 4602, 4603, 4604, 4605, 4606, 4607, 4608,
    4656, 5057, 5066, 5095, 5349, 5472, 5473, 5474, 5476, 5477, 5478, 5479, 5480, 5525, 5526,
    5527, 6038, 6289, 6290, 6291, 6299, 6303, 6308, 6316, 6317, 6361, 6362, 6458, 6522, 6657,
    6807, 6887, 6888, 6890, 7097, 7228, 7806, 7807, 7808, 8075, 8076, 8243, 8364, 8365, 8543,
    8932, 8948, 8950, 8952, 8953, 8957, 8959, 9681, 11109, 11415, 11444, 11584, 11950, 11951, 11952,
    12209, 12210, 12211, 12212, 12213, 12214, 12215, 12216, 12217, 12218, 12224, 12238, 12763, 13546, 13724,
    13754, 13755, 13756, 13758, 13759, 13760, 13810, 13851, 13888, 13889, 13893, 13927, 13928, 13929, 13930,
    13931, 13932, 13933, 13934, 13935, 14894, 16166, 16167, 16168, 16169, 16170, 16171, 16766, 16971, 17119,
    17197, 17198, 17199, 17222, 17344, 17406, 17407, 17408, 18045, 18254, 18255, 18632, 18633, 18635, 19060,
    19061, 19062, 19223, 19224, 19225, 19301, 19304, 19305, 19306, 19696, 19994, 19995, 19996, 20031, 20062,
    20063, 20064, 20074, 20222, 20223, 20224, 20225, 20226, 20227, 20388, 20389, 20390, 20452, 20516, 20557,
    20857, 21023, 21030, 21031, 21033, 21071, 21072, 21153, 21215, 21217, 21235, 21236, 21240, 21254, 21537,
    21552, 22019, 22236, 22237, 22238, 22239, 22324, 22645, 22895, 23160, 23172, 23175, 23211, 23326, 23327,
    23435, 23495, 23756, 24008, 24009, 24072, 24105, 24338, 24408, 24421, 24539, 24540, 27635, 27636, 27651,
    27655, 27656, 27657, 27658, 27659, 27660, 27661, 27662, 27663, 27664, 27665, 27666, 27667, 27854, 27855,
    27856, 27857, 27858, 27859, 28112, 28486, 28501, 29292, 29293, 29393, 29394, 29412, 29448, 29449, 29450,
    29451, 29452, 29453, 30155, 30355, 30357, 30358, 30359, 30361, 30458, 30610, 30816, 31672, 31673, 32685,
    32686, 32721, 32722, 33004, 33024, 33025, 33026, 33043, 33048, 33052, 33053, 33218, 33226, 33246, 33254,
    33443, 33449, 33451, 33452, 33454, 33825, 33866, 33867, 33872, 33874, 33924, 34062, 34063, 34064, 34065,
    34125, 34410, 34747, 34748, 34749, 34750, 34751, 34752, 34753, 34754, 34755, 34756, 34757, 34758, 34759,
    34760, 34761, 34762, 34763, 34764, 34765, 34766, 34767, 34768, 34769, 34770, 34780, 35285, 35287, 35563,
    35565, 35710, 35947, 35948, 35949, 35950, 35951, 35952, 35953, 36831, 37252, 37452, 37582, 37583, 37584,
    37585, 38427, 38428, 38706, 39691, 40202, 40356, 40358, 40359, 41729, 41751, 42342, 42350, 42428, 42429,
    42430, 42431, 42432, 42433, 42434, 42778, 42779, 42942, 42993, 42994, 42995, 42996, 42997, 42998, 42999,
    43000, 43001, 43004, 43005, 43015, 43087, 43088, 43268, 43478, 43480, 43488, 43490, 43491, 43492, 43518,
    43523, 43571, 43572, 43647, 44049, 44071, 44072, 45901, 45932, 58258, 58259, 58260, 58261, 58262, 58263,
    58264, 58265, 58266, 58267, 58268, 58269, 58275, 58276, 58277, 58278, 58279, 58280, 59227, 59228, 59231,
    59232, 62649, 62651, 62652, 62653, 62654, 62655, 62656, 62657, 62658, 62659, 62660, 62661, 62662, 62663,
    62664, 62665, 62666, 62667, 62668, 62669, 62670, 62671, 62676, 62677, 62680, 65499, 65500, 65515, 65516,
    65517, 67270, 67271, 67272, 67273, 68687, 73260, 74921, 75027, 75028, 75029, 75030, 75031, 75032, 75033,
    75034, 75035, 75036,
  })
  populate(DrinkCriteria, Overachiever_CharVars_Consumed.Drink, drinkID, {
    159, 1119, 1179, 1205, 1262, 1322, 1645, 1708, 2136, 2288, 2593, 2594, 2595, 2596, 2686,
    2723, 2894, 3703, 3772, 4595, 4600, 4791, 4952, 4953, 5265, 5342, 5350, 7676, 8077, 8078,
    8079, 8766, 9260, 9360, 9361, 9451, 10841, 11846, 12003, 13813, 15723, 17048, 17196, 17198, 17199,
    17402, 17403, 17404, 18269, 18284, 18287, 18288, 18300, 19221, 19222, 19299, 19300, 19318, 19997, 20709,
    21114, 21151, 21241, 21721, 22018, 22778, 22779, 23161, 23164, 23176, 23246, 23492, 23584, 23585, 23586,
    23704, 23848, 24006, 24007, 27553, 27860, 28284, 28399, 29112, 29395, 29401, 29454, 29482, 30309, 30457,
    30499, 30615, 30703, 30858, 31451, 32424, 32453, 32455, 32667, 32668, 32722, 33028, 33029, 33030, 33031,
    33032, 33033, 33034, 33035, 33036, 33042, 33234, 33236, 33444, 33445, 33929, 33956, 34017, 34018, 34019,
    34020, 34021, 34022, 34411, 34412, 34832, 35720, 35954, 36748, 37253, 37488, 37489, 37490, 37491, 37492,
    37493, 37494, 37495, 37496, 37497, 37498, 37499, 37898, 37899, 37900, 37901, 37902, 37903, 37904, 37905,
    37906, 37907, 37908, 37909, 38294, 38300, 38320, 38350, 38429, 38430, 38431, 38432, 38466, 38698, 39520,
    39738, 40035, 40036, 40042, 40357, 41731, 42381, 42777, 43086, 43695, 43696, 44570, 44571, 44573, 44574,
    44575, 44616, 44617, 44618, 44619, 44620, 44716, 44941, 46319, 46399, 46400, 46401, 46402, 46403, 58256,
    58257, 58274, 59029, 59229, 59230, 61982, 61983, 61984, 61985, 61986, 62672, 62674, 62675, 62790, 74822,
  })
end

local ConsumeItemAch = {
  TastesLikeChicken = { "Item_consumed", L.ACH_CONSUME_COMPLETE, L.ACH_CONSUME_INCOMPLETE, L.ACH_CONSUME_INCOMPLETE_EXTRA, FoodCriteria },
  HappyHour = { "Item_consumed", L.ACH_CONSUME_COMPLETE, L.ACH_CONSUME_INCOMPLETE, L.ACH_CONSUME_INCOMPLETE_EXTRA, DrinkCriteria },
};

local function ItemConsumedCheck(ach, itemID)
  local id = OVERACHIEVER_ACHID[ach]
  ach = ConsumeItemAch[ach]
  local achcomplete = select(4, GetAchievementInfo(id))
  if (achcomplete and not Overachiever_Settings[ ach[1].."_whencomplete" ]) then
    return;
  end
  local isCrit = ach[5][itemID]
  if (isCrit) then
    local complete = isCrit == true
    return id, complete and ach[2] or achcomplete and ach[4] or ach[3], complete, achcomplete
  end
end

function Overachiever.ExamineItem(tooltip)
  tooltip = tooltip or GameTooltip  -- Workaround in case another addon breaks this
  local name, link = tooltip:GetItem()
  if (not link) then  return;  end
  
  local _, _, itemID  = strfind(link, "item:(%d+)")
  itemID = tonumber(itemID)
  local id, text, complete, achcomplete
  for key,tab in pairs(ConsumeItemAch) do
    if (Overachiever_Settings[ tab[1] ]) then
      id, text, complete, achcomplete = ItemConsumedCheck(key, itemID)
      if (text) then  break;  end
    end
  end
  if (text) then
    local r, g, b
    if (complete) then
      r, g, b = tooltip_complete.r, tooltip_complete.g, tooltip_complete.b
    else
      r, g, b = tooltip_incomplete.r, tooltip_incomplete.g, tooltip_incomplete.b
      local itemMinLevel = select(5, GetItemInfo(link))
      if (not achcomplete and tooltip == GameTooltip and itemMinLevel and itemMinLevel <= UnitLevel("player")) then
        -- Extra checks needed since the previous item sometimes shows up on the tooltip?
        PlayReminder()
        RecentReminders[id] = time()
      end
    end
    tooltip:AddLine(text, r, g, b)
    tooltip:AddTexture(AchievementIcon)
    tooltip:Show()
  end
end

local function MarkConsumed(criteria, saved, oldCount, newCount, ...)
  if (not oldCount or not newCount or newCount <= oldCount) then  return;  end
  local lost = 0
  for i=1,select("#", ...),3 do
    local itemID, old, new = select(i, ...)
    if (criteria[itemID] and old > new) then  lost = lost + old - new;  end
  end
  if (lost ~= newCount - oldCount) then  return;  end
  for i=1,select("#", ...),3 do
    local itemID, old, new = select(i, ...)
    if (criteria[itemID] and old > new) then
      criteria[itemID] = true
      saved[itemID] = true
    end
  end
end

local function BagUpdate(...)
  local oldF, oldD = numFoodConsumed, numDrinksConsumed
  numFoodConsumed = GetStatNum(OVERACHIEVER_ACHID.Stat_ConsumeFood)
  numDrinksConsumed = GetStatNum(OVERACHIEVER_ACHID.Stat_ConsumeDrinks)
  local saved = Overachiever_CharVars_Consumed
  if (not saved) then  return;  end
  MarkConsumed(FoodCriteria, saved.Food, oldF, numFoodConsumed, ...)
  MarkConsumed(DrinkCriteria, saved.Drink, oldD, numDrinksConsumed, ...)
end

TjBagWatch.RegisterFunc(BagUpdate, true)


-- Register some Blizzard sounds
-----------------------------------

if (SharedMedia) then
  local soundtab = {
  ["Sound\\Doodad\\BellTollAlliance.wav"] = L.SOUND_BELL_ALLIANCE,
  ["Sound\\Doodad\\BellTollHorde.wav"] = L.SOUND_BELL_HORDE,
  ["Sound\\Doodad\\BellTollNightElf.wav"] = L.SOUND_BELL_NIGHTELF,
  ["Sound\\Doodad\\BellTollTribal.wav"] = L.SOUND_DRUMHIT,
  ["Sound\\Doodad\\BoatDockedWarning.wav"] = L.SOUND_BELL_BOATARRIVED,
  ["Sound\\Doodad\\G_GongTroll01.wav"] = L.SOUND_GONG_TROLL,
  ["Sound\\Spells\\ShaysBell.wav"] = L.SOUND_BELL_MELLOW,

  ["Sound\\Spells\\PVPEnterQueue.wav"] = L.SOUND_ENTERQUEUE,
  ["Sound\\Spells\\bind2_Impact_Base.wav"] = L.SOUND_HEARTHBIND,
  ["Sound\\Doodad\\KharazahnBellToll.wav"] = L.SOUND_BELL_KARA,

  ["Sound\\Interface\\AuctionWindowOpen.wav"] = L.SOUND_DING_AUCTION,
  ["Sound\\Interface\\AuctionWindowClose.wav"] = L.SOUND_BELL_AUCTION,
  ["Sound\\Interface\\AlarmClockWarning1.wav"] = L.SOUND_ALARM1,
  ["Sound\\Interface\\AlarmClockWarning2.wav"] = L.SOUND_ALARM2,
  ["Sound\\Interface\\AlarmClockWarning3.wav"] = L.SOUND_ALARM3,
  ["Sound\\Interface\\MapPing.wav"] = L.SOUND_MAP_PING,

  ["Sound\\Spells\\SimonGame_Visual_GameTick.wav"] = L.SOUND_SIMON_DING,
  ["Sound\\Spells\\SimonGame_Visual_LevelStart.wav"] = L.SOUND_SIMON_STARTGAME,
  ["Sound\\Spells\\SimonGame_Visual_GameStart.wav"] = L.SOUND_SIMON_STARTLEVEL,

  ["Sound\\Spells\\YarrrrImpact.wav"] = L.SOUND_YAR,
  }
  for data,name in pairs(soundtab) do
    SharedMedia:Register("sound", "Blizzard: "..name, data)
  end
  soundtab = nil
end