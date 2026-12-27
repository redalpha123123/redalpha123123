using System.Collections.Generic;
using UnityEngine;

namespace GreatFlood
{
    /// <summary>One big wave: runs over the sea, breaks over the coast, tears things down and flows back.</summary>
    internal sealed class Tsunami
    {
        public const string PowerId = "great_flood_tsunami";
        private const float Reach = 46f;
        private const float RunSpeed = 15f;
        private const float BackSpeed = 9f;
        private const float HoldTime = 2.5f;
        private const int MaxWaves = 4;

        private static readonly List<Tsunami> Waves = new List<Tsunami>();

        private struct Land
        {
            public WorldTile Tile;
            public TileType Main;
            public TopTileType Top;
            public float Cost;
        }

        public static bool Running => Waves.Count > 0;

        private readonly WorldTile _start;
        private readonly List<WaveReach.Hit> _hits;
        private readonly List<Land> _covered = new List<Land>();
        private float _time;
        private int _front;
        private float _back = -1f;

        private Tsunami(WorldTile start)
        {
            _start = start;
            WorldTile[] tiles = World.world.tiles_list;
            _hits = WaveReach.Compute(MapBox.width, MapBox.height, start.data.tile_id, Reach, i => PriceOf(tiles[i]));
        }

        /// <summary>Starts a wave at the clicked water, or at the sea next to a clicked coast.</summary>
        public static bool Start(WorldTile tile)
        {
            if (!FloodDirector.WorldReady || tile == null)
            {
                return false;
            }
            if (FloodDirector.Active)
            {
                Texts.Tip("great_flood_tip_no_tsunami");
                return false;
            }
            if (Waves.Count >= MaxWaves)
            {
                Texts.Tip("great_flood_tip_waves");
                return false;
            }
            WorldTile sea = FindSea(tile);
            if (sea == null)
            {
                Texts.Tip("great_flood_tip_needs_sea");
                return false;
            }
            Waves.Add(new Tsunami(sea));
            MusicBox.playSound("event:/SFX/NATURE/EarthQuake", sea);
            MusicBox.playSound("event:/SFX/DROPS/DropWaterBomb", sea);
            World.world.startShake(1.2f, 0.02f, 1.6f);
            return true;
        }

        public static void Update(float elapsed)
        {
            for (int i = Waves.Count - 1; i >= 0; i--)
            {
                if (!Waves[i].Step(elapsed))
                {
                    Waves.RemoveAt(i);
                }
            }
        }

        /// <summary>Puts all covered land back at once: before a save, and before a great flood takes its picture of the map.</summary>
        public static void RestoreNow()
        {
            for (int i = Waves.Count - 1; i >= 0; i--)
            {
                Waves[i].Uncover(-1f);
            }
            Waves.Clear();
        }

        public static void Forget()
        {
            Waves.Clear();
        }

        private bool Step(float elapsed)
        {
            _time += elapsed;
            float reach = _time * RunSpeed;
            while (_front < _hits.Count && _hits[_front].Cost <= reach)
            {
                Break(_hits[_front]);
                _front++;
            }
            if (_front < _hits.Count)
            {
                return true;
            }
            if (_back < 0f)
            {
                float end = _hits.Count == 0 ? 0f : _hits[_hits.Count - 1].Cost;
                if (_time < end / RunSpeed + HoldTime)
                {
                    return true;
                }
                _back = end;
                MusicBox.playSound("event:/SFX/NATURE/FillWaterTile", _start);
            }
            _back -= BackSpeed * elapsed;
            Uncover(_back);
            return _covered.Count > 0 && _back > -1f;
        }

        private void Break(WaveReach.Hit hit)
        {
            WorldTile tile = World.world.tiles_list[hit.Tile];
            float power = 1f - hit.Cost / Reach;
            World.world.flash_effects.flashPixel(tile, 18, Randy.randomChance(0.3f) ? ColorType.White : ColorType.Blue);
            bool land = !tile.main_type.ocean;
            if (land && PriceOf(tile) > 0f)
            {
                _covered.Add(new Land
                {
                    Tile = tile,
                    Main = tile.main_type,
                    Top = tile.top_type != null && tile.top_type.is_biome ? tile.top_type : null,
                    Cost = hit.Cost
                });
                MapAction.terraformTile(tile, TileLibrary.shallow_waters, null, FloodWater.Drown);
            }
            if (Randy.randomChance(land ? 0.06f : 0.015f))
            {
                EffectsLibrary.spawnAtTile("fx_water_splash", tile, 0.2f);
            }
            if (tile.hasUnits())
            {
                tile.doUnits(actor => Strike(actor, power));
            }
        }

        private void Strike(Actor actor, float power)
        {
            if (!actor.isAlive() || actor.asset.id == Ark.AssetId || actor.asset.special || actor.isInAir() || actor.isInsideSomething())
            {
                return;
            }
            float push = 0.8f + 2.2f * power;
            actor.calculateForce(actor.current_position.x, actor.current_position.y, _start.x, _start.y, push, 0f, true);
            if (actor.isWaterCreature() && !actor.asset.is_boat)
            {
                return;
            }
            float damage = Mathf.Max(8f, actor.getMaxHealth() * (0.12f + 0.3f * power));
            actor.getHit(damage, true, AttackType.Drowning, null, false, false, false);
        }

        /// <summary>Gives back all land that lies further out than the given cost, the last covered first.</summary>
        private void Uncover(float down)
        {
            while (_covered.Count > 0)
            {
                Land land = _covered[_covered.Count - 1];
                if (land.Cost < down)
                {
                    return;
                }
                _covered.RemoveAt(_covered.Count - 1);
                if (land.Tile.main_type.ocean)
                {
                    MapAction.terraformTile(land.Tile, land.Main, land.Top, FloodWater.Drown);
                }
            }
        }

        private static float PriceOf(WorldTile tile)
        {
            TileType type = tile.main_type;
            if (type.ocean)
            {
                return 1f;
            }
            if (type.lava || type.block || type.can_be_filled_with_ocean || type.grey_goo || tile.Type.block || tile.Type.wall)
            {
                return 0f;
            }
            if (type.height_min < 108)
            {
                return 1.3f;
            }
            if (type.height_min < 128)
            {
                return 1.9f;
            }
            return type.height_min < 199 ? 3.4f : 0f;
        }

        private static WorldTile FindSea(WorldTile from)
        {
            if (from.main_type.ocean)
            {
                return from;
            }
            WorldTile best = null;
            float bestDistance = float.MaxValue;
            for (int x = -14; x <= 14; x++)
            {
                for (int y = -14; y <= 14; y++)
                {
                    WorldTile tile = World.world.GetTile(from.x + x, from.y + y);
                    float distance = x * x + y * y;
                    if (tile != null && tile.main_type.ocean && distance < bestDistance)
                    {
                        bestDistance = distance;
                        best = tile;
                    }
                }
            }
            return best;
        }
    }
}
