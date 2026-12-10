ForeverDungeonJournal: Boss Spells
==================================

This is a companion addon. Install it beside the ForeverDungeonJournal addon;
it depends on ForeverDungeonJournal and does not modify that addon's files.

In the journal's Bosses view, use the Items and Spells buttons above the
selected boss's list. Items shows the original loot list. Spells shows that
boss's ability rows in the same pane. Selecting another boss updates the
spell list automatically. The buttons are hidden on Recipes & Patterns and
Trash Drops pages.

Long spell lists show a Compact/Detailed button when detailed rows would
overflow the pane. The choice is saved per boss by this companion addon.

Boss ability data belongs in Data.lua. The base list was imported from the
supplied ForeverBossSpellsWithIcons.txt file, then supplemented with
Wowhead ability pages and supplied spell-name/icon data. Paired NPCs are
combined under the journal's shared boss page. Dungeon and boss keys use the
names stored by ForeverDungeonJournal_NS.DB. Spell icons may use a numeric
FileDataID or an Interface\Icons texture path. Some Forever spell entries do
not have a public spell ID; those rows show their supplied name and icon but
cannot open an ID-based client spell tooltip. Some bosses still have no
verified ability rows and show the empty-state message.

Raid spell data is included for Onyxia's Lair, 5 Barrow Deeps bosses, and 9
Hyjal Summit boss entries. Vaelorian, Elder Sendariel, Lady Starsong, and Mave
Whisperwind are combined under Council of Thorns. Each entry uses the spell IDs
and icon names from the provided Wowhead: Forever ability lists. The remaining
raid encounters can be filled in as their spell data becomes available.

License
-------
The original addon code and data mappings are licensed under MIT; see LICENSE.
Third-party game content, assets, and linked source material are not relicensed here.
