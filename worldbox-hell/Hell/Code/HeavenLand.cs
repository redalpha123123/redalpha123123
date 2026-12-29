using System;

namespace HellBelow
{
    /// <summary>
    /// The land of Heaven: the gate in the clouds, the meadow of the children, the golden fields of the good, the temples of
    /// the chosen, and the light above them all. Everything that does not move is painted once into one tall picture.
    /// </summary>
    internal sealed class HeavenLand
    {
        public const int Width = 1100;
        public const int Height = 890;
        /// <summary>From the bottom to the top: the gate, one part for each grace, and the light.</summary>
        public const int Layers = 5;
        public const int Light = 4;
        public const int BeamX = Width / 2;
        public const int RayHeight = 340;

        public static readonly int[] Swings = { 150, 402, 742, 990 };
        public static readonly int[] Mills = { 236, 900 };
        public static readonly int[] Fountains = { BeamX - 122, BeamX + 122 };

        private static readonly int[] Tops = { 700, 520, 340, 160, 0 };
        private static readonly int[] Steps = { Light, 3, 2, 1, 0 };

        // The sky from top to bottom: height and colour.
        private static readonly int[] SkyAt = { 0, 90, 170, 260, 335, 380, 450, 515, 560, 640, 700, 770, 830, 890 };
        private static readonly int[] Sky =
        {
            0xFFF8DC, 0xFFE39A, 0xFFC873, 0xFFDDA6, 0xF7E4D2, 0x7FC0EC, 0xA9DAF2, 0xE4F4F4, 0x86D2E6, 0xC4ECEC, 0xFBE2EA, 0x9B93DC, 0xE2A9CC, 0xFFD2B6
        };

        public readonly Pic Land = new Pic(Width, Height);
        /// <summary>For the turning rays: the direction from the light, once around in 256 steps, and how strong they are.</summary>
        public readonly byte[] Direction = new byte[Width * RayHeight];
        public readonly byte[] Shine = new byte[Width * RayHeight];
        private readonly int[][] _floor = new int[Layers][];
        private readonly Grain _grain = new Grain(1212);
        private int _next;

        /// <summary>First the sky for every part, then what stands in front of it.</summary>
        public bool Done => _next >= Layers * 2;

        public static int TopOf(int layer)
        {
            return Tops[layer];
        }

        public static int HeightOf(int layer)
        {
            return (layer == 0 ? Height : Tops[layer - 1]) - Tops[layer];
        }

        public static int LayerAt(float y)
        {
            for (int i = 0; i < Light; i++)
            {
                if (y >= Tops[i])
                {
                    return i;
                }
            }
            return Light;
        }

        public HeavenLand()
        {
            for (int layer = 0; layer < Layers; layer++)
            {
                _floor[layer] = new int[Width];
                int bumps = layer == 3 ? 0 : layer == 1 ? 6 : layer == 2 ? 4 : 5;
                for (int x = 0; x < Width; x++)
                {
                    int bump = _grain.At(x / 2 + layer * 71, layer * 37) - 128;
                    _floor[layer][x] = TopOf(layer) + HeightOf(layer) - (layer == 0 ? 38 : 30) + bump * bumps / 128;
                }
            }
        }

        public int Floor(int layer, float x)
        {
            return _floor[layer][Math.Max(0, Math.Min(Width - 1, (int)x))];
        }

        /// <summary>Paints the next piece. Called once per frame, so that opening Heaven does not freeze the game.</summary>
        public void PaintNext()
        {
            if (Done)
            {
                return;
            }
            int layer = Steps[_next % Layers];
            if (_next < Layers)
            {
                PaintSky(layer);
            }
            else
            {
                Stand(layer);
            }
            _next++;
        }

        // ---- sky ----

        private static uint SkyColor(int y)
        {
            int i = 1;
            while (i < SkyAt.Length - 1 && y > SkyAt[i])
            {
                i++;
            }
            int t = (y - SkyAt[i - 1]) * 256 / (SkyAt[i] - SkyAt[i - 1]);
            return Pic.Mix(Pic.Hex(Sky[i - 1]), Pic.Hex(Sky[i]), Math.Max(0, Math.Min(256, t)));
        }

        private void PaintSky(int layer)
        {
            int top = TopOf(layer), bottom = top + HeightOf(layer);
            uint white = Pic.Rgb(255, 255, 255);
            for (int y = top; y < bottom; y++)
            {
                uint sky = SkyColor(y);
                for (int x = 0; x < Width; x++)
                {
                    int wisp = _grain.At(x + layer * 60, y * 3) - 150;
                    Land.P[y * Width + x] = wisp > 0 ? Pic.Mix(sky, white, Math.Min(110, wisp * 2)) : sky;
                }
            }
            for (int y = top; y < Math.Min(bottom, RayHeight); y++)
            {
                for (int x = 0; x < Width; x++)
                {
                    float dx = x - BeamX, dy = y - LightY;
                    float far = (float)Math.Sqrt(dx * dx + dy * dy);
                    Direction[y * Width + x] = (byte)(int)((Math.Atan2(dy, dx) / Math.PI + 1.0) * 128.0);
                    Shine[y * Width + x] = (byte)Math.Max(0f, Math.Min(255f, 255f * (1f - far / 430f)));
                }
            }
            var dice = new Dice(500 + layer * 11);
            for (int i = 0; i < 9; i++)
            {
                int x = dice.Int(Width), y = top + dice.Range(18, HeightOf(layer) - 80);
                int half = dice.Range(16, 46);
                uint far = Pic.Mix(SkyColor(y), white, 120);
                Cloud(x, y, half, dice.Range(5, 10), Pic.Mix(far, white, 90), far, ref dice);
            }
        }

        /// <summary>The middle of the light at the very top.</summary>
        public const int LightY = 66;

        private void Cloud(float cx, float cy, float half, float tall, uint light, uint shade, ref Dice dice)
        {
            int count = Math.Max(4, (int)(half / 5f));
            var same = dice;
            for (int pass = 0; pass < 2; pass++)
            {
                dice = same;
                for (int i = 0; i < count; i++)
                {
                    float along = (i + 0.5f) / count * 2f - 1f;
                    float r = tall * (1f - along * along * 0.72f) * dice.Range(0.7f, 1.15f);
                    Land.Ellipse(cx + along * half, cy - r * 0.5f - pass * 2f, r * 1.7f, r * (pass == 0 ? 1f : 0.8f), pass == 0 ? shade : light);
                }
            }
        }

        // ---- the ground ----

        private void Stand(int layer)
        {
            var dice = new Dice(layer * 131 + 7);
            switch (layer)
            {
                case Light: Glory(ref dice); break;
                case 3: Temples(ref dice); break;
                case 2: FarHills(ref dice); break;
                case 1: Rainbows(); break;
                case 0: PearlyGate(); break;
            }
            CloudFloor(layer, ref dice);
            switch (layer)
            {
                case 3: Marble(ref dice); break;
                case 2:
                    Turf(2, Pic.Rgb(150, 196, 74), Pic.Rgb(196, 224, 104), Pic.Rgb(96, 146, 58), ref dice);
                    Village(ref dice);
                    break;
                case 1:
                    Turf(1, Pic.Rgb(98, 190, 98), Pic.Rgb(152, 226, 122), Pic.Rgb(58, 140, 88), ref dice);
                    Meadow(ref dice);
                    break;
            }
        }

        /// <summary>A thick bank of cloud that carries one part of Heaven and hangs a little into the one below.</summary>
        private void CloudFloor(int layer, ref Dice dice)
        {
            int bottom = TopOf(layer) + HeightOf(layer) + (layer == 0 ? 30 : 4);
            uint sky = SkyColor(Math.Min(Height - 1, bottom + 10));
            uint light = layer >= 3 ? Pic.Rgb(255, 250, 232) : Pic.Rgb(255, 255, 255);
            uint middle = layer >= 3 ? Pic.Rgb(255, 232, 190) : layer == 0 ? Pic.Rgb(248, 230, 244) : Pic.Rgb(230, 240, 254);
            uint shade = Pic.Mix(layer >= 3 ? Pic.Rgb(238, 190, 140) : layer == 0 ? Pic.Rgb(196, 160, 214) : Pic.Rgb(176, 196, 232), sky, 70);
            for (int x = -10; x < Width + 20; x += 13)
            {
                Land.Ellipse(x + dice.Range(-4, 4), bottom - dice.Range(1, 6), dice.Range(12, 22), dice.Range(7, 12), shade);
            }
            for (int x = 0; x < Width; x++)
            {
                int floor = _floor[layer][x];
                for (int y = floor + 5; y < bottom - 2 && y < Height; y++)
                {
                    int t = (y - floor) * 256 / Math.Max(1, bottom - floor) + (_grain.At(x * 2, y * 3) - 128) / 3;
                    Land.P[y * Width + x] = Pic.Mix(middle, shade, Math.Max(0, Math.Min(256, t)));
                }
            }
            for (int x = -6; x < Width + 20; x += 17)
            {
                Land.Ellipse(x + dice.Range(-5, 5), bottom - dice.Range(9, 14), dice.Range(9, 18), dice.Range(5, 9), Pic.Mix(middle, shade, 110));
            }
            for (int pass = 0; pass < 2; pass++)
            {
                for (int x = -8; x < Width + 20; x += 11)
                {
                    int at = x + dice.Range(-3, 3), wide = dice.Range(10, 17), tall = dice.Range(6, 10);
                    int floor = Floor(layer, at);
                    Land.Ellipse(at, floor + tall + (pass == 0 ? 4 : 0), wide, tall, pass == 0 ? middle : light);
                }
            }
        }

        private void Turf(int layer, uint green, uint light, uint dark, ref Dice dice)
        {
            for (int x = 0; x < Width; x++)
            {
                int floor = _floor[layer][x], thick = 11 + (_grain.At(x * 3, layer * 90) - 128) / 22;
                for (int y = floor - 1; y < floor + thick; y++)
                {
                    int grain = _grain.At(x * 4, y * 5);
                    uint c = y <= floor ? light : grain > 168 ? light : grain < 92 ? Pic.Mix(green, dark, 110) : green;
                    Land.P[y * Width + x] = y > floor + thick - 3 ? dark : c;
                }
                if (dice.Chance(0.45f))
                {
                    Land.Fill(x, floor - dice.Range(2, 4), 1, 3, dice.Chance(0.5f) ? green : light);
                }
            }
        }

        // ---- the gate ----

        private void PearlyGate()
        {
            int floor = Floor(0, BeamX) + 6;
            uint gold = Pic.Rgb(246, 194, 74), bright = Pic.Rgb(255, 240, 170), deep = Pic.Rgb(190, 126, 40);
            uint pearl = Pic.Rgb(250, 246, 255), shade = Pic.Rgb(206, 200, 232), dark = Pic.Rgb(164, 154, 206);
            // a golden fence to both sides
            for (int side = -1; side <= 1; side += 2)
            {
                for (int i = 0; i < 46; i++)
                {
                    int x = BeamX + side * (96 + i * 9);
                    int at = Floor(0, x) + 5;
                    Land.Fill(x, at - 24, 1, 24, gold);
                    Land.Fill(x + 1, at - 24, 1, 24, deep);
                    Land.Poly(bright, x - 1, at - 24, x + 1, at - 30, x + 3, at - 24);
                    Land.Line(x, at - 19, x + side * 9, Floor(0, x + side * 9) - 14, gold);
                    Land.Line(x, at - 6, x + side * 9, Floor(0, x + side * 9) - 1, gold);
                    if (i % 9 == 8)
                    {
                        Pillar(x, at, 11, 44, pearl, shade, dark, gold, bright);
                    }
                }
            }
            // the open wings of the gate
            for (int side = -1; side <= 1; side += 2)
            {
                int hinge = BeamX + side * 56, end = BeamX + side * 34;
                for (int i = 0; i <= 5; i++)
                {
                    float t = i / 5f;
                    int x = (int)(hinge + (end - hinge) * t), top = floor - 88 - (int)(t * 12f), low = floor + (int)(t * 5f);
                    Land.Fill(x, top, 2, low - top, i == 0 || i == 5 ? gold : bright);
                    Land.Ellipse(x + 0.5f, top - 2, 1.6f, 1.6f, bright);
                }
                foreach (int height in new[] { 82, 46, 10 })
                {
                    Land.Line(hinge, floor - height, end, floor - height - (height > 40 ? 9 : -3), gold);
                    Land.Line(hinge, floor - height + 1, end, floor - height + 1 - (height > 40 ? 9 : -3), deep);
                }
                Land.Ellipse((hinge + end) / 2f, floor - 62, 6, 6, gold);
                Land.Ellipse((hinge + end) / 2f, floor - 62, 3.4f, 3.4f, bright);
            }
            for (int side = -1; side <= 1; side += 2)
            {
                Pillar(BeamX + side * 72, floor, 26, 106, pearl, shade, dark, gold, bright);
            }
            // the arch
            for (int pass = 0; pass < 3; pass++)
            {
                uint c = pass == 0 ? deep : pass == 1 ? gold : bright;
                float outer = 74f - pass * 2.2f, inner = 62f + pass * 2.2f;
                for (int x = -76; x <= 76; x++)
                {
                    for (int y = 0; y <= 50; y++)
                    {
                        float far = (float)Math.Sqrt(x * x + y * y * 2.6f);
                        if (far <= outer && far >= inner)
                        {
                            Land.Set(BeamX + x, floor - 110 - y, c);
                        }
                    }
                }
            }
            Land.Ellipse(BeamX, floor - 158, 9, 9, deep);
            Land.Ellipse(BeamX, floor - 158, 7.6f, 7.6f, gold);
            Land.Ellipse(BeamX - 1, floor - 159, 4.4f, 4.4f, bright);
        }

        private void Pillar(int cx, int foot, int width, int height, uint light, uint shade, uint dark, uint gold, uint bright)
        {
            int left = cx - width / 2;
            Land.Fill(left, foot - height, width, height, light);
            for (int x = 0; x < width; x++)
            {
                uint c = x < width / 5 ? shade : x > width * 3 / 4 ? dark : x % 4 == 0 && width > 8 ? shade : light;
                Land.Fill(left + x, foot - height, 1, height, c);
            }
            int cap = Math.Max(3, width / 5);
            Land.Fill(left - 2, foot - height - cap, width + 4, cap, gold);
            Land.Fill(left - 2, foot - height - cap, width + 4, 1, bright);
            Land.Fill(left - 2, foot - cap, width + 4, cap, gold);
            Land.Fill(left - 2, foot - cap, width + 4, 1, bright);
            Land.Ellipse(cx, foot - height - cap - width / 5f, width / 4f, width / 4f, light);
            Land.Ellipse(cx + 0.6f, foot - height - cap - width / 5f + 0.6f, width / 5f, width / 5f, shade);
            Land.Ellipse(cx - 0.4f, foot - height - cap - width / 5f - 0.6f, width / 6f, width / 6f, light);
        }

        // ---- the meadow of the children ----

        private void Rainbows()
        {
            int[] colors = { 0xFF6E6E, 0xFFB05A, 0xFFE86A, 0x86E07A, 0x6EC4FF, 0x8A8CF4, 0xC48AF0 };
            int[] middles = { BeamX - 232, BeamX + 290 };
            for (int bow = 0; bow < 2; bow++)
            {
                int cx = middles[bow], cy = Floor(1, cx) + 26, radius = bow == 0 ? 158 : 122;
                for (int y = cy - radius; y < cy; y++)
                {
                    for (int x = cx - radius; x <= cx + radius; x++)
                    {
                        float far = (float)Math.Sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy));
                        int band = (int)((radius - far) / (bow == 0 ? 3f : 2.4f));
                        if (far <= radius && band < colors.Length)
                        {
                            Land.Blend(x, y, Pic.Hex(colors[band]), bow == 0 ? 168 : 120);
                        }
                    }
                }
            }
        }

        private void Meadow(ref Dice dice)
        {
            int[] trees = { 52, 268, 470, 660, 818, 1060 };
            foreach (int x in trees)
            {
                Tree(1, x, dice.Range(34, 44), Pic.Rgb(255, 178, 208), Pic.Rgb(255, 218, 232), Pic.Rgb(226, 128, 172), ref dice);
            }
            Toadstool(338, ref dice);
            Toadstool(612, ref dice);
            Toadstool(908, ref dice);
            foreach (int x in Swings)
            {
                int floor = Floor(1, x) + 3;
                uint wood = Pic.Rgb(196, 122, 72), dark = Pic.Rgb(140, 80, 52);
                for (int side = -1; side <= 1; side += 2)
                {
                    Land.Line(x + side * 17, floor - 48, x + side * 24, floor, wood);
                    Land.Line(x + side * 17 + 1, floor - 48, x + side * 24 + 1, floor, dark);
                    Land.Line(x + side * 17, floor - 48, x + side * 10, floor - 2, wood);
                }
                Land.Fill(x - 20, floor - 50, 41, 3, wood);
                Land.Fill(x - 20, floor - 48, 41, 1, dark);
            }
            uint[] petals = { Pic.Rgb(255, 110, 130), Pic.Rgb(255, 226, 90), Pic.Rgb(255, 255, 255), Pic.Rgb(190, 130, 255), Pic.Rgb(255, 160, 70) };
            for (int i = 0; i < 210; i++)
            {
                int x = dice.Int(Width), y = Floor(1, x) + dice.Range(-2, 8);
                uint c = petals[dice.Int(petals.Length)];
                Land.Fill(x, y - 2, 1, 3, Pic.Rgb(58, 140, 88));
                Land.Fill(x - 1, y - 3, 3, 1, c);
                Land.Fill(x, y - 4, 1, 3, c);
                Land.Set(x, y - 3, Pic.Rgb(255, 240, 150));
            }
        }

        private void Tree(int layer, int x, int tall, uint leaf, uint light, uint dark, ref Dice dice)
        {
            int foot = Floor(layer, x) + 3;
            uint bark = Pic.Rgb(128, 84, 66), shade = Pic.Rgb(94, 58, 54);
            Land.Poly(bark, x - 4, foot, x + 4, foot, x + 2, foot - tall, x - 2, foot - tall);
            Land.Line(x + 3, foot, x + 2, foot - tall, shade);
            Land.Line(x, foot - tall / 2f, x - 9, foot - tall + 4, bark);
            Land.Line(x, foot - tall / 2f, x + 10, foot - tall + 2, bark);
            for (int pass = 0; pass < 3; pass++)
            {
                uint c = pass == 0 ? dark : pass == 1 ? leaf : light;
                Land.Ellipse(x - pass, foot - tall - 5 - pass * 2.4f, 11f - pass * 1.5f, 8f - pass * 1.5f, c);
                for (int i = 0; i < 9; i++)
                {
                    float angle = i * 0.7f, r = dice.Range(6f, 10f) * (pass == 2 ? 0.5f : 1f);
                    Land.Ellipse(x + (float)Math.Cos(angle) * 13f - pass, foot - tall - 5 + (float)Math.Sin(angle) * 8f - pass * 2.4f, r * 1.2f, r, c);
                }
            }
        }

        private void Toadstool(int x, ref Dice dice)
        {
            int foot = Floor(1, x) + 4;
            uint wall = Pic.Rgb(255, 242, 214), shade = Pic.Rgb(224, 200, 172), cap = Pic.Rgb(232, 74, 78), dark = Pic.Rgb(176, 46, 66);
            Land.Poly(wall, x - 12, foot, x + 12, foot, x + 9, foot - 24, x - 9, foot - 24);
            Land.Poly(shade, x + 6, foot, x + 12, foot, x + 9, foot - 24, x + 5, foot - 24);
            for (int y = 0; y < 20; y++)
            {
                int half = (int)(25.0 * Math.Sqrt(1.0 - y * y / 400.0));
                Land.Fill(x - half, foot - 22 - y, half * 2 + 1, 1, y < 4 ? dark : cap);
            }
            int[] dots = { -15, 6, -4, 12, 8, 5, 16, 9, 0, 17 };
            for (int i = 0; i < dots.Length; i += 2)
            {
                Land.Ellipse(x + dots[i], foot - 23 - dots[i + 1], 3f, 2.2f, wall);
            }
            Land.Fill(x - 4, foot - 13, 8, 13, Pic.Rgb(140, 84, 60));
            Land.Fill(x - 3, foot - 14, 6, 1, Pic.Rgb(140, 84, 60));
            Land.Set(x + 2, foot - 6, HeavenArt.Gold);
            Land.Fill(x + 6, foot - 17, 4, 4, Pic.Rgb(255, 226, 120));
        }

        // ---- the golden fields ----

        private void FarHills(ref Dice dice)
        {
            for (int row = 0; row < 3; row++)
            {
                uint c = Pic.Mix(Pic.Rgb(136, 196, 132), SkyColor(TopOf(2) + 120), 190 - row * 56);
                for (int i = 0; i < 8; i++)
                {
                    int x = dice.Int(Width), foot = Floor(2, x) + 8, high = 52 - row * 20;
                    float half = dice.Range(80, 150);
                    for (int y = 0; y < high; y++)
                    {
                        // only the upper part of a big, flat round
                        float t = (y + 26f) / (high + 26f), reach = half * (float)Math.Sqrt(1f - t * t);
                        Land.Fill((int)(x - reach), foot - y, (int)(reach * 2f), 1, c);
                    }
                }
            }
        }

        private void Village(ref Dice dice)
        {
            // wheat between the houses
            for (int x = 0; x < Width; x++)
            {
                bool field = _grain.At(x / 2 + 30, 200) > 132;
                if (!field || Math.Abs(x - BeamX) < 40)
                {
                    continue;
                }
                int floor = Floor(2, x), tall = 9 + _grain.At(x * 9, 77) / 60;
                Land.Fill(x, floor - tall, 1, tall + 3, x % 3 == 0 ? Pic.Rgb(214, 158, 54) : Pic.Rgb(242, 196, 84));
                if (x % 2 == 0)
                {
                    Land.Fill(x, floor - tall - 2, 1, 3, Pic.Rgb(255, 226, 130));
                }
            }
            int[] roofs = { 0xD8584C, 0x4C86C8, 0x3FA39A, 0xC8764C, 0x8A6AC8, 0xD8584C };
            int[] houses = { 84, 330, 438, 664, 772, 1026 };
            for (int i = 0; i < houses.Length; i++)
            {
                House(houses[i], Pic.Hex(roofs[i]), i % 2 == 0);
            }
            foreach (int x in Mills)
            {
                Mill(x);
            }
            int[] trees = { 30, 160, 384, 612, 720, 838, 962 };
            foreach (int x in trees)
            {
                int tall = dice.Range(30, 38);
                Tree(2, x, tall, Pic.Rgb(92, 172, 82), Pic.Rgb(146, 212, 104), Pic.Rgb(56, 122, 74), ref dice);
                for (int k = 0; k < 9; k++)
                {
                    int ax = x + dice.Range(-17, 16), ay = Floor(2, x) - tall + dice.Range(-14, 6);
                    Land.Fill(ax, ay, 2, 2, Pic.Rgb(232, 58, 58));
                    Land.Set(ax, ay, Pic.Rgb(255, 150, 130));
                }
            }
        }

        private void House(int x, uint roof, bool tall)
        {
            int foot = Floor(2, x) + 4, high = tall ? 30 : 24;
            uint wall = Pic.Rgb(255, 244, 222), shade = Pic.Rgb(222, 200, 176), beam = Pic.Rgb(150, 96, 70);
            Land.Fill(x + 10, foot - high - 24, 6, 16, shade);
            Land.Fill(x + 9, foot - high - 25, 8, 2, beam);
            Land.Fill(x - 21, foot - high, 42, high, wall);
            Land.Fill(x + 13, foot - high, 8, high, shade);
            Land.Fill(x - 21, foot - 2, 42, 2, beam);
            Land.Fill(x - 21, foot - high, 2, high, beam);
            Land.Fill(x + 19, foot - high, 2, high, beam);
            Land.Poly(roof, x - 27, foot - high + 1, x + 27, foot - high + 1, x + 14, foot - high - 19, x - 14, foot - high - 19);
            Land.Fill(x - 27, foot - high + 1, 54, 2, Pic.Shade(roof, 66));
            for (int row = 4; row < 18; row += 5)
            {
                int half = 27 - row * 13 / 20;
                Land.Fill(x - half + 1, foot - high - row, half * 2 - 2, 1, Pic.Shade(roof, 84));
            }
            Land.Fill(x - 14, foot - high - 19, 28, 1, Pic.Mix(roof, Pic.Rgb(255, 255, 255), 110));
            Land.Fill(x - 4, foot - 15, 9, 15, Pic.Rgb(156, 94, 62));
            Land.Fill(x - 4, foot - 15, 1, 15, Pic.Rgb(110, 62, 48));
            Land.Set(x + 3, foot - 7, HeavenArt.Gold);
            foreach (int wx in new[] { x - 15, x + 9 })
            {
                Land.Fill(wx - 1, foot - high + 7, 8, 8, beam);
                Land.Fill(wx, foot - high + 8, 6, 6, Pic.Rgb(255, 232, 140));
                Land.Fill(wx + 3, foot - high + 8, 1, 6, beam);
                Land.Fill(wx - 1, foot - high + 15, 8, 1, Pic.Rgb(232, 74, 98));
            }
        }

        /// <summary>The hub of a windmill. The sails turn, so they are drawn later.</summary>
        public int HubY(int x)
        {
            return Floor(2, x) - 62;
        }

        private void Mill(int x)
        {
            int foot = Floor(2, x) + 4;
            uint wall = Pic.Rgb(252, 238, 220), shade = Pic.Rgb(214, 190, 172), roof = Pic.Rgb(206, 90, 74);
            Land.Poly(wall, x - 17, foot, x + 17, foot, x + 11, foot - 62, x - 11, foot - 62);
            Land.Poly(shade, x + 7, foot, x + 17, foot, x + 11, foot - 62, x + 5, foot - 62);
            Land.Poly(roof, x - 14, foot - 61, x + 14, foot - 61, x + 7, foot - 78, x - 7, foot - 78);
            Land.Fill(x - 14, foot - 61, 28, 2, Pic.Shade(roof, 66));
            Land.Fill(x - 5, foot - 17, 10, 17, Pic.Rgb(156, 94, 62));
            Land.Fill(x - 3, foot - 40, 6, 7, Pic.Rgb(150, 96, 70));
            Land.Fill(x - 2, foot - 39, 4, 5, Pic.Rgb(255, 232, 140));
        }

        // ---- the temples of the chosen ----

        private void Temples(ref Dice dice)
        {
            // a golden city far away
            uint far = Pic.Mix(Pic.Rgb(255, 246, 214), SkyColor(TopOf(3) + 90), 120), farther = Pic.Mix(far, SkyColor(TopOf(3) + 60), 120);
            for (int i = 0; i < 40; i++)
            {
                int x = dice.Int(Width), half = dice.Range(7, 15), tall = dice.Range(34, 92), foot = Floor(3, x) + 6;
                uint c = i < 22 ? farther : far;
                Land.Fill(x - half, foot - tall, half * 2, tall, c);
                switch (dice.Int(3))
                {
                    case 0: Land.Ellipse(x - 0.5f, foot - tall, half, half, c); Land.Fill(x - 1, foot - tall - half - 7, 1, 8, c); break;
                    case 1: Land.Poly(c, x - half - 2, foot - tall, x + half + 1, foot - tall, x, foot - tall - half * 2); break;
                    default: Land.Fill(x - half - 2, foot - tall - 4, half * 2 + 4, 4, c); break;
                }
            }
            Temple(BeamX - 318, 172, 88);
            Temple(BeamX + 318, 172, 88);
            Temple(74, 92, 62);
            Temple(Width - 74, 92, 62);
        }

        private void Temple(int cx, int width, int height)
        {
            int foot = Floor(3, cx) + 4, left = cx - width / 2;
            uint light = Pic.Rgb(255, 252, 244), shade = Pic.Rgb(232, 214, 198), dark = Pic.Rgb(204, 178, 172);
            uint gold = Pic.Rgb(246, 194, 74), bright = Pic.Rgb(255, 240, 170), deep = Pic.Rgb(196, 134, 50);
            int body = height * 3 / 5, roof = height / 4;
            Land.Fill(left + 6, foot - body - 8, width - 12, body, Pic.Rgb(222, 178, 142));
            Land.Fill(cx - 10, foot - 38, 20, 32, Pic.Rgb(255, 236, 168));
            Land.Ellipse(cx - 0.5f, foot - 38, 10, 10, Pic.Rgb(255, 236, 168));
            for (int step = 0; step < 3; step++)
            {
                Land.Fill(left - 8 + step * 4, foot - 3 - step * 3, width + 16 - step * 8, 3, step == 1 ? shade : light);
                Land.Fill(left - 8 + step * 4, foot - 1 - step * 3, width + 16 - step * 8, 1, dark);
            }
            int columns = width / 21;
            for (int i = 0; i <= columns; i++)
            {
                int x = left + 5 + (width - 18) * i / columns;
                Land.Fill(x, foot - body - 8, 9, body, light);
                Land.Fill(x + 6, foot - body - 8, 3, body, dark);
                Land.Fill(x + 2, foot - body - 8, 1, body, shade);
                Land.Fill(x - 1, foot - body - 9, 11, 3, gold);
                Land.Fill(x - 1, foot - 11, 11, 2, gold);
            }
            int beam = foot - body - 16;
            Land.Fill(left - 4, beam, width + 8, 8, light);
            Land.Fill(left - 4, beam + 7, width + 8, 1, dark);
            Land.Fill(left - 4, beam + 3, width + 8, 1, gold);
            Land.Poly(deep, left - 9, beam, left + width + 9, beam, cx, beam - roof - 3);
            Land.Poly(gold, left - 7, beam - 1, left + width + 7, beam - 1, cx, beam - roof - 2);
            Land.Poly(light, left + 5, beam - 2, left + width - 5, beam - 2, cx, beam - roof + 2);
            Land.Ellipse(cx - 0.5f, beam - roof / 2.6f, roof / 4f, roof / 4f, gold);
            Land.Ellipse(cx - 1f, beam - roof / 2.6f - 0.5f, roof / 7f, roof / 7f, bright);
        }

        private void Marble(ref Dice dice)
        {
            uint light = Pic.Rgb(255, 253, 246), shade = Pic.Rgb(234, 220, 210), line = Pic.Rgb(206, 186, 182), gold = Pic.Rgb(246, 194, 74);
            int floor = Floor(3, 0);
            for (int x = 0; x < Width; x++)
            {
                for (int y = floor; y < floor + 12; y++)
                {
                    int row = (y - floor) / 6, at = x + row * 11;
                    bool joint = at % 22 == 0 || (y - floor) % 6 == 5;
                    Land.P[y * Width + x] = joint ? line : _grain.At(x * 2, y * 7) > 150 ? shade : light;
                }
                Land.Fill(x, floor + 12, 1, 2, gold);
                Land.Fill(x, floor + 14, 1, 1, Pic.Rgb(190, 126, 40));
            }
            foreach (int x in Fountains)
            {
                Land.Fill(x - 22, floor - 3, 44, 8, light);
                Land.Fill(x - 24, floor - 5, 48, 3, shade);
                Land.Fill(x - 24, floor - 5, 48, 1, gold);
                Land.Fill(x - 21, floor - 4, 42, 2, Pic.Rgb(110, 196, 236));
                Land.Fill(x - 3, floor - 24, 6, 20, light);
                Land.Fill(x + 1, floor - 24, 2, 20, shade);
                Land.Fill(x - 10, floor - 26, 20, 3, shade);
                Land.Fill(x - 10, floor - 26, 20, 1, gold);
            }
            int[] trees = { 182, 366, 742, 910 };
            foreach (int x in trees)
            {
                Tree(3, x, dice.Range(30, 38), Pic.Rgb(250, 200, 76), Pic.Rgb(255, 240, 160), Pic.Rgb(214, 146, 50), ref dice);
            }
        }

        // ---- the light ----

        private void Glory(ref Dice dice)
        {
            for (int ring = 0; ring < 5; ring++)
            {
                float r = 58f - ring * 8f;
                uint c = Pic.Mix(Pic.Rgb(255, 226, 130), Pic.Rgb(255, 255, 250), 40 + ring * 54);
                for (int y = (int)(LightY - r); y <= LightY + r; y++)
                {
                    for (int x = (int)(BeamX - r); x <= BeamX + r; x++)
                    {
                        if ((x - BeamX) * (x - BeamX) + (y - LightY) * (y - LightY) <= r * r)
                        {
                            Land.Blend(x, y, c, ring == 4 ? 256 : 96 + ring * 36);
                        }
                    }
                }
            }
            for (int i = 0; i < 12; i++)
            {
                int x = dice.Int(Width), y = Floor(Light, x) - dice.Range(4, 50);
                if (Math.Abs(x - BeamX) < 90)
                {
                    continue;
                }
                Cloud(x, y, dice.Range(30, 62), dice.Range(9, 15), Pic.Rgb(255, 254, 244), Pic.Rgb(255, 226, 168), ref dice);
            }
        }
    }
}
