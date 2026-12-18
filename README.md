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

Controller focus uses ForeverDungeonJournal's built-in gamepad navigation.
The Items and Spells tabs, compact toggle, and spell rows can be focused; A
activates a focused control, X switches between Items and Spells, and the
triggers scroll the spell list.

After selecting a boss with the controller, press A on the focused Spells
button. Focus then moves to the first spell so the triggers can scroll it.

If you do not have a controller, the journal has a keyboard simulation mode.
With the journal open, run:

```text
/run ForeverDungeonJournal_NS.fakePad=true; ForeverDungeonJournalFrame.FocusGamepad()
```

Use the arrow keys to move, Enter to activate, X to switch between Items and
Spells, Backspace to go back, and Insert/Delete to scroll. To turn simulation
off, run:

```text
/run ForeverDungeonJournal_NS.fakePad=nil; ForeverDungeonJournalFrame.UnfocusGamepad()
```

Boss ability data belongs in Data.lua. The base list was imported from the
supplied ForeverBossSpellsWithIcons.txt file, then supplemented with
Wowhead ability pages and supplied spell-name/icon data. Paired NPCs are
combined under the journal's shared boss page. Dungeon and boss keys use the
names stored by ForeverDungeonJournal_NS.DB. Spell icons may use a numeric
FileDataID or an Interface\Icons texture path. Some Forever spell entries do
not have a public spell ID; those rows show their supplied name and icon but
cannot open an ID-based client spell tooltip. Some bosses still have no
verified ability rows and show the empty-state message.

Raid spell data is included for Onyxia's Lair, 8 Barrow Deeps bosses, and 10
Hyjal Summit boss entries. Vaelorian, Elder Sendariel, Lady Starsong, and Mave
Whisperwind are combined under Council of Thorns. Each entry uses the spell IDs
and icon names from the provided Wowhead: Forever ability lists. The remaining
raid encounters can be filled in as their spell data becomes available.

License
-------
The original addon code and data mappings are licensed under MIT; see LICENSE.
Third-party game content, assets, and linked source material are not relicensed here.
