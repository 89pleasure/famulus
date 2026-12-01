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
    kind = "info",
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
                ns.AliasService.Set(entry.name, nil)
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
    editor:SetPoint("TOPLEFT", 16, -16)
    editor:SetPoint("BOTTOMRIGHT", -16, 16)

    local fieldWidth = math.floor((CONTENT_W - 32 - 96 - 20) / 2)
    local name = UI.Input(editor, 48)
    name:SetPoint("LEFT")
    name:SetWidth(fieldWidth)
    local alias = UI.Input(editor, 32)
    alias:SetPoint("LEFT", name, "RIGHT", 10, 0)
    alias:SetWidth(fieldWidth)
    editor.name, editor.alias = name, alias

    local function Save()
        local character = strtrim(name.edit:GetText() or "")
        local text = strtrim(alias.edit:GetText() or "")
        if character == "" then
            name.edit:SetFocus()
        elseif text == "" then
            alias.edit:SetFocus()
        else
            ns.AliasService.Set(character, text)
            name.edit:SetText("")
            alias.edit:SetText("")
            alias.edit:ClearFocus()
        end
    end
    local function FocusAlias()
        alias.edit:SetFocus()
    end
    name.onEnter, name.onTab = FocusAlias, FocusAlias
    alias.onEnter = Save
    alias.onTab = function()
        name.edit:SetFocus()
    end

    editor.save = UI.Button(editor, Save, "primary")
    editor.save:SetHeight(32)
    editor.save:SetPoint("RIGHT")

    function editor:Relabel()
        name.placeholder:SetText(L.ui_alias_name)
        alias.placeholder:SetText(L.ui_alias_alias)
        self.save:SetLabel(L.ui_alias_save)
    end

    -- Puts a character into the fields, ready to type or change the alias.
    function editor:Load(character, text)
        name.edit:SetText(character or "")
        alias.edit:SetText(text or "")
        alias.edit:SetFocus()
    end

    function editor:ClearFocus()
        name.edit:ClearFocus()
        alias.edit:ClearFocus()
    end
    return editor
end

-- Aliases: the list is the whole page; where aliases show up is in the settings.
function layouts.aliases()
    local names = {
        id = "names",
        category = "aliases",
        label = function()
            return L.ui_tab_names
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
