using System.Collections.Generic;
using ai;
using ai.behaviours;
using NeoModLoader.utils;
using UnityEngine;

namespace GreatFlood
{
    /// <summary>The Ark: a big boat that may stand on dry land, takes passengers in pairs and saves them from the water.</summary>
    internal static class Ark
    {
        public const string AssetId = "great_flood_ark";
        public const string JobId = "great_flood_ark_job";
        public const string TaskSail = "great_flood_ark_sail";
        public const string TaskBoard = "great_flood_board";
        public const string TaskFlee = "great_flood_flee";
        private const string TaskInside = "sit_inside_boat";
        private const string PlacedKey = "great_flood_placed";
        private const int MaxPassengers = 120;

        /// <summary>Tiles per second, close enough to plan a voyage with.</summary>
        public const float SailSpeed = 4.4f;

        /// <summary>A child born at sea would fall into the water, so births wait until the mother is ashore.</summary>
        private static readonly string[] Births = { "pregnant", "pregnant_parthenogenesis", "budding", "taking_roots" };

        private static long _id = -1L;
        private static readonly List<long> Invited = new List<long>();
        private static float _boardTimer;
        private static float _careTimer;
        private static float _leaveTimer;
        private static int _leaveAt;

        public static int InvitedCount => Invited.Count;

        /// <summary>True when the player put the Ark somewhere on purpose, so the flood should not move it.</summary>
        public static bool PlacedByPlayer { get; private set; }

        public static long Id => Actor == null ? -1L : _id;

        public static Actor Actor
        {
            get
            {
                if (_id < 0L)
                {
                    return null;
                }
                Actor actor = World.world.units.get(_id);
                if (actor == null || !actor.isAlive() || actor.asset.id != AssetId)
                {
                    _id = -1L;
                    return null;
                }
                return actor;
            }
        }

        public static Boat Boat
        {
            get
            {
                Actor actor = Actor;
                return actor == null ? null : actor.getSimpleComponent<Boat>();
            }
        }

        public static void AddAssets()
        {
            BehaviourTaskActor sail = AssetManager.tasks_actor.add(new BehaviourTaskActor { id = TaskSail, locale_key = "task_great_flood_sail" });
            sail.setIcon("ui/Icons/iconBoat");
            sail.addBeh(new BehArkFindWay());
            sail.addBeh(new BehGoToTileTarget());
            sail.addBeh(new BehRandomWait(1f, 3f));

            BehaviourTaskActor board = AssetManager.tasks_actor.add(new BehaviourTaskActor { id = TaskBoard, locale_key = "task_great_flood_board" });
            board.setIcon("ui/Icons/iconBoat");
            board.speed_multiplier = 1.6f;
            board.addBeh(new BehArkWalkTo());
            board.addBeh(new BehGoToTileTarget { limit_pathfinding_regions = 12 });
            board.addBeh(new BehArkEnter());

            BehaviourTaskActor flee = AssetManager.tasks_actor.add(new BehaviourTaskActor { id = TaskFlee, locale_key = "task_great_flood_flee" });
            flee.setIcon("ui/Icons/actor_traits/iconAgile");
            flee.speed_multiplier = 1.5f;
            flee.addBeh(new BehFindHighGround());
            flee.addBeh(new BehGoToTileTarget { limit_pathfinding_regions = 8 });
            flee.addBeh(new BehRandomWait(1f, 3f));

            ActorJob job = AssetManager.job_actor.add(new ActorJob { id = JobId });
            job.addTask(TaskSail);

            ActorAsset ark = AssetManager.actor_library.clone(AssetId, "$boat$");
            ark.name_locale = "great_flood_ark";
            ark.icon = "great_flood/ark";
            ark.show_icon_inspect_window = true;
            ark.show_icon_inspect_window_id = "great_flood/ark";
            ark.need_colored_sprite = false;
            ark.ignore_blocks = true;
            ark.move_from_block = false;
            ark.die_on_blocks = false;
            ark.die_in_lava = false;
            ark.cancel_beh_on_land = false;
            ark.run_to_water_when_on_fire = false;
            ark.skip_fight_logic = true;
            ark.can_attack_buildings = false;
            ark.can_be_moved_by_powers = false;
            ark.can_be_cloned = false;
            ark.allow_possession = false;
            ark.allow_strange_urge_movement = false;
            ark.inspect_home = false;
            ark.inspect_kills = false;
            ark.inspect_experience = false;
            ark.can_level_up = false;
            ark.count_as_unit = false;
            ark.show_on_meta_layer = false;
            ark.experience_given = 0;
            ark.boat_type = string.Empty;
            ark.job = new[] { JobId };
            ark.decision_ids = null;
            ark.base_stats["health"] = 20000f;
            ark.base_stats["speed"] = 22f;
            ark.base_stats["scale"] = 0.3f;
            ark.base_stats["armor"] = 50f;
            AssetLinker.LinkActorAsset(ark);
        }

        public static void Reset()
        {
            _id = -1L;
            Invited.Clear();
            PlacedByPlayer = false;
            _leaveAt = 0;
        }

        /// <summary>Looks for an Ark on a map that was just loaded.</summary>
        public static void Find(long wantedId)
        {
            _id = wantedId;
            Actor found = Actor;
            if (found == null)
            {
                foreach (Actor actor in World.world.units.getSimpleList())
                {
                    if (actor.asset.id == AssetId && actor.isAlive())
                    {
                        found = actor;
                        _id = actor.getID();
                        break;
                    }
                }
            }
            bool placed = false;
            if (found != null)
            {
                found.data.get(PlacedKey, out placed);
            }
            PlacedByPlayer = placed;
        }

        /// <summary>The note is kept on the Ark itself, so that it is saved with it.</summary>
        private static void SetPlacedByPlayer(Actor ark, bool placed)
        {
            PlacedByPlayer = placed;
            ark.data.set(PlacedKey, placed);
        }

        /// <summary>The guest list as text, for the save file.</summary>
        public static string InvitedText()
        {
            return string.Join(",", Invited);
        }

        public static void SetInvited(string text)
        {
            Invited.Clear();
            foreach (string part in text.Split(','))
            {
                if (long.TryParse(part, out long id))
                {
                    Invited.Add(id);
                }
            }
        }

        /// <summary>Builds the Ark on this tile, or brings the one that exists here.</summary>
        public static Actor PlaceAt(WorldTile tile, bool byPlayer)
        {
            Actor actor = Actor;
            if (actor == null)
            {
                actor = World.world.units.spawnNewUnit(AssetId, tile, false, false, 0f);
                if (actor == null)
                {
                    return null;
                }
                _id = actor.getID();
                actor.setName(Texts.Get("great_flood_ark"));
            }
            else
            {
                actor.cancelAllBeh();
                actor.spawnOn(tile);
            }
            SetPlacedByPlayer(actor, byPlayer);
            EffectsLibrary.spawnAt("fx_teleport_blue", tile.posV3, 0.5f);
            MusicBox.playSound("event:/SFX/UNIQUE/SpawnWhoosh", tile);
            return actor;
        }

        /// <summary>Puts the Ark on low, open ground close to where most creatures live.</summary>
        public static Actor PlaceNearLife(FloodWater water)
        {
            Actor existing = Actor;
            if (existing != null && PlacedByPlayer)
            {
                return existing;
            }
            WorldTile home = FindCrowd();
            WorldTile best = null;
            float bestScore = float.MinValue;
            WorldTile[] tiles = World.world.tiles_list;
            for (int i = 0; i < 400; i++)
            {
                WorldTile tile;
                if (home != null && i < 320)
                {
                    int range = 12 + i / 8;
                    tile = World.world.GetTile(home.x + Randy.randomInt(-range, range + 1), home.y + Randy.randomInt(-range, range + 1));
                }
                else
                {
                    tile = tiles[Randy.randomInt(0, tiles.Length)];
                }
                if (tile == null || !IsOpenGround(tile))
                {
                    continue;
                }
                if (home != null && home.region != null && tile.region != null && home.Type.ground && !tile.isSameIsland(home) && i < 320)
                {
                    continue;
                }
                float score = -water.ElevationOf(tile) * 2f - Crowding(tile, 2) * 0.35f + Randy.randomFloat(0f, 0.2f);
                if (home != null)
                {
                    score -= Toolbox.DistTile(tile, home) / 30f;
                }
                if (score > bestScore)
                {
                    bestScore = score;
                    best = tile;
                }
            }
            if (best == null)
            {
                best = home ?? tiles[tiles.Length / 2 + MapBox.width / 2];
            }
            return PlaceAt(best, false);
        }

        /// <summary>Picks who may come: a pair of every kind, a few more of the thinking ones, and all favourites.</summary>
        public static void Invite(int pairs)
        {
            Invited.Clear();
            var chosen = new HashSet<long>();
            var thinking = new List<Subspecies>();
            var animals = new List<Subspecies>();
            foreach (Subspecies kind in World.world.subspecies.list)
            {
                if (kind == null || !kind.isAlive() || kind.units.Count == 0)
                {
                    continue;
                }
                (kind.isSapient() ? thinking : animals).Add(kind);
            }
            foreach (Actor actor in World.world.units.getSimpleList())
            {
                if (chosen.Count < MaxPassengers / 2 && actor.isFavorite() && CanCome(actor))
                {
                    chosen.Add(actor.getID());
                }
            }
            // Big peoples and animals first, so that a crowded world loses its rarest splinter groups, not its main ones.
            thinking.Sort((a, b) => b.units.Count.CompareTo(a.units.Count));
            animals.Sort((a, b) => b.units.Count.CompareTo(a.units.Count));
            for (int round = 0; round < pairs + 1; round++)
            {
                foreach (Subspecies kind in thinking)
                {
                    TakePair(kind, chosen);
                }
                if (round < pairs)
                {
                    foreach (Subspecies kind in animals)
                    {
                        TakePair(kind, chosen);
                    }
                }
            }
            Invited.AddRange(chosen);
        }

        private static void TakePair(Subspecies kind, HashSet<long> chosen)
        {
            if (chosen.Count + 2 > MaxPassengers)
            {
                return;
            }
            Actor him = null;
            Actor her = null;
            float bestHim = float.MinValue;
            float bestHer = float.MinValue;
            WorldTile ark = Actor == null ? null : Actor.current_tile;
            int step = Mathf.Max(1, kind.units.Count / 200);
            for (int i = Randy.randomInt(0, step); i < kind.units.Count; i += step)
            {
                Actor actor = kind.units[i];
                if (!CanCome(actor) || !actor.isAdult() || chosen.Contains(actor.getID()))
                {
                    continue;
                }
                float score = 0f;
                float span = actor.stats["lifespan"];
                if (span > 0f)
                {
                    score -= actor.getAge() / span * 1.5f;
                }
                if (ark != null)
                {
                    score -= Toolbox.DistTile(actor.current_tile, ark) / 120f;
                }
                if (actor.isKing())
                {
                    score += 0.4f;
                }
                if (actor.isSexMale())
                {
                    if (score > bestHim)
                    {
                        bestHim = score;
                        him = actor;
                    }
                }
                else if (score > bestHer)
                {
                    bestHer = score;
                    her = actor;
                }
            }
            if (him != null)
            {
                chosen.Add(him.getID());
            }
            if (her != null)
            {
                chosen.Add(her.getID());
            }
        }

        private static bool CanCome(Actor actor)
        {
            return actor != null && actor.isAlive() && !actor.asset.is_boat && !actor.isWaterCreature() && !actor.isEgg()
                && !actor.asset.special && actor.asset.can_be_moved_by_powers && !actor.is_inside_boat && actor.current_tile != null;
        }

        /// <summary>Sends the invited ones towards the Ark while there is time.</summary>
        public static void UpdateBoarding(float elapsed)
        {
            _boardTimer -= elapsed;
            Boat boat = Boat;
            if (_boardTimer > 0f || boat == null)
            {
                return;
            }
            _boardTimer = 1.5f;
            WorldTile ark = boat.actor.current_tile;
            foreach (long id in Invited)
            {
                Actor actor = World.world.units.get(id);
                if (actor == null || !CanCome(actor) || actor.isTask(TaskBoard) || actor.current_tile.region == null || ark.region == null)
                {
                    continue;
                }
                if (Toolbox.DistTile(actor.current_tile, ark) <= 3f)
                {
                    Enter(actor, boat);
                }
                else if (actor.current_tile.isSameIsland(ark))
                {
                    actor.cancelAllBeh();
                    actor.setTask(TaskBoard, true, false, false);
                }
            }
        }

        /// <summary>The door closes: whoever has not made it on foot is lifted on board.</summary>
        public static void CloseDoor()
        {
            Boat boat = Boat;
            if (boat == null)
            {
                return;
            }
            int effects = 0;
            foreach (long id in Invited)
            {
                Actor actor = World.world.units.get(id);
                if (actor == null || !CanCome(actor))
                {
                    continue;
                }
                if (effects++ < 40)
                {
                    EffectsLibrary.spawnAt("fx_teleport_blue", actor.current_position, actor.stats["scale"]);
                }
                Enter(actor, boat);
            }
            Invited.Clear();
            // From here on the sea decides where the Ark goes, so the next flood may build it in a better place.
            SetPlacedByPlayer(boat.actor, false);
            MusicBox.playSound("event:/SFX/DROPS/DropBlessing", boat.actor.current_tile);
        }

        public static void Enter(Actor actor, Boat boat)
        {
            if (actor == null || boat == null || !actor.isAlive() || actor.is_inside_boat)
            {
                return;
            }
            actor.cancelAllBeh();
            actor.embarkInto(boat);
        }

        /// <summary>Food, rest and health for everybody on board, once a second.</summary>
        public static void CareForPassengers(float elapsed)
        {
            _careTimer -= elapsed;
            if (_careTimer > 0f)
            {
                return;
            }
            _careTimer = 1f;
            Boat boat = Boat;
            if (boat == null)
            {
                return;
            }
            foreach (Actor actor in boat.getPassengers())
            {
                if (!actor.isAlive())
                {
                    continue;
                }
                actor.setNutrition(actor.getMaxNutrition());
                actor.setMaxStamina();
                if (actor.getHealth() < actor.getMaxHealth())
                {
                    actor.restoreHealth(Mathf.Max(1, actor.getMaxHealth() / 10));
                }
                foreach (string birth in Births)
                {
                    if (actor.hasStatus(birth))
                    {
                        actor.addStatusEffect(birth, 10f, false);
                    }
                }
                if (!actor.isTask(TaskInside))
                {
                    actor.setTask(TaskInside, true, false, false);
                }
            }
        }

        public static int CountPassengers()
        {
            Boat boat = Boat;
            return boat == null ? 0 : boat.countPassengers();
        }

        /// <summary>Lets the passengers walk out one after the other. Returns true when the Ark is empty.</summary>
        public static bool LetOneOut(float elapsed)
        {
            Boat boat = Boat;
            if (boat == null || !boat.hasPassengers())
            {
                return true;
            }
            _leaveTimer -= elapsed;
            if (_leaveTimer > 0f)
            {
                return false;
            }
            _leaveTimer = Mathf.Min(0.35f, 12f / Mathf.Max(1, boat.countPassengers()));
            WorldTile shore = FindShore(boat.actor.current_tile);
            Actor next = null;
            foreach (Actor actor in boat.getPassengers())
            {
                next = actor;
                break;
            }
            boat.removePassenger(next);
            if (next != null && next.isAlive())
            {
                next.disembarkTo(boat, shore);
                if (_leaveAt++ % 2 == 0)
                {
                    EffectsLibrary.spawnAt("fx_hearts", next.current_position, next.stats["scale"]);
                }
            }
            return false;
        }

        /// <summary>Everybody out at once, for when a flood is called off or cut short.</summary>
        public static void LetAllOut()
        {
            Invited.Clear();
            Boat boat = Boat;
            if (boat != null && boat.hasPassengers())
            {
                boat.unloadPassengers(FindShore(boat.actor.current_tile), false);
            }
        }

        /// <summary>The closest dry place where creatures can stand, going round in rings from the given tile.</summary>
        private static WorldTile FindShore(WorldTile from)
        {
            int limit = Mathf.Max(MapBox.width, MapBox.height);
            int found = 0;
            WorldTile pick = null;
            for (int r = 1; r < limit; r++)
            {
                for (int k = -r; k <= r; k++)
                {
                    Look(from.x + k, from.y + r, ref pick, ref found);
                    Look(from.x + k, from.y - r, ref pick, ref found);
                    if (k > -r && k < r)
                    {
                        Look(from.x + r, from.y + k, ref pick, ref found);
                        Look(from.x - r, from.y + k, ref pick, ref found);
                    }
                }
                if (pick != null && (r >= 2 || found > 6))
                {
                    return pick;
                }
            }
            return pick ?? from;
        }

        private static void Look(int x, int y, ref WorldTile pick, ref int found)
        {
            WorldTile tile = World.world.GetTile(x, y);
            if (tile == null || !tile.Type.ground || tile.Type.lava || tile.region == null || tile.region.island == null
                || tile.region.island.getTileCount() < 40)
            {
                return;
            }
            found++;
            if (Randy.randomInt(0, found) == 0)
            {
                pick = tile;
            }
        }

        private static WorldTile FindCrowd()
        {
            City biggest = null;
            foreach (City city in World.world.cities.list)
            {
                if (city != null && city.isAlive() && city.getTile() != null
                    && (biggest == null || city.units.Count > biggest.units.Count))
                {
                    biggest = city;
                }
            }
            if (biggest != null)
            {
                return biggest.getTile();
            }
            List<Actor> units = World.world.units.getSimpleList();
            for (int i = 0; i < 60 && units.Count > 0; i++)
            {
                Actor actor = units[Randy.randomInt(0, units.Count)];
                if (actor.isAlive() && !actor.isWaterCreature() && actor.current_tile != null && actor.current_tile.Type.ground)
                {
                    return actor.current_tile;
                }
            }
            return null;
        }

        private static bool IsOpenGround(WorldTile tile)
        {
            if (!tile.Type.ground || tile.Type.lava || tile.hasBuilding() || tile.region == null)
            {
                return false;
            }
            foreach (WorldTile next in tile.neighboursAll)
            {
                if (!next.Type.ground)
                {
                    return false;
                }
            }
            return true;
        }

        private static int Crowding(WorldTile tile, int range)
        {
            int found = 0;
            for (int x = -range; x <= range; x++)
            {
                for (int y = -range; y <= range; y++)
                {
                    WorldTile other = World.world.GetTile(tile.x + x, tile.y + y);
                    if (other == null || other.hasBuilding())
                    {
                        found++;
                    }
                }
            }
            return found;
        }
    }

    /// <summary>
    /// The Ark drifts while the sea is high, and heads for its landing place once the water falls. Where the player has
    /// put it, it stays at anchor.
    /// </summary>
    internal sealed class BehArkFindWay : BehaviourActionActor
    {
        public override BehResult execute(Actor pActor)
        {
            WorldTile here = pActor.current_tile;
            if (!here.Type.ocean)
            {
                pActor.timer_action = 1.5f;
                return BehResult.RestartTask;
            }
            WorldTile landing = FloodDirector.LandingFor(here);
            if (landing != null)
            {
                if (Toolbox.DistTile(here, landing) <= 1.5f)
                {
                    // Over the mountain now: stay and wait for the ground to come up.
                    pActor.timer_action = 2f;
                    return BehResult.RestartTask;
                }
                if (landing.Type.ocean && landing.region != null && here.region != null && landing.isSameIsland(here))
                {
                    pActor.beh_tile_target = landing;
                    return BehResult.Continue;
                }
            }
            if (FloodDirector.ArkAnchored)
            {
                pActor.timer_action = 2f;
                return BehResult.RestartTask;
            }
            WorldTile next = ActorTool.getRandomTileForBoat(pActor);
            if (next == null || !next.Type.ocean)
            {
                pActor.timer_action = 1f;
                return BehResult.RestartTask;
            }
            pActor.beh_tile_target = next;
            return BehResult.Continue;
        }
    }

    internal sealed class BehArkWalkTo : BehaviourActionActor
    {
        public override BehResult execute(Actor pActor)
        {
            Actor ark = Ark.Actor;
            if (ark == null || FloodDirector.Phase != FloodPhase.Omen)
            {
                return BehResult.Stop;
            }
            WorldTile there = ark.current_tile;
            if (there.region == null || !pActor.current_tile.isSameIsland(there))
            {
                return BehResult.Stop;
            }
            pActor.beh_tile_target = there;
            return BehResult.Continue;
        }
    }

    internal sealed class BehArkEnter : BehaviourActionActor
    {
        public override BehResult execute(Actor pActor)
        {
            Boat boat = Ark.Boat;
            if (boat == null || FloodDirector.Phase != FloodPhase.Omen)
            {
                return BehResult.Stop;
            }
            if (Toolbox.DistTile(pActor.current_tile, boat.actor.current_tile) > 4f)
            {
                return BehResult.RestartTask;
            }
            pActor.embarkInto(boat);
            return BehResult.Skip;
        }
    }

    /// <summary>Runs from the water to the highest spot nearby.</summary>
    internal sealed class BehFindHighGround : BehaviourActionActor
    {
        public override BehResult execute(Actor pActor)
        {
            FloodWater water = FloodDirector.Water;
            WorldTile here = pActor.current_tile;
            if (water == null || here.region == null)
            {
                return BehResult.Stop;
            }
            WorldTile best = null;
            float bestScore = water.ElevationOf(here) + 0.03f;
            for (int i = 0; i < 18; i++)
            {
                int range = 6 + i;
                WorldTile tile = World.world.GetTile(here.x + Randy.randomInt(-range, range + 1), here.y + Randy.randomInt(-range, range + 1));
                if (tile == null || !tile.Type.ground || tile.Type.lava || tile.region == null || !tile.isSameIsland(here))
                {
                    continue;
                }
                float score = water.ElevationOf(tile);
                if (score > bestScore)
                {
                    bestScore = score;
                    best = tile;
                }
            }
            if (best == null)
            {
                return BehResult.Stop;
            }
            pActor.beh_tile_target = best;
            return BehResult.Continue;
        }
    }
}
