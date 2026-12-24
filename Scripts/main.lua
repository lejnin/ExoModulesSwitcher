local wtChat
local valuedText = common.CreateValuedText()
local addonName = common.GetAddonName()

local OpenConfigButton
local Panel
local ItemDesc

local TalentIdByIndex = {}
local SelectTalentByIndexAfterCombat

local dndOn = false
local aoPanelActive = false
local avatarId
local isInCombat = object.IsInCombat

local function LogToChat(text)
    if not wtChat then
        wtChat = stateMainForm:GetChildUnchecked("ChatLog", false)
        wtChat = wtChat:GetChildUnchecked("Container", true)
        local formatVT = "<html fontname='AllodsFantasy' fontsize='14' shadow='1'><rs class='color'><r name='addonName'/><r name='text'/></rs></html>"
        valuedText:SetFormat(userMods.ToWString(formatVT))
    end

    if wtChat and wtChat.PushFrontValuedText then
        if not common.IsWString(text) then
            text = userMods.ToWString(text)
        end

        valuedText:ClearValues()
        valuedText:SetClassVal('color', 'LogColorYellow')
        valuedText:SetVal('text', text)
        valuedText:SetVal('addonName', userMods.ToWString('EMS: '))
        wtChat:PushFrontValuedText(valuedText)
    end
end

local function StripTags(s)
    return common.IsWString(s) and common.CreateValuedText { format = s }:ToWString() or s
end

local function BuildItemWidgetName(index)
    return 'MountTalent' .. tostring(index)
end

local function AddItem(unlock, index)
    local widget = mainForm:CreateWidgetByDesc(ItemDesc)
    widget:SetName(BuildItemWidgetName(index))
    widget:GetChildUnchecked('ImageItem', false):SetBackgroundTexture(unlock.image)

    local placementPlain = widget:GetPlacementPlain()
    placementPlain.posX = index * config['ICON_SIZE']
    placementPlain.sizeX = config['ICON_SIZE']
    placementPlain.sizeY = config['ICON_SIZE']
    widget:SetPlacementPlain(placementPlain)

    Panel:AddChild(widget)
end

local function SelectTalent(talentIndex)
    if not avatar.IsExist() then return end
    local exoMountId = mount.GetExoMount()
    local talents = exoMountId and mount.GetSelectedTalents(exoMountId)
    if not talents or not next(talents) then return end
    talents[#talents] = TalentIdByIndex[talentIndex]

    mount.SelectTalents(exoMountId, talents)
end

local function UpdateModuleAfterCombatIsFinished(params)
    if params.inCombat == false and SelectTalentByIndexAfterCombat ~= nil then
        SelectTalent(SelectTalentByIndexAfterCombat)
        SelectTalentByIndexAfterCombat = nil
    end
end

local function GetTalentIndex(reaction)
    return tonumber(string.sub(reaction.sender, 12))
end

local function OnItemClick(reaction)
    if dndOn == true then
        LogToChat('Выключи DnD')
        return
    end

    local talentIndex = GetTalentIndex(reaction)
    if TalentIdByIndex[talentIndex] == nil then
        return
    end

    if isInCombat(avatarId) then
        if SelectTalentByIndexAfterCombat == talentIndex then
            SelectTalentByIndexAfterCombat = nil
            LogToChat('Отмена установки модуля после боя')
        else
            SelectTalentByIndexAfterCombat = talentIndex
            local moduleName = StripTags(avatar.GetUnlockInfo(TalentIdByIndex[talentIndex]:GetInfo().unlock).name)
            LogToChat(moduleName .. ' будет установлен после боя')
        end
    else
        SelectTalentByIndexAfterCombat = nil
        SelectTalent(talentIndex)
    end
end

local function invertTable(t)
    local s={}
    for k,v in pairs(t) do
        s[v]=k
    end
    return s
end

-- Collect the data before CreatePanel consumes the one-use widget template.
local function GetModulesToDisplay(exoMountId)
    local availableTalents = mount.GetAvailableTalents(exoMountId)
    local slot = availableTalents and availableTalents[#availableTalents]
    if not slot or not slot.talents or not next(slot.talents) then return end

    local modulesIndexesByNames = invertTable(modules)
    local modulesToDisplay = {}

    for _, talentId in pairs(slot.talents) do
        local info = talentId:GetInfo()
        local unlock = info and info.unlock and avatar.GetUnlockInfo(info.unlock)
        if not unlock or not unlock.name then return end
        local moduleName = userMods.FromWString(StripTags(unlock.name))
        if modulesIndexesByNames[moduleName] ~= nil then
            modulesToDisplay[modulesIndexesByNames[moduleName]] = {
                unlock = unlock,
                talentId = talentId,
            }
        end
    end

    -- An incomplete slot list can end on a different group of talents.
    if next(modulesToDisplay) then return modulesToDisplay end
end

local function LoadModulesToPanel(modulesToDisplay)
    local index = 0
    for _, talentInfo in pairs(modulesToDisplay) do
        AddItem(talentInfo.unlock, index)
        TalentIdByIndex[index] = talentInfo.talentId
        index = index + 1
    end

    return index
end

local function OnRightClickButton()
    if DnD:IsDragging() then
        return
    end

    if dndOn then
        DnD.Remove(Panel)
        Panel:SetBackgroundColor({ r = 1; g = 1; b = 1; a = 0 })
        LogToChat('DnD off')
    else
        DnD.Init(Panel, nil, true)
        Panel:SetBackgroundColor({ r = 1; g = 1; b = 1; a = 0.4 })
        LogToChat('DnD on')
    end

    dndOn = not dndOn
end

local function IsAoPanel(name)
    local id = name:lower():gsub('^useraddon/', '')
    return id == 'aopanel' or id == 'aopanelmod' or id == 'aopanelmodfetish'
        or id == 'aopanelmod (fetish)'
end

local function OnAoPanelRightClickButton(params)
    if aoPanelActive and params.sender == addonName then
        OnRightClickButton()
    end
end

local function OnAoPanelStart()
    -- AO Panel rebuilds all buttons when another addon is enabled or disabled.
    local ok, sent = pcall(common.SendUserModsEvent or common.SendEvent, 'AOPANEL_SEND_ADDON', {
        name = addonName,
        sysName = addonName,
        param = {header = {val = userMods.ToWString('EMS')}, ptype = 'button', size = 38}
    })
    aoPanelActive = ok and sent ~= false
    OpenConfigButton:Show(not aoPanelActive)
end

local function OnAddonLoadStateChanged(params)
    if not aoPanelActive or not IsAoPanel(params.name) then return end
    if params.state == ADDON_STATE_NOT_LOADED or params.state == ADDON_STATE_UNLOADING
            or params.state == ADDON_STATE_RELOADING then
        aoPanelActive = false
        OpenConfigButton:Show(true)
    end
end

local function CreatePanel(modulesToDisplay)
    Panel = mainForm:GetChildUnchecked('ItemsPanel', false)
    Panel:SetBackgroundColor({ a = 0.0 })

    local Item = Panel:GetChildUnchecked('PanelItem', false)
    ItemDesc = Item:GetWidgetDesc()
    Item:DestroyWidget()

    DnD.Init(Panel, nil, true)
    DnD.Remove(Panel)

    local loaded = LoadModulesToPanel(modulesToDisplay)
    local CommonPanelPlacement = Panel:GetPlacementPlain();
    CommonPanelPlacement.sizeY = config['ICON_SIZE']
    CommonPanelPlacement.sizeX = config['ICON_SIZE'] * loaded + 20
    Panel:SetPlacementPlain(CommonPanelPlacement)

    common.RegisterReactionHandler(OnItemClick, 'EVENT_ON_ITEM_CLICK')
end

local function CreateConfigButton()
    OpenConfigButton = mainForm:GetChildUnchecked('OpenConfigButton', false)
    DnD.Init(OpenConfigButton, nil, true)

    common.RegisterReactionHandler(OnRightClickButton, 'EVENT_ON_CONFIG_BUTTON_RIGHT_CLICK')
    common.RegisterEventHandler(OnAoPanelStart, 'AOPANEL_START')
    common.RegisterEventHandler(OnAoPanelRightClickButton, 'AOPANEL_BUTTON_RIGHT_CLICK')
    common.RegisterEventHandler(OnAddonLoadStateChanged, 'EVENT_ADDON_LOAD_STATE_CHANGED')

    -- EMS may be enabled after an older panel has already broadcast START.
    for _, addon in ipairs(common.GetStateManagedAddons()) do
        if addon.state == ADDON_STATE_LOADED and IsAoPanel(addon.name) then
            OnAoPanelStart()
            break
        end
    end
end

local startupEvents = { 'EVENT_AVATAR_CREATED', 'EVENT_STABLE_MOUNTS_CHANGED', 'EVENT_AVATAR_UNLOCKS_CHANGED' }
local retriesLeft = 0
local OnRetry

local function TryStart()
    if Panel or not avatar.IsExist() then return end

    avatarId = avatar.GetId()
    local exoMountId = avatarId and mount.GetExoMount()
    local modulesToDisplay = exoMountId and GetModulesToDisplay(exoMountId)
    if not modulesToDisplay then
        -- The stable may arrive after the avatar without a separate notification.
        if retriesLeft == 0 then
            retriesLeft = 10
            common.RegisterEventHandler(OnRetry, 'EVENT_SECOND_TIMER')
        end
        return
    end

    for _, event in ipairs(startupEvents) do
        common.UnRegisterEventHandler(TryStart, event)
    end
    if retriesLeft > 0 then
        common.UnRegisterEventHandler(OnRetry, 'EVENT_SECOND_TIMER')
        retriesLeft = 0
    end

    CreatePanel(modulesToDisplay)
    CreateConfigButton()
    common.RegisterEventHandler(UpdateModuleAfterCombatIsFinished, 'EVENT_OBJECT_COMBAT_STATUS_CHANGED', {objectId = avatarId})
    mainForm:Show(true)
end

OnRetry = function()
    TryStart()
    if retriesLeft > 0 then
        retriesLeft = retriesLeft - 1
        if retriesLeft == 0 then
            common.UnRegisterEventHandler(OnRetry, 'EVENT_SECOND_TIMER')
        end
    end
end

mainForm:Show(false)
for _, event in ipairs(startupEvents) do
    common.RegisterEventHandler(TryStart, event)
end
TryStart()
