using System;
using System.Collections.Generic;

namespace HellBelow
{
    /// <summary>
    /// The Heaven screen: the gate in the clouds and above it the children, the good and the chosen, up to the light.
    /// The lists, the soul card and the mouse are in SoulScene.
    /// </summary>
    internal sealed class HeavenScene : SoulScene
    {
        private static readonly uint Ink = Pic.Rgb(18, 26, 62);
        private static readonly uint White = Pic.Rgb(255, 255, 255);
        private static readonly int[] Parts = { 4, 3, 2, 1, 0 };
        private static readonly uint[] Tints =
        {
            Pic.Rgb(214, 176, 240), Pic.Rgb(255, 150, 190), Pic.Rgb(166, 220, 104), Pic.Rgb(255, 208, 84), Pic.Rgb(255, 246, 200)
        };
        private static readonly uint SignColor = Pic.Rgb(82, 88, 160);
        /// <summary>Not over the buttons on the left when the picture is narrow.</summary>
        private static readonly int[] SignX = { HeavenLand.BeamX - 330, HeavenLand.BeamX + 150 };
        private static readonly uint[] Kites = { Pic.Rgb(255, 92, 92), Pic.Rgb(80, 160, 255), Pic.Rgb(255, 170, 60), Pic.Rgb(160, 104, 240) };

        private readonly Glow _sun = new Glow(120, 120, 100, 44);
        private readonly Glow _dust = new Glow(5, 120, 100, 40);
        private readonly uint[] _outline = HeavenArt.Outline(Pic.Rgb(74, 84, 138));
        private readonly uint[] _angel = HeavenArt.RobeColors(Pic.Rgb(250, 214, 184), Pic.Rgb(226, 178, 84), White, Grace.Chosen);
        private readonly uint[] _keeper = HeavenArt.RobeColors(Pic.Rgb(240, 200, 170), Pic.Rgb(236, 236, 244), Pic.Rgb(120, 150, 220), Grace.Good);
        private readonly int[] _ray = new int[256];
        private Pic[] _wisps;
        private HeavenLand _land;
        private HeavenFigures _figures;

        public HeavenScene() : base(new Look
        {
            White = White,
            Soft = Pic.Rgb(190, 204, 240),
            Accent = Pic.Rgb(255, 216, 110),
            Ink = Ink,
            Board = Pic.Rgb(34, 48, 98),
            Edge = Pic.Rgb(206, 164, 80),
            Active = Pic.Rgb(94, 104, 176),
            Over = Pic.Rgb(66, 80, 146),
            Hot = Pic.Rgb(70, 86, 156),
            Row = Pic.Rgb(84, 104, 180)
        })
        {
        }

        // ---- the land ----

        protected override string Keys => "heaven_screen";
        protected override int LandW => HeavenLand.Width;
        protected override int LandH => HeavenLand.Height;
        public override bool Ready => _land != null && _land.Done;
        protected override List<Figure> Crowd => _figures?.All;
        /// <summary>Everybody comes in at the bottom, through the gate.</summary>
        protected override float StartY => Math.Max(0, HeavenLand.Height - Screen.H);
        protected override int[] Places => Parts;

        protected override int LayerAt(float y)
        {
            return HeavenLand.LayerAt(y);
        }

        protected override float MiddleOf(int layer)
        {
            return HeavenLand.TopOf(layer) + HeavenLand.HeightOf(layer) / 2f;
        }

        protected override uint Tint(int layer)
        {
            return Tints[layer];
        }

        protected override string PlaceName(int layer)
        {
            return Text("heaven_part_" + layer);
        }

        protected override bool HasSouls(int layer)
        {
            return layer > 0 && layer < HeavenLand.Light;
        }

        public override void Prepare()
        {
            if (_land == null)
            {
                _land = new HeavenLand();
            }
            else if (!_land.Done)
            {
                _land.PaintNext();
            }
        }

        public override void Drop()
        {
            base.Drop();
            _land = null;
            _figures = null;
        }

        protected override void MakeActors()
        {
            _figures = new HeavenFigures(_land);
            _wisps = new[] { HeavenArt.Wisp(0), HeavenArt.Wisp(1), HeavenArt.Wisp(2) };
        }

        protected override void Sync()
        {
            _figures.Sync(Book, Now, Selected);
        }

        protected override void Animate(float dt)
        {
            _figures.Update(dt, CamY, CamY + Screen.H, CamX, CamX + Screen.W);
        }

        // ---- picture ----

        protected override void Loading(string text)
        {
            for (int y = 0; y < Screen.H; y++)
            {
                Screen.Fill(0, y, Screen.W, 1, Pic.Mix(Pic.Rgb(112, 168, 232), Pic.Rgb(255, 236, 200), y * 256 / Screen.H));
            }
            PixelFont.Center(Screen, text, Screen.W / 2, Screen.H / 2 - 8, White, Ink, 2);
        }

        protected override void Paint(int camX, int camY)
        {
            Screen.CopyWindow(_land.Land, camX, camY, Pic.Rgb(190, 214, 244));
            int last = HeavenLand.LayerAt(camY), first = HeavenLand.LayerAt(camY + Screen.H - 1);
            Rays(camX, camY);
            Drift(camX, camY, first, last, 0);
            if (first <= 2 && last >= 2)
            {
                foreach (int x in HeavenLand.Mills)
                {
                    Sails(x - camX, _land.HubY(x) - camY);
                }
            }
            if (first <= 3 && last >= 3)
            {
                foreach (int x in HeavenLand.Fountains)
                {
                    Water(x - camX, _land.Floor(3, x) - camY);
                }
            }
            Beam(camX, camY);
            foreach (Dove dove in _figures.Doves)
            {
                HeavenArt.Dove(Screen, (int)dove.X - camX, (int)(dove.Y + Math.Sin(dove.Time * 1.3f) * 7.0) - camY, dove.Speed < 0f, dove.Time);
            }
            if (first == 0)
            {
                Keeper(camX, camY);
            }
            FindHover(camX, camY);
            foreach (Angel angel in _figures.Angels)
            {
                if (angel.Layer >= first && angel.Layer <= last)
                {
                    DrawAngel(angel, camX, camY);
                }
            }
            foreach (Figure figure in _figures.All)
            {
                if (figure.Circle >= first && figure.Circle <= last || figure.Act != Act.Stay)
                {
                    DrawFigure(figure, camX, camY);
                }
            }
            Drift(camX, camY, first, last, 1);
            DrawSparks(camX, camY);
            for (int layer = first; layer <= last; layer++)
            {
                Sign(layer, camX, camY);
            }
        }

        /// <summary>The rays turn slowly around the light at the top.</summary>
        private void Rays(int camX, int camY)
        {
            if (camY >= HeavenLand.RayHeight)
            {
                return;
            }
            for (int i = 0; i < 256; i++)
            {
                double wave = Math.Sin((i + Clock * 2.2f) * Math.PI / 128.0 * 9.0) + 0.6 * Math.Sin((i - Clock * 1.4f) * Math.PI / 128.0 * 5.0);
                _ray[i] = (int)Math.Max(0.0, wave * 74.0);
            }
            uint color = Pic.Rgb(255, 253, 232);
            int x0 = Math.Max(0, -camX), x1 = Math.Min(Screen.W, HeavenLand.Width - camX);
            for (int y = Math.Max(0, -camY); y < Screen.H && y + camY < HeavenLand.RayHeight; y++)
            {
                int from = (y + camY) * HeavenLand.Width + camX, row = y * Screen.W;
                for (int x = x0; x < x1; x++)
                {
                    int strong = _ray[_land.Direction[from + x]] * _land.Shine[from + x] >> 8;
                    if (strong > 3)
                    {
                        Screen.P[row + x] = Pic.Mix(Screen.P[row + x], color, strong);
                    }
                }
            }
            Screen.Glow(_sun, HeavenLand.BeamX - camX, HeavenLand.LightY - camY, 84 + (int)(Math.Sin(Clock * 1.1f) * 16.0));
        }

        /// <summary>Small clouds that move past, some behind the people and a few in front of them.</summary>
        private void Drift(int camX, int camY, int first, int last, int front)
        {
            for (int layer = first; layer <= last; layer++)
            {
                for (int i = 0; i < (front == 0 ? 5 : 2); i++)
                {
                    Pic wisp = _wisps[(i + layer) % _wisps.Length];
                    int length = HeavenLand.Width + wisp.W + 40;
                    float speed = (front == 0 ? 4f : 11f) + (i * 7 + layer * 3) % 5;
                    float x = (Clock * speed + i * 263 + layer * 97 + front * 140) % length - wisp.W;
                    int y = HeavenLand.TopOf(layer) + (front == 0 ? 26 + i * 47 % 84 : HeavenLand.HeightOf(layer) - 26 + i * 6);
                    Screen.Draw(wisp, (int)x - camX, y - camY, (i & 1) == 1, 0u, 0, front == 0 ? 120 : 150);
                }
            }
        }

        private void Beam(int camX, int camY)
        {
            int middle = HeavenLand.BeamX - camX;
            uint color = Pic.Rgb(255, 250, 214);
            const int half = 34;
            for (int y = Math.Max(0, HeavenLand.LightY - camY); y < Screen.H; y++)
            {
                int row = y * Screen.W;
                float shine = 0.82f + 0.18f * (float)Math.Sin((y + camY) * 0.045f + Clock * 2.2f);
                for (int x = Math.Max(0, middle - half); x <= Math.Min(Screen.W - 1, middle + half); x++)
                {
                    float side = 1f - Math.Abs(x - middle) / (float)half;
                    Screen.P[row + x] = Pic.Mix(Screen.P[row + x], color, (int)(150f * side * shine));
                }
            }
        }

        private void Sails(int x, int y)
        {
            if (x < -50 || x > Screen.W + 50)
            {
                return;
            }
            uint wood = Pic.Rgb(136, 88, 66), cloth = Pic.Rgb(255, 250, 236), shade = Pic.Rgb(226, 208, 190);
            for (int i = 0; i < 4; i++)
            {
                double angle = Clock * 0.6 + i * Math.PI / 2.0;
                float ax = (float)Math.Cos(angle), ay = (float)Math.Sin(angle), bx = -ay, by = ax;
                Screen.Poly(i % 2 == 0 ? cloth : shade, x + ax * 8f, y + ay * 8f, x + ax * 38f, y + ay * 38f,
                    x + ax * 38f + bx * 9f, y + ay * 38f + by * 9f, x + ax * 8f + bx * 7f, y + ay * 8f + by * 7f);
                Screen.Line(x, y, x + ax * 39f, y + ay * 39f, wood);
            }
            Screen.Ellipse(x, y, 3, 3, wood);
        }

        private void Water(int x, int floor)
        {
            if (x < -40 || x > Screen.W + 40)
            {
                return;
            }
            uint light = Pic.Rgb(226, 246, 255), blue = Pic.Rgb(120, 200, 240);
            for (int i = 0; i < 40; i++)
            {
                float t = (Clock * 0.8f + i * 0.618f) % 1f;
                int side = (i & 1) == 0 ? -1 : 1;
                float reach = 8f + i % 5 * 2.4f;
                float px = x + side * reach * t, py = floor - 27f - (float)Math.Sin(t * Math.PI) * (8f + i % 3 * 3f) + t * t * 24f;
                Screen.Fill((int)px, (int)py, 1, 2, i % 3 == 0 ? blue : light);
            }
        }

        /// <summary>The old man with the big book, who knows everybody by name.</summary>
        private void Keeper(int camX, int camY)
        {
            int x = HeavenLand.BeamX - 46 - camX, foot = _land.Floor(0, HeavenLand.BeamX - 46) + 8 - camY;
            Stencil body = HellArt.Of((int)(Clock * 0.8f) % 4 == 3 ? Pose.Strike : Pose.Stand);
            Person(body, x - 5, foot - body.H, false, _keeper, 256);
            // the beard
            Screen.Fill(x - 1, foot - 7, 4, 3, Pic.Rgb(246, 246, 252));
            Screen.Fill(x, foot - 4, 2, 1, Pic.Rgb(246, 246, 252));
            HeavenArt.Halo(Screen, x, foot - 15);
            uint wood = Pic.Rgb(176, 116, 78), dark = Pic.Rgb(120, 74, 60);
            Screen.Fill(x + 8, foot - 7, 11, 8, wood);
            Screen.Fill(x + 8, foot - 7, 2, 8, dark);
            Screen.Poly(dark, x + 5, foot - 8, x + 21, foot - 10, x + 22, foot - 8, x + 6, foot - 6);
            Screen.Fill(x + 7, foot - 11, 7, 2, White);
            Screen.Fill(x + 14, foot - 12, 6, 2, Pic.Rgb(240, 234, 220));
        }

        /// <summary>A body with a thin shadow around it.</summary>
        private void Person(Stencil body, int x, int y, bool flip, uint[] colors, int solid)
        {
            int soft = 92 * solid >> 8;
            body.Paint(Screen, x - 1, y, flip, _outline, soft);
            body.Paint(Screen, x + 1, y, flip, _outline, soft);
            body.Paint(Screen, x, y - 1, flip, _outline, soft);
            body.Paint(Screen, x, y + 1, flip, _outline, soft);
            body.Paint(Screen, x, y, flip, colors, solid);
        }

        private void DrawAngel(Angel angel, int camX, int camY)
        {
            int x = (int)Math.Round(angel.X) - camX, foot = (int)Math.Round(angel.Y) - camY;
            if (x < -30 || x > Screen.W + 30)
            {
                return;
            }
            Stencil body = HellArt.Of(angel.Trumpet ? Pose.Strike : Pose.Stand);
            int left = x - 5, top = foot - body.H;
            HeavenArt.Wings(Screen, left + 2, left + 6, top + 3, true, true, angel.Time * 1.5f % 1f, 256);
            Person(body, angel.Flip ? left - body.W + 9 : left, top, angel.Flip, _angel, 256);
            HeavenArt.Halo(Screen, x + (angel.Flip ? -1 : 0), top - 2);
            if (angel.Trumpet)
            {
                int side = angel.Flip ? -1 : 1, mouth = x + side * 4;
                Screen.Line(mouth, top + 5, mouth + side * 10, top + 2, HeavenArt.Gold);
                Screen.Line(mouth + side * 10, top, mouth + side * 10, top + 5, HeavenArt.Bright);
                Screen.Line(mouth + side * 9, top + 1, mouth + side * 9, top + 4, HeavenArt.Gold);
            }
        }

        private void DrawFigure(Figure f, int camX, int camY)
        {
            bool child = f.Circle == (int)Grace.Innocent;
            Stencil body = HeavenArt.Of(f.Pose, child);
            int cx = (int)Math.Round(f.X) - camX, foot = (int)Math.Round(f.Y) - camY;
            int x = cx - body.W / 2, y = foot - body.H;
            if (x < -40 || x > Screen.W + 40 || y < -40 || y > Screen.H + 60)
            {
                return;
            }
            bool chosen = f.Soul != null && f.Soul == Selected;
            int solid = chosen || f == Hover ? 256 : f.Solid;
            uint toy = Kites[(int)(f.Phase * 10f) & 3];
            if (f.Load == Toy.Swing)
            {
                int hang = HeavenLand.Swings[f.Side - 1] - camX, bar = _land.Floor(1, HeavenLand.Swings[f.Side - 1]) - 46 - camY;
                uint rope = Pic.Rgb(156, 116, 86);
                Screen.Line(hang - 5, bar, x, y + 2, rope);
                Screen.Line(hang + 5, bar, x + 6, y + 2, rope);
                Screen.Fill(x, foot - 1, 7, 2, Pic.Rgb(196, 122, 72));
            }
            else if (f.Load == Toy.Kite)
            {
                int side = f.Flip ? -1 : 1;
                HeavenArt.Kite(Screen, cx + side * 3, y, cx + side * (24 + (int)(Math.Sin(f.Time * 0.9f) * 6.0)), y - 40 + (int)(Math.Sin(f.Time * 1.7f) * 5.0), toy, f.Time);
            }
            if (f.Wings > 0)
            {
                bool flying = f.Act != Act.Stay || f.Circle == (int)Grace.Chosen || f.Wings == 2;
                float beat = (f.Time * (flying ? 1.6f : 0.5f) + f.Phase) % 1f;
                bool golden = f.Soul != null && f.Soul.Rank == Rank.King;
                HeavenArt.Wings(Screen, x + 2, x + body.W - 3, y + (f.Wings == 2 || child ? 3 : 5), f.Wings == 2, golden, beat, solid);
            }
            Person(body, x, y, f.Flip, f.Colors, solid);
            int up = 2;
            if (f.Soul != null)
            {
                HellArt.Hat(Screen, f.Soul.Rank == Rank.Warrior ? Rank.Commoner : f.Soul.Rank, body, x, y, f.Flip, solid);
                up = f.Soul.Rank == Rank.King ? 5 : 2;
            }
            if (solid > 100)
            {
                HeavenArt.Halo(Screen, cx, y - up + (int)Math.Round(Math.Sin(f.Time * 2f + f.Phase) * 0.7));
            }
            switch (f.Load)
            {
                case Toy.Balloon:
                    HeavenArt.Balloon(Screen, cx + (f.Flip ? -3 : 3) + (int)Math.Round(Math.Sin(f.Time * 1.6f) * 1.5), y - 9, toy);
                    break;
                case Toy.Harp:
                    Harp(f.Flip ? x - 5 : x + body.W - 2, foot);
                    break;
                case Toy.Basket:
                    Screen.Fill(cx - 5, y - 3, 11, 4, Pic.Rgb(190, 130, 72));
                    Screen.Fill(cx - 5, y - 2, 11, 1, Pic.Rgb(140, 90, 56));
                    Screen.Fill(cx - 4, y - 5, 3, 2, Pic.Rgb(232, 58, 58));
                    Screen.Fill(cx, y - 5, 4, 2, Pic.Rgb(255, 200, 84));
                    break;
            }
            if (chosen)
            {
                Arrow(cx, y - 9 + (int)(Math.Sin(Clock * 6f) * 2.0));
            }
        }

        private void Harp(int x, int foot)
        {
            uint gold = HeavenArt.Gold, deep = Pic.Rgb(196, 134, 50);
            Screen.Line(x, foot - 11, x + 1, foot - 1, deep);
            Screen.Line(x, foot - 11, x + 3, foot - 10, gold);
            Screen.Line(x + 3, foot - 10, x + 6, foot - 12, gold);
            Screen.Line(x + 6, foot - 12, x + 1, foot - 1, gold);
            Screen.Fill(x + 2, foot - 9, 1, 6, White);
            Screen.Fill(x + 4, foot - 10, 1, 4, White);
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
                float age = spark.Full - spark.Life;
                int strength = (int)(256f * Math.Min(1f, Math.Min(spark.Life, age + 0.15f) * 2f));
                switch (spark.Kind)
                {
                    case 5:
                        x += (int)(Math.Sin(age * 2.4f + spark.VX) * 5.0);
                        Screen.FillBlend(x, y, ((int)(age * 4f) & 1) == 0 ? 2 : 1, 1, spark.Color, strength);
                        Screen.Blend(x, y + 1, spark.Color, strength);
                        break;
                    case 6:
                        Screen.FillBlend(x - 2, y - 1, 2, 2, spark.Color, strength);
                        Screen.FillBlend(x + 1, y - 1, 2, 2, spark.Color, strength);
                        Screen.FillBlend(x - 1, y + 1, 3, 1, spark.Color, strength);
                        Screen.Blend(x, y, spark.Color, strength);
                        Screen.Blend(x, y + 2, spark.Color, strength);
                        break;
                    case 7:
                        Screen.FillBlend(x, y - 4, 1, 5, spark.Color, strength);
                        Screen.FillBlend(x - 1, y, 2, 2, spark.Color, strength);
                        Screen.FillBlend(x + 1, y - 4, 2, 1, spark.Color, strength);
                        break;
                    default:
                        Screen.Blend(x, y, spark.Color, strength);
                        Screen.Glow(_dust, x, y, strength / 4);
                        break;
                }
            }
        }

        private void Sign(int layer, int camX, int camY)
        {
            string name = PlaceName(layer).ToUpperInvariant();
            int width = PixelFont.Width(name) * 2, y = HeavenLand.TopOf(layer) + 26 - camY;
            foreach (int at in SignX)
            {
                int cx = at - camX;
                if (cx + width >= 0 && cx - width <= Screen.W && y > -20 && y < Screen.H)
                {
                    PixelFont.Center(Screen, name, cx, y, SignColor, White, 2);
                }
            }
        }

        protected override void Emblem(int part, int cx, int cy, uint c)
        {
            switch (part)
            {
                case 0:
                    Screen.Fill(cx - 4, cy - 2, 2, 7, c);
                    Screen.Fill(cx + 3, cy - 2, 2, 7, c);
                    Screen.Fill(cx - 3, cy - 4, 7, 2, c);
                    Screen.Fill(cx - 1, cy, 1, 5, c);
                    Screen.Fill(cx + 1, cy, 1, 5, c);
                    break;
                case 1:
                    Screen.Fill(cx - 1, cy - 4, 3, 3, c);
                    Screen.Fill(cx - 4, cy - 1, 3, 3, c);
                    Screen.Fill(cx + 2, cy - 1, 3, 3, c);
                    Screen.Fill(cx - 1, cy + 2, 3, 3, c);
                    Screen.Fill(cx - 1, cy - 1, 3, 3, Pic.Rgb(255, 236, 130));
                    break;
                case 2:
                    Screen.Ellipse(cx, cy + 1, 4, 3.6f, c);
                    Screen.Line(cx, cy - 2, cx + 1, cy - 5, c);
                    Screen.Fill(cx + 2, cy - 4, 2, 1, c);
                    break;
                case 3:
                    Screen.Poly(c, cx, cy - 5, cx + 2, cy - 1, cx + 5, cy - 1, cx + 3, cy + 1, cx + 4, cy + 5, cx, cy + 3, cx - 3, cy + 5, cx - 2, cy + 1, cx - 5, cy - 1, cx - 1, cy - 1);
                    break;
                default:
                    Screen.Ellipse(cx, cy, 2.4f, 2.4f, c);
                    for (int i = 0; i < 8; i++)
                    {
                        double angle = i * Math.PI / 4.0;
                        Screen.Set(cx + (int)Math.Round(Math.Cos(angle) * 4.4), cy + (int)Math.Round(Math.Sin(angle) * 4.4), c);
                    }
                    break;
            }
        }

        // ---- what is written about a soul ----

        protected override void Numbers(int x)
        {
            PixelFont.Write(Screen, Replace("heaven_screen_chosen", Big(Counts[(int)Grace.Chosen])), x, 3, Look.Soft);
        }

        protected override string Summary(Soul soul)
        {
            return PlaceName(soul.Circle) + ", " + Replace("hell_card_years", soul.YearsThere(Now).ToString());
        }

        protected override string CardTitle => "heaven_card_good";
        protected override string NoStory => "heaven_card_nothing";

        protected override string Remark(Soul soul)
        {
            return soul.Grace == Grace.Chosen || soul.Grace == Grace.Good && soul.YearsThere(Now) >= HeavenFigures.AngelYears ? Text("heaven_card_angel") : null;
        }

        protected override List<Line> Story(Soul soul)
        {
            var life = new Life { Age = 1, Level = 9 };
            Array.Copy(soul.Deeds, life.Deeds, soul.Deeds.Length);
            bool picked = false, family = false;
            foreach (string trait in soul.TraitList())
            {
                picked |= trait == Soul.Picked;
                family |= trait == Soul.Family;
                if (trait.Length > 0 && trait[0] != '@')
                {
                    life.Traits.Add(trait);
                }
            }
            var lines = new List<Line>();
            if (picked)
            {
                Tell(lines, Text("heaven_card_picked"), Grace.Chosen);
            }
            if (soul.Grace == Grace.Innocent)
            {
                Tell(lines, Text("heaven_card_child"), Grace.Innocent);
            }
            else
            {
                Tell(lines, Text(SinBook.ObeyedTheLaw(life) ? "heaven_card_law" : "heaven_card_forgiven"), Grace.Good);
            }
            foreach (Charge merit in SinBook.Judge(life, Strictness.Fair).Merits)
            {
                string text = Text(merit.Trait == null ? "hell_deed_" + (int)merit.Deed : TraitKey(merit.Trait));
                Tell(lines, merit.Times > 1 ? text + " x" + merit.Times : text, merit.Trait == "chosen_one" || merit.Trait == "blessed" ? Grace.Chosen : Grace.Good);
            }
            if (family)
            {
                Tell(lines, Text("heaven_card_family"), Grace.Innocent);
            }
            return lines;
        }

        private static void Tell(List<Line> lines, string text, Grace grace)
        {
            lines.Add(new Line { Text = text, Color = Tints[(int)grace] });
        }

        protected override void Foot(Soul soul, int x, int y, int inner)
        {
            PixelFont.Write(Screen, PixelFont.Fit(Text("heaven_card_forever"), inner), x, y, Look.Accent);
            PixelFont.Write(Screen, PixelFont.Fit(Replace("hell_card_so_far", soul.YearsThere(Now).ToString()), inner), x, y + 9, Look.Soft);
            y += 20;
            Action("heaven_card_back_to_life", x, y, inner, Green, () => OnPardon?.Invoke(soul));
            Action("hell_card_back", x, y + 15, inner, Look.Soft, Deselect);
        }

        protected override void Body(Soul soul, Pic small)
        {
            for (int i = 0; i < small.H; i++)
            {
                small.Fill(0, i, small.W, 1, Pic.Mix(Pic.Rgb(112, 176, 236), Pic.Mix(Tint(soul.Circle), White, 130), i * 256 / small.H));
            }
            bool child = soul.Grace == Grace.Innocent;
            Stencil body = HeavenArt.Of((int)(Clock * 2f) % 5 == 4 ? Pose.ArmsUpB : Pose.Stand, child);
            int x = child ? 5 : 4, y = child ? 11 : 8;
            bool angel = Remark(soul) != null;
            HeavenArt.Wings(small, x + 2, x + body.W - 3, y + (angel || child ? 3 : 5), angel, soul.Rank == Rank.King, Clock * 0.7f % 1f, 256);
            body.Paint(small, x, y, false, HeavenArt.RobeColors(soul.Skin, soul.Hair, soul.Cloth, soul.Grace));
            HellArt.Hat(small, soul.Rank == Rank.Warrior ? Rank.Commoner : soul.Rank, body, x, y, false, 256);
            HeavenArt.Halo(small, x + body.W / 2, y - (soul.Rank == Rank.King ? 5 : 3));
        }
    }
}
