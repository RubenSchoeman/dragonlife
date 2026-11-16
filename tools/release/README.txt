DragonLife {VERSION}
====================

A multiplayer open-world dragon survival game: start as an egg, grow up,
hunt, fight, court, nest and raise young.

Playing
-------
Linux:    ./DragonLife.x86_64
Windows:  DragonLife.exe

The start menu has New game, Load game, Join a game and Options.
Options -> Controls lists every key and lets you change them.
The ` key (left of 1) opens the debug console (type `help`).

Saves and options are kept in
  Linux:    ~/.local/share/godot/app_userdata/DragonLife/
  Windows:  %APPDATA%\Godot\app_userdata\DragonLife\

Playing together
----------------
New game (or Load game) with Players set to "Host: others may join" starts
a world others can join; the others choose Join a game and type the host's
address. The game uses UDP port 24555 (open
or forward it on the host's router to play over the internet). Everyone
must have the same version.

Dedicated server
----------------
A server with no window and no player of its own:
  Linux:    ./server.sh [--port=24555] [--seed=1] [--save=<name>]
  Windows:  server.bat [--port=24555] [--seed=1] [--save=<name>]
It saves to saves/<name> (default seed<n>) every minute and when you type
`quit` and Enter in its window. `help` lists its other commands (players,
save, net, ...).

Other options (also for the game itself, after `--`):
  --start=<egg|hatchling|juvenile|adolescent|adult>  stage new players start at
  --nosave                                            do not save
