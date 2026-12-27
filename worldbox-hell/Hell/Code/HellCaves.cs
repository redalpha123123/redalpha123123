using System;

namespace HellBelow
{
    /// <summary>The colours and the weather of one circle.</summary>
    internal readonly struct Mood
    {
        public readonly uint Top;
        public readonly uint Bottom;
        public readonly uint Rock;
        public readonly uint Rim;
        public readonly uint Tint;

        public Mood(int top, int bottom, int rock, int rim, int tint)
        {
            Top = Pic.Hex(top);
            Bottom = Pic.Hex(bottom);
            Rock = Pic.Hex(rock);
            Rim = Pic.Hex(rim);
            Tint = Pic.Hex(tint);
        }
    }

    /// <summary>
    /// The land of Hell: a hall with the gate, seven caves one under the other and the lake of fire at the bottom.
    /// Everything that does not move is painted once into one tall picture.
    /// </summary>
    internal sealed class HellCaves
    {
        public const int Width = 1100;
        public const int Height = 1340;
        public const int Layers = HellBook.CircleCount;
        public const int ShaftX = Width / 2;
        public const int ShaftHalf = 21;

        public static readonly Mood[] Moods =
        {
            new Mood(0x140A14, 0x6B2A26, 0x33222A, 0x8C5A50, 0x8A4038),
            new Mood(0x1C0820, 0x8E2C62, 0x3A1C34, 0xB4588C, 0xC04888),
            new Mood(0x0F130A, 0x5E6424, 0x2E2C1A, 0x8E8A3C, 0x7C8030),
            new Mood(0x1E1006, 0xA8701C, 0x3E2A16, 0xE8B048, 0xE0A030),
            new Mood(0x0C1016, 0x46565E, 0x26292E, 0x7C8C90, 0x64787C),
            new Mood(0x06101E, 0x3E86AC, 0x1E3040, 0xB4E6F4, 0x78C4E4),
            new Mood(0x140A24, 0x70489C, 0x30243E, 0xB494D8, 0x9870C8),
            new Mood(0x1A0406, 0xB83C14, 0x361416, 0xF07838, 0xE05020),
            new Mood(0x180204, 0xE06A14, 0x2C0C0E, 0xFFA040, 0xFF7020)
        };

        public readonly Pic Land = new Pic(Width, Height);
        private readonly int[][] _floor = new int[Layers][];
        private readonly int[][] _roof = new int[Layers][];
        private readonly byte[] _noise = new byte[256 * 256];
        private int _next;

        public bool Done => _next >= Layers;

        public static int TopOf(int layer)
        {
            return layer == 0 ? 0 : 150 + (layer - 1) * 140;
        }

        public static int HeightOf(int layer)
        {
            return layer == 0 ? 150 : layer == HellBook.Pit ? 210 : 140;
        }

        public static int LayerAt(float y)
        {
            for (int i = Layers - 1; i > 0; i--)
            {
                if (y >= TopOf(i))
                {
                    return i;
                }
            }
            return 0;
        }

        /// <summary>The surface of the burning lake.</summary>
        public static int LakeY => TopOf(HellBook.Pit) + 138;

        public HellCaves()
        {
            var dice = new Dice(77);
            var raw = new float[256 * 256];
            for (int octave = 0; octave < 4; octave++)
            {
                int cells = 8 << octave;
                var grid = new float[cells * cells];
                for (int i = 0; i < grid.Length; i++)
                {
                    grid[i] = dice.Float();
                }
                float size = 256f / cells, power = 1f / (1 << octave);
                for (int y = 0; y < 256; y++)
                {
                    float gy = y / size;
                    int y0 = (int)gy, y1 = (y0 + 1) % cells;
                    float fy = Smooth(gy - y0);
                    for (int x = 0; x < 256; x++)
                    {
                        float gx = x / size;
                        int x0 = (int)gx, x1 = (x0 + 1) % cells;
                        float fx = Smooth(gx - x0);
                        float a = grid[y0 * cells + x0] * (1 - fx) + grid[y0 * cells + x1] * fx;
                        float b = grid[y1 * cells + x0] * (1 - fx) + grid[y1 * cells + x1] * fx;
                        raw[y * 256 + x] += (a * (1 - fy) + b * fy) * power;
                    }
                }
            }
            float min = float.MaxValue, max = float.MinValue;
            foreach (float value in raw)
            {
                min = Math.Min(min, value);
                max = Math.Max(max, value);
            }
            for (int i = 0; i < raw.Length; i++)
            {
                _noise[i] = (byte)((raw[i] - min) / (max - min) * 255f);
            }
            for (int layer = 0; layer < Layers; layer++)
            {
                _floor[layer] = new int[Width];
                _roof[layer] = new int[Width];
                for (int x = 0; x < Width; x++)
                {
                    int bump = Noise(x / 2 + layer * 53, layer * 29) - 128;
                    int thick = layer == HellBook.Pit ? 0 : 25;
                    _floor[layer][x] = layer == HellBook.Pit ? LakeY : TopOf(layer) + HeightOf(layer) - thick + bump * FloorBumps(layer) / 128;
                    int roof = Noise(x + layer * 91, layer * 47 + 11);
                    int spike = Noise(x * 5 + layer * 17, layer * 71 + 5);
                    _roof[layer][x] = TopOf(layer) + 8 + roof * 12 / 255 + (spike > 176 ? (spike - 176) / 3 : 0);
                }
            }
        }

        private static int FloorBumps(int layer)
        {
            switch (layer)
            {
                case 0: return 0;
                case 5: return 0;
                case 2: return 3;
                default: return 7;
            }
        }

        private static float Smooth(float t)
        {
            return t * t * (3f - 2f * t);
        }

        /// <summary>Soft noise from 0 to 255 that repeats every 256 pixels.</summary>
        public int Noise(int x, int y)
        {
            return _noise[(y & 255) << 8 | (x & 255)];
        }

        public int Floor(int layer, float x)
        {
            return _floor[layer][Math.Max(0, Math.Min(Width - 1, (int)x))];
        }

        public int Roof(int layer, float x)
        {
            return _roof[layer][Math.Max(0, Math.Min(Width - 1, (int)x))];
        }

        /// <summary>Paints the next cave. Called once per frame, so that opening Hell does not freeze the game.</summary>
        public void PaintNext()
        {
            if (Done)
            {
                return;
            }
            Paint(_next);
            _next++;
        }

        private void Paint(int layer)
        {
            Mood mood = Moods[layer];
            int top = TopOf(layer), height = HeightOf(layer);
            uint deep = Pic.Shade(mood.Rock, 38);
            for (int y = top; y < top + height; y++)
            {
                for (int x = 0; x < Width; x++)
                {
                    int roof = _roof[layer][x], floor = _floor[layer][x];
                    uint c;
                    if (y >= roof && y < floor)
                    {
                        int t = (y - roof) * 256 / Math.Max(1, floor - roof);
                        int haze = Noise(x / 2 + 40 * layer, y + 90 * layer) - 128;
                        c = Pic.Mix(mood.Top, mood.Bottom, Clamp((t * t >> 8) + haze / 5, 0, 256));
                    }
                    else
                    {
                        int depth = y < roof ? roof - y : y - floor;
                        int grain = Noise(x * 3, y * 4 + layer * 31), strata = Noise(x, y * 6);
                        c = Pic.Mix(mood.Rock, deep, Clamp(depth * 12 + (128 - grain) / 2, 0, 256));
                        c = Pic.Shade(c, 80 + strata * 34 / 255);
                        if (depth <= 1)
                        {
                            c = Pic.Mix(c, mood.Rim, y < roof ? 60 : depth == 0 ? 210 : 130);
                        }
                        int vein = Math.Abs(Noise(x * 2 + 60, y * 3 + layer * 57) - 128);
                        if (vein < 4 && depth > 4 && layer != 5 && layer != 4)
                        {
                            c = Pic.Mix(c, Pic.Rgb(255, 110 - vein * 16, 24), 60 + layer * 14);
                        }
                    }
                    Land.P[y * Width + x] = c;
                }
            }
            Props(layer, mood);
            Shaft(layer, mood);
        }

        private static int Clamp(int v, int min, int max)
        {
            return v < min ? min : v > max ? max : v;
        }

        private void Shaft(int layer, Mood mood)
        {
            int top = TopOf(layer), bottom = top + HeightOf(layer);
            for (int y = top; y < bottom; y++)
            {
                int wobble = (Noise(40, y * 3) - 128) / 40;
                for (int x = ShaftX - ShaftHalf - 5; x <= ShaftX + ShaftHalf + 5; x++)
                {
                    bool rock = y < Roof(layer, x) || y >= Floor(layer, x);
                    if (!rock)
                    {
                        continue;
                    }
                    int off = Math.Abs(x - ShaftX - wobble);
                    if (off <= ShaftHalf)
                    {
                        Land.P[y * Width + x] = Pic.Mix(Pic.Rgb(28, 6, 8), Pic.Rgb(96, 24, 12), off * 256 / ShaftHalf);
                    }
                    else if (off <= ShaftHalf + 2)
                    {
                        Land.P[y * Width + x] = Pic.Mix(mood.Rock, mood.Rim, 150);
                    }
                }
            }
        }

        // ---- things that stand around ----

        private void Props(int layer, Mood mood)
        {
            var dice = new Dice(layer * 97 + 13);
            uint far = Pic.Mix(mood.Bottom, mood.Top, 150);
            uint farther = Pic.Mix(mood.Bottom, mood.Top, 90);
            for (int i = 0; i < 26; i++)
            {
                int x = dice.Int(Width), half = dice.Range(5, 15);
                uint c = i % 2 == 0 ? farther : far;
                Column(layer, x, half, c);
            }
            switch (layer)
            {
                case 0: GateHall(mood); break;
                case 1: DeadTrees(layer, dice, 13, Pic.Shade(mood.Rock, 60), 1); break;
                case 2: Bones(layer, dice, mood); break;
                case 3: Gold(layer, dice); break;
                case 4: Hourglasses(layer, dice, mood); break;
                case 5: Ice(layer, dice, mood); break;
                case 6: Statues(layer, dice, mood); break;
                case 7:
                    DeadTrees(layer, dice, 6, Pic.Rgb(26, 10, 12), 0);
                    Swords(layer, dice);
                    break;
                case 8: PitChains(dice); break;
            }
        }

        private bool NearShaft(int x, int room)
        {
            return Math.Abs(x - ShaftX) < ShaftHalf + room;
        }

        private void Column(int layer, int x, int half, uint c)
        {
            int top = TopOf(layer), bottom = top + HeightOf(layer);
            for (int xx = x - half - 6; xx <= x + half + 6; xx++)
            {
                if ((uint)xx >= Width)
                {
                    continue;
                }
                int roof = _roof[layer][xx], floor = _floor[layer][xx];
                for (int y = roof; y < floor && y < bottom; y++)
                {
                    float t = (y - roof) / (float)Math.Max(1, floor - roof);
                    float waist = half * (0.45f + 1.6f * (t - 0.5f) * (t - 0.5f) * 1.5f) + (Noise(x * 7, y * 5) - 128) / 60f;
                    if (Math.Abs(xx - x) <= waist)
                    {
                        Land.P[y * Width + xx] = c;
                    }
                }
            }
        }

        private void GateHall(Mood mood)
        {
            int floor = Floor(0, ShaftX);
            uint stone = Pic.Rgb(74, 58, 64), light = Pic.Rgb(122, 98, 98), dark = Pic.Rgb(40, 28, 36);
            for (int side = -1; side <= 1; side += 2)
            {
                int x = ShaftX + side * 62;
                Land.Fill(x - 15, 46, 30, floor - 46, stone);
                Land.Fill(x - 15, 46, 4, floor - 46, light);
                Land.Fill(x + 10, 46, 5, floor - 46, dark);
                for (int y = 60; y < floor - 10; y += 13)
                {
                    Land.Fill(x - 15, y, 30, 1, dark);
                }
                Land.Fill(x - 20, floor - 9, 40, 9, stone);
                Land.Fill(x - 20, floor - 9, 40, 1, light);
                Land.Fill(x - 19, 40, 38, 8, stone);
                Land.Fill(x - 19, 40, 38, 1, light);
                Skull(x, 70, 2);
            }
            // the beam with the famous words
            Land.Poly(dark, ShaftX - 96, 42, ShaftX + 96, 42, ShaftX + 82, 20, ShaftX, 8, ShaftX - 82, 20);
            Land.Poly(stone, ShaftX - 92, 40, ShaftX + 92, 40, ShaftX + 79, 22, ShaftX, 11, ShaftX - 79, 22);
            Land.Fill(ShaftX - 92, 40, 185, 2, light);
            PixelFont.Center(Land, "ABANDON ALL HOPE", ShaftX, 27, Pic.Rgb(255, 170, 70), Pic.Rgb(60, 12, 10));
            for (int i = 0; i < 12; i++)
            {
                int x = 40 + i * 92;
                if (!NearShaft(x, 90))
                {
                    Land.Fill(x - 5, floor - 52, 10, 52, Pic.Mix(stone, mood.Top, 90));
                    Land.Fill(x - 5, floor - 52, 2, 52, Pic.Mix(light, mood.Top, 90));
                    Land.Fill(x - 8, floor - 56, 16, 5, Pic.Mix(stone, mood.Top, 60));
                    if (i % 2 == 0)
                    {
                        Skull(x, floor - 66, 1);
                    }
                }
            }
        }

        private void Skull(int cx, int cy, int scale)
        {
            string[] rows = { ".WWWWW.", "WWWWWWW", "WKKWKKW", "WKKWKKW", "WWWKWWW", ".WWWWW.", ".WKWKW." };
            for (int y = 0; y < rows.Length; y++)
            {
                for (int x = 0; x < rows[y].Length; x++)
                {
                    if (rows[y][x] != '.')
                    {
                        Land.Fill(cx + (x - 3) * scale - scale / 2, cy + (y - 3) * scale, scale, scale,
                            rows[y][x] == 'W' ? Pic.Rgb(206, 190, 164) : Pic.Rgb(44, 16, 18));
                    }
                }
            }
        }

        private void DeadTrees(int layer, Dice dice, int count, uint c, int bend)
        {
            for (int i = 0; i < count; i++)
            {
                int x = 30 + i * (Width - 60) / count + dice.Range(-18, 18);
                if (NearShaft(x, 24))
                {
                    continue;
                }
                Branch(x, Floor(layer, x) + 1, -1.57f + bend * 0.25f, dice.Range(15f, 24f), 3, bend * 0.22f, ref dice, c);
            }
        }

        private void Branch(float x, float y, float angle, float length, int thick, float bend, ref Dice dice, uint c)
        {
            float ex = x + (float)Math.Cos(angle) * length, ey = y + (float)Math.Sin(angle) * length;
            for (int i = 0; i < thick; i++)
            {
                Land.Line(x + i, y, ex + i, ey, c);
            }
            if (length < 6f)
            {
                return;
            }
            int arms = dice.Range(2, 3);
            for (int i = 0; i < arms; i++)
            {
                Branch(ex, ey, angle + dice.Range(-0.7f, 0.7f) + bend, length * dice.Range(0.55f, 0.75f), Math.Max(1, thick - 1), bend, ref dice, c);
            }
        }

        private void Bones(int layer, Dice dice, Mood mood)
        {
            uint bone = Pic.Rgb(156, 150, 112), shade = Pic.Rgb(94, 90, 60);
            for (int i = 0; i < 7; i++)
            {
                int x = 60 + i * 160 + dice.Range(-20, 20);
                if (NearShaft(x + 24, 46))
                {
                    continue;
                }
                int y = Floor(layer, x);
                for (int rib = 0; rib < 6; rib++)
                {
                    int rx = x + rib * 9, tall = 30 - Math.Abs(rib - 2) * 4;
                    for (int k = 0; k <= 16; k++)
                    {
                        float t = k / 16f;
                        float px = rx + (float)Math.Sin(t * Math.PI) * 7f, py = y - t * tall;
                        Land.Fill((int)px, (int)py, 2, 2, k % 5 == 4 ? shade : bone);
                    }
                }
                Skull(x + 62, y - 6, 2);
            }
            for (int i = 0; i < 34; i++)
            {
                int x = dice.Int(Width);
                if (!NearShaft(x, 16))
                {
                    int y = Floor(layer, x) + dice.Range(4, 15), wide = dice.Range(8, 24);
                    Land.Ellipse(x, y, wide, 2.4f, Pic.Rgb(66, 62, 24));
                    Land.Ellipse(x - 2, y - 1, wide * 0.6f, 1.2f, Pic.Rgb(118, 116, 46));
                }
            }
        }

        private void Gold(int layer, Dice dice)
        {
            uint a = Pic.Rgb(156, 98, 20), b = Pic.Rgb(224, 160, 40), c = Pic.Rgb(255, 226, 116);
            for (int i = 0; i < 11; i++)
            {
                int x = 50 + i * 100 + dice.Range(-24, 24), wide = dice.Range(22, 44), tall = dice.Range(12, 27);
                if (NearShaft(x, 48))
                {
                    continue;
                }
                int y = Floor(layer, x) + 2;
                for (int xx = -wide; xx <= wide; xx++)
                {
                    int column = (int)(tall * (1f - Math.Abs(xx) / (float)wide) + Noise(x + xx * 9, i * 31) / 60);
                    for (int yy = 0; yy < column; yy++)
                    {
                        int grain = Noise((x + xx) * 23, yy * 41);
                        Land.Set(x + xx, y - yy, grain > 176 ? c : grain > 100 ? b : a);
                    }
                }
                if (i % 3 == 1)
                {
                    int cx = x + wide - 8;
                    Land.Fill(cx, y - 13, 22, 12, Pic.Rgb(96, 50, 24));
                    Land.Fill(cx, y - 13, 22, 1, Pic.Rgb(150, 86, 40));
                    Land.Fill(cx + 9, y - 13, 4, 12, b);
                    Land.Poly(Pic.Rgb(74, 36, 18), cx, y - 14, cx + 21, y - 14, cx + 25, y - 25, cx + 4, y - 25);
                    Land.Fill(cx + 1, y - 15, 20, 2, c);
                }
            }
        }

        private void Hourglasses(int layer, Dice dice, Mood mood)
        {
            uint frame = Pic.Rgb(62, 56, 58), glass = Pic.Rgb(112, 132, 138), sand = Pic.Rgb(160, 146, 112);
            for (int i = 0; i < 6; i++)
            {
                int x = 90 + i * 184 + dice.Range(-20, 20);
                if (NearShaft(x, 40))
                {
                    continue;
                }
                int y = Floor(layer, x) + 3;
                Land.Fill(x - 15, y - 5, 31, 5, frame);
                Land.Fill(x - 15, y - 58, 31, 5, frame);
                Land.Poly(glass, x - 11, y - 53, x + 12, y - 53, x + 2, y - 30, x + 12, y - 5, x - 11, y - 5, x - 1, y - 30);
                Land.Poly(mood.Top, x - 9, y - 52, x + 10, y - 52, x + 1, y - 31, x + 10, y - 6, x - 9, y - 6, x, y - 31);
                Land.Poly(sand, x - 9, y - 6, x + 10, y - 6, x + 1, y - 22);
                Land.Fill(x - 14, y - 53, 2, 48, frame);
                Land.Fill(x + 13, y - 53, 2, 48, frame);
            }
            for (int i = 0; i < 120; i++)
            {
                int x = dice.Int(Width);
                if (!NearShaft(x, 6))
                {
                    int y = Floor(layer, x), tall = dice.Range(3, 10);
                    Land.Line(x, y, x + dice.Range(-2, 2), y - tall, Pic.Mix(mood.Rim, mood.Top, dice.Range(60, 200)));
                }
            }
        }

        private void Ice(int layer, Dice dice, Mood mood)
        {
            for (int i = 0; i < 46; i++)
            {
                int x = dice.Int(Width);
                if (NearShaft(x, 20))
                {
                    continue;
                }
                bool hanging = i % 3 == 0;
                int half = dice.Range(3, 8), tall = dice.Range(12, 40);
                int y = hanging ? Roof(layer, x) - 1 : Floor(layer, x);
                int tip = hanging ? y + tall : y - tall;
                uint body = Pic.Mix(mood.Rim, mood.Top, dice.Range(70, 150));
                Land.Poly(body, x - half, y, x + half, y, x + dice.Range(-3, 3), tip);
                Land.Poly(Pic.Mix(body, mood.Rim, 150), x - half, y, x - half / 3, y, x, tip);
            }
            // the frozen lake
            for (int x = 0; x < Width; x++)
            {
                if (NearShaft(x, 3))
                {
                    continue;
                }
                int y = Floor(layer, x);
                for (int d = 0; d < 13; d++)
                {
                    int shine = Noise(x * 2 + d * 9, d * 26);
                    uint c = Pic.Mix(Pic.Rgb(160, 220, 240), Pic.Rgb(38, 84, 120), d * 18 + (128 - shine) / 3);
                    if (Math.Abs(Noise(x * 3, d * 21 + 80) - 128) < 5)
                    {
                        c = Pic.Rgb(224, 248, 255);
                    }
                    Land.Set(x, y + d, c);
                }
            }
        }

        private void Statues(int layer, Dice dice, Mood mood)
        {
            uint stone = Pic.Rgb(128, 116, 146), light = Pic.Rgb(186, 176, 204), dark = Pic.Rgb(74, 62, 92);
            for (int i = 0; i < 9; i++)
            {
                int x = 60 + i * 122 + dice.Range(-16, 16);
                if (NearShaft(x, 34))
                {
                    continue;
                }
                int y = Floor(layer, x) + 3;
                if (i % 3 == 0)
                {
                    // a broken column
                    int tall = dice.Range(26, 56);
                    Land.Fill(x - 7, y - tall, 14, tall, stone);
                    Land.Fill(x - 7, y - tall, 3, tall, light);
                    Land.Fill(x + 4, y - tall, 3, tall, dark);
                    for (int xx = -7; xx < 7; xx++)
                    {
                        Land.Fill(x + xx, y - tall - Noise(x * 9 + xx * 17, 7) / 36, 1, 8, xx < -4 ? light : stone);
                    }
                    Land.Fill(x - 10, y - 5, 20, 5, stone);
                    Land.Fill(x - 10, y - 5, 20, 1, light);
                }
                else
                {
                    // a king of stone, some without a head
                    Land.Fill(x - 13, y - 10, 26, 10, dark);
                    Land.Fill(x - 13, y - 10, 26, 1, light);
                    Land.Poly(stone, x - 9, y - 10, x + 9, y - 10, x + 6, y - 40, x - 6, y - 40);
                    Land.Poly(light, x - 9, y - 10, x - 5, y - 10, x - 3, y - 40, x - 6, y - 40);
                    Land.Poly(stone, x + 5, y - 38, x + 14, y - 30, x + 12, y - 27, x + 4, y - 32);
                    Land.Fill(x + 12, y - 52, 2, 42, dark);
                    if (i % 2 == 1)
                    {
                        Land.Ellipse(x, y - 46, 5, 6, stone);
                        Land.Fill(x - 5, y - 54, 11, 3, light);
                        Land.Set(x - 5, y - 55, light);
                        Land.Set(x, y - 56, light);
                        Land.Set(x + 5, y - 55, light);
                    }
                    else
                    {
                        Land.Ellipse(x + 22, y - 5, 5, 5, stone);
                        Land.Ellipse(x + 21, y - 6, 3, 3, light);
                    }
                }
            }
        }

        private void Swords(int layer, Dice dice)
        {
            for (int i = 0; i < 54; i++)
            {
                int x = dice.Int(Width);
                if (NearShaft(x, 12))
                {
                    continue;
                }
                int y = Floor(layer, x) + dice.Range(1, 8), tall = dice.Range(11, 20), lean = dice.Range(-5, 5);
                uint blade = Pic.Mix(Pic.Rgb(176, 160, 160), Pic.Rgb(90, 30, 24), dice.Range(20, 200));
                Land.Line(x, y, x + lean, y - tall, blade);
                if (i % 3 != 0)
                {
                    Land.Line(x + lean * 3 / 4f - 3, y - tall * 3 / 4f, x + lean * 3 / 4f + 3, y - tall * 3 / 4f, Pic.Rgb(118, 78, 40));
                }
                else
                {
                    Land.Poly(Pic.Rgb(128, 24, 24), x + lean, y - tall, x + lean + 9, y - tall + 3, x + lean, y - tall + 7);
                }
            }
        }

        private void PitChains(Dice dice)
        {
            int top = TopOf(HellBook.Pit);
            for (int i = 0; i < 15; i++)
            {
                int x = 40 + i * 74 + dice.Range(-14, 14), length = dice.Range(30, 92);
                if (NearShaft(x, 100))
                {
                    continue;
                }
                int y = Roof(HellBook.Pit, x);
                for (int k = 0; k < length; k += 5)
                {
                    Land.Frame(x - 1 + (k / 5 & 1), y + k, 3 - (k / 5 & 1), 5, Pic.Rgb(70, 40, 38));
                }
                Land.Fill(x - 5, y + length, 11, 2, Pic.Rgb(90, 52, 44));
                Land.Line(x - 5, y + length, x - 5, y + length + 7, Pic.Rgb(90, 52, 44));
                Land.Line(x + 5, y + length, x + 5, y + length + 7, Pic.Rgb(90, 52, 44));
            }
            for (int side = -1; side <= 1; side += 2)
            {
                // black rocks around the Devil's place
                for (int i = 0; i < 6; i++)
                {
                    int x = ShaftX + side * (150 + i * 66) + dice.Range(-12, 12), tall = dice.Range(8, 34), wide = dice.Range(12, 26);
                    int y = LakeY + 6;
                    Land.Poly(Pic.Rgb(34, 12, 14), x - wide, y, x + wide, y, x + wide / 3, y - tall, x - wide / 4, y - tall * 0.8f);
                    Land.Poly(Pic.Rgb(66, 24, 20), x - wide, y, x - wide / 2, y, x - wide / 4, y - tall * 0.8f);
                }
            }
            for (int y = top; y < top + 1; y++)
            {
                Land.Fill(0, y, Width, 1, Pic.Rgb(20, 4, 6));
            }
        }
    }
}
