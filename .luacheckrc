-- Luacheck config for Exact Item Count (a WoW addon for Retail and WoW: Forever).
-- WoW's interpreter is Lua 5.1-based; only globals listed below are legal —
-- anything else flagged as "undefined" is a typo'd API name or a leaked local.
std = "lua51"

-- Handler signatures (OnEvent, OnClick, dialog callbacks) carry args we don't always use.
unused_args = false

-- `local addonName, ns = ...` is the standard addon-vararg idiom in every file,
-- even where only `ns` is used.
ignore = { "211/addonName" }

-- Locale files hold one string per line, however long: a translator (or a translation
-- tool) needs each value whole, so the line-length limit doesn't apply there.
files["Locales/*.lua"] = { max_line_length = false }

-- Globals this addon owns or appends to.
globals = {
	"ExactItemCountDB",       -- SavedVariable (## SavedVariables in the TOC)
	"SLASH_EXACTITEMCOUNT1",
	"SLASH_EXACTITEMCOUNT2",
	"SlashCmdList",           -- field added, never replaced
	"StaticPopupDialogs",     -- field added, never replaced
}

-- WoW API surface in use (read-only).
read_globals = {
	-- C_ namespaces
	"C_AddOns",
	"C_AuctionHouse",
	"C_Bank",
	"C_Container",
	"C_GameRules",            -- IsGameRuleActive: which WoW: Forever ruleset this is
	"C_Intl",                 -- FoldCase: UTF-8 case folding (12.1.5+)
	"C_Item",
	"C_Mail",
	"C_TooltipInfo",
	"C_TradeSkillUI",
	-- The bare item/currency globals (GetItemInfo, GetItemInfoInstant, GetItemCount,
	-- GetDetailedItemLevelInfo, GetCoinTextureString, ...) are deliberately absent:
	-- patch 12.1.5 removed their deprecation shims (Blizzard_DeprecatedItemScript, which
	-- had aliased them since the 11.0 move into C_Item, plus the currency and socket
	-- shims), so the only spelling that exists in-game is C_Item.* / C_CurrencyInfo.*.
	-- Leaving them out makes a regression fail CI instead of failing in game. Fix the
	-- call site; don't add them here.

	-- frames, mixins, UI utilities
	"CreateAtlasMarkup",
	"CreateFrame",
	"CreateSettingsListSectionHeaderInitializer",
	"DEFAULT_CHAT_FRAME",
	"Enum",
	"GameTooltip",
	"GameTooltip_Hide",
	"hooksecurefunc",
	"ItemLocation",
	"ItemRefTooltip",
	"ShoppingTooltip1",
	"ShoppingTooltip2",
	"MinimalSliderWithSteppersMixin",
	"Settings",
	"StaticPopup_Show",
	"TooltipDataProcessor",
	"TooltipUtil",

	-- key state
	"IsAltKeyDown",
	"IsControlKeyDown",
	"IsShiftKeyDown",

	-- character / realm / client language / which game
	"GetLocale",              -- the client's language, read once by Locale.lua
	"GetNormalizedRealmName",
	"UnitName",
	"WOW_PROJECT_ID",         -- the running game; WOW_PROJECT_CAMELOT is WoW: Forever's
	"WOW_PROJECT_CAMELOT",    -- value for it, defined on that client only

	-- equipped inventory (legacy globals, still current)
	"GetInventoryItemID",
	"GetInventoryItemLink",

	-- mail (legacy globals, still current -- the mail API was never C_-namespaced)
	"CheckInbox",
	"GetInboxNumItems",
	"GetInboxHeaderInfo",
	"GetInboxItem",
	"GetInboxItemLink",
	"GetSendMailItem",
	"GetSendMailItemLink",
	"SendMail",

	-- Blizzard global strings and misc
	"ATTACHMENTS_MAX_RECEIVE", -- Lua globals from Blizzard_MailFrame, not C constants
	"ATTACHMENTS_MAX_SEND",
	"CANCEL",
	"DELETE",
	"INVSLOT_FIRST_EQUIPPED",
	"INVSLOT_LAST_EQUIPPED",
	"ITEM_UPGRADE_TOOLTIP_FORMAT_STRING",
	"time",                   -- WoW's global time(), not os.time
}
