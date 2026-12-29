using System;

namespace HellBelow
{
    /// <summary>
    /// A picture in memory with simple drawing. Colours are stored as 0xAABBGGRR, so the bytes lie in the order
    /// red, green, blue, alpha. Row 0 is the top. Used for the whole Hell screen, so it can be tested without the game.
    /// </summary>
    internal sealed class Pic
    {
        public readonly int W;
        public readonly int H;
        public readonly uint[] P;

        public Pic(int w, int h)
        {
            W = Math.Max(1, w);
            H = Math.Max(1, h);
            P = new uint[W * H];
        }

        public static uint Rgb(int r, int g, int b)
        {
            return 0xFF000000u | (uint)Byte(b) << 16 | (uint)Byte(g) << 8 | (uint)Byte(r);
        }

        /// <summary>From the usual 0xRRGGBB.</summary>
        public static uint Hex(int rgb)
        {
            return Rgb(rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255);
        }

        private static int Byte(int v)
        {
            return v < 0 ? 0 : v > 255 ? 255 : v;
        }

        public static int R(uint c)
        {
            return (int)(c & 255);
        }

        public static int G(uint c)
        {
            return (int)(c >> 8 & 255);
        }

        public static int B(uint c)
        {
            return (int)(c >> 16 & 255);
        }

        /// <summary>Mixes two colours. 0 gives the first one, 256 the second one.</summary>
        public static uint Mix(uint a, uint b, int t)
        {
            if (t <= 0)
            {
                return a;
            }
            if (t >= 256)
            {
                return b;
            }
            int s = 256 - t;
            uint rb = ((a & 0xFF00FFu) * (uint)s + (b & 0xFF00FFu) * (uint)t) >> 8 & 0xFF00FFu;
            uint g = ((a & 0x00FF00u) * (uint)s + (b & 0x00FF00u) * (uint)t) >> 8 & 0x00FF00u;
            return 0xFF000000u | rb | g;
        }

        /// <summary>Adds light and stops at full brightness.</summary>
        public static uint AddLight(uint a, int r, int g, int b)
        {
            return Rgb(R(a) + r, G(a) + g, B(a) + b);
        }

        public static uint Shade(uint a, int percent)
        {
            return Rgb(R(a) * percent / 100, G(a) * percent / 100, B(a) * percent / 100);
        }

        public void Set(int x, int y, uint c)
        {
            if ((uint)x < (uint)W && (uint)y < (uint)H)
            {
                P[y * W + x] = c;
            }
        }

        public uint Get(int x, int y)
        {
            return (uint)x < (uint)W && (uint)y < (uint)H ? P[y * W + x] : 0u;
        }

        public void Blend(int x, int y, uint c, int t)
        {
            if ((uint)x < (uint)W && (uint)y < (uint)H)
            {
                int i = y * W + x;
                P[i] = Mix(P[i], c, t);
            }
        }

        public void Light(int x, int y, int r, int g, int b)
        {
            if ((uint)x < (uint)W && (uint)y < (uint)H)
            {
                int i = y * W + x;
                P[i] = AddLight(P[i], r, g, b);
            }
        }

        public void Fill(int x, int y, int w, int h, uint c)
        {
            int x0 = Math.Max(0, x), x1 = Math.Min(W, x + w), y0 = Math.Max(0, y), y1 = Math.Min(H, y + h);
            for (int yy = y0; yy < y1; yy++)
            {
                int row = yy * W;
                for (int xx = x0; xx < x1; xx++)
                {
                    P[row + xx] = c;
                }
            }
        }

        public void FillBlend(int x, int y, int w, int h, uint c, int t)
        {
            int x0 = Math.Max(0, x), x1 = Math.Min(W, x + w), y0 = Math.Max(0, y), y1 = Math.Min(H, y + h);
            for (int yy = y0; yy < y1; yy++)
            {
                int row = yy * W;
                for (int xx = x0; xx < x1; xx++)
                {
                    P[row + xx] = Mix(P[row + xx], c, t);
                }
            }
        }

        public void Frame(int x, int y, int w, int h, uint c)
        {
            Fill(x, y, w, 1, c);
            Fill(x, y + h - 1, w, 1, c);
            Fill(x, y, 1, h, c);
            Fill(x + w - 1, y, 1, h, c);
        }

        public void Line(float x0, float y0, float x1, float y1, uint c)
        {
            float dx = x1 - x0, dy = y1 - y0;
            int steps = Math.Max(1, (int)Math.Ceiling(Math.Max(Math.Abs(dx), Math.Abs(dy))));
            for (int i = 0; i <= steps; i++)
            {
                Set((int)Math.Round(x0 + dx * i / steps), (int)Math.Round(y0 + dy * i / steps), c);
            }
        }

        public void Ellipse(float cx, float cy, float rx, float ry, uint c)
        {
            for (int y = (int)Math.Floor(cy - ry); y <= (int)Math.Ceiling(cy + ry); y++)
            {
                float v = (y - cy) / ry;
                float left = 1f - v * v;
                if (left < 0f)
                {
                    continue;
                }
                float half = rx * (float)Math.Sqrt(left);
                for (int x = (int)Math.Ceiling(cx - half); x <= (int)Math.Floor(cx + half); x++)
                {
                    Set(x, y, c);
                }
            }
        }

        /// <summary>Fills a shape given by its corners: x, y, x, y, ...</summary>
        public void Poly(uint c, params float[] points)
        {
            int n = points.Length / 2;
            float top = float.MaxValue, bottom = float.MinValue;
            for (int i = 0; i < n; i++)
            {
                top = Math.Min(top, points[i * 2 + 1]);
                bottom = Math.Max(bottom, points[i * 2 + 1]);
            }
            var cuts = new float[n];
            for (int y = Math.Max(0, (int)Math.Floor(top)); y <= Math.Min(H - 1, (int)Math.Ceiling(bottom)); y++)
            {
                int found = 0;
                float line = y + 0.5f;
                for (int i = 0; i < n; i++)
                {
                    int j = (i + 1) % n;
                    float ya = points[i * 2 + 1], yb = points[j * 2 + 1];
                    if (ya <= line == yb <= line)
                    {
                        continue;
                    }
                    cuts[found++] = points[i * 2] + (line - ya) / (yb - ya) * (points[j * 2] - points[i * 2]);
                }
                Array.Sort(cuts, 0, found);
                for (int k = 0; k + 1 < found; k += 2)
                {
                    for (int x = (int)Math.Ceiling(cuts[k] - 0.5f); x < cuts[k + 1] - 0.5f + 0.001f; x++)
                    {
                        Set(x, y, c);
                    }
                }
            }
        }

        /// <summary>Copies a window of a bigger picture over this one completely.</summary>
        public void CopyWindow(Pic from, int fromX, int fromY, uint outside)
        {
            for (int y = 0; y < H; y++)
            {
                int sy = fromY + y;
                int row = y * W;
                if (sy < 0 || sy >= from.H)
                {
                    for (int x = 0; x < W; x++)
                    {
                        P[row + x] = outside;
                    }
                    continue;
                }
                int x0 = Math.Max(0, -fromX), x1 = Math.Min(W, from.W - fromX);
                for (int x = 0; x < x0 && x < W; x++)
                {
                    P[row + x] = outside;
                }
                for (int x = Math.Max(0, x1); x < W; x++)
                {
                    P[row + x] = outside;
                }
                if (x1 > x0)
                {
                    Array.Copy(from.P, sy * from.W + fromX + x0, P, row + x0, x1 - x0);
                }
            }
        }

        /// <summary>Draws a sprite. Pixels without alpha are left out. Tint is mixed in with strength 0 to 256.</summary>
        public void Draw(Pic s, int x, int y, bool flip, uint tint, int tintStrength, int solid)
        {
            int x0 = Math.Max(0, -x), x1 = Math.Min(s.W, W - x), y0 = Math.Max(0, -y), y1 = Math.Min(s.H, H - y);
            for (int sy = y0; sy < y1; sy++)
            {
                int row = (y + sy) * W + x;
                int from = sy * s.W;
                for (int sx = x0; sx < x1; sx++)
                {
                    uint c = s.P[from + (flip ? s.W - 1 - sx : sx)];
                    if (c >> 24 == 0)
                    {
                        continue;
                    }
                    if (tintStrength > 0)
                    {
                        c = Mix(c, tint, tintStrength);
                    }
                    P[row + sx] = solid >= 256 ? c : Mix(P[row + sx], c, solid);
                }
            }
        }

        public void Draw(Pic s, int x, int y)
        {
            Draw(s, x, y, false, 0u, 0, 256);
        }

        /// <summary>Adds a round glow.</summary>
        public void Glow(Glow glow, int cx, int cy, int percent)
        {
            int r = glow.Radius;
            int x0 = Math.Max(0, cx - r), x1 = Math.Min(W - 1, cx + r), y0 = Math.Max(0, cy - r), y1 = Math.Min(H - 1, cy + r);
            for (int y = y0; y <= y1; y++)
            {
                int row = y * W;
                int from = (y - cy + r) * (r * 2 + 1) - cx + r;
                for (int x = x0; x <= x1; x++)
                {
                    int power = glow.Power[from + x] * percent / 100;
                    if (power > 0)
                    {
                        P[row + x] = AddLight(P[row + x], glow.R * power >> 8, glow.G * power >> 8, glow.B * power >> 8);
                    }
                }
            }
        }
    }

    /// <summary>A ready made round light.</summary>
    internal sealed class Glow
    {
        public readonly int Radius;
        public readonly int R;
        public readonly int G;
        public readonly int B;
        public readonly byte[] Power;

        public Glow(int radius, int r, int g, int b)
        {
            Radius = radius;
            R = r;
            G = g;
            B = b;
            int size = radius * 2 + 1;
            Power = new byte[size * size];
            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                    double d = Math.Sqrt((x - radius) * (x - radius) + (y - radius) * (y - radius)) / (radius + 0.5);
                    double power = d >= 1.0 ? 0.0 : (1.0 - d) * (1.0 - d);
                    Power[y * size + x] = (byte)(power * 255.0);
                }
            }
        }
    }

    /// <summary>Soft noise from 0 to 255 that repeats every 256 pixels.</summary>
    internal sealed class Grain
    {
        private readonly byte[] _noise = new byte[256 * 256];

        public Grain(int seed)
        {
            var dice = new Dice(seed);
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
        }

        private static float Smooth(float t)
        {
            return t * t * (3f - 2f * t);
        }

        public int At(int x, int y)
        {
            return _noise[(y & 255) << 8 | (x & 255)];
        }
    }

    /// <summary>Small, fast random numbers that give the same picture for the same seed.</summary>
    internal struct Dice
    {
        private uint _state;

        public Dice(int seed)
        {
            _state = (uint)seed * 2654435761u + 1013904223u;
            if (_state == 0u)
            {
                _state = 1u;
            }
        }

        public uint Next()
        {
            _state ^= _state << 13;
            _state ^= _state >> 17;
            _state ^= _state << 5;
            return _state;
        }

        /// <summary>From 0 up to, but not including, the limit.</summary>
        public int Int(int limit)
        {
            return limit <= 1 ? 0 : (int)(Next() % (uint)limit);
        }

        public int Range(int min, int max)
        {
            return min + Int(max - min + 1);
        }

        public float Float()
        {
            return (Next() & 0xFFFFFF) / 16777216f;
        }

        public float Range(float min, float max)
        {
            return min + (max - min) * Float();
        }

        public bool Chance(float chance)
        {
            return Float() < chance;
        }
    }
}
