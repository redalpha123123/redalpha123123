using System;
using System.Collections.Generic;

namespace HellBelow
{
    internal enum Act
    {
        Falling,
        Landing,
        Suffer,
        Rising
    }

    /// <summary>One damned soul on the screen of Hell and what it is doing there.</summary>
    internal sealed class Figure
    {
        /// <summary>Null for a soul whose name is forgotten.</summary>
        public Soul Soul;
        public int Circle;
        public Act Act;
        public float X;
        public float Y;
        public float VX;
        public float VY;
        public float Time;
        public float Phase;
        public float Speed;
        public float Hurt;
        public int Dir = 1;
        public int Lane;
        public float Home;
        public uint[] Colors;
        public Pose Pose;
        public bool Flip;
        /// <summary>0 to 256. The dead are a little see-through.</summary>
        public int Solid = 226;
        /// <summary>1 pushes a golden boulder, 2 carries a stone.</summary>
        public int Load;
        /// <summary>Whom this soul fights with in the circle of wrath, and on which side it stands.</summary>
        public Figure Partner;
        public int Side;
        public bool Gone;
    }

    /// <summary>A demon or a hound that keeps the souls busy.</summary>
    internal sealed class Warden
    {
        public int Circle;
        public bool Hound;
        public float X;
        public float Y;
        public int Dir = 1;
        public float Speed;
        public float Time;
        public float Strike;
        public uint[] Colors;
    }

    internal struct Spark
    {
        public float X;
        public float Y;
        public float VX;
        public float VY;
        public float Life;
        public float Full;
        public uint Color;
        public byte Kind;
    }

    /// <summary>Moves everybody in Hell. Only the circles near the camera are kept busy.</summary>
    internal sealed class HellFigures
    {
        private const int MostNamed = 110;
        private const int MostNameless = 36;
        private const int Edge = 16;

        public readonly List<Figure> All = new List<Figure>();
        public readonly List<Warden> Wardens = new List<Warden>();
        public readonly Spark[] Sparks = new Spark[420];
        public static readonly float[] StormX = { 200f, 420f, 700f, 915f };
        private readonly HellCaves _caves;
        private Dice _dice = new Dice(4242);
        private int _nextSpark;
        private bool _first = true;

        public float CerberusX = 300f;
        public int CerberusDir = 1;
        public float Clock;

        public HellFigures(HellCaves caves)
        {
            _caves = caves;
            for (int circle = 1; circle < HellBook.Pit; circle++)
            {
                int demons = circle == 4 || circle == 2 ? 1 : circle == 7 ? 4 : 2;
                for (int i = 0; i < demons; i++)
                {
                    AddWarden(circle, false, 140 + (i * 431 + circle * 173) % 860);
                }
            }
            for (int i = 0; i < 4; i++)
            {
                AddWarden(4, true, 60 + i * 260);
            }
            AddWarden(0, false, 420);
            AddWarden(0, false, 668);
        }

        private void AddWarden(int circle, bool hound, float x)
        {
            Wardens.Add(new Warden
            {
                Circle = circle,
                Hound = hound,
                X = Math.Abs(x - HellCaves.ShaftX) < 40 ? x + 80 : x,
                Dir = _dice.Chance(0.5f) || hound ? 1 : -1,
                Speed = hound ? _dice.Range(50f, 58f) : circle == 0 ? 0f : _dice.Range(9f, 16f),
                Time = _dice.Range(0f, 9f),
                Colors = hound ? HellArt.HoundColors : HellArt.DemonColors(Pic.Mix(Pic.Rgb(196, 40, 34), HellCaves.Moods[circle].Tint, 70))
            });
        }

        /// <summary>Makes the crowd on the screen match the book.</summary>
        public void Sync(HellBook book, double now)
        {
            var wanted = new HashSet<Soul>();
            var perCircle = new int[HellCaves.Layers];
            foreach (Soul soul in book.Newest(60))
            {
                if (perCircle[soul.Circle] < 20 && wanted.Add(soul))
                {
                    perCircle[soul.Circle]++;
                }
            }
            foreach (Soul soul in book.Worst(HellBook.MostSouls))
            {
                if (perCircle[soul.Circle] < MostNamed && wanted.Add(soul))
                {
                    perCircle[soul.Circle]++;
                }
            }
            var nameless = new int[HellCaves.Layers];
            for (int i = All.Count - 1; i >= 0; i--)
            {
                Figure figure = All[i];
                if (figure.Gone)
                {
                    All.RemoveAt(i);
                    continue;
                }
                if (figure.Act == Act.Rising)
                {
                    continue;
                }
                if (figure.Soul == null)
                {
                    nameless[figure.Circle]++;
                    if (nameless[figure.Circle] > Math.Min(MostNameless, book.Nameless[figure.Circle]))
                    {
                        All.RemoveAt(i);
                    }
                    continue;
                }
                if (!wanted.Remove(figure.Soul))
                {
                    if (book.Souls.Contains(figure.Soul))
                    {
                        All.RemoveAt(i);
                    }
                    else
                    {
                        figure.Act = Act.Rising;
                        figure.Time = 0f;
                    }
                    continue;
                }
                if (figure.Circle != figure.Soul.Circle)
                {
                    figure.Circle = figure.Soul.Circle;
                    Settle(figure);
                }
                figure.Load = 0;
            }
            bool added = false;
            foreach (Soul soul in wanted)
            {
                Add(soul, soul.Circle, !_first && now - soul.DiedAt < 90.0);
                added = true;
            }
            for (int circle = 1; circle < HellCaves.Layers; circle++)
            {
                int missing = Math.Min(MostNameless, book.Nameless[circle]) - nameless[circle];
                for (int i = 0; i < missing; i++)
                {
                    Add(null, circle, false);
                    added = true;
                }
            }
            if (added)
            {
                All.Sort((a, b) => a.Lane != b.Lane ? a.Lane.CompareTo(b.Lane) : a.Phase.CompareTo(b.Phase));
            }
            _first = false;
            Pair();
        }

        /// <summary>Gives every fighter in the circle of wrath somebody to fight with.</summary>
        private void Pair()
        {
            Figure waiting = null;
            foreach (Figure figure in All)
            {
                figure.Partner = null;
                if (figure.Circle != 7 || figure.Act != Act.Suffer || figure.Soul != null && figure.Soul.Demon)
                {
                    continue;
                }
                if (waiting == null)
                {
                    waiting = figure;
                    continue;
                }
                waiting.Partner = figure;
                waiting.Side = -1;
                figure.Partner = waiting;
                figure.Side = 1;
                waiting = null;
            }
        }

        private void Add(Soul soul, int circle, bool arriving)
        {
            Mood mood = HellCaves.Moods[circle];
            var figure = new Figure
            {
                Soul = soul,
                Circle = circle,
                Phase = _dice.Range(0f, 6.28f),
                Lane = _dice.Int(8),
                Time = _dice.Range(0f, 10f),
                Colors = soul == null
                    ? HellArt.SoulColors(Pic.Rgb(150, 140, 140), Pic.Rgb(90, 84, 88), Pic.Rgb(110, 104, 108), mood.Tint, 90)
                    : HellArt.SoulColors(soul.Skin, soul.Hair, soul.Cloth, mood.Tint, 62),
                Solid = soul == null ? 150 : 232
            };
            if (soul != null && soul.Demon)
            {
                figure.Colors = HellArt.DemonColors(Pic.Mix(Pic.Rgb(150, 26, 60), soul.Cloth, 70));
                figure.Solid = 256;
            }
            Settle(figure);
            if (arriving)
            {
                figure.Act = Act.Falling;
                figure.X = HellCaves.ShaftX + _dice.Range(-12f, 12f);
                figure.Y = -20f - _dice.Range(0f, 260f);
                figure.VY = 90f;
            }
            All.Add(figure);
        }

        private void Settle(Figure f)
        {
            f.Act = Act.Suffer;
            f.Home = RandomX();
            f.X = f.Home;
            f.Dir = _dice.Chance(0.5f) ? 1 : -1;
            f.Speed = _dice.Range(6f, 11f);
            f.Solid = Math.Max(f.Solid, f.Soul == null ? 150 : 232);
            if (f.Circle == 4)
            {
                f.Dir = 1;
                f.Speed = _dice.Range(42f, 60f);
            }
            f.Y = _caves.Floor(f.Circle, f.X) + f.Lane;
        }

        private float RandomX()
        {
            float x = _dice.Range(Edge + 6f, HellCaves.Width - Edge - 6f);
            if (Math.Abs(x - HellCaves.ShaftX) < HellCaves.ShaftHalf + 14)
            {
                x += x < HellCaves.ShaftX ? -50f : 50f;
            }
            return x;
        }

        public void Update(float dt, float viewTop, float viewBottom, float viewLeft, float viewRight)
        {
            Clock += dt;
            int first = HellCaves.LayerAt(viewTop), last = HellCaves.LayerAt(viewBottom);
            for (int i = 0; i < All.Count; i++)
            {
                Figure f = All[i];
                if (f.Act != Act.Suffer || f.Circle >= first && f.Circle <= last)
                {
                    Move(f, dt);
                }
            }
            for (int i = 0; i < Wardens.Count; i++)
            {
                Warden w = Wardens[i];
                if (w.Circle >= first && w.Circle <= last)
                {
                    Move(w, dt);
                }
            }
            CerberusX += CerberusDir * 15f * dt;
            if (CerberusX > HellCaves.ShaftX - 70 && CerberusDir > 0 && CerberusX < HellCaves.ShaftX)
            {
                CerberusDir = -1;
            }
            if (CerberusX < 60)
            {
                CerberusDir = 1;
            }
            MoveSparks(dt, first, last, viewTop, viewBottom, viewLeft, viewRight);
        }

        private void Walk(Figure f, float speed, float dt)
        {
            f.X += f.Dir * speed * dt;
            if (f.X < Edge)
            {
                f.X = Edge;
                f.Dir = 1;
            }
            if (f.X > HellCaves.Width - Edge)
            {
                f.X = HellCaves.Width - Edge;
                f.Dir = -1;
            }
            float off = f.X - HellCaves.ShaftX;
            if (Math.Abs(off) < HellCaves.ShaftHalf + 8)
            {
                f.Dir = off < 0 ? -1 : 1;
                f.X = HellCaves.ShaftX + f.Dir * (HellCaves.ShaftHalf + 8);
            }
            f.Y = _caves.Floor(f.Circle, f.X) + f.Lane;
            f.Flip = f.Dir < 0;
        }

        private static bool Beat(float time, float perSecond)
        {
            return ((int)(time * perSecond) & 1) == 0;
        }

        private void Move(Figure f, float dt)
        {
            f.Time += dt;
            f.Hurt = Math.Max(0f, f.Hurt - dt);
            switch (f.Act)
            {
                case Act.Falling: Fall(f, dt); return;
                case Act.Landing: Land(f, dt); return;
                case Act.Rising: Rise(f, dt); return;
            }
            if (f.Soul != null && f.Soul.Demon && f.Circle != HellBook.Pit)
            {
                Walk(f, 10f, dt);
                return;
            }
            switch (f.Circle)
            {
                case 1: Storm(f, dt); break;
                case 2: Mud(f, dt); break;
                case 3:
                    if (f.Lane % 3 == 2)
                    {
                        Walk(f, f.Speed * 0.7f, dt);
                        f.Pose = Beat(f.Time, 3f) ? Pose.CrawlA : Pose.CrawlB;
                    }
                    else
                    {
                        f.Load = 1;
                        Walk(f, f.Speed, dt);
                        f.Pose = Beat(f.Time, 3f) ? Pose.PushA : Pose.PushB;
                    }
                    break;
                case 4: Run(f, dt); break;
                case 5:
                    f.Pose = Pose.Sunk;
                    f.Flip = f.Phase > 3.14f;
                    f.X = f.Home + (Beat(f.Time + f.Phase, 14f) && (int)(f.Time * 0.7f + f.Phase) % 3 == 0 ? 1 : 0);
                    f.Y = _caves.Floor(5, f.Home) + 3 + f.Lane;
                    break;
                case 6:
                    f.Load = 2;
                    Walk(f, (int)(f.Time * 0.4f + f.Phase) % 5 == 0 ? 0f : f.Speed * 0.6f, dt);
                    f.Pose = Beat(f.Time, 2f) ? Pose.CarryA : Pose.CarryB;
                    break;
                case 7: Fight(f, dt); break;
                case 8: Burn(f, dt); break;
            }
            if (f.Hurt > 0f && f.Circle != 1 && f.Circle != 5 && f.Circle != 8)
            {
                f.Pose = Beat(f.Time, 9f) ? Pose.ArmsUpA : Pose.ArmsUpB;
                f.Load = 0;
            }
        }

        private void Fall(Figure f, float dt)
        {
            f.VY = Math.Min(210f, f.VY + 160f * dt);
            f.Y += f.VY * dt;
            f.X += (float)Math.Sin(f.Time * 5f + f.Phase) * 14f * dt;
            f.Pose = Beat(f.Time, 8f) ? Pose.ArmsUpA : Pose.ArmsUpB;
            f.Flip = Beat(f.Time, 3f);
            if (_dice.Chance(dt * 24f))
            {
                AddSpark(f.X, f.Y - 8f, _dice.Range(-10f, 10f), -20f, 0.6f, Pic.Rgb(255, 170, 60), 0);
            }
            float goal = f.Circle == HellBook.Pit ? HellCaves.LakeY - 24 : _caves.Floor(f.Circle, HellCaves.ShaftX) - 46;
            if (f.Y >= goal)
            {
                f.Act = Act.Landing;
                f.Dir = f.Home < HellCaves.ShaftX ? -1 : 1;
                f.VX = f.Dir * _dice.Range(46f, 120f);
                f.VY = -56f;
            }
        }

        private void Land(Figure f, float dt)
        {
            f.VY += 190f * dt;
            f.X += f.VX * dt;
            f.Y += f.VY * dt;
            f.Pose = Beat(f.Time, 8f) ? Pose.ArmsUpA : Pose.ArmsUpB;
            float ground = f.Circle == HellBook.Pit ? HellCaves.LakeY + 4 : _caves.Floor(f.Circle, f.X) + f.Lane;
            bool overShaft = Math.Abs(f.X - HellCaves.ShaftX) < HellCaves.ShaftHalf + 8 && f.Circle != HellBook.Pit;
            if (f.VY > 0f && f.Y >= ground && !overShaft)
            {
                f.Y = ground;
                f.Home = f.X;
                f.Act = Act.Suffer;
                f.Hurt = 1.2f;
                for (int i = 0; i < 12; i++)
                {
                    AddSpark(f.X, f.Y, _dice.Range(-46f, 46f), _dice.Range(-60f, -10f), 0.7f, Pic.Rgb(255, 150, 50), 1);
                }
            }
        }

        private void Rise(Figure f, float dt)
        {
            f.Y -= (26f + f.Time * 60f) * dt;
            f.Pose = Pose.ArmsUpB;
            f.Load = 0;
            f.Solid = Math.Max(0, 256 - (int)(f.Time * 90f));
            if (f.Time > 2.8f)
            {
                f.Gone = true;
            }
        }

        private void Storm(Figure f, float dt)
        {
            float storm = StormX[(int)(f.Home * 7f) % StormX.Length];
            float high = 0.5f + 0.5f * (float)Math.Sin(f.Time * 0.31f + f.Phase * 3f);
            float angle = f.Time * (2.7f - high * 1.1f) + f.Phase;
            float radius = 12f + high * 78f;
            f.X = storm + (float)Math.Cos(angle) * radius + (float)Math.Sin(Clock * 0.5f + storm) * 14f;
            f.Y = _caves.Floor(1, storm) - 4f - high * 78f + (float)Math.Sin(angle) * (3f + high * 7f);
            f.Flip = Math.Sin(angle) > 0;
            f.Lane = f.Lane & 7;
            f.Pose = Beat(f.Time + f.Phase, 5f) ? Pose.ArmsUpA : Pose.ArmsUpB;
            f.Solid = Math.Sin(angle) < 0 ? 140 : f.Soul == null ? 150 : 236;
        }

        private void Mud(Figure f, float dt)
        {
            bool chased = Math.Abs(f.X - CerberusX) < 60f;
            if (chased)
            {
                f.Dir = f.X < CerberusX ? -1 : 1;
                Walk(f, 34f, dt);
                f.Pose = Beat(f.Time, 9f) ? Pose.WalkA : Pose.WalkB;
                return;
            }
            Walk(f, f.Speed * 0.5f, dt);
            f.Pose = Beat(f.Time, 1.6f) ? Pose.CrawlA : Pose.CrawlB;
        }

        private void Run(Figure f, float dt)
        {
            bool fallen = (int)(f.Time * 0.35f + f.Phase * 2f) % 9 == 0;
            f.X += f.Speed * (fallen ? 0.12f : 1f) * dt;
            if (f.X > HellCaves.Width + 10)
            {
                f.X = -10f;
            }
            f.Flip = false;
            f.Y = _caves.Floor(4, f.X) + f.Lane - Jump(f.X);
            f.Pose = fallen ? Beat(f.Time, 4f) ? Pose.CrawlA : Pose.CrawlB : Beat(f.Time, 9f) ? Pose.WalkA : Pose.WalkB;
        }

        /// <summary>How high a runner is while leaping over the shaft.</summary>
        public static float Jump(float x)
        {
            float off = Math.Abs(x - HellCaves.ShaftX) / (HellCaves.ShaftHalf + 12f);
            return off >= 1f ? 0f : (1f - off * off) * 22f;
        }

        private void Fight(Figure f, float dt)
        {
            Figure other = f.Partner;
            int side = f.Side;
            if (other == null || other.Act != Act.Suffer)
            {
                Walk(f, f.Speed * 1.5f, dt);
                f.Pose = Beat(f.Time, 4f) ? Pose.WalkA : Pose.WalkB;
                return;
            }
            float meet = side < 0 ? f.Home : other.Home;
            float swing = (float)Math.Sin(Clock * 3.1f + meet);
            float goal = meet + side * (7f + Math.Max(0f, (float)Math.Sin(Clock * 0.6f + meet * 0.3f)) * 9f);
            float step = Math.Max(-52f * dt, Math.Min(52f * dt, goal - f.X));
            bool there = Math.Abs(goal - f.X) < 6f;
            f.X += step;
            f.Y = _caves.Floor(7, f.X) + (side < 0 ? f.Lane : other.Lane);
            f.Flip = side > 0;
            if (!there)
            {
                f.Pose = Beat(f.Time, 7f) ? Pose.WalkA : Pose.WalkB;
                f.Flip = step < 0f;
                return;
            }
            bool strikes = swing * side > 0.35f;
            if (strikes && f.Pose != Pose.Strike && Math.Abs(f.X - other.X) < 22f)
            {
                AddSpark(meet, f.Y - 7f, _dice.Range(-30f, 30f), _dice.Range(-50f, -10f), 0.35f, Pic.Rgb(255, 226, 140), 1);
                AddSpark(meet, f.Y - 7f, _dice.Range(-30f, 30f), _dice.Range(-40f, 0f), 0.35f, Pic.Rgb(255, 120, 50), 1);
            }
            f.Pose = strikes ? Pose.Strike : Pose.Stand;
        }

        private void Burn(Figure f, float dt)
        {
            f.X += (float)Math.Sin(f.Time * 0.4f + f.Phase) * 5f * dt;
            float off = f.X - HellCaves.ShaftX;
            if (Math.Abs(off) < 84f)
            {
                f.X += Math.Sign(off == 0f ? 1f : off) * 30f * dt;
            }
            f.X = Math.Max(Edge, Math.Min(HellCaves.Width - Edge, f.X));
            f.Y = HellCaves.LakeY + 5 + f.Lane * 5 + (float)Math.Sin(f.Time * 1.7f + f.Phase) * 3f;
            f.Pose = Pose.Sunk;
            f.Flip = Beat(f.Time * 0.5f + f.Phase, 1f);
        }

        private void Move(Warden w, float dt)
        {
            w.Time += dt;
            w.Strike = Math.Max(0f, w.Strike - dt);
            if (w.Hound)
            {
                w.X += w.Speed * dt;
                if (w.X > HellCaves.Width + 20)
                {
                    w.X = -20f;
                }
                w.Y = _caves.Floor(w.Circle, w.X) + 5 - Jump(w.X);
                return;
            }
            if (w.Strike <= 0f && w.Speed > 0f)
            {
                w.X += w.Dir * w.Speed * dt;
            }
            float off = w.X - HellCaves.ShaftX;
            if (w.X < 24 || w.X > HellCaves.Width - 24)
            {
                w.Dir = w.X < 24 ? 1 : -1;
            }
            else if (w.Speed > 0f && Math.Abs(off) < HellCaves.ShaftHalf + 14)
            {
                w.Dir = off < 0 ? -1 : 1;
            }
            if (w.Speed <= 0f)
            {
                w.Dir = off < 0 ? 1 : -1;
            }
            w.Y = _caves.Floor(w.Circle, w.X) + 4;
            if (w.Strike > 0f || !_dice.Chance(dt * 1.6f))
            {
                return;
            }
            foreach (Figure f in All)
            {
                if (f.Circle == w.Circle && f.Act == Act.Suffer && (f.Soul == null || !f.Soul.Demon) && Math.Abs(f.X - (w.X + w.Dir * 14)) < 14f
                    && f.Circle != 1)
                {
                    w.Strike = 0.5f;
                    f.Hurt = 0.9f;
                    for (int i = 0; i < 6; i++)
                    {
                        AddSpark(f.X, f.Y - 7f, _dice.Range(-40f, 40f), _dice.Range(-60f, -10f), 0.5f, Pic.Rgb(255, 110, 60), 1);
                    }
                    break;
                }
            }
        }

        // ---- sparks, snow, rain and ash ----

        public void AddSpark(float x, float y, float vx, float vy, float life, uint color, byte kind)
        {
            Sparks[_nextSpark] = new Spark { X = x, Y = y, VX = vx, VY = vy, Life = life, Full = life, Color = color, Kind = kind };
            _nextSpark = (_nextSpark + 1) % Sparks.Length;
        }

        private void MoveSparks(float dt, int first, int last, float top, float bottom, float left, float right)
        {
            for (int i = 0; i < Sparks.Length; i++)
            {
                if (Sparks[i].Life <= 0f)
                {
                    continue;
                }
                Sparks[i].Life -= dt;
                Sparks[i].X += Sparks[i].VX * dt;
                Sparks[i].Y += Sparks[i].VY * dt;
                if (Sparks[i].Kind == 1)
                {
                    Sparks[i].VY += 150f * dt;
                }
            }
            for (int layer = first; layer <= last; layer++)
            {
                float expected = Weather(layer) * dt * (right - left) / 480f;
                while (expected > 0f)
                {
                    if (_dice.Chance(Math.Min(1f, expected)))
                    {
                        AddWeather(layer, _dice.Range(left, right));
                    }
                    expected -= 1f;
                }
            }
        }

        private static float Weather(int layer)
        {
            switch (layer)
            {
                case 1: return 30f;
                case 2: return 70f;
                case 3: return 14f;
                case 5: return 26f;
                case 7: return 34f;
                case 8: return 46f;
                default: return 8f;
            }
        }

        private void AddWeather(int layer, float x)
        {
            float roof = _caves.Roof(layer, x), floor = _caves.Floor(layer, x);
            switch (layer)
            {
                case 1:
                    AddSpark(x, _dice.Range(roof, floor), _dice.Range(90f, 170f), _dice.Range(-10f, 10f), 0.8f, Pic.Rgb(232, 150, 200), 2);
                    break;
                case 2:
                    AddSpark(x, roof, 12f, 150f, (floor - roof) / 150f, Pic.Rgb(142, 146, 70), 3);
                    break;
                case 3:
                    AddSpark(x, _dice.Range(roof, floor), 0f, _dice.Range(4f, 12f), 1.6f, Pic.Rgb(255, 226, 120), 0);
                    break;
                case 5:
                    AddSpark(x, roof, _dice.Range(-14f, 14f), _dice.Range(16f, 28f), 4f, Pic.Rgb(226, 246, 255), 4);
                    break;
                case 7:
                case 8:
                    AddSpark(x, floor, _dice.Range(-8f, 8f), _dice.Range(-46f, -18f), _dice.Range(1f, 2.4f), Pic.Rgb(255, _dice.Range(110, 200), 50), 0);
                    break;
                default:
                    AddSpark(x, floor, _dice.Range(-5f, 5f), _dice.Range(-22f, -9f), _dice.Range(1.5f, 3f), Pic.Rgb(230, 110, 60), 0);
                    break;
            }
        }
    }
}
