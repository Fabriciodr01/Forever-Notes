-- Forever Notes - English strings.
-- Every user-facing string goes through ns.L. A missing key falls back to the key itself,
-- so a typo shows up as raw text instead of an error.
local _, ns = ...

local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

L.ADDON_TITLE        = "Forever Notes"
L.LOADED             = "v%s loaded. Type %s for help."
L.HELP_HEADER        = "Commands:"
L.HELP_TOGGLE        = "open/close the notes list"
L.HELP_ADD           = "quick note without location (if an NPC is targeted: linked to it, at your position)"
L.HELP_ZONE          = "quick note for your current zone"
L.HELP_HERE          = "quick note at your exact position"
L.HELP_PANEL         = "show/hide this zone's to-do panel"
L.HELP_AT            = "note at X Y in your current zone (45.3 or 45,3)"
L.HELP_DEBUG         = "print diagnostics and toggle debug messages"
L.HELP_SAVETEST      = "write a test value to saved data"
L.HELP_VERSION       = "show the addon version"
L.HELP_HELP          = "show this list"
L.HELP_EXAMPLES      = "Examples: %s zone buy 20 linen cloth · %s here herbs by this tree · %s at 45,3 67,8 class trainer"
L.SLASH_TAKEN        = "%s is used by another addon, use %s"
L.DEBUG_ON           = "Debug messages ON"
L.DEBUG_OFF          = "Debug messages OFF"
L.SAVETEST_WRITTEN   = "Saved test value #%d at %s. Now fully exit the game, restart, and run %s debug."
L.VERSION            = "Version %s (interface %s)"

-- Note types
L.TYPE_GENERAL       = "General"
L.TYPE_TOBUY         = "To Buy"
L.TYPE_PROFESSION    = "Profession"
L.TYPE_CLASSTRAINING = "Class Training"
L.TYPE_QUEST         = "Quest"
L.TYPE_NPC           = "NPC"
L.TYPE_RARE          = "Rare / Mob"
L.TYPE_GATHERING     = "Gathering"

-- Notes & groups
L.GROUP_GENERAL      = "General"
L.LINKED_TO          = "linked to %s"

-- Slash feedback
L.ADDED              = 'added "%s" — %s'
L.NO_POSITION        = "Your position isn't available here (instances hide it)."
L.AT_USAGE           = "Usage: %s at <x> <y> <text>   e.g. 45.3 67.8 or 45,3 67,8"
L.AT_AMBIGUOUS       = "Use a space between X and Y: %s at 45 67 <text>"
L.AT_RANGE           = "X and Y must be between 0 and 100."
L.AT_NO_ZONE         = "No zone map here (instance or non-zone map). Use the editor to pick a zone."
L.DELETED            = "Note deleted."
L.RESTORED           = 'restored "%s" — %s'

-- List window
L.NEW_NOTE           = "+ New note"
L.EDIT_NOTE          = "Edit note"
L.HISTORY            = "History"
L.HISTORY_ON         = "Hide history"
L.CLEAR_ALL          = "Clear all"
L.FOOTER_HISTORY     = "%d completed in history"
L.TT_HISTORY         = "Show or hide completed notes. They appear grayed out in their zone, above the open notes. Uncheck one to reopen it."
L.TT_COMPLETED       = "Completed %s"
L.DELETE_CONFIRM     = 'Delete "%s"? This can\'t be undone.'
L.CLEAR_HISTORY_CONFIRM = "Remove all completed notes from history? This can't be undone."
L.CURRENT_ZONE       = "(you are here)"
L.FOOTER             = "%d open"
L.FOOTER_DONE        = "%d open · %d done (move to History at your next login)"
L.EMPTY_HINT         = "No notes yet. How to add notes:\n\n• Click \"+ New note\" above\n• Type %s zone <text> for a note about the zone you're in\n  (or  add / here / at x y)\n• Later: click on the world map, or right-click an NPC"
L.TT_TYPE            = "Type"
L.TT_TAGS            = "Tags"
L.TT_NPC             = "NPC"
L.TT_ZONE            = "Zone"
L.TT_COORDS          = "Coords"
L.TT_DISTANCE        = "Distance"
L.TT_DONE            = "Done — moves to History at your next login"
L.TT_EDIT            = "Edit"
L.TT_DELETE          = "Delete"
L.YARDS              = "%d yd"

-- Editor
L.FIELD_TEXT         = "Note"
L.FIELD_TYPE         = "Type"
L.FIELD_ICON         = "Pin icon"
L.FIELD_TAGS         = "Tags (comma-separated)"
L.FIELD_NPC          = "NPC name (optional)"
L.FIELD_ZONE         = "Zone (optional — leave empty for General)"
L.FIELD_SPOT         = "Exact spot (optional, 0-100)"
L.CURRENT_ZONE_BUTTON = "Current zone"
L.TT_ZONE_MENU       = "Pick a zone from the list"
L.NO_ZONE            = "No zone (General)"
L.UNKNOWN_ZONE       = "Unknown zone — pick one from the suggestions or the ▾ list."
L.SPOT_NEEDS_ZONE    = "An exact spot needs a zone."
L.USE_MY_POSITION    = "Use my position"
L.PICK_ZONE          = "Pick a zone"
L.CURRENT_ZONE_ITEM  = "Current zone: %s"
L.ICON_DEFAULT       = "Use the type's icon"
L.TT_PICK_ICON       = "Choose the pin icon"
L.TT_TAG_SUGGESTIONS = "Add an existing tag"
L.NO_TAGS_YET        = "No tags yet"
L.BAD_COORDS         = "Fill both X and Y with numbers from 0 to 100 (45.3 or 45,3), or leave both empty."
L.TEXT_REQUIRED      = "Write something first — the note text can't be empty."
L.DISCARD_CHANGES    = "Discard your unsaved changes to this note?"
L.SAVE               = "Save"
L.CANCEL             = "Cancel"
L.DELETE             = "Delete"


-- Zone notifications
L.ZONE_TODO          = "%d thing to do here"
L.ZONE_TODO_PLURAL   = "%d things to do here"
L.LEAVE_TITLE        = "Leaving %s?"
L.LEAVE_BODY         = "You still have %s here."
L.LEAVE_ONE          = "1 thing to do"
L.LEAVE_MANY         = "%d things to do"
L.LEAVE_TAXI         = "Flight path"
L.LEAVE_TELEPORT     = "Teleport"
L.LEAVE_EDGE         = "Zone edge"
L.OPEN               = "Open"
L.MORE_NOTES         = "+%d more"
L.PANEL_EMPTY        = "Nothing to do here. Add something with +"
L.PANEL_ADD          = "Add a note for this zone"
L.TT_ZONE_BUTTON     = "Click: show this zone's to-do list\nDrag: move this button"
L.NO_ZONE_HERE       = "No zone here (instance?)."
L.TT_TOAST          = "Click to open this zone's to-do list. Drag to move."
L.ZONE_PLACEHOLDER   = "Type a zone…"
