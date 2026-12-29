using System;
using System.Collections.Generic;

namespace HellBelow
{
    /// <summary>What somebody in Heaven holds in their hands.</summary>
    internal static class Toy
    {
        public const int Swing = 3;
        public const int Kite = 4;
        public const int Balloon = 5;
        public const int Harp = 6;
        public const int Basket = 7;
    }

    /// <summary>An angel who was never a person: a guard at the gate or a singer around the light.</summary>
    internal sealed class Angel
    {
        public int Layer;
        public bool Trumpet;
        public float X;
        public float Y;
        public float Home;
        public float Time;
        public float Speed;
        public bool Flip;
    }

    internal sealed class Dove
    {
        public float X;
        public float Y;
        public float Speed;
        public float Time;
    }

    /// <summary>Moves everybody in Heaven. Only the parts near the camera are kept busy.</summary>
    internal sealed class HeavenFigures : SoulCrowd
    {
        /// <summary>After this many years a good soul has grown big wings.</summary>
        public const int AngelYears = 100;
        private const int Edge = 18;

        public readonly List<Angel> Angels = new List<Angel>();
        public readonly List<Dove> Doves = new List<Dove>();
        public float Clock;
        private readonly HeavenLand _land;

        public HeavenFigures(HeavenLand land) : base(HeavenLand.Light, 7007)
        {
            _land = land;
            for (int side = -1; side <= 1; side += 2)
            {
                Angels.Add(new Angel { Layer = 0, Trumpet = true, Home = HeavenLand.BeamX + side * 112, Flip = side > 0, Time = side });
                Angels.Add(new Angel { Layer = 3, Home = HeavenLand.BeamX + side * 210, Time = _dice.Range(0f, 9f), Speed = 0.32f });
            }
            for (int i = 0; i < 12; i++)
            {
                Angels.Add(new Angel { Layer = HeavenLand.Light, Home = i, Time = i * 0.5236f, Speed = i % 2 == 0 ? 0.22f : -0.17f, Trumpet = i % 3 == 0 });
            }
            for (int i = 0; i < 12; i++)
            {
                int layer = i % 4;
                Doves.Add(new Dove
                {
                    X = _dice.Range(0f, HeavenLand.Width),
                    Y = HeavenLand.TopOf(layer) + _dice.Range(34f, 100f),
                    Speed = _dice.Range(24f, 46f) * (_dice.Chance(0.5f) ? 1f : -1f),
                    Time = _dice.Range(0f, 5f)
                });
            }
        }

        protected override void Add(Soul soul, int circle, bool arriving)
        {
            var figure = new Figure
            {
                Soul = soul,
                Circle = circle,
                Phase = _dice.Range(0f, 6.28f),
                Lane = _dice.Int(8),
                Time = _dice.Range(0f, 10f)
            };
            Dress(figure);
            Settle(figure);
            if (arriving)
            {
                figure.Act = Act.Arrive;
                figure.X = HeavenLand.BeamX + _dice.Range(-12f, 12f);
                figure.Y = HeavenLand.Height + 20f + _dice.Range(0f, 160f);
                figure.VY = -70f;
            }
            All.Add(figure);
        }

        protected override void Dress(Figure f)
        {
            Soul soul = f.Soul;
            f.Solid = soul == null ? 190 : 256;
            f.Colors = soul == null ? HeavenArt.RobeColors(Pic.Rgb(236, 220, 214), Pic.Rgb(200, 190, 196), Pic.Rgb(210, 216, 240), (Grace)f.Circle)
                : HeavenArt.RobeColors(soul.Skin, soul.Hair, soul.Cloth, (Grace)f.Circle);
        }

        protected override void Settle(Figure f)
        {
            f.Act = Act.Stay;
            f.Side = 0;
            f.Home = _dice.Range(Edge + 8f, HeavenLand.Width - Edge - 8f);
            f.X = f.Home;
            f.Dir = _dice.Chance(0.5f) ? 1 : -1;
            f.Speed = f.Circle == (int)Grace.Innocent ? _dice.Range(26f, 44f) : _dice.Range(8f, 15f);
            f.High = _dice.Range(16f, 78f);
            f.Y = _land.Floor(f.Circle, f.X) + f.Lane;
        }

        /// <summary>Puts children on free swings, and lets the good find somebody to talk to.</summary>
        protected override void Synced()
        {
            var taken = new bool[HeavenLand.Swings.Length + 1];
            Figure waiting = null;
            foreach (Figure f in All)
            {
                int years = f.Soul == null ? 40 : f.Soul.YearsThere(Now);
                f.Wings = f.Circle == (int)Grace.Chosen || years >= AngelYears && f.Circle == (int)Grace.Good ? 2 : f.Circle == (int)Grace.Good || years >= 25 ? 1 : 0;
                if (f.Circle == (int)Grace.Innocent && f.Side > 0 && f.Act != Act.Leave)
                {
                    taken[f.Side] = true;
                }
                if (f.Circle != (int)Grace.Good)
                {
                    continue;
                }
                f.Partner = null;
                if (f.Act != Act.Stay || Role(f, 6) != 1)
                {
                    continue;
                }
                if (waiting == null)
                {
                    waiting = f;
                    continue;
                }
                waiting.Partner = f;
                waiting.Side = -1;
                f.Partner = waiting;
                f.Side = 1;
                waiting = null;
            }
            foreach (Figure f in All)
            {
                if (f.Circle != (int)Grace.Innocent || f.Side > 0 || f.Act != Act.Stay)
                {
                    continue;
                }
                int free = Array.IndexOf(taken, false, 1);
                if (free < 0)
                {
                    break;
                }
                f.Side = free;
                taken[free] = true;
            }
        }

        /// <summary>What somebody likes to do. It stays the same as long as they are on the screen.</summary>
        private static int Role(Figure f, int roles)
        {
            return (int)(f.Phase * 1000f) % roles;
        }

        public void Update(float dt, float viewTop, float viewBottom, float viewLeft, float viewRight)
        {
            Clock += dt;
            int last = HeavenLand.LayerAt(viewTop), first = HeavenLand.LayerAt(viewBottom);
            foreach (Figure f in All)
            {
                if (f.Act != Act.Stay || f.Circle >= first && f.Circle <= last)
                {
                    Move(f, dt);
                }
            }
            foreach (Angel angel in Angels)
            {
                Move(angel, dt);
            }
            foreach (Dove dove in Doves)
            {
                dove.Time += dt;
                dove.X += dove.Speed * dt;
                if (dove.X < -30f || dove.X > HeavenLand.Width + 30f)
                {
                    dove.Speed = -dove.Speed;
                    dove.X += dove.Speed * dt * 2f;
                }
            }
            MoveSparks(dt);
            Weather(dt, first, last, viewLeft, viewRight);
        }

        private void Move(Angel angel, float dt)
        {
            angel.Time += dt;
            float t = angel.Time;
            if (angel.Layer == HeavenLand.Light)
            {
                float turn = t * angel.Speed + angel.Home * 0.5236f, wide = angel.Home % 2 == 0 ? 104f : 176f;
                angel.X = HeavenLand.BeamX + (float)Math.Cos(turn) * wide;
                angel.Y = HeavenLand.LightY + 10f + (float)Math.Sin(turn) * wide * 0.32f + (float)Math.Sin(t * 1.4f) * 3f;
                angel.Flip = Math.Sin(turn) * angel.Speed > 0f;
            }
            else if (angel.Layer == 0)
            {
                angel.X = angel.Home;
                angel.Y = _land.Floor(0, angel.Home) - 8f + (float)Math.Sin(t * 1.8f) * 3f;
            }
            else
            {
                angel.X = angel.Home + (float)Math.Sin(t * angel.Speed) * 110f;
                angel.Y = _land.Floor(3, angel.Home) - 84f + (float)Math.Sin(t * angel.Speed * 2f) * 18f;
                angel.Flip = Math.Cos(t * angel.Speed) < 0f;
            }
        }

        private static bool Beat(float time, float perSecond)
        {
            return ((int)(time * perSecond) & 1) == 0;
        }

        private void Walk(Figure f, float speed, float dt)
        {
            f.X += f.Dir * speed * dt;
            if (f.X < Edge || f.X > HeavenLand.Width - Edge)
            {
                f.Dir = f.X < Edge ? 1 : -1;
                f.X = Math.Max(Edge, Math.Min(HeavenLand.Width - Edge, f.X));
            }
            f.Y = _land.Floor(f.Circle, f.X) + f.Lane;
            f.Flip = f.Dir < 0;
        }

        private void Move(Figure f, float dt)
        {
            f.Time += dt;
            f.Load = 0;
            switch (f.Act)
            {
                case Act.Arrive: Arrive(f, dt); return;
                case Act.Land: Land(f, dt); return;
                case Act.Leave: Leave(f, dt); return;
            }
            switch (f.Circle)
            {
                case (int)Grace.Innocent: Play(f, dt); break;
                case (int)Grace.Good: Live(f, dt); break;
                default: Shine(f, dt); break;
            }
        }

        private void Arrive(Figure f, float dt)
        {
            f.VY = Math.Max(-150f, f.VY - 60f * dt);
            f.Y += f.VY * dt;
            f.X += (float)Math.Sin(f.Time * 2.4f + f.Phase) * 12f * dt;
            f.Pose = Pose.ArmsUpB;
            f.Flip = false;
            if (_dice.Chance(dt * 26f))
            {
                AddSpark(f.X + _dice.Range(-5f, 5f), f.Y, _dice.Range(-8f, 8f), 14f, 1.1f, HeavenArt.Bright, 0);
            }
            if (f.Y <= _land.Floor(f.Circle, HeavenLand.BeamX) - 54f)
            {
                f.Act = Act.Land;
                f.Dir = f.Home < HeavenLand.BeamX ? -1 : 1;
                f.VX = f.Dir * _dice.Range(26f, 74f);
                f.VY = -26f;
            }
        }

        private void Land(Figure f, float dt)
        {
            f.VY = Math.Min(24f, f.VY + 26f * dt);
            f.X += f.VX * dt;
            f.Y += f.VY * dt;
            f.Pose = Pose.ArmsUpB;
            f.Flip = f.Dir < 0;
            float ground = _land.Floor(f.Circle, f.X) + f.Lane;
            if (f.Y < ground)
            {
                return;
            }
            f.Y = ground;
            f.Home = f.X;
            f.Act = Act.Stay;
            for (int i = 0; i < 16; i++)
            {
                AddSpark(f.X, f.Y - 5f, _dice.Range(-34f, 34f), _dice.Range(-44f, -6f), 1f, i % 2 == 0 ? HeavenArt.Gold : HeavenArt.Bright, 0);
            }
        }

        /// <summary>Back to the world below.</summary>
        private void Leave(Figure f, float dt)
        {
            f.Y += (18f + f.Time * 50f) * dt;
            f.Pose = Pose.ArmsUpB;
            f.Solid = Math.Max(0, 256 - (int)(f.Time * 90f));
            f.Gone = f.Time > 2.8f;
        }

        private void Play(Figure f, float dt)
        {
            if (f.Side > 0)
            {
                f.Load = Toy.Swing;
                f.Pose = Pose.CrawlA;
                int x = HeavenLand.Swings[f.Side - 1];
                float angle = (float)Math.Sin(Clock * 2.1f + f.Phase) * 0.8f;
                f.X = x + (float)Math.Sin(angle) * 34f;
                f.Y = _land.Floor(1, x) - 45f + (float)Math.Cos(angle) * 34f + 5f;
                f.Flip = false;
                return;
            }
            switch (Role(f, 9))
            {
                case 3:
                    f.Load = Toy.Kite;
                    Walk(f, (int)(f.Time * 0.3f + f.Phase) % 3 == 0 ? 0f : f.Speed * 0.5f, dt);
                    f.Pose = Pose.ArmsUpA;
                    break;
                case 4:
                    f.Load = Toy.Balloon;
                    Walk(f, f.Speed * 0.4f, dt);
                    f.Pose = Beat(f.Time, 5f) ? Pose.WalkA : Pose.WalkB;
                    break;
                case 5:
                case 6:
                    float hop = Math.Max(0f, (float)Math.Sin(f.Time * 5f + f.Phase));
                    f.Y = _land.Floor(1, f.X) + f.Lane - hop * 8f;
                    f.Pose = hop > 0.05f ? Pose.ArmsUpA : Pose.Stand;
                    f.Flip = f.Phase > 3f;
                    break;
                case 7:
                    f.Y = _land.Floor(1, f.X) + f.Lane;
                    f.Pose = Pose.CrawlA;
                    f.Flip = f.Phase > 3f;
                    break;
                default:
                    if (_dice.Chance(dt * 0.25f))
                    {
                        f.Dir = -f.Dir;
                    }
                    Walk(f, f.Speed, dt);
                    f.Pose = Beat(f.Time, 7f) ? Pose.WalkA : Pose.WalkB;
                    break;
            }
        }

        private void Live(Figure f, float dt)
        {
            if (f.Wings == 2 && Role(f, 2) == 0)
            {
                Fly(f, dt, 0.5f);
                return;
            }
            switch (Role(f, 6))
            {
                case 1:
                    Talk(f, dt);
                    break;
                case 2:
                    // brings in the harvest
                    f.Load = Toy.Basket;
                    Walk(f, f.Speed * 0.7f, dt);
                    f.Pose = Beat(f.Time, 2.4f) ? Pose.CarryA : Pose.CarryB;
                    break;
                case 3:
                    f.Y = _land.Floor(2, f.X) + f.Lane;
                    f.Pose = Beat(f.Time + f.Phase, 1.1f) ? Pose.Strike : Pose.Stand;
                    f.Flip = f.Phase > 3f;
                    break;
                default:
                    bool rests = (int)(f.Time * 0.25f + f.Phase) % 3 == 0;
                    Walk(f, rests ? 0f : f.Speed, dt);
                    f.Pose = rests ? Pose.Stand : Beat(f.Time, 3f) ? Pose.WalkA : Pose.WalkB;
                    break;
            }
        }

        private void Talk(Figure f, float dt)
        {
            Figure other = f.Partner;
            if (other == null || other.Act != Act.Stay)
            {
                Walk(f, f.Speed, dt);
                f.Pose = Beat(f.Time, 3f) ? Pose.WalkA : Pose.WalkB;
                return;
            }
            float goal = (f.Side < 0 ? f.Home : other.Home) + f.Side * 7f;
            float step = Math.Max(-26f * dt, Math.Min(26f * dt, goal - f.X));
            f.X += step;
            f.Y = _land.Floor(2, f.X) + (f.Side < 0 ? f.Lane : other.Lane);
            if (Math.Abs(goal - f.X) > 1f)
            {
                f.Flip = step < 0f;
                f.Pose = Beat(f.Time, 5f) ? Pose.WalkA : Pose.WalkB;
                return;
            }
            f.Flip = f.Side > 0;
            bool speaks = ((int)(Clock * 0.7f + f.Home) & 1) == 0 == f.Side < 0;
            f.Pose = speaks && Beat(f.Time, 3f) ? Pose.ArmsUpB : Pose.Stand;
            if (speaks && _dice.Chance(dt * 0.5f))
            {
                AddSpark(f.X, f.Y - 15f, 0f, -9f, 1.6f, Pic.Rgb(255, 96, 128), 6);
            }
        }

        private void Shine(Figure f, float dt)
        {
            int role = Role(f, 5);
            if (role == 1)
            {
                f.Load = Toy.Harp;
                f.Y = _land.Floor(3, f.X) + f.Lane;
                f.Pose = Pose.Stand;
                f.Flip = f.Phase > 3f;
                if (_dice.Chance(dt * 0.7f))
                {
                    AddSpark(f.X + (f.Flip ? -7f : 7f), f.Y - 12f, _dice.Range(-5f, 5f), -14f, 1.8f, Pic.Rgb(150, 96, 40), 7);
                }
                return;
            }
            if (role == 2)
            {
                bool rests = (int)(f.Time * 0.2f + f.Phase) % 3 == 0;
                Walk(f, rests ? 0f : f.Speed * 0.8f, dt);
                f.Pose = rests ? Pose.Stand : Beat(f.Time, 2.4f) ? Pose.WalkA : Pose.WalkB;
                return;
            }
            Fly(f, dt, 1f);
        }

        /// <summary>A slow, wide loop through the air.</summary>
        private void Fly(Figure f, float dt, float high)
        {
            float turn = f.Time * 0.35f + f.Phase;
            float wide = Math.Min(70f, Math.Min(f.Home - Edge, HeavenLand.Width - Edge - f.Home));
            f.X = f.Home + (float)Math.Sin(turn) * wide;
            f.Y = _land.Floor(f.Circle, f.Home) - 8f - f.High * high + (float)Math.Sin(turn * 2f) * 12f * high;
            f.Flip = Math.Cos(turn) < 0f;
            f.Pose = Pose.Stand;
        }

        // ---- petals, seeds and golden dust ----

        private void Weather(float dt, int first, int last, float left, float right)
        {
            for (int layer = first; layer <= last; layer++)
            {
                float expected = (layer == 1 ? 12f : layer == 2 ? 7f : 14f) * dt * (right - left) / 480f;
                if (_dice.Chance(Math.Min(1f, expected)))
                {
                    AddWeather(layer, _dice.Range(left, right));
                }
            }
            if (_dice.Chance(dt * 9f))
            {
                float x = HeavenLand.BeamX + _dice.Range(-20f, 20f);
                AddSpark(x, _dice.Range(HeavenLand.TopOf(last), HeavenLand.TopOf(first) + HeavenLand.HeightOf(first)), 0f, _dice.Range(-46f, -24f), 2.4f, HeavenArt.Bright, 0);
            }
        }

        private void AddWeather(int layer, float x)
        {
            float top = HeavenLand.TopOf(layer), floor = _land.Floor(layer, x);
            switch (layer)
            {
                case 1:
                    AddSpark(x, _dice.Range(top + 30f, floor - 30f), _dice.Range(6f, 18f), _dice.Range(9f, 18f), 5f, _dice.Chance(0.5f) ? Pic.Rgb(255, 150, 190) : Pic.Rgb(255, 214, 230), 5);
                    break;
                case 2:
                    AddSpark(x, _dice.Range(top + 60f, floor), _dice.Range(8f, 20f), _dice.Range(-6f, 4f), 4f, Pic.Rgb(255, 246, 190), 5);
                    break;
                default:
                    AddSpark(x, _dice.Range(top + 20f, floor), _dice.Range(-3f, 3f), _dice.Range(-12f, -4f), 2.4f, layer == 0 ? Pic.Rgb(255, 250, 220) : HeavenArt.Gold, 0);
                    break;
            }
        }
    }
}
