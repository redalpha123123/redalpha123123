using System;
using System.Collections.Generic;
using ai.behaviours;
using UnityEngine;

namespace HellBelow
{
    /// <summary>
    /// The trait Can't Die. Nothing kills whoever has it: no weapon, no hunger, no old age and no act of god. Somebody who is
    /// beaten in a fight falls down for a moment and gets up again, so that a war between two undying peoples can still be won.
    /// </summary>
    internal static class Undying
    {
        public const string TraitId = "hell_cant_die";

        private const string StunnedId = "stunned";
        private const string FallenId = "hell_fallen";

        /// <summary>Health never falls below this share. Any lower, and the game makes people run away or change sides.</summary>
        private const float Lowest = 0.35f;
        private const float Risen = 0.75f;
        /// <summary>In game seconds. A city needs about ten seconds without defenders to fall.</summary>
        private const float DownSeconds = 20f;
        private const int MostWithoutCity = 300;

        /// <summary>The game needs these to be able to end, or it gets stuck.</summary>
        private static readonly HashSet<string> Never = new HashSet<string> { "worm", "printer", "sand_spider", "crabzilla" };
        private static readonly string[] Illnesses =
        {
            "infected", "plague", "tumor_infection", "mush_spores", "death_mark", "crippled", "eyepatch", "skin_burns"
        };

        /// <summary>Who lies on the ground, and until when.</summary>
        private static readonly Dictionary<long, double> Down = new Dictionary<long, double>();
        private static readonly List<long> Rising = new List<long>();
        private static ActorTrait _trait;

        public static void AddAssets()
        {
            // The game has already linked its own traits when mods are loaded, so everything is set right here.
            var trait = new ActorTrait
            {
                id = TraitId,
                group_id = "protection",
                path_icon = "ui/Icons/hell/undying",
                type = TraitType.Positive,
                rarity = Rarity.R3_Legendary,
                priority = 100,
                needs_to_be_explored = false,
                unlocked_with_achievement = false,
                show_in_knowledge_window = false,
                show_for_unlockables_ui = false,
                can_be_given = true,
                can_be_removed = true,
                can_be_in_book = false,
                spawn_random_trait_allowed = false,
                is_mutation_box_allowed = false,
                rate_birth = 0,
                rate_acquire_grow_up = 0,
                rate_inherit = 0,
                opposite_traits = new HashSet<ActorTrait>()
            };
            AssetManager.traits.add(trait);
            // An illness that can neither kill nor end would stay for ever, and so would every wound of a long war.
            var cured = new List<ActorTrait>();
            foreach (string id in Illnesses)
            {
                ActorTrait illness = AssetManager.traits.get(id);
                if (illness == null)
                {
                    continue;
                }
                illness.opposite_traits = illness.opposite_traits ?? new HashSet<ActorTrait>();
                illness.opposite_traits.Add(trait);
                trait.opposite_traits.Add(illness);
                cured.Add(illness);
            }
            trait.traits_to_remove = cured.ToArray();
            foreach (string id in new[] { "drowning", "ash_fever" })
            {
                StatusAsset status = AssetManager.status.get(id);
                if (status == null)
                {
                    continue;
                }
                var opposites = new List<string>(status.opposite_traits ?? new string[0]) { TraitId };
                status.opposite_traits = opposites.ToArray();
            }
            _trait = trait;
            AddFallen();
        }

        /// <summary>Tough creatures cannot be stunned, but even they must fall down when they are beaten.</summary>
        private static void AddFallen()
        {
            StatusAsset stunned = AssetManager.status.get(StunnedId);
            if (stunned == null)
            {
                return;
            }
            StatusAsset fallen = AssetManager.status.clone(FallenId, StunnedId);
            fallen.opposite_traits = null;
            fallen.tier = StatusTier.Basic;
            // The game has filled these in for its own states before mods are loaded.
            fallen.material = stunned.material;
            fallen.sprite_list = stunned.sprite_list;
            fallen.need_visual_render = stunned.need_visual_render;
        }

        public static void Forget()
        {
            Down.Clear();
        }

        // ---- who has it ----

        /// <summary>True for everybody alive who cannot die. Called for every hit, so it is quick.</summary>
        public static bool Has(Actor actor)
        {
            return _trait != null && actor != null && actor.data != null && actor.traits.Contains(_trait) && actor.isAlive() && CanHave(actor);
        }

        public static bool CanHave(Actor actor)
        {
            return actor.asset != null && !actor.asset.is_boat && !Never.Contains(actor.asset.id);
        }

        public static void Give(Actor actor)
        {
            if (CanHave(actor))
            {
                actor.addTrait(_trait, true);
            }
        }

        public static void Take(Actor actor)
        {
            actor.removeTrait(_trait);
            Down.Remove(actor.data.id);
        }

        /// <summary>True when children of this kind of creature are born with the trait.</summary>
        public static bool HasWholeKind(ActorAsset kind)
        {
            return HasWholeKind(kind, null, out _);
        }

        private static bool HasWholeKind(ActorAsset kind, Subspecies except, out bool others)
        {
            others = false;
            foreach (Subspecies people in World.world.subspecies)
            {
                if (people == except || people.isRekt() || people.getActorAsset() != kind)
                {
                    continue;
                }
                others = true;
                if (people.getActorBirthTraits().hasTrait(_trait))
                {
                    return true;
                }
            }
            return false;
        }

        /// <summary>Gives the trait to every creature of this kind and to all their children, or takes it back.</summary>
        public static int SetWholeKind(ActorAsset kind, bool undying)
        {
            foreach (Subspecies people in World.world.subspecies)
            {
                if (people.isRekt() || people.getActorAsset() != kind)
                {
                    continue;
                }
                if (undying)
                {
                    people.getActorBirthTraits().addTrait(_trait, true);
                }
                else
                {
                    people.getActorBirthTraits().removeTrait(_trait);
                }
            }
            int count = 0;
            foreach (Actor actor in new List<Actor>(World.world.units.getSimpleList()))
            {
                if (actor.isRekt() || actor.asset != kind)
                {
                    continue;
                }
                if (undying)
                {
                    Give(actor);
                }
                else
                {
                    Take(actor);
                }
                actor.startColorEffect(ActorColorEffect.White);
                count++;
            }
            return count;
        }

        /// <summary>A new branch of a people has appeared. It is like the others of its kind, and the first angels cannot die.</summary>
        public static void NewPeople(Subspecies people)
        {
            ActorAsset kind = people.getActorAsset();
            if (_trait == null || kind == null)
            {
                return;
            }
            if (HasWholeKind(kind, people, out bool others) || !others && kind.id == Angels.Id)
            {
                people.getActorBirthTraits().addTrait(_trait, true);
            }
        }

        /// <summary>Children of two undying parents are undying too. One hero does not make a whole family undying.</summary>
        public static void Born(Actor child, Actor parent1, Actor parent2)
        {
            if (!Has(parent1))
            {
                return;
            }
            // Some kinds need only one parent. For the others, a missing one means that the father has died before the birth.
            bool alone = parent2 == null && !(parent1.hasSubspecies() && parent1.subspecies.isReproductionSexual());
            if (alone || Has(parent2))
            {
                Give(child);
            }
        }

        /// <summary>A copy of its only parent. The game leaves out the traits that everybody of its kind is born with.</summary>
        public static void Copied(Actor child, Actor parent)
        {
            if (Has(parent) || _trait != null && child.hasSubspecies() && child.subspecies.getActorBirthTraits().hasTrait(_trait))
            {
                Give(child);
            }
        }

        /// <summary>True for an illness or a wound that would drive the trait out. It does not get in.</summary>
        public static bool KeepsOut(Actor actor, ActorTrait illness)
        {
            return Has(actor) && illness != null && _trait.opposite_traits.Contains(illness);
        }

        // ---- not dying ----

        private static int LowestOf(Actor actor)
        {
            return Mathf.Max(1, Mathf.CeilToInt(actor.getMaxHealth() * Lowest));
        }

        /// <summary>Makes a hit smaller, so that it cannot kill. Everything else about the hit stays as it is.</summary>
        public static void Soften(Actor actor, ref float damage, bool skipIfShake)
        {
            if (!actor.hasHealth() || actor.is_invincible || skipIfShake && actor._shake_active)
            {
                return;
            }
            int health = actor.getHealth();
            int lowest = Mathf.Min(LowestOf(actor), health);
            if (health > lowest)
            {
                damage = Mathf.Min(damage, health - lowest);
                return;
            }
            // Every hit takes at least one point, so that point is given first.
            actor.data.health = health + 1;
            damage = Mathf.Min(damage, 1f);
        }

        /// <summary>After a hit: whoever has nothing left to lose falls down, but only when somebody did this to them.</summary>
        public static void Hit(Actor actor, BaseSimObject by)
        {
            if (by == null || by == actor || by.isRekt() || actor.getHealth() > LowestOf(actor) || Down.ContainsKey(actor.data.id))
            {
                return;
            }
            Down[actor.data.id] = World.world.getCurWorldTime() + DownSeconds;
            actor.clearAttackTarget();
            actor.makeStunned(DownSeconds);
            if (!actor.hasStatus(StunnedId))
            {
                actor.addStatusEffect(FallenId, DownSeconds);
            }
            // A dragon only forgets its enemies when they are dead.
            if (by.isActor())
            {
                by.a.getActorComponent<Dragon>()?.aggroTargets.Remove(actor);
            }
        }

        /// <summary>The last net, for everything that kills without a hit. True when the creature stays alive.</summary>
        public static bool Refuses(Actor actor, AttackType type)
        {
            // When a body is exchanged for another one, the new one is already there.
            if (type == AttackType.Metamorphosis || !Has(actor))
            {
                return false;
            }
            Mend(actor);
            return true;
        }

        public static void Mend(Actor actor)
        {
            if (!actor.hasHealth())
            {
                actor.data.health = LowestOf(actor);
            }
        }

        public static void Tick()
        {
            if (Down.Count == 0)
            {
                return;
            }
            double now = World.world.getCurWorldTime();
            Rising.Clear();
            foreach (KeyValuePair<long, double> fallen in Down)
            {
                if (fallen.Value <= now)
                {
                    Rising.Add(fallen.Key);
                }
            }
            foreach (long id in Rising)
            {
                Down.Remove(id);
                Actor actor = World.world.units.get(id);
                if (Has(actor))
                {
                    actor.data.health = Mathf.Max(actor.data.health, Mathf.CeilToInt(actor.getMaxHealth() * Risen));
                    actor.finishStatusEffect(StunnedId);
                    actor.finishStatusEffect(FallenId);
                    actor.timer_action = 0f;
                }
            }
        }

        /// <summary>Lies beaten on the ground. Such people are left alone and hold no city.</summary>
        public static bool IsDown(BaseSimObject somebody)
        {
            return Down.Count > 0 && somebody != null && somebody.isActor() && Down.ContainsKey(somebody.a.data.id);
        }

        /// <summary>True when a city has warriors, but all of them lie on the ground.</summary>
        public static bool NobodyStands(City city)
        {
            if (Down.Count == 0 || !city._professions_dict.TryGetValue(UnitProfession.Warrior, out List<Actor> warriors) || warriors.Count == 0)
            {
                return false;
            }
            foreach (Actor warrior in warriors)
            {
                if (!warrior.isRekt() && !IsDown(warrior))
                {
                    return false;
                }
            }
            return true;
        }

        /// <summary>Somebody eats or hunts a creature that never dies. Without this they would never stop.</summary>
        public static void Bitten(Actor eater, ref BehResult result)
        {
            if (result != BehResult.RepeatStep || eater == null || eater.beh_actor_target == null || !eater.beh_actor_target.isActor())
            {
                return;
            }
            Actor prey = eater.beh_actor_target.a;
            if (Has(prey) && (IsDown(prey) || prey.getHealth() <= LowestOf(prey) || eater.getNutrition() >= eater.getMaxNutrition()))
            {
                result = BehResult.Stop;
            }
        }

        /// <summary>Where nobody dies, children are only born when there is a house for them. Otherwise the world would fill up.</summary>
        public static bool TooMany(Actor parent)
        {
            if (!Has(parent))
            {
                return false;
            }
            return parent.hasCity() ? parent.city.status.housing_free <= 0
                : parent.hasSubspecies() && parent.subspecies.countUnits() >= MostWithoutCity;
        }

        /// <summary>Thrown over the edge of the world. True when the creature was put back.</summary>
        public static bool BackFromTheEdge(Actor actor)
        {
            if (!Has(actor) || actor.inMapBorder())
            {
                return false;
            }
            Vector2 place = actor.current_position;
            WorldTile tile = Toolbox.getTileAt(place.x, place.y);
            if (tile == null)
            {
                return false;
            }
            actor.setCurrentTilePosition(tile);
            return true;
        }
    }
}
