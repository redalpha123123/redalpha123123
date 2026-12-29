using System;
using System.Collections.Generic;

namespace HellBelow
{
    internal enum Act
    {
        Arrive,
        Land,
        Stay,
        Leave
    }

    /// <summary>One soul on the screen of Hell or Heaven and what it is doing there.</summary>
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
        /// <summary>Wears the look of a demon.</summary>
        public bool Demon;
        public Pose Pose;
        public bool Flip;
        /// <summary>0 to 256. The dead are a little see-through.</summary>
        public int Solid = 226;
        /// <summary>In Hell 1 pushes a golden boulder and 2 carries a stone. Heaven has its own things to hold.</summary>
        public int Load;
        /// <summary>In Heaven: 0 without wings, 1 with small ones, 2 for an angel. And how high they fly.</summary>
        public int Wings;
        public float High;
        /// <summary>Whom this soul fights with in the circle of wrath, and on which side it stands.</summary>
        public Figure Partner;
        public int Side;
        public bool Gone;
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

    /// <summary>What the souls of Hell and Heaven have in common: who of them is shown, and the sparks around them.</summary>
    internal abstract class SoulCrowd
    {
        private const int MostNamed = 110;
        private const int MostNameless = 36;

        public readonly List<Figure> All = new List<Figure>();
        public readonly Spark[] Sparks = new Spark[420];
        protected Dice _dice;
        protected double Now;
        private readonly int _layers;
        private int _nextSpark;
        private bool _first = true;

        protected SoulCrowd(int layers, int seed)
        {
            _layers = layers;
            _dice = new Dice(seed);
        }

        /// <summary>Puts somebody new on the screen. Nobody for the soul means a soul without a name.</summary>
        protected abstract void Add(Soul soul, int circle, bool arriving);
        /// <summary>Gives a soul its colours, also when it has become a demon or its name is forgotten.</summary>
        protected abstract void Dress(Figure f);
        /// <summary>Gives a soul its place.</summary>
        protected abstract void Settle(Figure f);
        /// <summary>Called when everybody who belongs on the screen is there.</summary>
        protected abstract void Synced();

        /// <summary>Makes the crowd on the screen match the book.</summary>
        /// <param name="selected">The soul whose card is open. It is always there. May be null.</param>
        public void Sync(HellBook book, double now, Soul selected)
        {
            Now = now;
            var wanted = new HashSet<Soul>();
            var perCircle = new int[_layers];
            if (selected != null && book.Souls.Contains(selected))
            {
                wanted.Add(selected);
                perCircle[selected.Circle]++;
            }
            foreach (Soul soul in book.Newest(60))
            {
                if (perCircle[soul.Circle] < 20 && wanted.Add(soul))
                {
                    perCircle[soul.Circle]++;
                }
            }
            // Whoever is there already stays, so that nobody blinks out when somebody new comes.
            List<Soul> known = book.Top(HellBook.MostSouls);
            var shown = new HashSet<Soul>();
            foreach (Figure figure in All)
            {
                if (figure.Soul != null)
                {
                    shown.Add(figure.Soul);
                }
            }
            foreach (Soul soul in known)
            {
                if (shown.Contains(soul) && perCircle[soul.Circle] < MostNamed && wanted.Add(soul))
                {
                    perCircle[soul.Circle]++;
                }
            }
            foreach (Soul soul in known)
            {
                if (perCircle[soul.Circle] < MostNamed && wanted.Add(soul))
                {
                    perCircle[soul.Circle]++;
                }
            }
            var nameless = new int[_layers];
            for (int i = All.Count - 1; i >= 0; i--)
            {
                Figure figure = All[i];
                if (figure.Gone)
                {
                    All.RemoveAt(i);
                    continue;
                }
                if (figure.Act == Act.Leave)
                {
                    continue;
                }
                if (figure.Soul != null && figure.Soul.Forgotten)
                {
                    // Only the name is gone. Nobody has left.
                    figure.Soul = null;
                    Dress(figure);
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
                        figure.Act = Act.Leave;
                        figure.Time = 0f;
                    }
                    continue;
                }
                if (figure.Circle != figure.Soul.Circle)
                {
                    figure.Circle = figure.Soul.Circle;
                    Settle(figure);
                }
                if (figure.Soul.Demon != figure.Demon)
                {
                    Dress(figure);
                }
                figure.Load = 0;
            }
            bool added = false;
            foreach (Soul soul in wanted)
            {
                Add(soul, soul.Circle, !_first && now - soul.DiedAt < 90.0);
                added = true;
            }
            for (int circle = 1; circle < _layers; circle++)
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
            Synced();
        }

        // ---- sparks ----

        public void AddSpark(float x, float y, float vx, float vy, float life, uint color, byte kind)
        {
            Sparks[_nextSpark] = new Spark { X = x, Y = y, VX = vx, VY = vy, Life = life, Full = life, Color = color, Kind = kind };
            _nextSpark = (_nextSpark + 1) % Sparks.Length;
        }

        protected void MoveSparks(float dt)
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
        }
    }
}
