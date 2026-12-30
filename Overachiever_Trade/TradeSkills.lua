
local L = OVERACHIEVER_STRINGS
local LBI = LibStub:GetLibrary("LibBabble-Inventory-3.0"):GetReverseLookupTable()

local TradeSkillAch = {
  Cooking = {
    GourmetNorthrend = true,
    GourmetOutland = true
  }
}

local TradeSkillLookup = setmetatable({}, { __index = function(self, tradeName)
  local list = TradeSkillAch[tradeName]
  if (list) then
    local lookup = {}
    local id, ctype, spell, _
    for ach in pairs(list) do
      id = OVERACHIEVER_ACHID[ach]
      local count = GetAchievementNumCriteria(id)
      while count == 0 do
        local previous = GetPreviousAchievement(id)
        if (not previous or previous == id) then  break;  end
        id = previous
        count = GetAchievementNumCriteria(id)
      end
      for i=1,count do
        _, ctype, _, _, _, _, _, spell = GetAchievementCriteriaInfo(id, i)
        if (ctype == 29 and spell and spell > 0) then
          lookup[spell] = lookup[spell] or {}
          lookup[spell][id] = i
        end
      end
    end
    self[tradeName] = lookup
    return lookup
  end
end })


local incomplete = {}

local events = CreateFrame("Frame")
events:RegisterEvent("CRITERIA_UPDATE")
events:RegisterEvent("ACHIEVEMENT_EARNED")

local function GetRecipeSpellID(index)
  local recipe = C_TradeSkillUI.GetRecipeIDForIndex(index)
  if (recipe and recipe > 0) then  return recipe;  end
  local link = GetTradeSkillRecipeLink(index)
  return link and tonumber(strmatch(link, "enchant:(%d+)") or strmatch(link, "spell:(%d+)"))
end

local function TradeSkillCheck(tradeName, spell, getList)
  local recipes = TradeSkillLookup[tradeName]
  local lookup = recipes and recipes[spell]
  if (lookup) then
    local list = incomplete[spell]
    if (not list) then
      list = {}
      for id,i in pairs(lookup) do
        local _, _, completed = GetAchievementCriteriaInfo(id, i)
        if (not completed) then  list[#list+1] = id;  end
      end
      incomplete[spell] = list
    end

    if (list[1]) then  return getList and list or list[1];  end
  end
end


local icons, highlights = {}
local currentButton

local ExamineTradeSkillUI

local skillButtonOnEnter

local function skillButtonOnLeave()
  currentButton = nil
  GameTooltip:Hide()
end

local function skillButtonOnClick(self)
  if (IsControlKeyDown()) then
    local icon = icons[self]
    if (icon.spell) then
      local id = TradeSkillCheck(LBI[GetTradeSkillLine()], icon.spell)
      if (id) then  Overachiever.OpenToAchievement(id);  end
    end
  end
end

local function GetIcon(skillButton)
  local icon = icons[skillButton]
  if (icon) then  return icon;  end
  icon = skillButton:CreateTexture(nil, "OVERLAY")
  icon:SetTexture("Interface\\AddOns\\Overachiever\\AchShield")
  icon:SetWidth(12)
  icon:SetHeight(12)
  if (skillButton.TrackedIcon) then
    icon:SetPoint("RIGHT", skillButton, "RIGHT", -3, 0)
  else
    icon:SetPoint("LEFT", skillButton, "LEFT", 7, 0)
  end
  icons[skillButton] = icon

  local highlight = skillButton:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetTexture("Interface\\AddOns\\Overachiever_Trade\\AchShieldGlow")
  highlight:SetWidth(12)
  highlight:SetHeight(12)
  highlight:SetPoint("CENTER", icon, "CENTER")
  highlights = highlights or {}
  highlights[icon] = highlight

  -- Tooltip handling:
  local prev = skillButton:GetScript("OnEnter")
  if (prev) then
    skillButton:HookScript("OnEnter", skillButtonOnEnter)
  else
    skillButton:SetScript("OnEnter", skillButtonOnEnter)
  end
  prev = skillButton:GetScript("OnLeave")
  if (prev) then
    skillButton:HookScript("OnLeave", skillButtonOnLeave)
  else
    skillButton:SetScript("OnLeave", skillButtonOnLeave)
  end

  -- OnClick hook:
  skillButton:HookScript("OnClick", skillButtonOnClick)

  if (skillButton:IsMouseOver()) then
    currentButton = skillButton  -- Causes ExamineTradeSkillUI to trigger skillButtonOnEnter.
  end

  return icon
end



-- ---------- Support for other addons: ----------

-- Skillet:
if (Skillet and Skillet.AddRecipeSorter and Skillet.AddPreButtonShowCallback and
    Skillet.GetExtraItemDetailText and Skillet.GetRecipeNamePrefix) then
  local lilsparkys = Skillet.SkillButton_OnEnter and tostring(Skillet.version):find("LS")

  local function sortByAchRequired(tradeName, a, b)
-- This groups recipes that are required by the same number of achievements together. Each group is ordered according
-- to the first achievement (by ID) that requires each recipe, sorting them first by the achievement name, then the
-- achievement ID, then the recipe name. Recipes that are required by the most achievements go first.
    if (a and b) then
      -- Support for lilsparky's branch:
      if (lilsparkys) then
        a, b = a.skillIndex, b.skillIndex
        tradeName = GetTradeSkillLine()
      end

      local aName = GetTradeSkillInfo(a)
      local bName = GetTradeSkillInfo(b)
      tradeName = LBI[tradeName]

      if (TradeSkillLookup[tradeName]) then
        -- Get number of achievements that require this recipe:
        a = TradeSkillCheck(tradeName, GetRecipeSpellID(a), true)
        local aNum = a and #a or 0
        if (a) then  -- This can't wait since TradeSkillCheck is going to be called again, which wipes the table.
          sort(a)
          a = a[1]
        end
        b = TradeSkillCheck(tradeName, GetRecipeSpellID(b), true)
        local bNum = b and #b or 0

        if (aNum ~= bNum) then
          return aNum > bNum  -- Notice that we check greater-than, not less-than here.
        elseif (aNum > 0) then  -- If both are greater than zero:
          sort(b)
          b = b[1]
          local aID, aV = GetAchievementInfo(a)
          local bID, bV = GetAchievementInfo(b)
          if (aID ~= bID) then
            if (aV ~= bV) then
              return aV < bV
            else
              return aID < bID
            end
          end
        end
      end

      -- Fall back to names by alphabetical order:
      return aName < bName

    else
      return not b
    end
  end

  Skillet:AddRecipeSorter(L.TRADE_SKILLET_ACHSORT, sortByAchRequired)

  local orig_get_extra = Skillet.GetExtraItemDetailText
  Skillet.GetExtraItemDetailText = function(obj, tradeskill, skill_index)
    --print("Skillet.GetExtraItemDetailText")
    local before = orig_get_extra(obj, tradeskill, skill_index)
    tradeskill = LBI[tradeskill]
    local achs = TradeSkillLookup[tradeskill] and TradeSkillCheck(tradeskill, GetRecipeSpellID(skill_index), true)
    if (not achs) then  return before;  end

    local myvalue = "|TInterface\\AddOns\\Overachiever_Trade\\AchShieldGlow:0|t |cffffd100" ..
      L.REQUIREDFORMETATIP .. "|cffffffff"
    local _, name
    if (#achs > 1) then
      for i,id in ipairs(achs) do
        _, name = GetAchievementInfo(id)
        myvalue = myvalue.."|n  - "..name
      end
    else
      _, name = GetAchievementInfo(achs[1])
      myvalue = myvalue.."  "..name
    end
    myvalue = myvalue.."|r"

    if (before) then
      return before .. "|n" .. myvalue
    else
      return myvalue
    end
  end

  local orig_get_prefix = Skillet.GetRecipeNamePrefix
  Skillet.GetRecipeNamePrefix = function(obj, tradeskill, skill_index)
    local before = orig_get_prefix(obj, tradeskill, skill_index)

    -- Support for lilsparky's branch:
    if (lilsparkys) then
      tradeskill = GetTradeSkillLine()
    end
    tradeskill = LBI[tradeskill]

    local ach = TradeSkillLookup[tradeskill] and TradeSkillCheck(tradeskill, GetRecipeSpellID(skill_index), false)
    if (not ach) then  return before;  end

    local myvalue = "|TInterface\\AddOns\\Overachiever\\AchShield:16:16:-4:-2|t"
    if (before) then
      return myvalue .. before
    else
      return myvalue
    end
  end

  local function SkilletButtonOnClick(self)
    if ( (not lilsparkys and IsControlKeyDown()) or (lilsparkys and IsAltKeyDown()) ) then
      local index = self:GetID()
      if (index) then
        local tradeName = LBI[GetTradeSkillLine()]
        local id = TradeSkillLookup[tradeName] and TradeSkillCheck(tradeName, GetRecipeSpellID(index), false)
        if (id) then  Overachiever.OpenToAchievement(id);  end
      end
    end
  end

  local SkilletButtonOnEnter
  if (lilsparkys) then
  -- For some reason, lilsparky's branch explicitly removed support for GetExtraItemDetailText, so we're "forcing"
  -- our way in, at least to the tooltips:
    function SkilletButtonOnEnter(self)
      currentButton = self
      local index = self:GetID()
      if (index and not self.locked) then
        local tradeName = LBI[GetTradeSkillLine()]
        local achlist = TradeSkillLookup[tradeName] and TradeSkillCheck(tradeName, GetRecipeSpellID(index), true)
        if (achlist) then
          -- The custom tooltip used by Skillet doesn't handle AddTexture, or we'd use that instead of this method:
          SkilletTradeskillTooltip:AddLine("|TInterface\\AddOns\\Overachiever_Trade\\AchShieldGlow:0|t |cffffd100" .. L.REQUIREDFORMETATIP)
          Overachiever.AddAchListToTooltip(SkilletTradeskillTooltip, achlist)
          SkilletTradeskillTooltip:Show()
        end
      end
    end

    -- Needed for when the button's contents change while the cursor is over it:
    local orig_Skillet_SkillButton_OnEnter = Skillet.SkillButton_OnEnter
    Skillet.SkillButton_OnEnter = function(obj, button, ...)
      orig_Skillet_SkillButton_OnEnter(obj, button, ...)
      if (currentButton) then  SkilletButtonOnEnter(currentButton);  end
    end
  end

  local hookedOnClick = {}

  local function SkilletButtonPreShow(button)
    if (not hookedOnClick[button]) then
      hookedOnClick[button] = true
      button:HookScript("OnClick", SkilletButtonOnClick)
      if (lilsparkys) then
        button:HookScript("OnEnter", SkilletButtonOnEnter)
        button:HookScript("OnLeave", skillButtonOnLeave)  -- so currentButton will be set to nil
      end
    end
    return button
  end

  Skillet:AddPreButtonShowCallback(SkilletButtonPreShow)

end

-- Advanced Trade Skill Window:
if (ATSWFrame and ATSWFrame_Update) then

  function skillButtonOnEnter(self, _, calledByExamine)
    currentButton = self
    local icon = icons[self]
    if (icon.spell) then
      local achlist = TradeSkillCheck(LBI[GetTradeSkillLine()], icon.spell, true)
      if (achlist) then
        ATSWTradeskillTooltip:AddLine(" ")
        -- The custom tooltip used by ATSW doesn't handle AddTexture, or we'd use that instead of this method:
        ATSWTradeskillTooltip:AddLine("|TInterface\\AddOns\\Overachiever_Trade\\AchShieldGlow:0|t |cffffd100" .. L.REQUIREDFORMETATIP)
        Overachiever.AddAchListToTooltip(ATSWTradeskillTooltip, achlist)
        ATSWTradeskillTooltip:Show()
        return true
      elseif (not calledByExamine) then
      -- A criteria must have been earned while the Trade Skills frame was open. Reexamine it:
        ExamineTradeSkillUI()
      end
    end
  end

  function ExamineTradeSkillUI()
    if (not ATSWFrame:IsVisible()) then  return;  end  -- Using IsVisible instead of IsShown because ATSW uses this.

    -- Hide all icons:
    for btn, icon in pairs(icons) do
      icon:Hide()
      highlights[icon]:Hide()
      icon.spell = nil
    end

    local tradeName = LBI[GetTradeSkillLine()]
    if (TradeSkillLookup[tradeName]) then
      -- Find icons that should be displayed:
      local skillButton, i = ATSWSkill1, 1
      local skillName, skillType, spell
      while (skillButton and skillButton:IsShown()) do
        skillName, skillType = GetTradeSkillInfo(skillButton:GetID())
        spell = skillName and skillType ~= "header" and GetRecipeSpellID(skillButton:GetID())
        if (spell and TradeSkillCheck(tradeName, spell)) then
          local icon = GetIcon(skillButton)
          icon:Show()
          highlights[icon]:Show()
          icon.spell = spell
        end
        i = i + 1
        skillButton = _G["ATSWSkill"..i]
      end
    end

    -- Needed for when the button's contents change while the cursor is over it:
    if (currentButton) then  skillButtonOnEnter(currentButton, nil, true);  end
  end

  hooksecurefunc("ATSWFrame_Update", ExamineTradeSkillUI)

end

-- Producer:
if (Producer and Producer.CraftFrame and Producer.CraftFrame.AddTradeSkillLines and
    Producer.CraftFrame.RegisterTradeSkillChanger) then

  local function producer_achievementClick(id)
    if (IsShiftKeyDown()) then
      if ( ChatEdit_GetActiveWindow() ) then
        ChatEdit_InsertLink(GetAchievementLink(id));
      else
        ChatFrame_OpenChat(GetAchievementLink(id));
      end
    else
      Overachiever.OpenToAchievement(id)
    end
  end

  local function GetRecipeSpellIDByName(name)
    for i=1,GetNumTradeSkills() do
      if (GetTradeSkillInfo(i) == name) then  return GetRecipeSpellID(i);  end
    end
  end

  local titleLine

  local orig_AddTradeSkillLines = Producer.CraftFrame.AddTradeSkillLines
  function Producer.CraftFrame:AddTradeSkillLines(trade, grp)
    local tradeskill = LBI[GetTradeSkillLine()]
    local achs = TradeSkillLookup[tradeskill] and TradeSkillCheck(tradeskill, GetRecipeSpellIDByName(trade.name), true)
    if (achs) then
      titleLine = titleLine or { type = "header", text = "|cffffd100" .. L.REQUIREDFORMETATIP, isPlain = true, icon = "Interface\\AddOns\\Overachiever_Trade\\AchShieldGlow" }
      grp:AddLine(titleLine)
      local _, name
      for i,id in ipairs(achs) do
        _, name = GetAchievementInfo(id)
        grp:AddLine({ text = name, link = GetAchievementLink(id), action = producer_achievementClick, params = { id } })
        --closeWhenClicked = true
      end
      grp:AddLine()
    end
    return orig_AddTradeSkillLines(self, trade, grp)
  end

  -- Thanks to CMTitan (CurseForge.com user) for the code this is based on:
  local function ProducerTradeskillChanger(trade, line)
      if (not trade.name) then  return line;  end
      local tradeName = LBI[GetTradeSkillLine()]
      if (TradeSkillLookup[tradeName] and TradeSkillCheck(tradeName, GetRecipeSpellIDByName(trade.name))) then
        line.text = "|TInterface\\AddOns\\Overachiever\\AchShield:16:16:-4:-2|t" .. line.text
      end
      return line
  end
  Producer.CraftFrame:RegisterTradeSkillChanger( ProducerTradeskillChanger )

end

-- ---------- End addon support section. ----------



skillButtonOnEnter = skillButtonOnEnter or function(self, _, calledByExamine)
  currentButton = self
  local icon = icons[self]
  if (icon.spell) then
    local achlist = TradeSkillCheck(LBI[GetTradeSkillLine()], icon.spell, true)
    if (achlist) then
      GameTooltip:SetOwner(self, "ANCHOR_NONE")
      GameTooltip:SetPoint("TOPLEFT", self, "TOPRIGHT", -45, 0)
      GameTooltip:SetBackdropColor(TOOLTIP_DEFAULT_BACKGROUND_COLOR.r, TOOLTIP_DEFAULT_BACKGROUND_COLOR.g, TOOLTIP_DEFAULT_BACKGROUND_COLOR.b)
      GameTooltip:AddLine(L.REQUIREDFORMETATIP)
      GameTooltip:AddLine(" ")
      Overachiever.AddAchListToTooltip(GameTooltip, achlist)
      GameTooltip:AddLine(" ")
      GameTooltip:Show()
      return true
    elseif (not calledByExamine) then
    -- A criteria must have been earned while the Trade Skills frame was open. Reexamine it:
      ExamineTradeSkillUI()
    end
  end
end

if (ExamineTradeSkillUI == nil) then
  function ExamineTradeSkillUI()
    -- Hide all icons:
    for btn, icon in pairs(icons) do
      icon:Hide()
      highlights[icon]:Hide()
      icon.spell = nil
    end

    local tradeName = LBI[GetTradeSkillLine()]
    if (TradeSkillLookup[tradeName]) then
      -- Find icons that should be displayed:
      local first = TradeSkillFilterBar:IsShown() and 2 or 1
      for i=first,TRADE_SKILLS_DISPLAYED do
        local button = _G["TradeSkillSkill"..i]
        local index = button and button:IsShown() and button:GetID()
        local skillName, skillType
        if (index and index > 0) then  skillName, skillType = GetTradeSkillInfo(index);  end
        local spell = skillName and skillType ~= "header" and skillType ~= "subheader" and GetRecipeSpellID(index)
        if (spell and TradeSkillCheck(tradeName, spell)) then
          local icon = GetIcon(button)
          icon:Show()
          highlights[icon]:Show()
          icon.spell = spell
        end
      end
    end

    -- Needed for when the button's contents change while the cursor is over it:
    if (currentButton and not skillButtonOnEnter(currentButton, nil, true)) then
      GameTooltip:Hide()  -- Hide tooltip if skillButtonOnEnter didn't show it.
    end
  end

  if (TradeSkillFrame_Update) then
    hooksecurefunc("TradeSkillFrame_Update", ExamineTradeSkillUI)
    if (TradeSkillFrame:IsShown()) then  ExamineTradeSkillUI();  end
  else
    events:RegisterEvent("ADDON_LOADED")
  end
end

events:RegisterEvent("TRADE_SKILL_CLOSE")
events:SetScript("OnEvent", function(self, event, addon)
  if (event == "ADDON_LOADED") then
    if (addon == "Blizzard_TradeSkillUI") then
      self:UnregisterEvent("ADDON_LOADED")
      hooksecurefunc("TradeSkillFrame_Update", ExamineTradeSkillUI)
      if (TradeSkillFrame:IsShown()) then  ExamineTradeSkillUI();  end
    end
  elseif (event == "TRADE_SKILL_CLOSE") then
    currentButton = nil
  else
    wipe(incomplete)
    if (event == "ACHIEVEMENT_EARNED") then  wipe(TradeSkillLookup);  end
    if (TradeSkillFrame and TradeSkillFrame:IsVisible() or ATSWFrame and ATSWFrame:IsVisible()) then
      ExamineTradeSkillUI()
    end
  end
end)
