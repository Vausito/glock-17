Glock 17 1.0.0
==============
GTA VI single-player mod (VISE), for game v1.0.2.1.

Turns the game's Klose K17 into a black Glock 17 Gen 5: name, icon and 3D model.
The K17 stays the real gun (stats, ammo, shop, saves), and its sounds do not
change. No game file is modified: the mod only adds files through VISE.


WHAT THE MOD CHANGES
--------------------

  * The Glock 17 model: frame, slide, trigger and magazine. The slide moves
    back when firing, stays back on an empty gun, and the magazine comes out
    and goes in as on the K17.
  * The K17's looks on the Glock: its 13 patterns, its 6 unique K17s (Caminos,
    Dwnply, EJ, Nite Raptor, PTT, San4San), 14 plain two-tone tints and a red
    trigger.
  * The K17's accessories, remade by hand: 2 suppressors, 4 muzzle devices,
    2 lights (Surefire X300U-B and Olight PL-2, on the two light items), the
    long barrel, 3 long magazines (21, 24 and 33 rounds), a magwell (black,
    gold or yellow), the tall iron sights and the plain cover plate.
  * The 4 optics of the store: Trijicon RMR, Vortex Viper, Holosun HE-509T-RD
    and Swampfox Kraken, each with a red dot in the window.
  * A Glock 17 preview in the gun store (done by plugins\glock17_store.asi).
  * A "Glock 17" page in the VISE menu (vise-menu): give the gun, remove it,
    fill ammo, choose a red dot, move the gun by 5 mm, turn it, reset.


REQUIREMENTS
------------

  * GTA VI v1.0.2.1 on PC, with a VISE runner: tested on LMB 0.8.1 with
    VISE 1.2.1, which brings vise-menu (scripts\lib\menu_bridge.luau) and the
    texture plugin (vise-textures.asi, in plugins\). Other runners and VISE
    versions are not tested.
  * Your own copy of the game.


INSTALL
-------

Easy way:
1. Close the game and extract the whole zip anywhere.
2. Double-click Install.cmd. It looks for your LMB and VODKA installs (and other
   VISE runners), shows which ones are ready, and installs where you choose.
   If yours is not listed, pick [B] and select the folder that contains
   vise_core.dll (LMB: the bin folder; VODKA: the vodka.exe folder).
   The installer is a plain PowerShell script (installer\install.ps1): it only
   copies the mod's files.

By hand:
1. Close the game.
2. Find your VISE folder: the one that contains vise_core.dll (for LMB 0.8.1:
   the bin folder).
3. Copy the three folders of this zip (mods, scripts, plugins) into it. You get:
       mods\stream\addon\gl_*.zdr and gl_*.ztyp    (117 models)
       mods\textures\glock17\*.dgtex               (55 textures)
       scripts\glock17.luau
       scripts\glock17_preview.luau
       scripts\lib\glock17_parts.luau
       plugins\glock17_store.asi
   The texture plugin of VISE (plugins\vise-textures.asi) must be enabled: if
   it is in plugins\.disabled, move it into plugins\.
4. Start the game. The model files are read when the game starts: after any
   change, start the game again.


UNINSTALL
---------

Close the game, run Install.cmd, pick your install and choose [R]emove. Or
delete these files from your VISE folder by hand:
  * the gl_*.zdr and gl_*.ztyp files in mods\stream\addon
  * the folder mods\textures\glock17
  * scripts\glock17.luau, scripts\glock17_preview.luau and
    scripts\lib\glock17_parts.luau
  * plugins\glock17_store.asi
The K17 comes back with its own look. Nothing in your saves is lost.


GOOD TO KNOW
------------

  * The Glock takes the K17's place in the game: same weapon, same save data.
  * The paint jobs are the game's own K17 skins laid on the Glock; some small
    colours are ours. A few tints cover only the frame or only the slide, as
    in the store.
  * The red dot of the store optics is drawn on the Glock; the glass is left
    open. The "Red dot" rows of the VISE menu force one optic (or none) and win
    over the store item; "from the store" puts the store choice back.
  * Nite Raptor and San4San keep their own painted RMR on the slide.
  * The "Move gun 5 mm" and "Turn gun 90 degrees" rows are there to fit the
    model to the hand if it ever sits off; "Reset fine tuning" puts it back.


LICENSE
-------

Copyright (c) 2026 Vausito, all rights reserved. The code is there to be read,
not to be reused: please do not reupload the mod or use parts of it without
asking. Videos and pictures are welcome. See LICENSE.txt.

The Glock 17 model is AisuruArmy's (Sketchfab Standard licence); the
accessories are from Sketchfab under CC BY 4.0. See THIRD-PARTY.txt and
CREDITS.txt. Please keep those files with the mod if you share it.


DISCLAIMER
----------

Fan-made, free, single-player only. Do not use online. Not affiliated with or
endorsed by Rockstar Games or Take-Two Interactive. Grand Theft Auto and GTA VI
are trademarks of Take-Two Interactive. Use at your own risk.
