using System;
using System.Collections.Generic;

namespace HellBelow
{
    /// <summary>
    /// The Hell screen: the seven caves and the Pit with everybody in them. The lists, the soul card and the mouse are in SoulScene.
    /// </summary>
    internal sealed class HellScene : SoulScene
    {
        private static readonly uint Fire = Pic.Rgb(255, 172, 66);
        private static readonly uint Ink = Pic.Rgb(22, 6, 8);
        private static readonly int[] Circles = { 1, 2, 3, 4, 5, 6, 7, 8 };

        public Action<Soul> OnFreeDemon;

        private HellCaves _caves;
        private HellFigures _figures;
        private int[] _shadeX = new int[0];
        private int[] _shadeY = new int[0];
        private Pic[] _devil;
        private Pic[] _cerberus;
        private Pic _gold;
        private Pic _stone;
        private Glow _lamp;
        private Glow _big;
        private Glow _small;
        private float _roar;

        public HellScene() : base(new Look
        {
            White = Pic.Rgb(250, 236, 214),
            Soft = Pic.Rgb(206, 178, 156),
            Accent = Fire,
            Ink = Ink,
            Board = Pic.Rgb(38, 14, 18),
            Edge = Pic.Rgb(150, 66, 40),
            Active = Pic.Rgb(120, 40, 28),
            Over = Pic.Rgb(92, 34, 28),
            Hot = Pic.Rgb(104, 40, 28),
            Row = Pic.Rgb(120, 46, 30)
        })
        {
        }

        // ---- the land ----

        protected override string Keys => "hell_screen";
        protected override int LandW => HellCaves.Width;
        protected override int LandH => HellCaves.Height;
        public override bool Ready => _caves != null && _caves.Done;
        protected override List<Figure> Crowd => _figures?.All;
        protected override float StartY => 0f;
        protected override int[] Places => Circles;

        protected override int LayerAt(float y)
        {
            return HellCaves.LayerAt(y);
        }

        protected override float MiddleOf(int layer)
        {
            return HellCaves.TopOf(layer) + HellCaves.HeightOf(layer) / 2f;
        }

        protected override uint Tint(int layer)
        {
            return HellCaves.Moods[layer].Rim;
        }

        protected override string PlaceName(int layer)
        {
            return Text("hell_circle_" + layer);
        }

        public override void Prepare()
        {
            if (_caves == null)
            {
                _caves = new HellCaves();
            }
            else if (!_caves.Done)
            {
                _caves.PaintNext();
            }
        }

        public override void Drop()
        {
            base.Drop();
            _caves = null;
            _figures = null;
        }

        protected override void Resized()
        {
            _shadeX = Shade(Screen.W, 90);
            _shadeY = Shade(Screen.H, 40);
        }

        private static int[] Shade(int length, int border)
        {
            var shade = new int[length];
            for (int i = 0; i < length; i++)
            {
                float edge = Math.Min(1f, Math.Min(i, length - 1 - i) / (float)border);
                shade[i] = (int)(256f * (0.62f + 0.38f * edge * (2f - edge)));
            }
            return shade;
        }

        protected override void MakeActors()
        {
            _figures = new HellFigures(_caves);
            _devil = new[] { HellArt.Devil(0), HellArt.Devil(1), HellArt.Devil(2), HellArt.Devil(3) };
            _cerberus = new[] { HellArt.Cerberus(0), HellArt.Cerberus(1) };
            _gold = HellArt.Boulder(13, true);
            _stone = HellArt.Boulder(12, false);
            _lamp = new Glow(34, 200, 96, 30);
            _big = new Glow(120, 150, 56, 14);
            _small = new Glow(9, 220, 120, 40);
        }

        protected override void Sync()
        {
            _figures.Sync(Book, Now, Selected);
        }

        protected override void Animate(float dt)
        {
            _figures.Update(dt, CamY, CamY + Screen.H, CamX, CamX + Screen.W);
            _roar -= dt;
            if (_roar < -9f)
            {
                _roar = 1.6f;
            }
        }

        // ---- picture ----

        protected override void Loading(string text)
        {
            Screen.Fill(0, 0, Screen.W, Screen.H, Pic.Rgb(10, 3, 5));
            PixelFont.Center(Screen, text, Screen.W / 2, Screen.H / 2 - 8, Fire, Ink, 2);
        }

        protected override void Paint(int camX, int camY)
        {
            Screen.CopyWindow(_caves.Land, camX, camY, Pic.Rgb(8, 3, 4));
            int first = HellCaves.LayerAt(camY), last = HellCaves.LayerAt(camY + Screen.H - 1);
            FireFall(camX, camY);
            for (int layer = first; layer <= last; layer++)
            {
                BehindSouls(layer, camX, camY);
            }
            FindHover(camX, camY);
            DrawFigures(camX, camY, first, last);
            for (int layer = first; layer <= last; layer++)
            {
                InFrontOfSouls(layer, camX, camY);
            }
            DrawSparks(camX, camY);
            Vignette();
            for (int layer = Math.Max(1, first); layer <= last; layer++)
            {
                Sign(layer, camX, camY);
            }
        }

        private void Vignette()
        {
            uint[] p = Screen.P;
            for (int y = 0; y < Screen.H; y++)
            {
                int row = y * Screen.W, sy = _shadeY[y];
                for (int x = 0; x < Screen.W; x++)
                {
                    int s = _shadeX[x] * sy >> 8;
                    if (s >= 254)
                    {
                        continue;
                    }
                    uint c = p[row + x];
                    uint rb = (c & 0xFF00FFu) * (uint)s >> 8 & 0xFF00FFu;
                    uint g = (c & 0x00FF00u) * (uint)s >> 8 & 0x00FF00u;
                    p[row + x] = 0xFF000000u | rb | g;
                }
            }
        }

        private static uint Lava(int heat)
        {
            if (heat < 70)
            {
                return Pic.Rgb(70 + heat, 12 + heat / 6, 10);
            }
            if (heat < 140)
            {
                return Pic.Rgb(140 + (heat - 70) * 3 / 2, 24 + (heat - 70), 12);
            }
            return Pic.Rgb(245 + (heat - 140) / 10, 94 + (heat - 140), 20 + (heat - 140) / 2);
        }

        /// <summary>The stream of fire that falls through the shaft into the lake.</summary>
        private void FireFall(int camX, int camY)
        {
            int left = HellCaves.ShaftX - 8, right = HellCaves.ShaftX + 8, end = HellCaves.LakeY - 122;
            int drop = (int)(Clock * 74f);
            for (int y = Math.Max(0, 41 - camY); y < Screen.H && y + camY < end; y++)
            {
                int wy = y + camY;
                int sway = (_caves.Noise(9, wy * 2 - drop) - 128) / 34;
                for (int wx = left; wx <= right; wx++)
                {
                    int off = Math.Abs(wx - HellCaves.ShaftX);
                    int heat = _caves.Noise(wx * 9, wy * 3 - drop * 3) + 60 - off * 17;
                    if (heat > 86)
                    {
                        Screen.Blend(wx + sway - camX, y, Lava(Math.Min(250, heat - 12)), Math.Min(256, (heat - 86) * 5));
                    }
                }
            }
        }

        private void BehindSouls(int layer, int camX, int camY)
        {
            int flicker = 82 + (int)(12.0 * Math.Sin(Clock * 7.0 + layer)) + (int)(8.0 * Math.Sin(Clock * 17.3 + layer * 2));
            int shaft = HellCaves.ShaftX - camX, middle = HellCaves.TopOf(layer) + HellCaves.HeightOf(layer) / 2 - camY;
            if (layer != HellBook.Pit)
            {
                Screen.Glow(_big, shaft, middle, flicker * 2 / 3);
            }
            switch (layer)
            {
                case 0:
                    Torch(HellCaves.ShaftX - 62, 34, camX, camY, flicker);
                    Torch(HellCaves.ShaftX + 62, 34, camX, camY, flicker);
                    for (int i = 1; i < 12; i += 2)
                    {
                        int x = 40 + i * 92;
                        if (Math.Abs(x - HellCaves.ShaftX) >= HellCaves.ShaftHalf + 90)
                        {
                            Torch(x, _caves.Floor(0, x) - 58, camX, camY, flicker);
                        }
                    }
                    break;
                case 1:
                    foreach (float storm in HellFigures.StormX)
                    {
                        Tornado(storm, camX, camY);
                    }
                    break;
                case 3:
                    GoldFall(150, camX, camY);
                    GoldFall(816, camX, camY);
                    break;
                case 7:
                    for (int i = 0; i < 6; i++)
                    {
                        int x = 70 + i * 196;
                        Screen.Glow(_big, x - camX, _caves.Floor(7, x) - 10 - camY, flicker);
                    }
                    break;
                case 8:
                    DrawDevil(camX, camY, flicker);
                    break;
            }
        }

        private void Torch(int x, int y, int camX, int camY, int power)
        {
            int sx = x - camX, sy = y - camY;
            if (sx < -40 || sx > Screen.W + 40)
            {
                return;
            }
            Screen.Glow(_lamp, sx, sy, power + 30);
            for (int i = 0; i < 9; i++)
            {
                int wide = Math.Max(0, 3 - i / 3);
                int sway = (_caves.Noise(x + i * 5, (int)(Clock * 190f) + i * 11) - 128) / 50 * i / 5;
                for (int d = -wide; d <= wide; d++)
                {
                    Screen.Set(sx + d + sway, sy + 2 - i, Lava(Math.Max(110, 246 - i * 12 - Math.Abs(d) * 34)));
                }
            }
        }

        /// <summary>A whirlwind: a dim funnel with bright bands of wind that run around it and climb.</summary>
        private void Tornado(float x, int camX, int camY)
        {
            const int tall = 98;
            int floor = _caves.Floor(1, x);
            uint wind = Pic.Rgb(232, 160, 206), dark = Pic.Rgb(74, 22, 74);
            for (int high = 0; high < tall; high++)
            {
                int sy = floor - high - camY;
                if (sy < 0 || sy >= Screen.H)
                {
                    continue;
                }
                float up = high / (float)tall;
                float middle = x + (float)Math.Sin(Clock * 1.1f + x + up * 3.4f) * (3f + up * 13f) - camX;
                float half = 4f + up * up * 46f + 10f * up;
                int left = (int)(middle - half), right = (int)(middle + half);
                for (int sx = left; sx <= right; sx++)
                {
                    float side = (sx - middle) / half;
                    float around = (float)Math.Asin(Math.Max(-1f, Math.Min(1f, side)));
                    // bands wind up the funnel, and the front turns against the back
                    float front = (float)Math.Sin(around * 1.6f - Clock * 8f + high * 0.42f);
                    int rough = _caves.Noise((int)(around * 60f - Clock * 210f), high * 5) - 128;
                    int light = (int)(front * 74f) + rough / 2 + (int)(Math.Abs(side) * 34f);
                    if (light > 30)
                    {
                        Screen.Blend(sx, sy, wind, Math.Min(150, light));
                    }
                    else
                    {
                        Screen.Blend(sx, sy, dark, 58);
                    }
                }
            }
        }

        private void GoldFall(int x, int camX, int camY)
        {
            int roof = _caves.Roof(3, x), floor = _caves.Floor(3, x), drop = (int)(Clock * 60f);
            Screen.Glow(_lamp, x - camX, floor - camY, 120);
            for (int y = roof - 2; y < floor + 2; y++)
            {
                int half = 5 + (y > floor - 5 ? (y - floor + 5) * 3 : 0);
                for (int d = -half; d <= half; d++)
                {
                    int heat = _caves.Noise((x + d) * 7, y * 3 - drop * 3);
                    Screen.Set(x + d - camX, y - camY, heat > 150 ? Pic.Rgb(255, 236, 140) : heat > 96 ? Pic.Rgb(246, 186, 56) : Pic.Rgb(198, 126, 26));
                }
            }
        }

        private void DrawDevil(int camX, int camY, int flicker)
        {
            int frame = _roar > 0f ? (Clock * 9f % 2f < 1f ? 2 : 3) : Math.Sin(Clock * 1.3f) > 0.0 ? 1 : 0;
            Pic pic = _devil[frame];
            int breath = (int)(Math.Sin(Clock * 1.3f) * 2.0);
            Screen.Glow(_big, HellCaves.ShaftX - camX, HellCaves.LakeY - 40 - camY, flicker + 40);
            Screen.Draw(pic, HellCaves.ShaftX - pic.W / 2 - camX, HellCaves.LakeY - 122 + breath - camY);
            if (_roar > 0f)
            {
                int spread = (int)((1.6f - _roar) * 60f);
                Screen.Glow(_lamp, HellCaves.ShaftX - camX, HellCaves.LakeY - 62 + breath - camY, 150);
                _figures.AddSpark(HellCaves.ShaftX, HellCaves.LakeY - 62, (float)Math.Sin(Clock * 31f) * (20f + spread), 30f + spread * 0.4f, 0.8f,
                    Pic.Rgb(255, 190, 70), 0);
            }
        }

        private void InFrontOfSouls(int layer, int camX, int camY)
        {
            if (layer == 5)
            {
                // the ice closes over everybody who is stuck in it
                for (int x = 0; x < Screen.W; x++)
                {
                    int wx = x + camX;
                    if ((uint)wx >= HellCaves.Width || Math.Abs(wx - HellCaves.ShaftX) < HellCaves.ShaftHalf + 3)
                    {
                        continue;
                    }
                    int y = _caves.Floor(5, wx) - camY;
                    for (int d = 0; d < 13; d++)
                    {
                        Screen.Blend(x, y + d, _caves.Land.Get(wx, y + d + camY), 170);
                    }
                }
                return;
            }
            if (layer != HellBook.Pit)
            {
                return;
            }
            int surface = HellCaves.LakeY - camY;
            int flow = (int)(Clock * 9f), rise = (int)(Clock * 13f);
            for (int y = Math.Max(0, surface - 2); y < Screen.H; y++)
            {
                int depth = y - surface;
                int row = y * Screen.W;
                for (int x = 0; x < Screen.W; x++)
                {
                    int wx = x + camX;
                    if ((uint)wx >= HellCaves.Width)
                    {
                        continue;
                    }
                    int wave = (_caves.Noise(wx * 2 + flow * 2, 3) - 128) / 60;
                    if (depth < wave)
                    {
                        continue;
                    }
                    int heat = (_caves.Noise(wx + flow, depth * 4 + rise) + _caves.Noise(wx * 2 - flow, depth * 5 - rise + 90)) / 2;
                    heat = heat * 3 / 2 - 40 + (depth - wave < 2 ? 90 : 0);
                    uint lava = Lava(Math.Max(0, Math.Min(250, heat)));
                    // souls shine through the first pixels of the lake
                    Screen.P[row + x] = depth < 34 ? Pic.Mix(Screen.P[row + x], lava, 128 + Math.Max(0, depth) * 5) : lava;
                }
            }
        }

        private void DrawFigures(int camX, int camY, int first, int last)
        {
            foreach (Warden warden in _figures.Wardens)
            {
                if (warden.Circle < first || warden.Circle > last)
                {
                    continue;
                }
                Stencil body = warden.Hound ? HellArt.Hound((int)(warden.Time * 9f)) : HellArt.Demon(warden.Strike > 0f ? 1 : (int)(warden.Time * (warden.Speed > 0f ? 3f : 1f)));
                int x = (int)warden.X - body.W / 2 - camX, y = (int)warden.Y - body.H - camY;
                if (warden.Strike > 0f)
                {
                    x += warden.Dir * 3;
                    y -= 1;
                }
                body.Paint(Screen, x, y, warden.Dir < 0, warden.Colors);
            }
            if (first <= 2 && last >= 2)
            {
                Pic dog = _cerberus[(int)(Clock * 4f) & 1];
                Screen.Draw(dog, (int)_figures.CerberusX - dog.W / 2 - camX, _caves.Floor(2, _figures.CerberusX) + 6 - dog.H - camY,
                    _figures.CerberusDir < 0, 0u, 0, 256);
            }
            foreach (Figure figure in _figures.All)
            {
                bool moving = figure.Act == Act.Arrive || figure.Act == Act.Land || figure.Act == Act.Leave;
                if (figure.Circle >= first && figure.Circle <= last || moving)
                {
                    DrawFigure(figure, camX, camY);
                }
            }
        }

        private void DrawFigure(Figure figure, int camX, int camY)
        {
            bool demon = figure.Soul != null && figure.Soul.Demon;
            Stencil body = demon ? HellArt.Demon((int)(figure.Time * 3f)) : HellArt.Of(figure.Pose);
            int x = (int)Math.Round(figure.X) - body.W / 2 - camX, y = (int)Math.Round(figure.Y) - body.H - camY;
            if (x < -30 || x > Screen.W + 30 || y < -40 || y > Screen.H + 40)
            {
                return;
            }
            if (figure.Act == Act.Leave)
            {
                int strength = Math.Max(0, 110 - (int)(figure.Time * 38f));
                Screen.FillBlend(x - 1, Math.Max(0, y - 90), body.W + 2, 90 + body.H, Pic.Rgb(255, 246, 206), strength);
            }
            int solid = figure.Solid;
            bool chosen = figure.Soul != null && figure.Soul == Selected;
            if (chosen || figure == Hover)
            {
                solid = 256;
            }
            body.Paint(Screen, x, y, figure.Flip, figure.Colors, solid);
            if (figure.Soul != null)
            {
                HellArt.Hat(Screen, demon ? Rank.Commoner : figure.Soul.Rank, body, x, y, figure.Flip, solid);
            }
            if (figure.Load == 1)
            {
                Screen.Draw(_gold, figure.Flip ? x - _gold.W + 1 : x + body.W - 1, y + body.H - _gold.H);
            }
            else if (figure.Load == 2)
            {
                Screen.Draw(_stone, x + body.W / 2 - _stone.W / 2, y - _stone.H + 1);
            }
            if (chosen)
            {
                Arrow(x + body.W / 2, y - 7 + (int)(Math.Sin(Clock * 6f) * 2.0) - (figure.Load == 2 ? 11 : 0));
            }
        }

        private void DrawSparks(int camX, int camY)
        {
            foreach (Spark spark in _figures.Sparks)
            {
                if (spark.Life <= 0f)
                {
                    continue;
                }
                int x = (int)spark.X - camX, y = (int)spark.Y - camY;
                int strength = (int)(256f * Math.Min(1f, spark.Life / Math.Max(0.01f, spark.Full) * 1.6f));
                switch (spark.Kind)
                {
                    case 2:
                        Screen.FillBlend(x, y, 12, 1, spark.Color, strength / 3);
                        break;
                    case 3:
                        Screen.FillBlend(x, y, 1, 5, spark.Color, 130);
                        break;
                    default:
                        Screen.Blend(x, y, spark.Color, strength);
                        if (spark.Kind == 0 && strength > 90)
                        {
                            Screen.Glow(_small, x, y, strength / 7);
                        }
                        break;
                }
            }
        }

        private void Sign(int layer, int camX, int camY)
        {
            string name = Text("hell_circle_" + layer).ToUpperInvariant();
            int width = PixelFont.Width(name) * 2;
            int y = HellCaves.TopOf(layer) + 22 - camY;
            uint color = Pic.Mix(HellCaves.Moods[layer].Rim, Pic.Rgb(255, 255, 255), 70);
            for (int i = 0; i < 2; i++)
            {
                int cx = (i == 0 ? HellCaves.ShaftX - 150 : HellCaves.ShaftX + 150) - camX;
                if (cx + width < 0 || cx - width > Screen.W || y < -20 || y > Screen.H)
                {
                    continue;
                }
                PixelFont.Center(Screen, name, cx, y, color, Ink, 2);
            }
        }

        // ---- lists, card and buttons ----

        protected override void Emblem(int circle, int cx, int cy, uint c)
        {
            switch (circle)
            {
                case 1:
                    Screen.Fill(cx - 3, cy - 2, 3, 2, c);
                    Screen.Fill(cx + 1, cy - 2, 3, 2, c);
                    Screen.Fill(cx - 3, cy, 7, 1, c);
                    Screen.Fill(cx - 2, cy + 1, 5, 1, c);
                    Screen.Fill(cx - 1, cy + 2, 3, 1, c);
                    Screen.Fill(cx, cy + 3, 1, 1, c);
                    break;
                case 2:
                    Screen.Ellipse(cx - 1, cy - 1, 3, 3, c);
                    Screen.Line(cx + 1, cy + 1, cx + 3, cy + 3, c);
                    Screen.Set(cx + 4, cy + 3, c);
                    Screen.Set(cx + 3, cy + 4, c);
                    break;
                case 3:
                    Screen.Ellipse(cx, cy, 4, 4, c);
                    Screen.Fill(cx, cy - 2, 1, 5, Ink);
                    break;
                case 4:
                    Screen.Fill(cx - 3, cy - 4, 7, 1, c);
                    Screen.Fill(cx - 3, cy + 4, 7, 1, c);
                    Screen.Poly(c, cx - 2, cy - 3, cx + 3, cy - 3, cx + 1, cy, cx + 3, cy + 4, cx - 2, cy + 4, cx, cy);
                    break;
                case 5:
                    Screen.Ellipse(cx, cy, 5, 2.6f, c);
                    Screen.Fill(cx - 1, cy - 1, 3, 3, Ink);
                    Screen.Set(cx, cy, c);
                    break;
                case 6:
                    Screen.Fill(cx - 4, cy + 1, 9, 3, c);
                    Screen.Fill(cx - 4, cy - 2, 1, 3, c);
                    Screen.Fill(cx, cy - 3, 1, 4, c);
                    Screen.Fill(cx + 4, cy - 2, 1, 3, c);
                    Screen.Fill(cx - 2, cy, 1, 1, c);
                    Screen.Fill(cx + 2, cy, 1, 1, c);
                    break;
                case 7:
                    Screen.Line(cx - 3, cy + 3, cx + 3, cy - 3, c);
                    Screen.Line(cx - 3, cy - 3, cx + 3, cy + 3, c);
                    Screen.Line(cx - 4, cy + 1, cx - 1, cy + 4, c);
                    Screen.Line(cx + 1, cy + 4, cx + 4, cy + 1, c);
                    break;
                default:
                    Screen.Poly(c, cx - 3, cy + 4, cx + 4, cy + 4, cx + 3, cy - 1, cx + 1, cy + 1, cx, cy - 5, cx - 2, cy);
                    break;
            }
        }

        // ---- what is written about a soul ----

        protected override void Numbers(int x)
        {
            PixelFont.Write(Screen, Replace("hell_screen_pit", Big(Counts[HellBook.Pit])), x, 3, Look.Soft);
        }

        protected override string Summary(Soul soul)
        {
            string years = Replace("hell_card_years", soul.YearsThere(Now).ToString());
            return Charges(soul).Count > 0 ? Text("hell_circle_" + (1 + (int)soul.Worst)) + ", " + years : years;
        }

        protected override string CardTitle => "hell_card_sins";
        protected override string NoStory => "hell_card_no_sins";
        protected override uint RemarkColor => Red;

        protected override string Remark(Soul soul)
        {
            return soul.Demon ? Text("hell_card_demon") : soul.Fugitive ? Text("hell_card_fugitive") : null;
        }

        protected override List<Line> Story(Soul soul)
        {
            var lines = new List<Line>();
            foreach (Charge charge in Charges(soul))
            {
                string text = Text(charge.Trait == null ? "hell_deed_" + (int)charge.Deed : TraitKey(charge.Trait));
                lines.Add(new Line { Text = charge.Times > 1 ? text + " x" + charge.Times : text, Color = HellCaves.Moods[(int)charge.Sin + 1].Rim });
            }
            return lines;
        }

        protected override void Foot(Soul soul, int x, int y, int inner)
        {
            PixelFont.Write(Screen, PixelFont.Fit(Text("hell_card_forever"), inner), x, y, Red);
            PixelFont.Write(Screen, PixelFont.Fit(Replace("hell_card_so_far", soul.YearsThere(Now).ToString()), inner), x, y + 9, Look.Soft);
            y += 20;
            int half = (inner - 4) / 2;
            Action("hell_card_pardon", x, y, half, Green, () => OnPardon?.Invoke(soul));
            Action("hell_card_free", x + 4 + half, y, inner - half - 4, Red, () => OnFreeDemon?.Invoke(soul));
            Action("hell_card_back", x, y + 15, inner, Look.Soft, Deselect);
        }

        protected override void Body(Soul soul, Pic small)
        {
            Mood mood = HellCaves.Moods[soul.Circle];
            for (int i = 0; i < small.H; i++)
            {
                small.Fill(0, i, small.W, 1, Pic.Mix(mood.Top, mood.Bottom, i * 200 / small.H));
            }
            if (soul.Demon)
            {
                HellArt.Demon((int)(Clock * 2f)).Paint(small, 0, 2, false, HellArt.DemonColors(Pic.Mix(Pic.Rgb(150, 26, 60), soul.Cloth, 70)));
                return;
            }
            Stencil body = HellArt.Of((int)(Clock * 2f) % 5 == 4 ? Pose.ArmsUpB : Pose.Stand);
            body.Paint(small, 4, 6, false, HellArt.SoulColors(soul.Skin, soul.Hair, soul.Cloth, mood.Tint, 24));
            HellArt.Hat(small, soul.Rank, body, 4, 6, false, 256);
        }

        private static Sin WayOfLife(string way)
        {
            switch (way)
            {
                case "@hoard": return Sin.Greed;
                case "@feast": return Sin.Gluttony;
                case "@affairs": return Sin.Lust;
                default: return Sin.Sloth;
            }
        }

        private Soul _chargesOf;
        private List<Charge> _charges;

        /// <summary>The soul's sins, heaviest first, worked out again from what is stored.</summary>
        internal List<Charge> Charges(Soul soul)
        {
            if (_chargesOf == soul && _charges != null)
            {
                return _charges;
            }
            _chargesOf = soul;
            if (Array.IndexOf(soul.TraitList(), Soul.Pure) >= 0)
            {
                return _charges = new List<Charge>();
            }
            var life = new Life { Age = 1, Level = 9 };
            Array.Copy(soul.Deeds, life.Deeds, soul.Deeds.Length);
            var ways = new List<Charge>();
            foreach (string trait in soul.TraitList())
            {
                if (trait.Length == 0)
                {
                    continue;
                }
                if (trait[0] == '@')
                {
                    ways.Add(new Charge(Deed.Murder, trait, 1, 9f, WayOfLife(trait)));
                }
                else
                {
                    life.Traits.Add(trait);
                }
            }
            Verdict verdict = SinBook.Judge(life, Strictness.Merciless);
            var charges = new List<Charge>();
            var traits = new HashSet<string>();
            foreach (Charge charge in verdict.Charges)
            {
                if (charge.Trait == null || traits.Add(charge.Trait))
                {
                    charges.Add(charge);
                }
            }
            charges.AddRange(ways);
            charges.Sort((a, b) => b.Points.CompareTo(a.Points));
            return _charges = charges;
        }
    }
}
