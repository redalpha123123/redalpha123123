using System;
using System.Collections.Generic;
using UnityEngine;

namespace GreatFlood
{
    /// <summary>
    /// The water on the real map. Remembers the land before the flood, turns tiles into sea while the level
    /// rises, and gives every tile back its old ground, and later its grass and trees, when the level falls.
    /// </summary>
    internal sealed class FloodWater
    {
        private struct Waiting
        {
            public int Tile;
            public float Due;
            public int Tries;
        }

        private const float SoilDelay = 5f;
        private const float PlantDelay = 7f;
        private const int PlantTries = 6;

        private static TerraformOptions _drown;
        private static TerraformOptions _grow;

        private readonly WorldTile[] _tiles;
        private readonly LandRecord _record;
        private readonly FloodModel _model;
        private readonly TileType[] _water;
        private readonly Queue<Waiting> _soil = new Queue<Waiting>();
        private readonly Queue<Waiting> _plants = new Queue<Waiting>();
        private readonly Action<int, int> _apply;
        private float _clock;

        public FloodModel Model => _model;

        public bool Regrowing => _soil.Count > 0 || _plants.Count > 0;

        /// <summary>True when nothing of the flood is left on the map.</summary>
        public bool Gone => _model.Level <= 0f && _model.Settled && !Regrowing;

        private FloodWater(LandRecord record)
        {
            _tiles = World.world.tiles_list;
            _record = record;
            _model = new FloodModel(record.Width, record.Height, record.Bands, record.Seed);
            _water = new[]
            {
                null,
                TileLibrary.shallow_waters,
                TileLibrary.close_ocean,
                TileLibrary.deep_ocean
            };
            _apply = Apply;
        }

        /// <summary>Terraforming that drowns buildings but leaves geysers and volcanoes alone, as the game's own water does.</summary>
        public static TerraformOptions Drown
        {
            get { return _drown; }
        }

        public static void AddAssets()
        {
            _drown = AssetManager.terraform.add(new TerraformOptions
            {
                id = "great_flood_drown",
                destroy_buildings = true,
                remove_frozen = true,
                remove_fire = true,
                remove_burned = true,
                ignore_buildings = new List<string> { "geyser", "volcano", "geyser_acid" }
            });
            _grow = AssetManager.terraform.add(new TerraformOptions
            {
                id = "great_flood_grow",
                remove_frozen = true
            });
        }

        /// <summary>Takes a picture of the whole map as it is now.</summary>
        public static FloodWater Capture()
        {
            WorldTile[] tiles = World.world.tiles_list;
            var record = new LandRecord(MapBox.width, MapBox.height, Randy.randomInt(1, 1000000));
            for (int i = 0; i < tiles.Length; i++)
            {
                WorldTile tile = tiles[i];
                record.Bands[i] = BandOf(tile.main_type);
                RecordGround(record, i, tile);
                Building building = tile.building;
                if (building != null && building.current_tile == tile)
                {
                    record.Plant[i] = PlantIndex(record, building);
                }
            }
            return new FloodWater(record);
        }

        /// <summary>Brings back a flood that was running when the map was saved. Returns null when that is not possible.</summary>
        public static FloodWater Load(string text, float level, int p1, int p2, int p3)
        {
            LandRecord record = LandRecord.Decode(text, MapBox.width, MapBox.height);
            if (record == null || World.world.tiles_list.Length != record.Bands.Length)
            {
                return null;
            }
            var water = new FloodWater(record);
            int count = water._model.Order.Length;
            if (p1 < p2 || p2 < p3 || p3 < 0 || p1 > count)
            {
                return null;
            }
            water._model.Level = Mathf.Clamp(level, 0f, FloodModel.FullLevel);
            water._model.P1 = p1;
            water._model.P2 = p2;
            water._model.P3 = p3;
            for (int i = 0; i < record.Flags.Length; i++)
            {
                if ((record.Flags[i] & LandRecord.FlagSoilWaits) != 0)
                {
                    water._soil.Enqueue(new Waiting { Tile = i, Due = 1f });
                }
                else if ((record.Flags[i] & LandRecord.FlagPlantWaits) != 0)
                {
                    water._plants.Enqueue(new Waiting { Tile = i, Due = 3f });
                }
            }
            return water;
        }

        public string Encode()
        {
            return _record.Encode();
        }

        public float ElevationOf(WorldTile tile)
        {
            return _model.Elevation[tile.data.tile_id];
        }

        /// <summary>Main ground type a tile had before the flood, or null when it is not known any more.</summary>
        public TileType GroundBefore(int tile)
        {
            return AssetManager.tiles.get(_record.Names[_record.Main[tile]]);
        }

        /// <summary>True where lava will glow again once the water is gone. No place to land.</summary>
        public bool IsLavaBelow(int tile)
        {
            TileType ground = GroundBefore(tile);
            return ground != null && ground.lava;
        }

        /// <summary>How many tiles of lava and mountain lie within five tiles of this one.</summary>
        public int RoughAround(int tile)
        {
            const int range = 5;
            int found = 0;
            int x = tile % _record.Width;
            int y = tile / _record.Width;
            for (int j = Math.Max(0, y - range); j <= Math.Min(_record.Height - 1, y + range); j++)
            {
                for (int i = Math.Max(0, x - range); i <= Math.Min(_record.Width - 1, x + range); i++)
                {
                    int other = j * _record.Width + i;
                    if (_model.BandOf(other) >= Band.Mountains || IsLavaBelow(other))
                    {
                        found++;
                    }
                }
            }
            return found;
        }

        /// <summary>Grass or another biome that grew on a tile before the flood, or null.</summary>
        public TopTileType TopBefore(int tile)
        {
            return _record.Top[tile] != 0 ? AssetManager.top_tiles.get(_record.Names[_record.Top[tile]]) : null;
        }

        /// <summary>
        /// High, open ground with soil that the water will reach, on a piece of land big enough to start again. The land
        /// where the Ark was built comes first. Bare rock, and places beside lava or mountains, are only for need.
        /// Works on dry land only, so before the water rises. Returns -1 when there is no such place.
        /// </summary>
        public int ChooseLanding(int start, float target, Func<WorldTile, int> landSize, Func<WorldTile, bool> sameLand)
        {
            int covered = _model.CountUpTo(target - 0.01f);
            int first = _model.CountUpTo(0f);
            float size = Math.Max(_record.Width, _record.Height);
            int best = -1;
            float bestScore = float.MinValue;
            for (int i = 0; i < 4000 && covered > first; i++)
            {
                int index = _model.Order[Randy.randomInt(first, covered)];
                WorldTile tile = _tiles[index];
                int land = landSize(tile);
                if (land <= 0 || !IsOpenGround(index))
                {
                    continue;
                }
                float dx = index % _record.Width - start % _record.Width;
                float dy = index / _record.Width - start / _record.Width;
                int band = _model.BandOf(index);
                float score = FloodModel.LandingScore(_model.Elevation[index], band == Band.SoilLow || band == Band.SoilHigh, land,
                    sameLand(tile), (float)Math.Sqrt(dx * dx + dy * dy) / size);
                if (score > bestScore)
                {
                    score -= FloodModel.RoughPenalty(RoughAround(index));
                }
                if (score > bestScore)
                {
                    bestScore = score;
                    best = index;
                }
            }
            return best;
        }

        private bool IsOpenGround(int tile)
        {
            int x = tile % _record.Width;
            int y = tile / _record.Width;
            for (int j = Math.Max(0, y - 1); j <= Math.Min(_record.Height - 1, y + 1); j++)
            {
                for (int i = Math.Max(0, x - 1); i <= Math.Min(_record.Width - 1, x + 1); i++)
                {
                    TileTypeBase type = _tiles[j * _record.Width + i].Type;
                    if (!type.ground || type.lava)
                    {
                        return false;
                    }
                }
            }
            return true;
        }

        /// <summary>Moves the shore line by at most this many tiles and returns how many it was.</summary>
        public int MoveShore(int budget)
        {
            return _model.AdvanceShore(budget, _apply);
        }

        public void MoveDepth(float seconds)
        {
            _model.AdvanceDepth(_model.DepthBudget(seconds), _apply);
        }

        /// <summary>
        /// Empties the holes that were dry before the flood. This has to wait until the sea has left all land:
        /// the game fills every hole that lies next to water, so they would run full again one from the other.
        /// </summary>
        public void DryPits()
        {
            for (int i = 0; i < _tiles.Length; i++)
            {
                WorldTile tile = _tiles[i];
                if (_model.BaseState(i) != 0 || !tile.main_type.ocean)
                {
                    continue;
                }
                TileType ground = GroundBefore(i);
                if (ground != null && ground.can_be_filled_with_ocean)
                {
                    // Some maps have grass on top of a hole. It comes back at once, because it keeps the sea out.
                    TopTileType top = TopBefore(i);
                    MapAction.terraformTile(tile, ground, top, _drown);
                }
            }
        }

        /// <summary>Lets grass, and later trees and minerals, come back on land that has dried.</summary>
        public void UpdateRegrowth(float elapsed)
        {
            _clock += elapsed;
            int soil = Math.Max(40, _tiles.Length / 600);
            while (soil-- > 0 && _soil.Count > 0 && _soil.Peek().Due <= _clock)
            {
                RegrowSoil(_soil.Dequeue().Tile);
            }
            int plants = Math.Max(3, _tiles.Length / 20000);
            while (plants-- > 0 && _plants.Count > 0 && _plants.Peek().Due <= _clock)
            {
                RegrowPlant(_plants.Dequeue());
            }
        }

        private void Apply(int index, int state)
        {
            WorldTile tile = _tiles[index];
            bool wet = tile.main_type.ocean;
            if (state > _model.BaseState(index))
            {
                TileType water = _water[state];
                if (wet)
                {
                    if (tile.main_type != water)
                    {
                        MapAction.terraformTile(tile, water, null, _drown);
                    }
                }
                else if (state == 1 && !_model.Falling)
                {
                    Remember(index, tile);
                    MapAction.terraformTile(tile, water, null, _drown);
                }
                return;
            }
            // The water is back where it was. Land that somebody made in the meantime is left as it is.
            if (!wet && !tile.main_type.can_be_filled_with_ocean)
            {
                return;
            }
            TileType ground = GroundBefore(index);
            if (ground == null || ground == tile.main_type || (state == 0 && ground.can_be_filled_with_ocean))
            {
                return;
            }
            MapAction.terraformTile(tile, ground, null, _drown);
            if (state == 0)
            {
                if (_record.Top[index] != 0)
                {
                    _record.Flags[index] |= LandRecord.FlagSoilWaits;
                    _soil.Enqueue(new Waiting { Tile = index, Due = _clock + SoilDelay });
                }
                else
                {
                    WaitForPlant(index);
                }
            }
        }

        /// <summary>The land may have changed since the start, so look again right before the water covers it.</summary>
        private void Remember(int index, WorldTile tile)
        {
            bool waiting = _record.Flags[index] != 0;
            _record.Flags[index] = 0;
            if (waiting)
            {
                return;
            }
            RecordGround(_record, index, tile);
            Building building = tile.building;
            if (building != null && building.current_tile == tile)
            {
                _record.Plant[index] = PlantIndex(_record, building);
            }
        }

        private void RegrowSoil(int index)
        {
            if ((_record.Flags[index] & LandRecord.FlagSoilWaits) == 0)
            {
                return;
            }
            _record.Flags[index] = (byte)(_record.Flags[index] & ~LandRecord.FlagSoilWaits);
            WorldTile tile = _tiles[index];
            TopTileType top = AssetManager.top_tiles.get(_record.Names[_record.Top[index]]);
            TopTileType now = tile.top_type;
            if (top == null || tile.main_type != GroundBefore(index) || (now != null && (!now.is_biome || now.creep)))
            {
                return;
            }
            // Grass from next door may have been faster. The old kind of ground wins, and its trees come back too.
            if (now != top)
            {
                MapAction.terraformTile(tile, tile.main_type, top, _grow);
            }
            WaitForPlant(index);
        }

        private void WaitForPlant(int index)
        {
            if (_record.Plant[index] != 0 && Settings.Regrow)
            {
                _record.Flags[index] |= LandRecord.FlagPlantWaits;
                _plants.Enqueue(new Waiting { Tile = index, Due = _clock + PlantDelay });
            }
        }

        private void RegrowPlant(Waiting waiting)
        {
            int index = waiting.Tile;
            if ((_record.Flags[index] & LandRecord.FlagPlantWaits) == 0)
            {
                return;
            }
            _record.Flags[index] = (byte)(_record.Flags[index] & ~LandRecord.FlagPlantWaits);
            WorldTile tile = _tiles[index];
            BuildingAsset plant = AssetManager.buildings.get(_record.Names[_record.Plant[index]]);
            if (plant == null || tile.hasBuilding() || !tile.Type.ground)
            {
                return;
            }
            if (waiting.Tries == 0 && plant.building_type != BuildingType.Building_Mineral && !Randy.randomChance(0.6f))
            {
                return;
            }
            if (World.world.buildings.addBuilding(plant, tile, true) == null && waiting.Tries < PlantTries)
            {
                // A tree stands on several tiles, and the last of them may still be wet or bare.
                _record.Flags[index] |= LandRecord.FlagPlantWaits;
                _plants.Enqueue(new Waiting { Tile = index, Due = _clock + PlantDelay, Tries = waiting.Tries + 1 });
            }
        }

        private static void RecordGround(LandRecord record, int index, WorldTile tile)
        {
            TileType main = tile.main_type;
            string ground = main.id;
            if (main.grey_goo)
            {
                // Grey goo is simply washed away. Lava is kept like any other ground and glows again afterwards.
                ground = "soil_low";
            }
            record.Main[index] = record.IndexOf(ground);
            TopTileType top = tile.top_type;
            record.Top[index] = top != null && top.is_biome && !top.creep ? record.IndexOf(top.id) : (ushort)0;
        }

        private static ushort PlantIndex(LandRecord record, Building building)
        {
            if (!building.isAlive() || building.isRuin() || building.asset.city_building)
            {
                return 0;
            }
            switch (building.asset.building_type)
            {
                case BuildingType.Building_Tree:
                case BuildingType.Building_Plant:
                case BuildingType.Building_Fruits:
                case BuildingType.Building_Hives:
                case BuildingType.Building_Mineral:
                    return record.IndexOf(building.asset.id);
                default:
                    return 0;
            }
        }

        private static byte BandOf(TileType type)
        {
            switch (type.id)
            {
                case "deep_ocean": return Band.Deep;
                case "close_ocean": return Band.Close;
                case "shallow_waters": return Band.Shallow;
                case "sand": return Band.Sand;
                case "soil_low": return Band.SoilLow;
                case "soil_high": return Band.SoilHigh;
                case "hills": return Band.Hills;
                case "mountains": return Band.Mountains;
                case "summit": return Band.Summit;
            }
            if (type.can_be_filled_with_ocean)
            {
                return Band.Sand | FloodModel.DryPit;
            }
            if (type.lava)
            {
                return Band.SoilHigh;
            }
            if (type.grey_goo)
            {
                return Band.SoilLow;
            }
            if (type.ocean)
            {
                return Band.Deep;
            }
            int h = type.height_min;
            return h < 108 ? Band.Sand : h < 128 ? Band.SoilLow : h < 199 ? Band.SoilHigh
                : h < 210 ? Band.Hills : h < 230 ? Band.Mountains : Band.Summit;
        }
    }
}
