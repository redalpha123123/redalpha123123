// The smallest possible stand-in for the game, so that the mod's own FloodWater.cs can run without it.
// Only what that file touches is here, and only as much of it as the checks need.
using System;
using System.Collections.Generic;

#pragma warning disable CS0649 // The checks use no buildings, so a few of their fields are never set.

namespace UnityEngine
{
    internal static class Mathf
    {
        public static float Clamp(float value, float min, float max) => Math.Max(min, Math.Min(max, value));
    }
}

namespace GreatFlood
{
    internal static class Settings
    {
        public static bool Regrow = true;
    }
}

internal class TileTypeBase
{
    public string id;
    public bool ocean;
    public bool ground;
    public bool lava;
    public bool grey_goo;
    public bool can_be_filled_with_ocean;
    public bool is_biome;
    public bool creep;
    public int height_min;
}

internal sealed class TileType : TileTypeBase
{
}

internal sealed class TopTileType : TileTypeBase
{
}

internal enum BuildingType
{
    Building_None,
    Building_Tree,
    Building_Plant,
    Building_Fruits,
    Building_Hives,
    Building_Mineral
}

internal sealed class BuildingAsset
{
    public string id;
    public bool city_building;
    public BuildingType building_type;
}

internal sealed class Building
{
    public BuildingAsset asset;
    public WorldTile current_tile;
    public bool isAlive() => true;
    public bool isRuin() => false;
}

internal sealed class WorldTile
{
    internal sealed class Data
    {
        public int tile_id;
    }

    public Data data = new Data();
    public TileType main_type;
    public TopTileType top_type;
    public Building building;
    public TileTypeBase Type => (TileTypeBase)top_type ?? main_type;
    public bool hasBuilding() => building != null;
}

internal sealed class TerraformOptions
{
    public string id;
    public bool destroy_buildings;
    public bool remove_frozen;
    public bool remove_fire;
    public bool remove_burned;
    public List<string> ignore_buildings;
}

internal sealed class Library<T>
{
    public readonly Dictionary<string, T> dict = new Dictionary<string, T>();
    public T get(string id) => id != null && dict.TryGetValue(id, out T found) ? found : default(T);
    public T add(T asset) => asset;
}

internal static class AssetManager
{
    public static readonly Library<TerraformOptions> terraform = new Library<TerraformOptions>();
    public static readonly Library<TileType> tiles = new Library<TileType>();
    public static readonly Library<TopTileType> top_tiles = new Library<TopTileType>();
    public static readonly Library<BuildingAsset> buildings = new Library<BuildingAsset>();
}

internal static class TileLibrary
{
    public static readonly TileType deep_ocean = Add("deep_ocean", 0, ocean: true);
    public static readonly TileType close_ocean = Add("close_ocean", 30, ocean: true);
    public static readonly TileType shallow_waters = Add("shallow_waters", 70, ocean: true);

    static TileLibrary()
    {
        foreach (string pit in new[] { "pit_deep_ocean", "pit_close_ocean", "pit_shallow_waters" })
        {
            Add(pit, 0).can_be_filled_with_ocean = true;
        }
        Add("sand", 98);
        Add("soil_low", 108);
        Add("soil_high", 128);
        Add("hills", 199);
        Add("mountains", 210).ground = false;
        Add("summit", 230).ground = false;
        for (int i = 0; i < 4; i++)
        {
            TileType lava = Add("lava" + i, 0);
            lava.lava = true;
            lava.ground = false;
        }
        Add("grey_goo", 0).grey_goo = true;
    }

    private static TileType Add(string id, int height, bool ocean = false)
    {
        var type = new TileType { id = id, height_min = height, ocean = ocean, ground = !ocean };
        AssetManager.tiles.dict[id] = type;
        return type;
    }
}

internal static class MapAction
{
    public static void terraformTile(WorldTile tile, TileType main, TopTileType top, TerraformOptions options)
    {
        tile.main_type = main;
        tile.top_type = top;
        if (options.destroy_buildings)
        {
            tile.building = null;
        }
    }
}

internal sealed class BuildingManager
{
    public Building addBuilding(BuildingAsset asset, WorldTile tile, bool check)
    {
        tile.building = new Building { asset = asset, current_tile = tile };
        return tile.building;
    }
}

internal static class MapBox
{
    public static int width;
    public static int height;
}

internal sealed class FakeWorld
{
    public WorldTile[] tiles_list;
    public readonly BuildingManager buildings = new BuildingManager();
}

internal static class World
{
    public static readonly FakeWorld world = new FakeWorld();
}

internal static class Randy
{
    private static readonly Random Source = new Random(5);
    public static int randomInt(int from, int to) => Source.Next(from, to);
    public static bool randomChance(float chance) => Source.NextDouble() < chance;
}
