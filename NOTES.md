# Bass Pro: developer notes (not for players)

- This repo folder is the MASTER copy. The addon is the `WillScarlet_BassPro/` subfolder; everything else stays outside it so it is not installed. Edit here, then copy the subfolder into the client's AddOns folder.
- `WillScarlet_BassPro.lua`: the reckoning, the line in tooltips, the Alt-click. `Window.lua`: the window and the minimap button. SavedVariables `BASSPRO_DB`.
- `Data.lua`: **generated**, never edit by hand: `MASTER_DATA_DIR=<server data folder with dbc/ and maps/> python3 tools/make-data.py`; reads the world database in a local MySQL (`MASTER_MYSQL_*`), read only. Re-run after fishing loot, school loot, school spawns or the fishing skill of a zone changed.
- Chance of a fish instead of junk in open water: (skill / (zone skill + 95)) squared, as in the server's `GameObject::GetFishLoot`; a school always gives.
