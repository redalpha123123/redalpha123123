using System;
using System.Collections.Generic;
using UnityEngine;

namespace HellBelow
{
    /// <summary>Watches what people do and writes it into their own data, where it is saved with them.</summary>
    internal static class Crimes
    {
        private const string LastSin = "hell_last_sin";
        private const string Forgiven = "hell_forgiven";
        private const string ForHeaven = "hell_chosen";

        private static readonly string[] Keys = BuildKeys();
        private static readonly HashSet<string> Watched = new HashSet<string>();
        private static readonly HashSet<string> DarkPlots = new HashSet<string>
        {
            "clan_ascension", "summon_meteor_rain", "summon_earthquake", "summon_thunderstorm", "summon_stormfront",
            "summon_hellstorm", "big_cast_madness", "cause_rebellion", "summon_demons", "summon_skeletons"
        };

        // What a victim owned before the killer took it.
        private static long _robbed = -1L;
        private static int _robbedWealth;
        private static long _thief = -1L;
        private static int _theftFrame;

        private static string[] BuildKeys()
        {
            var keys = new string[SinBook.DeedCount];
            for (int i = 0; i < keys.Length; i++)
            {
                keys[i] = "hell_deed_" + i;
            }
            return keys;
        }

        public static void Forget()
        {
            _robbed = -1L;
            _thief = -1L;
            _reborn = -1L;
        }

        // ---- who has a soul ----

        /// <summary>People of any civilised kind. No animals, boats, eggs or walking dead.</summary>
        public static bool IsPerson(Actor actor)
        {
            if (actor == null || actor.data == null || actor.asset == null)
            {
                return false;
            }
            ActorAsset asset = actor.asset;
            return asset.civ && asset.has_soul && !asset.is_boat && !asset.unit_zombie && !actor.isEgg();
        }

        /// <summary>Hell only judges humans unless the player wants all peoples.</summary>
        public static bool IsJudged(Actor actor)
        {
            return IsPerson(actor) && (actor.asset.id == "human" || Settings.AllPeoples);
        }

        // ---- picked for Heaven ----

        /// <summary>The player has picked this one for Heaven.</summary>
        public static bool IsPicked(Actor actor)
        {
            actor.data.get(ForHeaven, out int picked);
            return picked != 0;
        }

        public static void Pick(Actor actor, bool picked)
        {
            if (picked)
            {
                actor.data.set(ForHeaven, 1);
            }
            else
            {
                actor.data.removeInt(ForHeaven);
            }
        }

        private static long _reborn = -1L;

        /// <summary>The game gives somebody a new body, and takes the old one away right after this.</summary>
        public static void NewBody(Actor old, Actor body)
        {
            if (old == null || body == null || old.data == null || body.data == null || !IsPicked(old))
            {
                return;
            }
            _reborn = -1L;
            if (IsPerson(body))
            {
                Pick(body, true);
                _reborn = old.data.id;
            }
        }

        /// <summary>A picked person whose body turns into a monster, a demon for example. The soul goes to Heaven instead of getting lost.</summary>
        public static bool LosesSoul(Actor actor)
        {
            return IsPerson(actor) && IsPicked(actor) && _reborn != actor.data.id;
        }

        // ---- the list of deeds ----

        public static void Note(Actor actor, Deed deed)
        {
            if (!IsPerson(actor))
            {
                return;
            }
            string key = Keys[(int)deed];
            actor.data.get(key, out int times);
            actor.data.set(key, Math.Min(9999, times + 1));
            if (SinBook.IsBad(deed))
            {
                actor.data.set(LastSin, (int)Math.Min(int.MaxValue, Underworld.Now));
                actor.data.removeInt(Forgiven);
            }
        }

        public static void Forgive(Actor actor)
        {
            bool picked = IsPicked(actor);
            Clean(actor.data);
            Pick(actor, picked);
            // Bad habits do not count either, until the next bad deed.
            actor.data.set(Forgiven, 1);
        }

        /// <summary>Takes every trace of the mod off. Copies of a person start with a clean soul.</summary>
        public static void Clean(BaseSystemData data)
        {
            foreach (string key in Keys)
            {
                data.removeInt(key);
            }
            data.removeInt(LastSin);
            data.removeInt(Forgiven);
            data.removeInt(ForHeaven);
            data.removeString(HellGate.SoulKey);
        }

        public static bool HasRecord(Actor actor)
        {
            actor.data.get(LastSin, out int last, -1);
            return last >= 0;
        }

        public static Life LifeOf(Actor actor)
        {
            ActorData data = actor.data;
            var life = new Life
            {
                Age = actor.getAge(),
                Births = data.births,
                Level = data.level,
                Kills = data.kills,
                Renown = data.renown,
                Wealth = data.money + data.loot,
                Ruler = actor.isKing() || actor.isCityLeader(),
                Child = actor.isBaby(),
                Picked = IsPicked(actor)
            };
            if (_robbed == data.id)
            {
                life.Wealth = Math.Max(life.Wealth, _robbedWealth);
            }
            for (int i = 0; i < SinBook.DeedCount; i++)
            {
                data.get(Keys[i], out life.Deeds[i]);
            }
            data.get(LastSin, out int last, -1);
            life.YearsSinceSin = last < 0 ? 0f : (float)((Underworld.Now - last) / HellBook.SecondsPerYear);
            data.get(Forgiven, out int forgiven);
            foreach (ActorTrait trait in actor.getTraits())
            {
                if (forgiven == 0 || !SinBook.IsVice(trait.id))
                {
                    life.Traits.Add(trait.id);
                }
            }
            if (forgiven != 0)
            {
                life.Wealth = 0;
                life.Level = 9;
                return life;
            }
            // A meal fills about sixty points. The body burns its rate four times a year, and every child costs fifty.
            int rate = actor.hasSubspecies() ? Math.Max(1, actor.subspecies.getMetabolicRate()) : 1;
            life.Meals = data.food_consumed;
            life.MealsNeeded = (life.Age * 4f * rate + data.births * 50f) / 60f + 1f;
            return life;
        }

        public static Verdict Weigh(Actor actor)
        {
            return SinBook.Judge(LifeOf(actor), Settings.Strictness);
        }

        // ---- killing ----

        /// <summary>Called before the game hands the victim's belongings to the killer.</summary>
        public static void Killed(Actor killer, Actor victim, Kingdom victimKingdom, AttackType type)
        {
            if (killer == null || victim == null || killer == victim || victim.data == null || victim.asset == null)
            {
                return;
            }
            if (IsPerson(victim))
            {
                _robbed = victim.data.id;
                _robbedWealth = victim.data.money + victim.data.loot;
            }
            if (!IsPerson(killer) || victim.asset.is_boat || victim.isAnimal())
            {
                return;
            }
            if (victim.isEgg() && victim.asset.civ && victim.asset.has_soul)
            {
                Note(killer, Deed.ChildKilling);
                return;
            }
            if (!IsPerson(victim))
            {
                Note(killer, Deed.SlewMonster);
                return;
            }
            bool sameKind = killer.isSameSpecies(victim);
            if (sameKind && (type == AttackType.Eaten || killer.hasTrait("savage") && killer.hasCity()))
            {
                Note(killer, Deed.AteFlesh);
            }
            if (victimKingdom != null && victimKingdom.asset != null && victimKingdom.asset.is_forced_by_trait)
            {
                // Mad and possessed people attack everybody. Stopping one is neither a sin nor a good deed.
                return;
            }
            if (victim.isKing())
            {
                Note(killer, Deed.Regicide);
            }
            bool family = killer.isParentOf(victim) || killer.isChildOf(victim) || killer.hasLover() && killer.lover == victim
                || killer.isRelatedTo(victim);
            if (family)
            {
                Note(killer, Deed.KinSlaying);
                return;
            }
            if (victim.isBaby())
            {
                Note(killer, Deed.ChildKilling);
                return;
            }
            Kingdom own = killer.hasKingdom() ? killer.kingdom : null;
            bool civil = own != null && victimKingdom != null && own.isCiv() && victimKingdom.isCiv();
            if (civil && own == victimKingdom)
            {
                Note(killer, Deed.Murder);
            }
            else if (civil && World.world.wars.isInWarWith(own, victimKingdom))
            {
                Note(killer, Deed.WarKill);
            }
            else
            {
                Note(killer, Deed.KilledStranger);
            }
        }

        // ---- stealing ----

        /// <summary>Called before the purse changes hands.</summary>
        public static void Stole(Actor thief, Actor victim)
        {
            if (victim != null && victim.data != null && victim.data.money + victim.data.loot > 0)
            {
                NoteTheft(thief);
            }
        }

        /// <summary>One robbery counts once, even when it was the purse and the sword.</summary>
        public static void NoteTheft(Actor thief)
        {
            if (thief == null || thief.data == null || _thief == thief.data.id && _theftFrame == Time.frameCount)
            {
                return;
            }
            _thief = thief.data.id;
            _theftFrame = Time.frameCount;
            Note(thief, Deed.Theft);
        }

        // ---- plots ----

        /// <summary>Puts an ear on every plot. The game runs a plot's action once, when it succeeds.</summary>
        public static void WatchPlots()
        {
            foreach (PlotAsset asset in AssetManager.plots_library.list)
            {
                if (asset.action == null || !Watched.Add(asset.id))
                {
                    continue;
                }
                string id = asset.id;
                PlotAction original = asset.action;
                asset.action = actor =>
                {
                    // The action may end the plot or change sides, so ask for the author first.
                    Actor author = actor;
                    try
                    {
                        Actor planner = actor == null || actor.plot == null ? null : actor.plot.getAuthor();
                        author = planner ?? actor;
                    }
                    catch (Exception e)
                    {
                        HellMod.Problem("A plot has no author", e);
                    }
                    bool done = original(actor);
                    if (done)
                    {
                        try
                        {
                            PlotDone(id, author);
                        }
                        catch (Exception e)
                        {
                            HellMod.Problem("A plot could not be written down", e);
                        }
                    }
                    return done;
                };
            }
        }

        private static void PlotDone(string id, Actor author)
        {
            if (author.isRekt())
            {
                return;
            }
            switch (id)
            {
                case "rebellion":
                    Note(author, Deed.Rebellion);
                    break;
                case "new_war":
                    Note(author, Deed.StartedWar);
                    break;
                case "alliance_destroy":
                    Note(author, Deed.BrokeAlliance);
                    break;
                case "attacker_stop_war":
                case "alliance_create":
                    Note(author, Deed.MadePeace);
                    break;
                default:
                    if (DarkPlots.Contains(id))
                    {
                        Note(author, Deed.DarkRite);
                    }
                    break;
            }
        }
    }
}
