using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Text;

namespace GreatFlood
{
    /// <summary>Height bands of the map, from the sea floor to the summits.</summary>
    public static class Band
    {
        public const byte Deep = 0;
        public const byte Close = 1;
        public const byte Shallow = 2;
        public const byte Sand = 3;
        public const byte SoilLow = 4;
        public const byte SoilHigh = 5;
        public const byte Hills = 6;
        public const byte Mountains = 7;
        public const byte Summit = 8;
        public const int Count = 9;
    }

    /// <summary>How far up the water may climb.</summary>
    public static class FloodHeight
    {
        public const int Lowlands = 0;
        public const int Highlands = 1;
        public const int Peaks = 2;
        public const int Everything = 3;
    }

    /// <summary>
    /// Turns the few height steps of a WorldBox map into a smooth height map, and keeps track of which
    /// tiles are under water while the level moves. Holds no game objects, so it can be tested on its own.
    ///
    /// Heights: the first land tile is just above 0, the highest tile of the map is 1, the sea bed is below 0.
    /// Water states: 0 dry, 1 shallow, 2 close ocean, 3 deep ocean.
    /// </summary>
    public sealed class FloodModel
    {
        public const float CloseDepth = 0.07f;
        public const float DeepDepth = 0.20f;
        public const float FullLevel = 1.22f;

        /// <summary>Set on the band byte of a dry pit: it lies as low as a beach but starts without water.</summary>
        public const byte DryPit = 0x40;

        private const int LonelyDistance = 12;

        public readonly int Width;
        public readonly int Height;
        public readonly byte[] Bands;

        /// <summary>Tiles from low to high. Deep ocean is left out, because it never changes.</summary>
        public readonly int[] Order;

        /// <summary>Height by tile. Deep ocean tiles have -1.</summary>
        public readonly float[] Elevation;

        private readonly float[] _sorted;
        private readonly float[] _bandEnd = new float[Band.Count];

        public float Level;

        /// <summary>The first P1 tiles of Order are at least shallow, the first P2 close, the first P3 deep.</summary>
        public int P1;
        public int P2;
        public int P3;

        public int LandCount { get; private set; }

        /// <summary>True while a tile is being handed out because the water gets lower there, not higher.</summary>
        public bool Falling { get; private set; }

        /// <summary>Set while the sea is being emptied in a hurry: tiles then dry at once instead of getting shallower first.</summary>
        public bool Hurry { get; set; }

        /// <summary>
        /// How good a place is for the Ark to land. Soil to live on counts most, then the land it was built on, then the
        /// size of the land and the height. The distance is a part of the map's longer side.
        /// </summary>
        public static float LandingScore(float elevation, bool soil, int landSize, bool sameLand, float distance)
        {
            return (soil ? 1.2f : 0f) + (sameLand && landSize >= 150 ? 0.8f : 0f) + Math.Min(1f, landSize / 1500f)
                + elevation * 0.8f - distance * 0.5f;
        }

        /// <summary>What a place loses for the lava and mountain tiles close to it.</summary>
        public static float RoughPenalty(int tiles)
        {
            return Math.Min(1f, tiles / 12f) * 1.5f;
        }

        public FloodModel(int width, int height, byte[] bands, int seed)
        {
            if (bands.Length != width * height)
            {
                throw new ArgumentException("bands do not match the map size");
            }
            Width = width;
            Height = height;
            Bands = bands;

            int count = bands.Length;
            var share = new int[Band.Count];
            int used = 0;
            for (int i = 0; i < count; i++)
            {
                int b = BandOf(i);
                share[b]++;
                if (b != Band.Deep)
                {
                    used++;
                }
            }

            int[] low = Distances(true);
            int[] high = Distances(false);
            var keys = new ulong[used];
            int n = 0;
            for (int i = 0; i < count; i++)
            {
                int b = BandOf(i);
                if (b == Band.Deep)
                {
                    continue;
                }
                float t = 0f;
                if ((bands[i] & DryPit) == 0)
                {
                    t = Position(low[i], high[i]) * 0.78f + SmoothNoise(i % width, i / width, seed) * 0.19f
                        + Hash(i, seed) * 0.03f;
                }
                ulong q = (ulong)(Math.Max(0f, Math.Min(1f, t)) * 16777215f);
                keys[n++] = ((ulong)b << 48) | (q << 24) | (uint)i;
            }
            Array.Sort(keys);

            ComputeBandEnds(share);
            Order = new int[used];
            _sorted = new float[used];
            Elevation = new float[count];
            for (int i = 0; i < count; i++)
            {
                Elevation[i] = -1f;
            }
            var seen = new int[Band.Count];
            for (int r = 0; r < used; r++)
            {
                int tile = (int)(keys[r] & 0xFFFFFF);
                int b = (int)(keys[r] >> 48);
                float part = (seen[b]++ + 0.5f) / share[b];
                float e;
                if (b == Band.Close)
                {
                    e = -0.11f + 0.039f * part;
                }
                else if (b == Band.Shallow)
                {
                    e = -0.04f + 0.039f * part;
                }
                else
                {
                    float start = b == Band.Sand ? 0f : _bandEnd[b - 1];
                    e = start + (_bandEnd[b] - start) * part;
                }
                Order[r] = tile;
                _sorted[r] = e;
                Elevation[tile] = e;
            }
            LandCount = used - share[Band.Close] - share[Band.Shallow];
            Level = 0f;
            P1 = CountUpTo(0f);
            P2 = CountUpTo(-CloseDepth);
            P3 = CountUpTo(-DeepDepth);
        }

        public int BandOf(int tile)
        {
            return Bands[tile] & 0x0F;
        }

        /// <summary>Water state the tile had before the flood.</summary>
        public int BaseState(int tile)
        {
            switch (BandOf(tile))
            {
                case Band.Deep: return 3;
                case Band.Close: return 2;
                case Band.Shallow: return 1;
                default: return 0;
            }
        }

        public float BandEnd(int band)
        {
            return _bandEnd[band];
        }

        public float TargetFor(int floodHeight)
        {
            if (floodHeight >= FloodHeight.Everything)
            {
                return FullLevel;
            }
            int band = floodHeight <= FloodHeight.Lowlands ? Band.SoilLow
                : floodHeight == FloodHeight.Highlands ? Band.SoilHigh : Band.Hills;
            float level = _bandEnd[band];
            if (LandCount == 0)
            {
                return level;
            }
            // A flat map has nothing above that band, so always leave the highest one or two percent dry.
            int dry = Math.Max(1, LandCount / 65);
            float cap = _sorted[Math.Max(0, _sorted.Length - 1 - dry)];
            return Math.Max(0.02f, Math.Min(level, cap));
        }

        /// <summary>How many tiles the shore line may move in one step.</summary>
        public int ShoreBudget => Math.Max(1200, Bands.Length / (Hurry ? 18 : 25));

        /// <summary>True when the shore line has more to do than it can manage in one step.</summary>
        public bool Behind => Math.Abs(CountUpTo(Level) - P1) > ShoreBudget;

        /// <summary>How many tiles may change their depth in the given game time.</summary>
        public int DepthBudget(float seconds)
        {
            return Math.Max(120, (int)(Bands.Length * seconds * (Hurry ? 0.12f : 0.04f)));
        }

        /// <summary>Moves the shore line towards the current level. Returns how many tiles were handled.</summary>
        public int AdvanceShore(int budget, Action<int, int> apply)
        {
            int target = CountUpTo(Level);
            int done = 0;
            if (Hurry)
            {
                while (P1 > target && done < budget)
                {
                    P1--;
                    P2 = Math.Min(P2, P1);
                    P3 = Math.Min(P3, P1);
                    Leave(Order[P1], 0, apply);
                    done++;
                }
            }
            while (P1 < target && done < budget)
            {
                Enter(Order[P1], 1, apply);
                P1++;
                done++;
            }
            int floor = Math.Max(target, P2);
            while (P1 > floor && done < budget)
            {
                P1--;
                Leave(Order[P1], 0, apply);
                done++;
            }
            return done;
        }

        /// <summary>Deepens or lightens the water behind the shore line. Returns how many tiles were handled.</summary>
        public int AdvanceDepth(int budget, Action<int, int> apply)
        {
            int target3 = CountUpTo(Level - DeepDepth);
            int target2 = CountUpTo(Level - CloseDepth);
            int done = 0;
            while (P3 > target3 && done < budget)
            {
                P3--;
                Leave(Order[P3], 2, apply);
                done++;
            }
            int floor2 = Math.Max(target2, P3);
            while (P2 > floor2 && done < budget)
            {
                P2--;
                Leave(Order[P2], 1, apply);
                done++;
            }
            int top2 = Math.Min(target2, P1);
            while (P2 < top2 && done < budget)
            {
                Enter(Order[P2], 2, apply);
                P2++;
                done++;
            }
            int top3 = Math.Min(target3, P2);
            while (P3 < top3 && done < budget)
            {
                Enter(Order[P3], 3, apply);
                P3++;
                done++;
            }
            return done;
        }

        public bool Settled
        {
            get
            {
                return P1 == CountUpTo(Level) && P2 == CountUpTo(Level - CloseDepth) && P3 == CountUpTo(Level - DeepDepth);
            }
        }

        private void Enter(int tile, int state, Action<int, int> apply)
        {
            if (state > BaseState(tile))
            {
                Falling = false;
                apply(tile, state);
            }
        }

        private void Leave(int tile, int state, Action<int, int> apply)
        {
            int start = BaseState(tile);
            if (state >= start)
            {
                Falling = true;
                apply(tile, state);
            }
        }

        /// <summary>Number of tiles that lie at or below the given height.</summary>
        public int CountUpTo(float level)
        {
            int lo = 0;
            int hi = _sorted.Length;
            while (lo < hi)
            {
                int mid = (lo + hi) >> 1;
                if (_sorted[mid] <= level)
                {
                    lo = mid + 1;
                }
                else
                {
                    hi = mid;
                }
            }
            return lo;
        }

        private void ComputeBandEnds(int[] share)
        {
            double land = 0;
            for (int b = Band.Sand; b < Band.Count; b++)
            {
                land += share[b];
            }
            double total = 0;
            var width = new double[Band.Count];
            for (int b = Band.Sand; b < Band.Count; b++)
            {
                if (share[b] > 0)
                {
                    width[b] = 0.06 + Math.Sqrt(share[b] / land);
                    total += width[b];
                }
            }
            double at = 0;
            for (int b = Band.Sand; b < Band.Count; b++)
            {
                if (total > 0)
                {
                    at += width[b] / total;
                }
                _bandEnd[b] = (float)Math.Min(1.0, at);
            }
        }

        private static float Position(int low, int high)
        {
            if (low < 0 && high < 0)
            {
                return 0.5f;
            }
            float a = low < 0 ? LonelyDistance : low;
            float b = high < 0 ? LonelyDistance : high;
            return a / (a + b);
        }

        /// <summary>Steps from every tile to the next lower (or higher) band, walking inside its own band.</summary>
        private int[] Distances(bool toLower)
        {
            int count = Bands.Length;
            var dist = new int[count];
            var queue = new int[count];
            int tail = 0;
            for (int i = 0; i < count; i++)
            {
                dist[i] = -1;
                int b = BandOf(i);
                int x = i % Width;
                int y = i / Width;
                bool edge = false;
                for (int d = 0; d < 4 && !edge; d++)
                {
                    int nx = x + (d == 0 ? 1 : d == 1 ? -1 : 0);
                    int ny = y + (d == 2 ? 1 : d == 3 ? -1 : 0);
                    if (nx < 0 || ny < 0 || nx >= Width || ny >= Height)
                    {
                        edge = toLower;
                        continue;
                    }
                    int other = BandOf(ny * Width + nx);
                    edge = toLower ? other < b : other > b;
                }
                if (edge)
                {
                    dist[i] = 1;
                    queue[tail++] = i;
                }
            }
            for (int head = 0; head < tail; head++)
            {
                int i = queue[head];
                int x = i % Width;
                int y = i / Width;
                for (int d = 0; d < 4; d++)
                {
                    int nx = x + (d == 0 ? 1 : d == 1 ? -1 : 0);
                    int ny = y + (d == 2 ? 1 : d == 3 ? -1 : 0);
                    if (nx < 0 || ny < 0 || nx >= Width || ny >= Height)
                    {
                        continue;
                    }
                    int j = ny * Width + nx;
                    if (dist[j] < 0 && BandOf(j) == BandOf(i))
                    {
                        dist[j] = dist[i] + 1;
                        queue[tail++] = j;
                    }
                }
            }
            return dist;
        }

        private static float Hash(int value, int seed)
        {
            unchecked
            {
                uint h = (uint)value * 2654435761u ^ (uint)seed * 40503u;
                h ^= h >> 15;
                h *= 2246822519u;
                h ^= h >> 13;
                h *= 3266489917u;
                h ^= h >> 16;
                return (h & 0xFFFFFF) / 16777215f;
            }
        }

        private static float SmoothNoise(int x, int y, int seed)
        {
            const int cell = 9;
            int cx = x / cell;
            int cy = y / cell;
            float fx = (x % cell) / (float)cell;
            float fy = (y % cell) / (float)cell;
            fx = fx * fx * (3f - 2f * fx);
            fy = fy * fy * (3f - 2f * fy);
            float a = Hash(cx + cy * 4099, seed);
            float b = Hash(cx + 1 + cy * 4099, seed);
            float c = Hash(cx + (cy + 1) * 4099, seed);
            float d = Hash(cx + 1 + (cy + 1) * 4099, seed);
            return (a + (b - a) * fx) * (1f - fy) + (c + (d - c) * fx) * fy;
        }
    }

    /// <summary>How a tsunami runs: cheap over water, slower over land, stopped by hills.</summary>
    public static class WaveReach
    {
        public const int Steps = 5;

        public struct Hit
        {
            public int Tile;
            public float Cost;
        }

        /// <summary>Spreads from the start tile. A cost of 0 or less blocks a tile. The result is sorted by cost.</summary>
        public static List<Hit> Compute(int width, int height, int start, float maxCost, Func<int, float> cost)
        {
            int limit = (int)(maxCost * Steps);
            var best = new Dictionary<int, int>();
            var buckets = new List<int>[limit + 1];
            var result = new List<Hit>();
            best[start] = 0;
            buckets[0] = new List<int> { start };
            for (int at = 0; at <= limit; at++)
            {
                List<int> bucket = buckets[at];
                if (bucket == null)
                {
                    continue;
                }
                for (int k = 0; k < bucket.Count; k++)
                {
                    int tile = bucket[k];
                    if (best[tile] != at)
                    {
                        continue;
                    }
                    result.Add(new Hit { Tile = tile, Cost = at / (float)Steps });
                    int x = tile % width;
                    int y = tile / width;
                    for (int dy = -1; dy <= 1; dy++)
                    {
                        for (int dx = -1; dx <= 1; dx++)
                        {
                            int nx = x + dx;
                            int ny = y + dy;
                            if ((dx == 0 && dy == 0) || nx < 0 || ny < 0 || nx >= width || ny >= height)
                            {
                                continue;
                            }
                            int other = ny * width + nx;
                            float price = cost(other);
                            if (price <= 0f)
                            {
                                continue;
                            }
                            int step = Math.Max(1, (int)Math.Round(price * (dx != 0 && dy != 0 ? 1.4f : 1f) * Steps));
                            int next = at + step;
                            if (next > limit || (best.TryGetValue(other, out int old) && old <= next))
                            {
                                continue;
                            }
                            best[other] = next;
                            if (buckets[next] == null)
                            {
                                buckets[next] = new List<int>();
                            }
                            buckets[next].Add(other);
                        }
                    }
                }
                buckets[at] = null;
            }
            return result;
        }
    }

    /// <summary>What the land looked like before the water came. Ids are looked up in Names.</summary>
    public sealed class LandRecord
    {
        public const byte Version = 1;

        public const byte FlagSoilWaits = 1;
        public const byte FlagPlantWaits = 2;

        public int Width;
        public int Height;
        public int Seed;
        public byte[] Bands;
        public ushort[] Main;
        public ushort[] Top;
        public ushort[] Plant;
        public byte[] Flags;

        /// <summary>Asset ids. Entry 0 is always empty and stands for nothing.</summary>
        public readonly List<string> Names = new List<string> { string.Empty };
        private readonly Dictionary<string, ushort> _lookup = new Dictionary<string, ushort>();

        public LandRecord()
        {
        }

        public LandRecord(int width, int height, int seed)
        {
            Width = width;
            Height = height;
            Seed = seed;
            int count = width * height;
            Bands = new byte[count];
            Main = new ushort[count];
            Top = new ushort[count];
            Plant = new ushort[count];
            Flags = new byte[count];
        }

        public ushort IndexOf(string id)
        {
            if (string.IsNullOrEmpty(id))
            {
                return 0;
            }
            if (_lookup.TryGetValue(id, out ushort index))
            {
                return index;
            }
            if (Names.Count >= ushort.MaxValue)
            {
                return 0;
            }
            index = (ushort)Names.Count;
            Names.Add(id);
            _lookup[id] = index;
            return index;
        }

        public string Encode()
        {
            using (var memory = new MemoryStream())
            {
                using (var zip = new GZipStream(memory, CompressionLevel.Fastest, true))
                using (var writer = new BinaryWriter(zip, Encoding.UTF8))
                {
                    writer.Write(Version);
                    writer.Write(Width);
                    writer.Write(Height);
                    writer.Write(Seed);
                    writer.Write((ushort)Names.Count);
                    foreach (string name in Names)
                    {
                        writer.Write(name);
                    }
                    writer.Write(Bands);
                    Write(writer, Main);
                    Write(writer, Top);
                    Write(writer, Plant);
                    writer.Write(Flags);
                }
                return Convert.ToBase64String(memory.ToArray());
            }
        }

        /// <summary>Reads a saved record. Returns null when it is damaged or was made for another map size.</summary>
        public static LandRecord Decode(string text, int width, int height)
        {
            if (string.IsNullOrEmpty(text))
            {
                return null;
            }
            try
            {
                using (var memory = new MemoryStream(Convert.FromBase64String(text)))
                using (var zip = new GZipStream(memory, CompressionMode.Decompress))
                using (var reader = new BinaryReader(zip, Encoding.UTF8))
                {
                    if (reader.ReadByte() != Version)
                    {
                        return null;
                    }
                    int w = reader.ReadInt32();
                    int h = reader.ReadInt32();
                    int seed = reader.ReadInt32();
                    if (w != width || h != height)
                    {
                        return null;
                    }
                    var record = new LandRecord(w, h, seed);
                    int names = reader.ReadUInt16();
                    for (int i = 0; i < names; i++)
                    {
                        string name = reader.ReadString();
                        if (i > 0)
                        {
                            record.Names.Add(name);
                            record._lookup[name] = (ushort)i;
                        }
                    }
                    int count = w * h;
                    if (!Read(reader, record.Bands, count) || !Read(reader, record.Main, count, names)
                        || !Read(reader, record.Top, count, names) || !Read(reader, record.Plant, count, names)
                        || !Read(reader, record.Flags, count))
                    {
                        return null;
                    }
                    for (int i = 0; i < count; i++)
                    {
                        if ((record.Bands[i] & 0x0F) >= Band.Count)
                        {
                            return null;
                        }
                    }
                    return record;
                }
            }
            catch (Exception)
            {
                return null;
            }
        }

        private static void Write(BinaryWriter writer, ushort[] values)
        {
            // Low bytes first, then high bytes: packs far better than mixed pairs.
            var bytes = new byte[values.Length * 2];
            for (int i = 0; i < values.Length; i++)
            {
                bytes[i] = (byte)values[i];
                bytes[values.Length + i] = (byte)(values[i] >> 8);
            }
            writer.Write(bytes);
        }

        private static bool Read(BinaryReader reader, byte[] into, int count)
        {
            int at = 0;
            while (at < count)
            {
                int got = reader.Read(into, at, count - at);
                if (got <= 0)
                {
                    return false;
                }
                at += got;
            }
            return true;
        }

        private static bool Read(BinaryReader reader, ushort[] into, int count, int names)
        {
            var bytes = new byte[count * 2];
            if (!Read(reader, bytes, bytes.Length))
            {
                return false;
            }
            for (int i = 0; i < count; i++)
            {
                into[i] = (ushort)(bytes[i] | (bytes[count + i] << 8));
                if (into[i] >= names)
                {
                    return false;
                }
            }
            return true;
        }
    }
}
