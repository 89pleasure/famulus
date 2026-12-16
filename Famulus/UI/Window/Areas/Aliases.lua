-- The aliases' page: the row to type a new one into, then one row per alias.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options

local CONTENT_W, layouts, CategoryTab = O.CONTENT_W, O.layouts, O.CategoryTab

---------------------------------------------------------------------------
-- Alias list. Unlike the other rows these are data, not settings: one row
-- to type a name and its alias into, then one row per stored alias.
---------------------------------------------------------------------------

local function Empty()
    return ""
end

local ALIAS_EDIT_ITEM = { kind = "aliasEdit", label = Empty, desc = Empty }
local ALIAS_EMPTY_ITEM = {
    kind = "info", statusIcon = "tag", caption = "ui_alias_new", action = function() O.aliasEditor.name.edit:SetFocus() end,
    label = function()
        return L.ui_alias_empty
    end,
    desc = function()
        return L.ui_alias_empty_desc
    end,
}

local function AliasItems()
    local items = {}
    for _, entry in ipairs(ns.AliasService.List()) do
        items[#items + 1] = {
            kind = "alias",
            entry = entry,
            open = function()
                ns:EditAlias(entry.name)
            end,
            remove = function()
                if ns.AliasService.Set(entry.name, nil) then
                    UI.Feedback("success", "ui_feedback_alias_removed", nil, function()
                        if ns.AliasService.Restore(entry) then
                            UI.Feedback("success", "ui_alias_restored")
                        else
                            UI.Feedback("info", "ui_feedback_unchanged")
                        end
                    end, entry.alias)
                end
            end,
            label = function()
                return entry.alias
            end,
            desc = function()
                if not entry.account then
                    return entry.name
                end
                -- An account: its BattleTag, then the characters known so far.
                local chars = #entry.chars > 0 and table.concat(entry.chars, ", ") or L.ui_alias_account_empty
                return L.ui_alias_account_chars:format(L.ui_alias_account:format(entry.name), chars)
            end,
        }
    end
    return items
end

local function CreateAliasEditor(row)
    local editor = CreateFrame("Frame", nil, row)
    editor:SetPoint("TOPLEFT")
    editor:SetPoint("TOPRIGHT")
    editor:SetHeight(UI.controlHeight)

    local name = UI.Input(editor, 48)
    name:SetPoint("LEFT")
    local alias = UI.Input(editor, 32)
    alias:SetPoint("LEFT", name, "RIGHT", UI.space.action, 0)
    editor.name, editor.alias = name, alias

    local originalName, originalAlias = "", ""
    function editor:Changed()
        local character, nickname = strtrim(name.edit:GetText()), strtrim(alias.edit:GetText())
        if character == "" and nickname == "" then return false end
        return character ~= originalName or nickname ~= originalAlias
    end

    local function ClearOnEdit(box)
        box.edit:HookScript("OnTextChanged", function()
            if editor.loading then return end
            if box.problem then
                box:SetError(nil)
                if editor:IsVisible() then O.Render() end
            else
                editor:FitFields()
            end
        end)
    end
    ClearOnEdit(name)
    ClearOnEdit(alias)

    local function Save()
        local character, text = name.edit:GetText(), alias.edit:GetText()
        character = ns.ChatService.IsPlainText(character) and strtrim(character) or ""
        local service = ns.AliasService
        local invalid = not service.Key(character) or (character:find("#", 1, true) and not service.BattleTag(character))
        local clean = service.CleanAlias(text)
        name:SetError(invalid and "ui_alias_need_name" or nil)
        alias:SetError(not clean and "ui_alias_need_alias" or nil)
        if invalid or not clean then
            O.Render()
            local missing = invalid and name or alias
            missing.edit:SetFocus()
            return
        end
        local previous = service.GetOwn(character)
        if not service.Set(character, clean) then
            originalName, originalAlias = character, strtrim(text)
            editor:ClearFocus()
            UI.Feedback("info", "ui_feedback_unchanged")
            return
        end
        UI.Feedback("success", previous and "ui_feedback_alias_changed" or "ui_feedback_alias_saved")
        editor:Clear()
    end
    name.onEnter = function()
        if strtrim(name.edit:GetText()) == "" then Save() else alias.edit:SetFocus() end
    end
    alias.onEnter = Save
    UI.FocusOrder(name, alias)

    editor.save = UI.Button(editor, Save, "primary")
    editor.save:SetPoint("RIGHT")

    editor.cancel = UI.IconButton(editor, "close", function()
        editor:Clear()
        O.Render()
    end, UI.controlHeight, false, "control")
    editor.cancel.tipKey = "ui_action_cancel"
    editor.cancel:SetPoint("RIGHT", editor.save, "LEFT", -UI.space.action, 0)
    function editor:FitFields()
        local active = name.edit:GetText() ~= "" or alias.edit:GetText() ~= ""
        local fields = CONTENT_W - self.save:GetWidth() - 2 * UI.space.action - (active and UI.controlHeight + UI.space.action or 0)
        if self.fieldWidth == fields and self.cancel:IsShown() == active then return end
        self.fieldWidth = fields
        self.cancel:SetShown(active)
        name:SetWidth(math.floor(fields / 2))
        alias:SetWidth(math.ceil(fields / 2))
    end

    function editor:Relabel()
        name.placeholder:SetText(L.ui_alias_name)
        alias.placeholder:SetText(L.ui_alias_alias)
        self.save:SetLabel(L.ui_action_save)
        self:FitFields()
        self.errorHeight = math.max(name:SetError(name.problem), alias:SetError(alias.problem))
    end

    -- Puts a character into the fields, ready to type or change the alias.
    function editor:Load(character, text)
        originalName, originalAlias = character or "", text or ""
        self.loading = true
        name.edit:SetText(originalName)
        alias.edit:SetText(originalAlias)
        self.loading = nil
        local invalid = name.problem or alias.problem
        name:SetError(nil)
        alias:SetError(nil)
        self:FitFields()
        if invalid and self:IsVisible() then O.Render() end
        if character and character ~= "" and self:IsVisible() then
            alias.edit:SetFocus()
            if originalAlias ~= "" then alias.edit:HighlightText() end
        end
    end

    function editor:Clear()
        self:ClearFocus()
        self:Load(nil, nil)
    end
    editor:SetScript("OnHide", function(self) self:ClearFocus() end)

    function editor:ClearFocus()
        name.edit:ClearFocus()
        alias.edit:ClearFocus()
    end
    return editor
end

-- The list and the settings for where aliases appear share one page.
function layouts.aliases()
    local names = {
        id = "names",
        category = "aliases",
        label = function()
            return L.area_aliases
        end,
        settings = {},
        blocks = function()
            local list = AliasItems()
            return {
                { title = L.ui_alias_new, items = { ALIAS_EDIT_ITEM } },
                {
                    title = L.ui_alias_list,
                    note = tostring(#list),
                    items = #list > 0 and list or { ALIAS_EMPTY_ITEM },
                },
            }
        end,
    }
    return { names }, CategoryTab("aliases")
end

O.CreateAliasEditor = CreateAliasEditor
