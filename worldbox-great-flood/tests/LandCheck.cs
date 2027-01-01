using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text.Json;
using GreatFlood;

/// <summary>Runs the mod's own FloodWater over a whole map and compares the land before and after, tile by tile.</summary>
internal static class LandCheck
{
    private const float Step = 0.1f;

    /// <summary>A made-up map: land from beach to summit with lakes of lava in all four strengths, and a few dry pits.</summary>
    public static string[] MakeMap(byte[] bands, int size)
    {
        string[] names = { "deep_ocean", "close_ocean", "shallow_waters", "sand", "soil_low", "soil_high", "hills", "mountains", "summit" };
        var map = new string[bands.Length];
        for (int i = 0; i < map.Length; i++)
        {
            int band = bands[i] & 0x0F;
            string name = (bands[i] & FloodModel.DryPit) != 0 ? "pit_shallow_waters" : names[band];
            int x = i % size;
            int y = i / size;
            if (band >= Band.Sand && (x / 16 + y / 16) % 3 == 0)
            {
                name = "lava" + (x / 4 + y / 4) % 4;
            }
            else if (name == "soil_low" || name == "soil_high")
            {
                name += ":" + (x / 9 % 2 == 0 ? "grass" : "infernal") + name.Substring(4);
            }
            else if (name == "pit_shallow_waters" && x % 2 == 0)
            {
                name += ":grass_low";
            }
            map[i] = name;
        }
        return map;
    }

    /// <summary>The ground of a real WorldBox save, for a check on a player's own world.</summary>
    public static string[] ReadSave(string path, out int width, out int height)
    {
        byte[] raw = File.ReadAllBytes(path);
        if (raw[0] == 0x78)
        {
            using (var zip = new ZLibStream(new MemoryStream(raw), CompressionMode.Decompress))
            using (var all = new MemoryStream())
            {
                zip.CopyTo(all);
                raw = all.ToArray();
            }
        }
        using (JsonDocument save = JsonDocument.Parse(raw))
        {
            string[] names = save.RootElement.GetProperty("tileMap").EnumerateArray().Select(e => e.GetString() ?? "deep_ocean").ToArray();
            var rows = save.RootElement.GetProperty("tileArray").EnumerateArray().ToArray();
            var counts = save.RootElement.GetProperty("tileAmounts").EnumerateArray().ToArray();
            var map = new List<string>();
            for (int r = 0; r < rows.Length; r++)
            {
                foreach (var (tile, amount) in rows[r].EnumerateArray().Zip(counts[r].EnumerateArray()))
                {
                    map.AddRange(Enumerable.Repeat(names[tile.GetInt32()], amount.GetInt32()));
                }
            }
            height = rows.Length;
            width = map.Count / height;
            return map.ToArray();
        }
    }

    public static void Run(string name, string[] map, int width, int height, int floodHeight, bool quick, bool reload,
        Action<bool, string> check)
    {
        System.Runtime.CompilerServices.RuntimeHelpers.RunClassConstructor(typeof(TileLibrary).TypeHandle);
        FloodWater.AddAssets();
        MapBox.width = width;
        MapBox.height = height;
        World.world.tiles_list = map.Select((text, i) => MakeTile(text, i)).ToArray();
        WorldTile[] tiles = World.world.tiles_list;
        Dictionary<string, int> lavaBefore = CountLava(tiles);

        FloodWater water = FloodWater.Capture();
        float target = water.Model.TargetFor(floodHeight);
        Move(water, target, target / 100f);
        int covered = 0;
        for (int i = 0; i < tiles.Length; i++)
        {
            covered += map[i].StartsWith("lava") && tiles[i].main_type.ocean ? 1 : 0;
        }
        if (reload)
        {
            FloodModel old = water.Model;
            water = FloodWater.Load(water.Encode(), old.Level, old.P1, old.P2, old.P3);
            check(water != null, name + ": a flood in a save can be read again");
        }
        water.Model.Hurry = quick;
        Move(water, 0f, quick ? target / 8f : target / 100f);
        water.DryPits();
        for (int i = 0; i < 4000 && water.Regrowing; i++)
        {
            water.UpdateRegrowth(Step);
        }

        int wrong = 0;
        string first = null;
        for (int i = 0; i < tiles.Length; i++)
        {
            string now = tiles[i].main_type.id + (tiles[i].top_type != null ? ":" + tiles[i].top_type.id : string.Empty);
            // Roads and fields go for good, and so does the odd leaf on open water. Everything else has to be the same.
            string[] old = map[i].Split(':');
            bool keeps = old.Length == 1 || (IsGrown(old[1]) && !AssetManager.tiles.get(old[0]).ocean);
            string want = keeps ? map[i] : old[0];
            if (now != want && now != map[i])
            {
                wrong++;
                first = first ?? "tile " + i + " was " + map[i] + " and is " + now;
            }
        }
        Dictionary<string, int> lavaAfter = CountLava(tiles);
        string before = string.Join(", ", lavaBefore.OrderBy(p => p.Key).Select(p => p.Key + " " + p.Value));
        string after = string.Join(", ", lavaAfter.OrderBy(p => p.Key).Select(p => p.Key + " " + p.Value));
        Console.WriteLine(name + ": lava before [" + before + "], under water " + covered + ", after [" + after + "]");
        check(covered > 0 || floodHeight == FloodHeight.Lowlands, name + ": the flood reaches some of the lava");
        check(before == after, name + ": the lava is the same as before");
        check(wrong == 0, name + ": " + wrong + " tiles are not what they were, " + first);
    }

    /// <summary>Lets the Ark choose its landing place from many starts, and checks that it comes home to soil.</summary>
    public static void Landing(string name, string[] map, int width, int height, Action<bool, string> check)
    {
        System.Runtime.CompilerServices.RuntimeHelpers.RunClassConstructor(typeof(TileLibrary).TypeHandle);
        MapBox.width = width;
        MapBox.height = height;
        World.world.tiles_list = map.Select((text, i) => MakeTile(text, i)).ToArray();
        WorldTile[] tiles = World.world.tiles_list;
        int[] land = FindLands(tiles, width, out List<int> sizes);
        FloodWater water = FloodWater.Capture();
        var smooth = new int[sizes.Count];
        var starts = new Dictionary<int, List<int>>();
        for (int i = 0; i < tiles.Length; i++)
        {
            int band = water.Model.BandOf(i);
            if (land[i] >= 0 && sizes[land[i]] >= 300 && (band == Band.SoilLow || band == Band.SoilHigh))
            {
                smooth[land[i]] += water.RoughAround(i) == 0 ? 1 : 0;
                if (!starts.TryGetValue(land[i], out List<int> list))
                {
                    starts[land[i]] = list = new List<int>();
                }
                list.Add(i);
            }
        }
        int home = 0;
        int tries = 0;
        foreach (var pair in starts.Where(p => smooth[p.Key] >= 200))
        {
            for (int k = 0; k < 5; k++)
            {
                int start = pair.Value[Randy.randomInt(0, pair.Value.Count)];
                int place = water.ChooseLanding(start, water.Model.TargetFor(FloodHeight.Everything),
                    t => land[t.data.tile_id] < 0 ? 0 : sizes[land[t.data.tile_id]], t => land[t.data.tile_id] == land[start]);
                tries++;
                check(place >= 0, name + ": there is a landing place");
                if (place < 0)
                {
                    continue;
                }
                int band = water.Model.BandOf(place);
                check(band == Band.SoilLow || band == Band.SoilHigh, name + ": the Ark lands on soil, not on " + map[place]);
                check(water.RoughAround(place) <= 2, name + ": no lava or mountains beside the Ark at " + place);
                home += land[place] == land[start] ? 1 : 0;
                if (k == 0)
                {
                    Console.WriteLine(name + ": from " + start % width + "," + start / width + " on land of " + sizes[land[start]] + " to "
                        + place % width + "," + place / width + " on " + map[place] + (land[place] == land[start] ? ", home" : ", elsewhere"));
                }
            }
        }
        Console.WriteLine(name + ": " + home + " of " + tries + " landings on the land where the Ark was built");
        check(tries > 0 && home >= tries * 0.9, name + ": the Ark comes home most of the time");
    }

    /// <summary>Numbers every connected piece of walkable land, like the game does with its islands.</summary>
    private static int[] FindLands(WorldTile[] tiles, int width, out List<int> sizes)
    {
        var land = Enumerable.Repeat(-1, tiles.Length).ToArray();
        sizes = new List<int>();
        var open = new Queue<int>();
        for (int i = 0; i < tiles.Length; i++)
        {
            if (land[i] >= 0 || !Walkable(tiles[i]))
            {
                continue;
            }
            int count = 0;
            land[i] = sizes.Count;
            open.Enqueue(i);
            while (open.Count > 0)
            {
                int at = open.Dequeue();
                count++;
                int x = at % width;
                foreach (int next in new[] { x > 0 ? at - 1 : -1, x < width - 1 ? at + 1 : -1, at - width, at + width })
                {
                    if (next >= 0 && next < tiles.Length && land[next] < 0 && Walkable(tiles[next]))
                    {
                        land[next] = sizes.Count;
                        open.Enqueue(next);
                    }
                }
            }
            sizes.Add(count);
        }
        return land;
    }

    private static bool Walkable(WorldTile tile)
    {
        return tile.Type.ground && !tile.Type.lava;
    }

    private static void Move(FloodWater water, float goal, float speed)
    {
        for (int i = 0; i < 200000 && (water.Model.Level != goal || !water.Model.Settled); i++)
        {
            float level = water.Model.Level;
            water.Model.Level = level < goal ? Math.Min(goal, level + speed * Step) : Math.Max(goal, level - speed * Step);
            water.MoveDepth(Step);
            water.MoveShore(water.Model.ShoreBudget / 8);
            water.UpdateRegrowth(Step);
        }
    }

    private static WorldTile MakeTile(string text, int index)
    {
        string[] parts = text.Split(':');
        var tile = new WorldTile { main_type = AssetManager.tiles.get(parts[0]) ?? throw new InvalidDataException("Unknown ground " + text) };
        tile.data.tile_id = index;
        if (parts.Length > 1)
        {
            if (AssetManager.top_tiles.get(parts[1]) == null)
            {
                AssetManager.top_tiles.dict[parts[1]] = new TopTileType { id = parts[1], ground = true, is_biome = IsGrown(parts[1]) };
            }
            tile.top_type = AssetManager.top_tiles.get(parts[1]);
        }
        return tile;
    }

    private static bool IsGrown(string top)
    {
        return top.EndsWith("_low") || top.EndsWith("_high");
    }

    private static Dictionary<string, int> CountLava(WorldTile[] tiles)
    {
        return tiles.Where(t => t.main_type.lava).GroupBy(t => t.main_type.id).ToDictionary(g => g.Key, g => g.Count());
    }
}
