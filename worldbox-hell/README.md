# Heaven and Hell, a mod for WorldBox

People are judged when they die. Sinners fall into one of the seven circles of Hell and stay there forever. The chosen, children and good people who obey the law go to Heaven.

## What it does

* **Sins.** Murder, killing in war, theft, rebellion, starting wars, breaking alliances, taking cities, dark rituals, cannibalism and more are written down for every person. Bad habits (greedy, lustful, bloodlust and so on) and a wasted, greedy or gluttonous life count too. Gifts, peace, books, children and healing count against them. Old sins weigh less.
* **Hell.** Too many points mean Hell, and nobody gets out by waiting. The worst fall into the Pit, where they turn into demons after 150 years.
* **Heaven.** It takes the chosen (picked by the player, blessed, or with the trait Chosen One), everybody who dies as a child, and good people: never broke the law, and at least as much good as bad. Whoever is not bad enough for Hell and not good enough for Heaven simply rests in peace.
* **Looking in.** Two moving pictures with every soul in them. Click one to see the name, the life and the cause of death. Bring a soul back to life, or set a sinner loose as a demon.
* **Powers.** Weigh a Soul, Forgive Sins, Choose for Heaven, Raise to Heaven, Drag to Hell, Hell Gate (demons and escaped souls climb out until you use the power again, never too many at a time) and Judgement Day.
* **Can't Die.** A trait for any creature, or for all of its kind and their children. Nothing kills it: no war, no hunger, no old age and no act of god. Whoever is beaten in a fight falls down for a moment and gets up again, so cities can still be conquered.
* **Angels.** A people of its own, with wings and halos. Angels hover over the ground, found cities and kingdoms, have children and go to war like the others, and they are born with Can't Die.
* **Settings.** Humans only or all civilised peoples, how strict Hell is, effects, news, pausing, and gates that open by themselves.

Both places are saved inside the world. Worlds from version 1.0.0 keep their souls. A world saved with this mod still loads without it, **unless angels live in it**: the game cannot open a world with a people it does not know. The save file stays whole, so the world opens again once the mod is back.

## Install

Needs WorldBox 0.51.2 and NeoModLoader. Copy the folder `Hell` into the `Mods` folder of the game and start the game. It runs next to the Great Flood mod.

## For developers

* `Hell/Code/Sins.cs`, `HellBook.cs`: the rules and the book of souls (Heaven is a second book). `SoulScene.cs` is what the two screens share, `HellScene.cs` and `HeavenScene.cs` are the screens, painted in plain C# with `Pic.cs`. None of these files know the game, so they are tested outside of it.
* `Undying.cs` is the trait Can't Die. `Angels.cs` adds the people, `AngelArt.cs` paints the wings and halos onto the game's own human figures while the game starts, so no picture of the game is part of this mod.
* The other files connect them to the game. `Patches.cs` lists every place where the mod listens.
* `dotnet run --project tests` runs the checks. `-- pictures <folder>` paints both screens into PNG files, `-- icons Hell` paints the icons.
* `tools/build.sh <worldbox folder> <NeoModLoader.dll>` compiles the mod against the files of an installed game.
