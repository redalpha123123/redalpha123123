using System;

namespace HellBelow
{
    /// <summary>The small animations for the world map, painted once: a soul dragged under the ground, one rising in a beam of light, and the Hell gate.</summary>
    internal static class MapPics
    {
        public const int DragFrames = 22;
        public const int RiseFrames = 26;
        public const int GateFrames = 8;
        public const int GateOpening = 10;

        private static readonly uint Night = Pic.Rgb(16, 4, 8);
        private static readonly uint Ember = Pic.Rgb(255, 120, 30);
        private static readonly uint Flame = Pic.Rgb(255, 196, 80);
        private static readonly uint Glowing = Pic.Rgb(190, 44, 18);

        /// <summary>One picture of the ground opening, burning hands coming up and pulling the soul down.</summary>
        public static Pic Drag(int frame)
        {
            const int w = 30, h = 34, hole = 27;
            var pic = new Pic(w, h);
            float t = frame / (float)(DragFrames - 1);
            float open = t < 0.2f ? t / 0.2f : t > 0.82f ? Math.Max(0f, (1f - t) / 0.18f) : 1f;
            float rx = 12f * open, ry = 4.4f * open;
            if (rx > 0.8f)
            {
                pic.Ellipse(w / 2f, hole, rx + 1.6f, ry + 1.4f, Glowing);
                pic.Ellipse(w / 2f, hole, rx + 0.6f, ry + 0.5f, Ember);
                pic.Ellipse(w / 2f, hole + 0.4f, rx - 0.8f, ry - 0.6f, Night);
            }
            // flames at the far edge
            if (open > 0.3f)
            {
                for (int i = 0; i < 7; i++)
                {
                    float x = w / 2f + (i - 3) * rx * 0.3f;
                    float tall = open * (3f + 3f * (float)Math.Abs(Math.Sin(frame * 1.3f + i * 2.1f)));
                    pic.Line(x, hole - ry * 0.7f, x, hole - ry * 0.7f - tall, Ember);
                    pic.Line(x, hole - ry * 0.7f, x, hole - ry * 0.7f - tall * 0.5f, Flame);
                }
            }
            // the soul: hangs in the air for a moment, then sinks
            float sink = t < 0.34f ? 0f : (t - 0.34f) / 0.46f;
            if (t < 0.82f && open > 0.2f)
            {
                Stencil body = HellArt.Of(sink > 0f && (frame & 1) == 0 ? Pose.ArmsUpA : Pose.ArmsUpB);
                uint[] pale = HellArt.SoulColors(Pic.Rgb(255, 226, 190), Pic.Rgb(236, 176, 120), Pic.Rgb(250, 190, 140), Pic.Rgb(255, 150, 70), 60);
                float down = sink * sink * 15f;
                int x = (int)Math.Round(w / 2f - body.W / 2f + (sink > 0f ? Math.Sin(frame * 2.4f) * 1.2f : 0.0));
                int y = (int)Math.Round(hole + 1f - body.H - 2f * open + down);
                Cut(pic, body, pale, x, y, hole + 1);
            }
            // hands
            float reach = t < 0.18f ? 0f : t < 0.4f ? (t - 0.18f) / 0.22f : t < 0.82f ? 1f - Math.Max(0f, sink) * 0.95f : 0f;
            if (reach > 0.05f)
            {
                Arm(pic, w / 2f - 7f, hole + 1f, reach, 1, frame);
                Arm(pic, w / 2f + 7f, hole + 1f, reach, -1, frame + 3);
            }
            // the near edge covers what is in the hole
            if (rx > 2f)
            {
                for (int x = (int)(w / 2f - rx); x <= (int)(w / 2f + rx); x++)
                {
                    float v = (x - w / 2f) / (rx + 0.6f);
                    int y = (int)Math.Round(hole + ry * Math.Sqrt(Math.Max(0f, 1f - v * v)));
                    pic.Set(x, y, Ember);
                    pic.Set(x, y + 1, Glowing);
                }
            }
            // sparks when it shuts
            if (t > 0.7f)
            {
                for (int i = 0; i < 6; i++)
                {
                    float up = (t - 0.7f) / 0.3f;
                    pic.Set((int)(w / 2f + (i - 2.5f) * (2.4f + up * 2f)), (int)(hole - up * (8f + i * 37 % 11)), i % 2 == 0 ? Flame : Ember);
                }
            }
            return pic;
        }

        /// <summary>One picture of light falling on a good soul, which gets wings and floats away in it.</summary>
        public static Pic Rise(int frame)
        {
            const int w = 34, h = 74, ground = 69;
            const float cx = w / 2f;
            var pic = new Pic(w, h);
            float t = frame / (float)(RiseFrames - 1);
            float light = t < 0.16f ? t / 0.16f : t > 0.8f ? Math.Max(0f, (1f - t) / 0.2f) : 1f;
            // the beam is see-through, and brighter in the middle
            for (int y = 0; y <= ground; y++)
            {
                float half = (4f + 6f * y / ground) * light;
                float fade = Math.Min(1f, y / 16f);
                for (int x = (int)(cx - half); x <= (int)(cx + half); x++)
                {
                    float side = half < 0.5f ? 1f : Math.Abs(x + 0.5f - cx) / half;
                    int strong = (int)(150f * fade * light * (1f - side * 0.75f));
                    if (strong > 0)
                    {
                        pic.Set(x, y, Clear(Pic.Rgb(255, 238, 168), strong));
                    }
                }
            }
            // a pool of light on the ground
            for (int y = -3; y <= 3; y++)
            {
                for (int x = -13; x <= 13; x++)
                {
                    float far = x * x / 169f + y * y / 9f;
                    if (far < light)
                    {
                        pic.Set((int)cx + x, ground + y, Clear(Pic.Rgb(255, 244, 190), (int)(190f * light * (1f - far * 0.8f))));
                    }
                }
            }
            float up = t < 0.2f ? 0f : (t - 0.2f) / 0.72f;
            if (t < 0.94f && t > 0.06f)
            {
                Stencil body = HellArt.Of(up > 0f ? Pose.ArmsUpB : Pose.Stand);
                uint[] pale = HeavenArt.RobeColors(Pic.Rgb(250, 220, 190), Pic.Rgb(226, 178, 96), Pic.Rgb(255, 252, 240), Grace.Chosen);
                int x = (int)Math.Round(cx - body.W / 2f + Math.Sin(up * 7f) * 1.4);
                int y = (int)Math.Round(ground + 1f - body.H - up * up * 0.55f * ground - up * 10f);
                if (up > 0.04f)
                {
                    Wing(pic, x + 1, y + 6, -1, frame);
                    Wing(pic, x + body.W - 2, y + 6, 1, frame);
                }
                Cut(pic, body, pale, x, y, h);
                if (y > 3)
                {
                    pic.Fill(x + body.W / 2 - 2, y - 2, 5, 1, Pic.Rgb(255, 216, 90));
                }
            }
            for (int i = 0; i < 9; i++)
            {
                float climb = (i * 0.37f + t * 1.6f) % 1f;
                int x = (int)(cx + Math.Sin(i * 2.6f + t * 5f) * (4f + i % 4 * 1.6f)), y = (int)(ground - climb * ground * 0.92f);
                if (light > 0.3f)
                {
                    pic.Set(x, y, i % 2 == 0 ? Pic.Rgb(255, 255, 240) : Pic.Rgb(255, 214, 96));
                }
            }
            return pic;
        }

        private static uint Clear(uint color, int strong)
        {
            return color & 0x00FFFFFFu | (uint)Math.Min(255, strong) << 24;
        }

        private static void Wing(Pic pic, int x, int y, int side, int frame)
        {
            bool raised = frame / 3 % 2 == 0;
            uint white = Pic.Rgb(255, 255, 250), shade = Pic.Rgb(224, 226, 240);
            for (int i = 0; i < 5; i++)
            {
                int top = raised ? y - i : y - 1 + i / 2;
                int tall = i == 0 ? 2 : 5 - i / 2;
                pic.Fill(x + side * i, top, 1, tall, white);
                pic.Fill(x + side * i, top + tall, 1, 1, shade);
            }
        }

        private static void Cut(Pic pic, Stencil body, uint[] colors, int x, int y, int floor)
        {
            for (int row = 0; row < body.H && y + row <= floor; row++)
            {
                for (int column = 0; column < body.W; column++)
                {
                    uint c = colors[body.Cells[row * body.W + column]];
                    if (c != 0u)
                    {
                        pic.Set(x + column, y + row, c);
                    }
                }
            }
        }

        private static void Arm(Pic pic, float x, float floor, float reach, int side, int frame)
        {
            float shake = (float)Math.Sin(frame * 1.7f) * 0.8f;
            float elbowX = x - side * 2f + shake, elbowY = floor - 6f * reach;
            float handX = x + side * 3.5f * reach + shake, handY = floor - 11f * reach;
            uint skin = Pic.Rgb(150, 26, 24), light = Pic.Rgb(214, 62, 38);
            pic.Line(x, floor, elbowX, elbowY, skin);
            pic.Line(x + 1, floor, elbowX + 1, elbowY, light);
            pic.Line(elbowX, elbowY, handX, handY, skin);
            pic.Line(elbowX + 1, elbowY, handX + 1, handY, light);
            // claws
            pic.Line(handX, handY, handX + side * 2f, handY - 2f, light);
            pic.Line(handX, handY, handX + side * 3f, handY, light);
            pic.Set((int)Math.Round(handX + side * 3f), (int)Math.Round(handY - 3f), Pic.Rgb(240, 220, 180));
            pic.Set((int)Math.Round(handX + side * 4f), (int)Math.Round(handY), Pic.Rgb(240, 220, 180));
        }

        /// <summary>The gate of Hell on the map. Below 1 it is still coming out of the ground.</summary>
        public static Pic Gate(int frame, float risen)
        {
            const int w = 66, h = 74, ground = 66;
            var pic = new Pic(w, h);
            const float cx = w / 2f;
            // burning cracks around the foot
            pic.Ellipse(cx, ground, 31f, 6.5f, Pic.Rgb(38, 14, 12));
            for (int i = 0; i < 9; i++)
            {
                float a = i * 0.698f + 0.3f;
                float x0 = cx + (float)Math.Cos(a) * 14f, y0 = ground + (float)Math.Sin(a) * 2.6f;
                float x1 = cx + (float)Math.Cos(a + 0.12f) * 29f, y1 = ground + (float)Math.Sin(a + 0.12f) * 5.6f;
                pic.Line(x0, y0, x1, y1, (i + frame) % 3 == 0 ? Flame : Ember);
            }
            int sunk = (int)Math.Round((1f - risen) * 60f);
            var gate = new Pic(w, h);
            Arch(gate, frame);
            for (int y = 0; y < ground + 3 - sunk; y++)
            {
                for (int x = 0; x < w; x++)
                {
                    uint c = gate.P[y * w + x];
                    if (c >> 24 != 0)
                    {
                        pic.Set(x, y + sunk, c);
                    }
                }
            }
            return pic;
        }

        private static void Arch(Pic pic, int frame)
        {
            const int w = 66, ground = 66;
            const float cx = w / 2f;
            uint dark = Pic.Rgb(34, 26, 34), stone = Pic.Rgb(74, 60, 70), light = Pic.Rgb(112, 92, 98), bone = Pic.Rgb(232, 218, 188);
            // horns
            for (int side = -1; side <= 1; side += 2)
            {
                pic.Poly(Pic.Rgb(150, 132, 110), cx + side * 14f, 22f, cx + side * 24f, 26f, cx + side * 31f, 14f, cx + side * 30f, 2f, cx + side * 25f, 12f, cx + side * 17f, 16f);
                pic.Poly(bone, cx + side * 15f, 20f, cx + side * 22f, 23f, cx + side * 28f, 13f, cx + side * 30f, 3f, cx + side * 24f, 12f, cx + side * 17f, 16f);
            }
            // stone frame with a round top
            pic.Ellipse(cx, 36f, 24f, 22f, dark);
            pic.Fill((int)cx - 24, 36, 49, ground - 35, dark);
            pic.Ellipse(cx, 36f, 22.5f, 20.5f, stone);
            pic.Fill((int)cx - 22, 36, 45, ground - 35, stone);
            pic.Fill((int)cx - 22, 36, 2, ground - 35, light);
            for (int y = 40; y < ground; y += 7)
            {
                pic.Fill((int)cx - 22, y, 8, 1, dark);
                pic.Fill((int)cx + 15, y + 3, 8, 1, dark);
            }
            for (int i = 0; i < 7; i++)
            {
                double a = Math.PI + i * Math.PI / 6.0;
                pic.Line(cx + (float)Math.Cos(a) * 15f, 36f + (float)Math.Sin(a) * 14f, cx + (float)Math.Cos(a) * 22f, 36f + (float)Math.Sin(a) * 20f, dark);
            }
            // the opening: fire that winds upward and repeats after eight pictures
            double phase = frame * Math.PI * 2.0 / GateFrames;
            for (int y = 22; y <= ground; y++)
            {
                for (int x = 0; x < w; x++)
                {
                    double dx = (x - cx) / 14.5, dy = y < 36 ? (y - 36) / 13.5 : 0.0;
                    double edge = dx * dx + dy * dy;
                    if (edge > 1.0)
                    {
                        continue;
                    }
                    double wave = Math.Sin(x * 0.55 + Math.Sin(y * 0.21 + phase) * 2.0) + Math.Sin(y * 0.42 + phase + x * 0.12) + Math.Sin((x + y) * 0.23 - phase);
                    double heat = 0.42 + wave * 0.17 + (y - 22) / 90.0 - edge * 0.25;
                    uint c = heat > 0.86 ? Pic.Rgb(255, 238, 160) : heat > 0.66 ? Flame : heat > 0.44 ? Ember : heat > 0.24 ? Glowing : Pic.Rgb(92, 12, 14);
                    pic.Set(x, y, edge > 0.86 ? Pic.Rgb(60, 8, 10) : c);
                }
            }
            // skull on the top stone
            pic.Ellipse(cx, 17f, 6.5f, 5.5f, bone);
            pic.Fill((int)cx - 3, 21, 7, 4, bone);
            uint eye = frame % 4 < 2 ? Ember : Flame;
            pic.Fill((int)cx - 4, 16, 3, 3, Night);
            pic.Fill((int)cx + 2, 16, 3, 3, Night);
            pic.Set((int)cx - 3, 17, eye);
            pic.Set((int)cx + 3, 17, eye);
            pic.Set((int)cx, 20, Night);
            pic.Set((int)cx - 2, 24, Night);
            pic.Set((int)cx, 24, Night);
            pic.Set((int)cx + 2, 24, Night);
        }
    }
}
