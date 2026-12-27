# Hell, a mod for WorldBox

People collect sins while they live. When they die they are judged, and sinners fall into one of the seven circles of Hell. The worst end up in the Pit and never leave.

## What it does

* **Sins.** Murder, killing in war, theft, rebellion, starting wars, breaking alliances, taking cities, dark rituals, cannibalism and more are written down for every person. Bad habits (greedy, lustful, bloodlust and so on) and a wasted, greedy or gluttonous life count too. Gifts, peace, books, children and healing count against them. Old sins weigh less.
* **Judgement.** Children are innocent. Everybody else is weighed at death. Too many points mean Hell, for years or forever.
* **Hell.** A moving picture of seven caves and the Pit, with every soul in it. Click one to see the name, the sins, the cause of death and the time left. Pardon a soul to bring the person back to life, set it loose as a demon, or add 50 years.
* **Powers.** Weigh a Soul, Drag to Hell, Forgive Sins, Hell Gate (demons and escaped souls climb out for a year) and Judgement Day.
* **Settings.** Humans only or all civilised peoples, how strict Hell is, how long sinners stay, effects, news, pausing, and gates that open by themselves.

Hell is saved inside the world. A world saved with this mod still loads without it.

## Install

Needs WorldBox 0.51.2 and NeoModLoader. Copy the folder `Hell` into the `Mods` folder of the game and start the game. It runs next to the Great Flood mod.

## For developers

* `Hell/Code/Sins.cs`, `HellBook.cs`: the rules and the book of souls. `Pic.cs`, `HellScene.cs` and their friends: the Hell screen, painted in plain C#. None of these files know the game, so they are tested outside of it.
* The other files connect them to the game. `Patches.cs` lists every place where the mod listens.
* `dotnet run --project tests` runs the checks. `-- pictures <folder>` paints the whole screen into PNG files, `-- icons Hell` paints the icons.
* `tools/build.sh <worldbox folder> <NeoModLoader.dll>` compiles the mod against the files of an installed game.
