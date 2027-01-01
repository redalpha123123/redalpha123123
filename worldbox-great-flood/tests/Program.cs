using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using GreatFlood;

/// <summary>Checks the flood maths on made-up maps, without the game.</summary>
internal static class Program
{
    private static int _failed;

    private static void Check(bool ok, string what)
    {
        if (!ok)
        {
            _failed++;
            Console.WriteLine("FAILED  " + what);
        }
    }

    private static int Main(string[] args)
    {
        if (args.Length > 0)
        {
            // dotnet run -c Release -- <map.wbox>: a flood over a real world, read from its save file.
            string[] world = LandCheck.ReadSave(args[0], out int width, out int height);
            for (int kind = 0; kind < 4; kind++)
            {
                LandCheck.Run("save, height " + kind, world, width, height, kind, kind == 1, kind == 2, Check);
            }
            LandCheck.Landing("save", world, width, height, Check);
            Console.WriteLine(_failed == 0 ? "All checks passed." : _failed + " checks failed.");
            return _failed == 0 ? 0 : 1;
        }
        foreach (int size in new[] { 64, 192, 640 })
        {
            foreach (int seed in new[] { 1, 7 })
            {
                foreach (string kind in new[] { "islands", "flat", "nowater", "pits" })
                {
                    if (size == 640 && kind != "islands")
                    {
                        continue;
                    }
                    Flood(size, seed, kind);
                }
            }
        }
        AllWater();
        Course();
        Codec();
        Wave();
        foreach (string kind in new[] { "islands", "pits", "nowater" })
        {
            string[] land = LandCheck.MakeMap(MakeMap(192, 3, kind), 192);
            LandCheck.Run(kind + " with lava", land, 192, 192, FloodHeight.Everything, false, false, Check);
            LandCheck.Run(kind + " with lava, plug", land, 192, 192, FloodHeight.Peaks, true, false, Check);
            LandCheck.Run(kind + " with lava, saved", land, 192, 192, FloodHeight.Highlands, false, true, Check);
            LandCheck.Landing(kind + " with lava", land, 192, 192, Check);
        }
        Console.WriteLine(_failed == 0 ? "All checks passed." : _failed + " checks failed.");
        return _failed == 0 ? 0 : 1;
    }

    private static byte[] MakeMap(int size, int seed, string kind)
    {
        var rnd = new Random(seed);
        var hills = new List<(double x, double y, double r, double h)>();
        for (int i = 0; i < 14; i++)
        {
            hills.Add((rnd.NextDouble() * size, rnd.NextDouble() * size, size * (0.06 + rnd.NextDouble() * 0.16), 0.5 + rnd.NextDouble() * 0.8));
        }
        var map = new byte[size * size];
        for (int y = 0; y < size; y++)
        {
            for (int x = 0; x < size; x++)
            {
                double v = 0;
                foreach (var h in hills)
                {
                    double d = ((x - h.x) * (x - h.x) + (y - h.y) * (y - h.y)) / (h.r * h.r);
                    v += h.h * Math.Exp(-d);
                }
                byte b;
                if (kind == "flat")
                {
                    b = Band.SoilLow;
                }
                else
                {
                    if (kind == "nowater")
                    {
                        v += 0.35;
                    }
                    b = v < 0.08 ? Band.Deep : v < 0.16 ? Band.Close : v < 0.25 ? Band.Shallow : v < 0.32 ? Band.Sand
                        : v < 0.55 ? Band.SoilLow : v < 0.8 ? Band.SoilHigh : v < 0.95 ? Band.Hills : v < 1.1 ? Band.Mountains : Band.Summit;
                }
                if (kind == "pits" && rnd.Next(40) == 0 && b >= Band.Sand)
                {
                    b = Band.Sand | FloodModel.DryPit;
                }
                map[y * size + x] = b;
            }
        }
        return map;
    }

    private static void Flood(int size, int seed, string kind)
    {
        string name = kind + " " + size + " seed " + seed;
        byte[] bands = MakeMap(size, seed, kind);
        var clock = Stopwatch.StartNew();
        var model = new FloodModel(size, size, bands, seed);
        long build = clock.ElapsedMilliseconds;
        if (size == 640)
        {
            Console.WriteLine(name + ": height map in " + build + " ms");
        }
        Check(build < 3000, name + ": building is too slow, " + build + " ms");

        var state = new int[size * size];
        for (int i = 0; i < state.Length; i++)
        {
            state[i] = model.BaseState(i);
        }
        int[] first = (int[])state.Clone();
        Check(model.Settled, name + ": settled at the start");
        for (int r = 1; r < model.Order.Length; r++)
        {
            if (model.Elevation[model.Order[r]] < model.Elevation[model.Order[r - 1]])
            {
                Check(false, name + ": order goes down at " + r);
                break;
            }
        }
        for (int i = 0; i < state.Length; i++)
        {
            int b = model.BandOf(i);
            float e = model.Elevation[i];
            bool ok = b == Band.Deep ? e == -1f : b < Band.Sand ? e < 0f && e > -0.12f : e > 0f && e <= 1f;
            if (!ok)
            {
                Check(false, name + ": odd height " + e + " in band " + b);
                break;
            }
        }

        int calls = 0;
        Action<int, int> apply = (tile, s) =>
        {
            calls++;
            if (Math.Abs(state[tile] - s) != 1)
            {
                Check(false, name + ": tile jumps from " + state[tile] + " to " + s);
            }
            if (s < first[tile])
            {
                Check(false, name + ": tile goes below its first state");
            }
            state[tile] = s;
        };
        float last = -1f;
        for (int height = 0; height < 4; height++)
        {
            float target = model.TargetFor(height);
            Check(target >= last, name + ": targets go up, " + last + " then " + target);
            last = target;
            var rnd = new Random(seed + height);
            int steps = 0;
            // Up, half way back, up again, then all the way down, with small budgets like in the game.
            foreach (float goal in new[] { target, target * 0.5f, target, 0f })
            {
                while (model.Level != goal || !model.Settled)
                {
                    float move = 0.013f;
                    model.Level = model.Level < goal ? Math.Min(goal, model.Level + move) : Math.Max(goal, model.Level - move);
                    model.AdvanceShore(1 + rnd.Next(size * size / 20), apply);
                    model.AdvanceDepth(1 + rnd.Next(size * size / 20), apply);
                    if (model.P1 < model.P2 || model.P2 < model.P3)
                    {
                        Check(false, name + ": pointers cross");
                    }
                    if (++steps > 200000)
                    {
                        Check(false, name + ": never settles");
                        break;
                    }
                }
                int dry = 0;
                for (int i = 0; i < state.Length; i++)
                {
                    float depth = model.Level - model.Elevation[i];
                    int want = model.BandOf(i) == Band.Deep ? 3 : depth < 0 ? 0 : depth < FloodModel.CloseDepth ? 1 : depth < FloodModel.DeepDepth ? 2 : 3;
                    want = Math.Max(want, first[i]);
                    if (want != state[i])
                    {
                        // One rounding step on the edge is fine, more is not.
                        float edge = Math.Min(Math.Abs(depth), Math.Min(Math.Abs(depth - FloodModel.CloseDepth), Math.Abs(depth - FloodModel.DeepDepth)));
                        if (edge > 0.0001f)
                        {
                            Check(false, name + ": tile " + i + " is " + state[i] + ", wanted " + want);
                            break;
                        }
                    }
                    dry += state[i] == 0 ? 1 : 0;
                }
                if (goal == target)
                {
                    Check(height == 3 ? dry == 0 : dry > 0, name + ": height " + height + " leaves " + dry + " dry tiles");
                    if (kind == "islands" && size == 640)
                    {
                        Console.WriteLine(name + ": height " + height + " level " + target.ToString("0.00") + " leaves " + dry + " of " + model.LandCount + " land tiles dry");
                    }
                }
            }
            Check(state.SequenceEqual(first), name + ": back to the first state after height " + height);
        }
    }

    /// <summary>Runs the same loop as the director, at several game speeds, and measures how long the water takes.</summary>
    private static void Course()
    {
        foreach (int size in new[] { 128, 256, 576, 640 })
        {
            byte[] bands = MakeMap(size, 3, "islands");
            foreach (float tick in new[] { 0.02f, 0.1f, 0.4f })
            {
                foreach (int height in new[] { 2, 3 })
                {
                    var model = new FloodModel(size, size, bands, 9);
                    var state = new int[bands.Length];
                    for (int i = 0; i < state.Length; i++)
                    {
                        state[i] = model.BaseState(i);
                    }
                    int[] first = (int[])state.Clone();
                    int most = 0;
                    int now = 0;
                    bool wrongWay = false;
                    Action<int, int> apply = (tile, s) =>
                    {
                        now++;
                        wrongWay |= model.Falling != (s < state[tile]);
                        state[tile] = s;
                    };
                    float target = model.TargetFor(height);
                    float[] seconds = new float[3];
                    for (int part = 0; part < 3; part++)
                    {
                        // A normal rise, then the plug is pulled, then a rise at the quick setting.
                        float goal = part == 1 ? 0f : target;
                        float speed = part == 1 ? target / 8f : target / (part == 0 ? 100f : 50f);
                        model.Hurry = part == 1;
                        float shore = 0f;
                        float depth = 0f;
                        while (model.Level != goal || !model.Settled)
                        {
                            now = 0;
                            if (!model.Behind)
                            {
                                model.Level = model.Level < goal ? Math.Min(goal, model.Level + speed * tick) : Math.Max(goal, model.Level - speed * tick);
                            }
                            depth -= tick;
                            if (depth <= 0f)
                            {
                                float passed = 0.1f - depth;
                                depth = 0.1f;
                                model.AdvanceDepth(model.DepthBudget(passed), apply);
                            }
                            shore -= tick;
                            if (shore <= 0f)
                            {
                                shore = 0.45f + 0.8f * Math.Min(1f, bands.Length / 409600f);
                                model.AdvanceShore(model.ShoreBudget, apply);
                            }
                            most = Math.Max(most, now);
                            seconds[part] += tick;
                            if (seconds[part] > 1000f)
                            {
                                break;
                            }
                        }
                        if (part == 1)
                        {
                            Check(state.SequenceEqual(first), "drain gives the land back, " + size + " tick " + tick);
                        }
                    }
                    string name = size + " tick " + tick + " height " + height;
                    if (tick != 0.1f)
                    {
                        Console.WriteLine("course " + name + ": rise " + seconds[0].ToString("0") + " s, plug " + seconds[1].ToString("0")
                            + " s, quick rise " + seconds[2].ToString("0") + " s, most tiles in one step " + most);
                    }
                    Check(!wrongWay, name + ": falling flag");
                    Check(seconds[0] < 106f, name + ": rise takes " + seconds[0]);
                    Check(seconds[1] < 25f, name + ": plug takes " + seconds[1]);
                    Check(seconds[2] < 60f, name + ": quick rise takes " + seconds[2]);
                }
            }
        }
    }

    private static void AllWater()
    {
        var bands = new byte[64 * 64];
        var model = new FloodModel(64, 64, bands, 3);
        Check(model.Order.Length == 0 && model.Settled, "sea only map");
        for (int h = 0; h < 4; h++)
        {
            float t = model.TargetFor(h);
            Check(!float.IsNaN(t), "sea only target");
        }
        model.Level = 1f;
        Check(model.AdvanceShore(100, (a, b) => Check(false, "sea only changes")) == 0, "sea only shore");
        var one = new byte[64 * 64];
        one[70] = Band.Sand;
        model = new FloodModel(64, 64, one, 3);
        model.Level = model.TargetFor(2);
        model.AdvanceShore(10, (a, b) => { });
        Check(model.LandCount == 1, "one tile map");
    }

    private static void Codec()
    {
        foreach (int size in new[] { 64, 640 })
        {
            var rnd = new Random(size);
            var record = new LandRecord(size, size, 1234);
            byte[] bands = MakeMap(size, 5, "islands");
            Array.Copy(bands, record.Bands, bands.Length);
            string[] tops = { null, "grass_low", "savanna_high", "swamp_low" };
            for (int i = 0; i < bands.Length; i++)
            {
                record.Main[i] = record.IndexOf("type_" + bands[i]);
                record.Top[i] = record.IndexOf(tops[(i % size) / 7 % 4]);
                record.Plant[i] = rnd.Next(12) == 0 ? record.IndexOf("tree_" + rnd.Next(300)) : (ushort)0;
                record.Flags[i] = (byte)(rnd.Next(30) == 0 ? 3 : 0);
            }
            var clock = Stopwatch.StartNew();
            string text = record.Encode();
            long write = clock.ElapsedMilliseconds;
            clock.Restart();
            LandRecord back = LandRecord.Decode(text, size, size);
            Console.WriteLine("save record " + size + ": " + text.Length / 1024 + " KB, write " + write + " ms, read " + clock.ElapsedMilliseconds + " ms");
            Check(back != null, "codec reads " + size);
            if (back == null)
            {
                continue;
            }
            Check(back.Bands.SequenceEqual(record.Bands) && back.Main.SequenceEqual(record.Main) && back.Top.SequenceEqual(record.Top)
                && back.Plant.SequenceEqual(record.Plant) && back.Flags.SequenceEqual(record.Flags) && back.Names.SequenceEqual(record.Names)
                && back.Seed == 1234, "codec round trip " + size);
            Check(back.IndexOf("grass_low") == record.IndexOf("grass_low"), "codec lookup");
            var one = new FloodModel(size, size, record.Bands, record.Seed);
            var two = new FloodModel(size, size, back.Bands, back.Seed);
            Check(one.Order.SequenceEqual(two.Order), "same order after loading");
            Check(LandRecord.Decode(text, size, size + 1) == null, "codec refuses another size");
            Check(LandRecord.Decode(text.Substring(0, text.Length / 2 / 4 * 4), size, size) == null, "codec refuses a cut text");
            Check(LandRecord.Decode("not base64!", size, size) == null, "codec refuses rubbish");
            Check(LandRecord.Decode(null, size, size) == null, "codec refuses nothing");
        }
    }

    private static void Wave()
    {
        const int size = 128;
        var cost = new float[size * size];
        for (int i = 0; i < cost.Length; i++)
        {
            cost[i] = i % size == 80 ? 0f : i % size > 64 ? 2f : 1f;
        }
        var clock = Stopwatch.StartNew();
        List<WaveReach.Hit> hits = WaveReach.Compute(size, size, 64 * size + 60, 40f, i => cost[i]);
        Check(clock.ElapsedMilliseconds < 500, "wave speed");
        Check(hits.Count > 1000, "wave reach");
        Check(hits.Select(h => h.Tile).Distinct().Count() == hits.Count, "wave hits every tile once");
        for (int i = 1; i < hits.Count; i++)
        {
            if (hits[i].Cost < hits[i - 1].Cost)
            {
                Check(false, "wave is sorted");
                break;
            }
        }
        Check(hits.All(h => h.Tile % size < 80), "wave does not climb the wall");
        Check(hits.All(h => h.Cost <= 40f), "wave stops");
        Check(hits[0].Tile == 64 * size + 60 && hits[0].Cost == 0f, "wave starts at the click");
        Check(WaveReach.Compute(size, size, 0, 10f, i => 1f).Count > 50, "wave in the corner");
    }
}
