using System;
using System.Collections.Generic;
using UnityEngine;

namespace HellBelow
{
    /// <summary>Takes living people to Hell or Heaven, and brings the dead back to the map.</summary>
    internal static class Reaper
    {
        /// <summary>Causes of death that the game does not have.</summary>
        public const int Dragged = 100;
        public const int Judged = 101;
        public const int Raised = 102;

        private const string Transformed = "transformation_done";

        private static readonly HashSet<string> LeftBehind = new HashSet<string>
        {
            "death_mark", "infected", "mush_spores", "tumor_infection", "plague", "madness", "death_bomb", "death_nuke",
            "miracle_born", "desire_alien_mold", "desire_computer", "desire_golden_egg", "desire_harp"
        };

        private static Actor _taking;
        private static int _cause;
        private static bool _taken;

        // ---- death ----

        /// <summary>Everything about a dying person is still in place here. One moment later the game clears it.</summary>
        public static void Died(Actor actor, AttackType type, bool counts)
        {
            if (actor == null || actor.data == null || actor.asset == null || !actor.isAlive())
            {
                // Corpses pass through here a second time when they are removed.
                return;
            }
            Vector2 place = actor.current_position;
            actor.data.get(HellGate.SoulKey, out string inside);
            if (!string.IsNullOrEmpty(inside))
            {
                actor.data.removeString(HellGate.SoulKey);
                HellGate.Caught(HellBook.Unpack(inside), place);
                return;
            }
            // People who are infected or cursed turn into monsters in the moment they are killed.
            bool risen = type == AttackType.Metamorphosis && !actor.hasHealth();
            bool taken = type == AttackType.Metamorphosis && actor.hasHealth() && Crimes.LosesSoul(actor);
            if (!counts && !risen && !taken)
            {
                return;
            }
            if (risen && Crimes.IsPerson(actor))
            {
                BaseSimObject by = actor.attackedBy;
                if (by != null && !by.isRekt() && by.isActor())
                {
                    Crimes.Killed(by.a, actor, actor.hasKingdom() ? actor.kingdom : null, AttackType.Weapon);
                }
            }
            bool forced = ReferenceEquals(actor, _taking);
            if (!Crimes.IsPerson(actor) || !forced && !Crimes.IsJudged(actor) && !Crimes.IsPicked(actor))
            {
                return;
            }
            if (risen && actor.hasSubspeciesTrait("fenix_born") && actor.isPrettyOld())
            {
                // Born again from the ashes in the same moment, so there is no soul to judge yet.
                return;
            }
            Underworld.Judge(actor, forced ? _cause : (int)type, forced);
            if (forced)
            {
                _taken = true;
            }
        }

        /// <summary>Kills a person the normal way and sends the soul to Hell, or to Heaven with the cause Raised. False when something protected them.</summary>
        public static bool Take(Actor actor, int cause)
        {
            if (actor.isRekt() || !actor.hasHealth() || !Crimes.IsPerson(actor))
            {
                return false;
            }
            if (Undying.Has(actor))
            {
                return false;
            }
            actor.data.get(Transformed, out bool transformed);
            bool invincible = actor._has_status_invincible;
            // Otherwise a cursed person would turn into a skeleton instead of dying.
            actor.setTransformed();
            actor._has_status_invincible = false;
            _taking = actor;
            _cause = cause;
            _taken = false;
            try
            {
                actor.getHitFullHealth(AttackType.Divine);
                if (actor.isAlive() && !actor.hasHealth())
                {
                    actor.checkDeath();
                }
            }
            finally
            {
                _taking = null;
            }
            if (!_taken && actor.data != null && actor.isAlive())
            {
                if (!transformed)
                {
                    actor.data.removeBool(Transformed);
                }
                actor._has_status_invincible = invincible;
            }
            return _taken;
        }

        /// <summary>Removes a body without a death, a corpse or anything left on the ground.</summary>
        public static void Vanish(Actor actor)
        {
            if (actor.isRekt())
            {
                return;
            }
            if (actor.hasEquipment())
            {
                actor.equipment.destroyAllEquipment();
            }
            actor.removeByMetamorphosis();
        }

        // ---- coming back ----

        /// <summary>Gives a soul its old body back, close to its city or where it died.</summary>
        public static Actor Revive(Soul soul)
        {
            if (AssetManager.actor_library.get(soul.AssetId) == null)
            {
                return null;
            }
            City city = World.world.cities.get(soul.CityId);
            if (city.isRekt() || city.isNeutral())
            {
                city = null;
            }
            WorldTile tile = FindGround(city, soul.X, soul.Y);
            if (tile == null)
            {
                return null;
            }
            var data = new ActorData
            {
                id = World.world.units.get(soul.Id) == null ? soul.Id : World.world.map_stats.getNextId("unit"),
                asset_id = soul.AssetId,
                name = soul.Name,
                custom_name = true,
                sex = soul.Female ? ActorSex.Female : ActorSex.Male,
                favorite = soul.Favorite,
                created_time = Underworld.Now,
                age_overgrowth = Math.Max(1, soul.Age),
                kills = soul.Kills,
                level = Math.Max(1, soul.Level),
                head = soul.Head,
                phenotype_index = soul.PhenotypeIndex,
                phenotype_shade = soul.PhenotypeShade,
                subspecies = soul.SubspeciesId,
                culture = soul.CultureId,
                language = soul.LanguageId,
                religion = soul.ReligionId,
                clan = soul.ClanId,
                profession = UnitProfession.Unit,
                saved_traits = KeptTraits(soul),
                x = tile.x,
                y = tile.y
            };
            if (city != null)
            {
                data.cityID = city.getID();
                data.civ_kingdom_id = city.kingdom.getID();
            }
            else
            {
                Kingdom kingdom = World.world.kingdoms.get(soul.KingdomId);
                if (!kingdom.isRekt())
                {
                    data.civ_kingdom_id = kingdom.getID();
                }
            }
            Actor actor = World.world.units.loadObject(data);
            if (actor == null)
            {
                return null;
            }
            // When the old kind of people has died out, the game has just given this one a new kind and not worked out its numbers yet.
            actor.updateStats();
            // Whoever died of old age gets some years to use the second chance.
            float lifespan = actor.stats["lifespan"];
            if (lifespan > 1f && soul.Age > lifespan * 0.6f)
            {
                actor.data.age_overgrowth = Math.Max(18, (int)(lifespan * 0.5f));
            }
            Crimes.Forgive(actor);
            actor.event_full_stats = true;
            actor.setStatsDirty();
            actor.setNutrition(actor.getMaxNutrition());
            EffectsLibrary.spawn("fx_spawn", tile);
            return actor;
        }

        private static List<string> KeptTraits(Soul soul)
        {
            var kept = new List<string>();
            foreach (string trait in soul.TraitList())
            {
                if (trait.Length > 0 && trait[0] != '@' && !LeftBehind.Contains(trait))
                {
                    kept.Add(trait);
                }
            }
            return kept;
        }

        // ---- places ----

        public static bool IsGoodGround(WorldTile tile)
        {
            return tile != null && tile.Type != null && tile.Type.ground && !tile.Type.block && !tile.Type.liquid && !tile.Type.lava
                && !tile.Type.damage_units && !tile.isOnFire() && tile.region != null && tile.region.island != null;
        }

        /// <summary>First the city, then the place itself and around it, then any land at all.</summary>
        public static WorldTile FindGround(City city, int x, int y)
        {
            if (city != null)
            {
                for (int i = 0; i < 30 && city.zones.Count > 0; i++)
                {
                    WorldTile tile = city.zones.GetRandom().getRandomTile();
                    if (IsGoodGround(tile) && !tile.hasBuilding())
                    {
                        return tile;
                    }
                }
            }
            WorldTile center = World.world.GetTile(x, y);
            if (center != null)
            {
                if (IsGoodGround(center))
                {
                    return center;
                }
                for (int i = 0; i < 40; i++)
                {
                    int range = 3 + i / 2;
                    WorldTile tile = World.world.GetTile(x + Randy.randomInt(-range, range + 1), y + Randy.randomInt(-range, range + 1));
                    if (IsGoodGround(tile))
                    {
                        return tile;
                    }
                }
            }
            return AnyGround();
        }

        public static WorldTile AnyGround()
        {
            for (int i = 0; i < 40; i++)
            {
                WorldTile tile = World.world.islands_calculator.tryGetRandomGround();
                if (IsGoodGround(tile))
                {
                    return tile;
                }
            }
            return null;
        }
    }
}
