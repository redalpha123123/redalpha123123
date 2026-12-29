using System;
using System.Collections.Generic;

namespace HellBelow
{
    /// <summary>The colours of the bars, lists and buttons on one of the two screens.</summary>
    internal sealed class Look
    {
        public uint White;
        public uint Soft;
        public uint Accent;
        public uint Ink;
        public uint Board;
        public uint Edge;
        /// <summary>Behind a tab that is open, and behind one the mouse is over.</summary>
        public uint Active;
        public uint Over;
        /// <summary>Behind a button on the card and a row in the list while the mouse is over them.</summary>
        public uint Hot;
        public uint Row;
    }

    /// <summary>One line on the card of a soul.</summary>
    internal struct Line
    {
        public string Text;
        public uint Color;
    }

    /// <summary>
    /// What the screens of Hell and Heaven have in common: the camera, the mouse, the lists, the soul card and the buttons.
    /// It paints into a plain picture and knows nothing about the game, so it can be looked at and tested outside of it.
    /// </summary>
    internal abstract class SoulScene
    {
        protected enum Panel
        {
            None,
            Best,
            Newest
        }

        private struct Button
        {
            public int X;
            public int Y;
            public int W;
            public int H;
            public Action Click;

            public bool Has(int x, int y)
            {
                return x >= X && x < X + W && y >= Y && y < Y + H;
            }
        }

        protected static readonly uint Red = Pic.Rgb(255, 92, 60);
        protected static readonly uint Green = Pic.Rgb(150, 224, 120);

        /// <summary>Looks up a text by its key.</summary>
        public Func<string, string> Text = key => key;
        public Action OnClose;
        public Action OnClick;
        /// <summary>The way over to the other screen.</summary>
        public Action OnOther;
        public Action<Soul> OnPardon;

        public Pic Screen { get; private set; }
        public Soul Selected { get; private set; }
        public float CamX;
        public float CamY;

        protected readonly Look Look;
        protected HellBook Book = new HellBook();
        protected double Now;
        protected float Clock;
        protected Figure Hover;
        protected readonly int[] Counts = new int[HellBook.CircleCount];

        private float _syncIn;
        /// <summary>The camera goes to this soul as soon as it is on the screen.</summary>
        private Soul _goTo;
        private float _speedY;
        private float _speedX;
        private float _goalY = -1f;
        private int _mouseX = -1;
        private int _mouseY = -1;
        private bool _dragging;
        private bool _pressed;
        private float _dragged;
        private Panel _panel = Panel.None;
        private readonly List<Button> _buttons = new List<Button>();
        private List<Soul> _list = new List<Soul>();
        private int _listScroll;

        protected SoulScene(Look look)
        {
            Look = look;
        }

        // ---- what each of the two has to bring ----

        /// <summary>The first half of the keys of all texts that differ: hell_screen or heaven_screen.</summary>
        protected abstract string Keys { get; }
        protected abstract int LandW { get; }
        protected abstract int LandH { get; }
        /// <summary>The land is painted.</summary>
        public abstract bool Ready { get; }
        /// <summary>Paints a piece of the land. Give it one call per frame until Ready is true.</summary>
        public abstract void Prepare();
        /// <summary>Everybody on the screen. Null before the first picture.</summary>
        protected abstract List<Figure> Crowd { get; }
        protected abstract void MakeActors();
        protected abstract void Sync();
        protected abstract void Animate(float dt);
        /// <summary>Paints the land and everybody in it.</summary>
        protected abstract void Paint(int camX, int camY);
        protected abstract float StartY { get; }
        protected abstract int LayerAt(float y);
        protected abstract float MiddleOf(int layer);
        /// <summary>The colour that stands for one circle or one part of Heaven.</summary>
        protected abstract uint Tint(int layer);
        protected abstract void Emblem(int layer, int cx, int cy, uint c);
        /// <summary>The places that have a button on the left, from top to bottom.</summary>
        protected abstract int[] Places { get; }
        protected abstract string PlaceName(int layer);
        protected virtual bool HasSouls(int layer)
        {
            return true;
        }
        /// <summary>Numbers in the bar at the top, next to the number of souls.</summary>
        protected abstract void Numbers(int x);
        /// <summary>What to say about a soul in one line, below the name.</summary>
        protected abstract string Summary(Soul soul);
        protected abstract string CardTitle { get; }
        /// <summary>A line below the home town, or null.</summary>
        protected abstract string Remark(Soul soul);
        protected abstract List<Line> Story(Soul soul);
        protected abstract string NoStory { get; }
        /// <summary>The end of the card with its buttons.</summary>
        protected abstract void Foot(Soul soul, int x, int y, int inner);
        protected abstract void Body(Soul soul, Pic small);
        protected abstract void Loading(string text);

        /// <summary>Lets go of everything big. The next opening paints the land again.</summary>
        public virtual void Drop()
        {
            Selected = null;
            Hover = null;
        }

        // ---- opening ----

        /// <summary>The open card or list covers this many pixels on the right.</summary>
        protected int CardWidth => Math.Min(176, Screen.W / 2);

        public void Open(HellBook book, double now)
        {
            Book = book;
            Now = now;
            Selected = null;
            _panel = Panel.None;
            Hover = null;
            _syncIn = 0f;
            CamY = Screen == null ? 0f : StartY;
            _goalY = -1f;
            _speedX = _speedY = 0f;
            _pressed = _dragging = false;
            if (Screen != null)
            {
                CamX = LandW / 2f - Screen.W / 2f;
            }
        }

        public void Resize(int w, int h)
        {
            if (Screen != null && Screen.W == w && Screen.H == h)
            {
                return;
            }
            Screen = new Pic(w, h);
            CamX = LandW / 2f - w / 2f;
            Resized();
        }

        protected virtual void Resized()
        {
        }

        // ---- time ----

        public void Update(float dt, double now)
        {
            Now = now;
            Clock += dt;
            if (!Ready || Screen == null)
            {
                return;
            }
            if (Crowd == null)
            {
                MakeActors();
            }
            _syncIn -= dt;
            if (_syncIn <= 0f)
            {
                _syncIn = 0.7f;
                if (Selected != null && !Book.Souls.Contains(Selected))
                {
                    Selected = null;
                }
                Sync();
                Book.CountAll(Counts);
                Center();
                if (_panel != Panel.None)
                {
                    Fill();
                }
            }
            if (!_dragging)
            {
                CamX += _speedX * dt;
                CamY += _speedY * dt;
                float slow = (float)Math.Exp(-dt * 6f);
                _speedX *= slow;
                _speedY *= slow;
            }
            if (_goalY >= 0f)
            {
                CamY += (_goalY - CamY) * Math.Min(1f, dt * 6f);
                if (Math.Abs(_goalY - CamY) < 1f)
                {
                    _goalY = -1f;
                }
            }
            ClampCamera();
            Animate(dt);
        }

        private void ClampCamera()
        {
            float maxX = LandW - Screen.W, maxY = LandH - Screen.H;
            CamX = maxX <= 0f ? maxX / 2f : Math.Max(0f, Math.Min(maxX, CamX));
            CamY = maxY <= 0f ? maxY / 2f : Math.Max(0f, Math.Min(maxY, CamY));
        }

        public void GoTo(int layer)
        {
            _goalY = Math.Max(0f, MiddleOf(layer) - Screen.H / 2f);
            _goalY = Math.Min(Math.Max(0f, LandH - Screen.H), _goalY);
            _speedY = 0f;
        }

        public void Select(Soul soul)
        {
            Selected = soul;
            _goTo = soul;
            _syncIn = 0f;
            if (soul != null)
            {
                GoTo(soul.Circle);
            }
        }

        private void Center()
        {
            if (_goTo == null)
            {
                return;
            }
            foreach (Figure figure in Crowd)
            {
                if (figure.Soul == _goTo)
                {
                    CamX = figure.X - (Screen.W - CardWidth) / 2f;
                    break;
                }
            }
            _goTo = null;
        }

        // ---- mouse ----

        /// <summary>Mouse position in picture pixels, whether the left button is held, and the wheel.</summary>
        public void Mouse(int x, int y, bool held, float wheel, float dt)
        {
            if (Screen == null)
            {
                return;
            }
            int movedX = x - _mouseX, movedY = y - _mouseY;
            _mouseX = x;
            _mouseY = y;
            if (Math.Abs(wheel) > 0.001f)
            {
                if (_panel != Panel.None && Selected == null && x >= Screen.W - CardWidth)
                {
                    _listScroll = Math.Max(0, _listScroll - Math.Sign(wheel) * 3);
                }
                else
                {
                    _goalY = -1f;
                    _speedY = Math.Max(-900f, Math.Min(900f, _speedY - Math.Sign(wheel) * 260f));
                }
            }
            if (held && !_pressed)
            {
                _pressed = true;
                _dragged = 0f;
                _dragging = !OverPanel(x, y);
            }
            else if (held)
            {
                _dragged += Math.Abs(movedX) + Math.Abs(movedY);
                if (_dragging && _dragged > 3f)
                {
                    _goalY = -1f;
                    CamX -= movedX;
                    CamY -= movedY;
                    float keep = dt > 0f ? 1f / dt : 0f;
                    _speedX = _speedX * 0.6f - movedX * keep * 0.4f;
                    _speedY = _speedY * 0.6f - movedY * keep * 0.4f;
                }
            }
            else if (_pressed)
            {
                _pressed = false;
                _dragging = false;
                if (_dragged <= 3f)
                {
                    _speedX = _speedY = 0f;
                    Click(x, y);
                }
            }
        }

        private bool OverPanel(int x, int y)
        {
            foreach (Button button in _buttons)
            {
                if (button.Has(x, y))
                {
                    return true;
                }
            }
            return (Selected != null || _panel != Panel.None) && x >= Screen.W - CardWidth;
        }

        private void Click(int x, int y)
        {
            foreach (Button button in _buttons)
            {
                if (button.Has(x, y))
                {
                    OnClick?.Invoke();
                    button.Click?.Invoke();
                    return;
                }
            }
            if (OverPanel(x, y))
            {
                return;
            }
            if (Hover != null && Hover.Soul != null)
            {
                OnClick?.Invoke();
                Selected = Hover.Soul;
                return;
            }
            Selected = null;
        }

        /// <summary>One step back: closes the card, then the list. False when there is nothing left to close.</summary>
        public bool Back()
        {
            if (Selected != null)
            {
                Selected = null;
                return true;
            }
            if (_panel != Panel.None)
            {
                _panel = Panel.None;
                return true;
            }
            return false;
        }

        private void Toggle(Panel panel)
        {
            _panel = _panel == panel && Selected == null ? Panel.None : panel;
            Selected = null;
            _listScroll = 0;
            Fill();
        }

        private void Fill()
        {
            _list = _panel == Panel.Best ? Book.Best(100) : Book.Newest(100);
        }

        /// <summary>Call this from Paint, once the camera is known and before the figures are drawn.</summary>
        protected void FindHover(int camX, int camY)
        {
            Hover = null;
            if (_mouseX < 0 || _pressed && _dragged > 3f || OverPanelLast())
            {
                return;
            }
            float best = 15f;
            foreach (Figure figure in Crowd)
            {
                float dx = figure.X - camX - _mouseX, dy = figure.Y - 7f - camY - _mouseY;
                float distance = Math.Abs(dx) + Math.Abs(dy);
                if (distance < best)
                {
                    best = distance;
                    Hover = figure;
                }
            }
        }

        private bool OverPanelLast()
        {
            return (Selected != null || _panel != Panel.None) && _mouseX >= Screen.W - CardWidth || _mouseX < 24 || _mouseY < 14;
        }

        // ---- picture ----

        public void Render()
        {
            if (Screen == null)
            {
                return;
            }
            _buttons.Clear();
            if (!Ready || Crowd == null)
            {
                Loading(Text(Keys + "_loading") + new string('.', 1 + (int)(Clock * 3f) % 3));
                return;
            }
            Paint((int)Math.Round(CamX), (int)Math.Round(CamY));
            Interface((int)Math.Round(CamY));
        }

        /// <summary>The small arrow above the soul whose card is open.</summary>
        protected void Arrow(int cx, int top)
        {
            Screen.Fill(cx - 3, top - 3, 7, 1, Look.Accent);
            Screen.Fill(cx - 2, top - 2, 5, 1, Look.Accent);
            Screen.Fill(cx - 1, top - 1, 3, 1, Look.Accent);
            Screen.Fill(cx, top, 1, 1, Look.Accent);
        }

        // ---- lists, card and buttons ----

        private void Interface(int camY)
        {
            int current = LayerAt(camY + Screen.H / 2f);
            Screen.FillBlend(0, 0, Screen.W, 13, Look.Ink, 190);
            Screen.Fill(0, 13, Screen.W, 1, Look.Edge);
            int x = PixelFont.Write(Screen, Text(Keys + "_title").ToUpperInvariant(), 6, 3, Look.Accent) + 8;
            x = PixelFont.Write(Screen, Replace("hell_screen_souls", Big(Book.Count)), x, 3, Look.White) + 8;
            if (Screen.W >= 420)
            {
                Numbers(x);
            }
            int right = Screen.W - 5;
            right = Tab("X", right, false, () => OnClose?.Invoke()) - 5;
            if (OnOther != null)
            {
                right = Tab(Text(Keys + "_other"), right, false, () => OnOther()) - 5;
            }
            right = Tab(Text("hell_screen_newest"), right, _panel == Panel.Newest && Selected == null, () => Toggle(Panel.Newest)) - 5;
            Tab(Text(Keys + "_best"), right, _panel == Panel.Best && Selected == null, () => Toggle(Panel.Best));

            for (int i = 0; i < Places.Length; i++)
            {
                int place = Places[i], y = 20 + i * 17;
                bool here = place == current;
                bool over = _mouseX >= 3 && _mouseX < 21 && _mouseY >= y && _mouseY < y + 15;
                Screen.FillBlend(3, y, 18, 15, Look.Ink, 200);
                Screen.Frame(3, y, 18, 15, here ? Look.White : over ? Look.Accent : Pic.Mix(Tint(place), Look.Ink, 90));
                Emblem(place, 12, y + 7, here || over ? Look.White : Tint(place));
                _buttons.Add(new Button { X = 3, Y = y, W = 18, H = 15, Click = () => GoTo(place) });
                if (over || here)
                {
                    string text = HasSouls(place) ? PlaceName(place) + "  " + Big(Counts[place]) : PlaceName(place);
                    int width = PixelFont.Width(text);
                    Screen.FillBlend(23, y + 2, width + 6, 11, Look.Ink, 190);
                    PixelFont.Write(Screen, text, 26, y + 4, here ? Look.White : Look.Accent);
                }
            }
            if (Selected != null)
            {
                Card(Selected);
            }
            else if (_panel != Panel.None)
            {
                List();
            }
            if (Book.Count == 0)
            {
                PixelFont.Center(Screen, Text(Keys + "_empty"), Screen.W / 2, Screen.H - 34, Look.White, Look.Ink);
                PixelFont.Center(Screen, Text(Keys + "_empty_2"), Screen.W / 2, Screen.H - 23, Look.Soft, Look.Ink);
            }
            else if (Clock < 14f || Selected == null && _panel == Panel.None && Hover == null)
            {
                string hint = Text("hell_screen_hint");
                Screen.FillBlend(4, Screen.H - 13, PixelFont.Width(hint) + 6, 11, Look.Ink, 150);
                PixelFont.Write(Screen, hint, 7, Screen.H - 11, Look.Soft);
            }
            if (Hover != null)
            {
                HoverTip();
            }
        }

        private int Tab(string text, int right, bool active, Action click)
        {
            int width = PixelFont.Width(text) + 8, x = right - width;
            bool over = _mouseX >= x && _mouseX < right && _mouseY >= 0 && _mouseY < 13;
            Screen.Fill(x, 1, width, 11, active ? Look.Active : over ? Look.Over : Look.Board);
            Screen.Frame(x, 1, width, 11, active || over ? Look.Accent : Look.Edge);
            PixelFont.Write(Screen, text, x + 4, 3, active || over ? Look.White : Look.Soft);
            _buttons.Add(new Button { X = x, Y = 0, W = width, H = 13, Click = click });
            return x;
        }

        private void HoverTip()
        {
            Figure f = Hover;
            string name = f.Soul == null ? Text("hell_screen_nameless") : FullName(f.Soul);
            string second = f.Soul == null ? PlaceName(f.Circle) : Summary(f.Soul);
            int width = Math.Max(PixelFont.Width(name), PixelFont.Width(second)) + 8;
            int x = Math.Max(2, Math.Min(Screen.W - width - 2, _mouseX + 10)), y = Math.Max(16, Math.Min(Screen.H - 26, _mouseY - 24));
            Screen.FillBlend(x, y, width, 23, Look.Ink, 214);
            Screen.Frame(x, y, width, 23, Look.Edge);
            PixelFont.Write(Screen, name, x + 4, y + 3, Look.White);
            PixelFont.Write(Screen, second, x + 4, y + 13, Look.Accent);
        }

        private string FullName(Soul soul)
        {
            string name = soul.Name.Length == 0 ? Text("hell_screen_unknown") : soul.Name;
            return soul.Rank == Rank.King ? Replace(soul.Female ? "hell_rank_queen" : "hell_rank_king", name) : name;
        }

        protected string Replace(string key, string value)
        {
            return Text(key).Replace("{0}", value);
        }

        protected static string Big(long number)
        {
            string digits = number.ToString();
            for (int i = digits.Length - 3; i > 0; i -= 3)
            {
                digits = digits.Insert(i, ",");
            }
            return digits;
        }

        private void Sheet(int x, int width)
        {
            Screen.FillBlend(x, 14, width, Screen.H - 14, Look.Board, 236);
            Screen.Fill(x, 14, 1, Screen.H - 14, Look.Edge);
            Screen.Fill(x + 1, 14, 1, Screen.H - 14, Look.Ink);
        }

        private void List()
        {
            int width = CardWidth, x = Screen.W - width;
            Sheet(x, width);
            PixelFont.Write(Screen, Text(_panel == Panel.Best ? Keys + "_best_long" : "hell_list_newest"), x + 7, 19, Look.Accent);
            const int row = 21;
            int rows = Math.Max(1, (Screen.H - 34) / row);
            _listScroll = Math.Max(0, Math.Min(_listScroll, _list.Count - rows));
            for (int i = 0; i < rows && i + _listScroll < _list.Count; i++)
            {
                Soul soul = _list[i + _listScroll];
                int y = 32 + i * row;
                bool over = _mouseX > x && _mouseY >= y && _mouseY < y + row - 1;
                Screen.FillBlend(x + 4, y, width - 8, row - 1, over ? Look.Row : Look.Ink, over ? 170 : 90);
                uint tint = Tint(soul.Circle);
                Screen.Fill(x + 4, y, 2, row - 1, tint);
                PixelFont.Write(Screen, PixelFont.Fit((_panel == Panel.Best ? i + _listScroll + 1 + ". " : string.Empty) + FullName(soul), width - 20), x + 10, y + 2, Look.White);
                PixelFont.Write(Screen, PixelFont.Fit(Summary(soul), width - 20), x + 10, y + 11, tint);
                _buttons.Add(new Button { X = x + 4, Y = y, W = width - 8, H = row - 1, Click = () => Select(soul) });
            }
            if (_list.Count > rows)
            {
                int track = rows * row, knob = Math.Max(8, track * rows / _list.Count);
                Screen.Fill(Screen.W - 3, 32 + (track - knob) * _listScroll / Math.Max(1, _list.Count - rows), 2, knob, Look.Edge);
            }
            if (_list.Count == 0)
            {
                Paragraph(Text(Keys + "_empty"), x + 7, 36, width - 14, Look.Soft);
            }
        }

        private void Card(Soul soul)
        {
            int width = CardWidth, x = Screen.W - width, y = 20, inner = width - 14;
            Sheet(x, width);
            // the portrait, twice as big
            Screen.Fill(x + 7, y, 37, 45, Look.Ink);
            Screen.Frame(x + 7, y, 37, 45, Tint(soul.Circle));
            Portrait(soul, x + 8, y + 1);
            int tx = x + 50, tw = width - 57;
            int ty = y;
            foreach (string line in PixelFont.Wrap(FullName(soul), tw))
            {
                if (ty > y + 18)
                {
                    break;
                }
                PixelFont.Write(Screen, PixelFont.Fit(line, tw), tx, ty, Look.White);
                ty += 9;
            }
            string from = soul.City.Length > 0 && soul.Kingdom.Length > 0 && soul.City != soul.Kingdom ? soul.City + ", " + soul.Kingdom
                : soul.Kingdom.Length > 0 ? soul.Kingdom : soul.City;
            if (from.Length > 0)
            {
                PixelFont.Write(Screen, PixelFont.Fit(from, tw), tx, ty, Look.Soft);
                ty += 9;
            }
            string remark = Remark(soul);
            if (remark != null)
            {
                PixelFont.Write(Screen, PixelFont.Fit(remark, tw), tx, ty, RemarkColor);
            }
            y += 50;
            string death = Text("hell_card_died").Replace("{0}", soul.Age.ToString()).Replace("{1}", ((int)(soul.DiedAt / HellBook.SecondsPerYear) + 1).ToString());
            y = Paragraph(death, x + 7, y, inner, Look.Soft);
            string cause = soul.Killer.Length > 0 ? Replace("hell_card_killer", soul.Killer) : Text("hell_cause_" + soul.Cause);
            y = Paragraph(cause, x + 7, y, inner, Look.Soft) + 3;

            Screen.Fill(x + 7, y, inner, 1, Look.Edge);
            y += 4;
            PixelFont.Write(Screen, Text(CardTitle), x + 7, y, Look.Accent);
            if (soul.Points >= 1f)
            {
                string points = Math.Floor(soul.Points).ToString();
                PixelFont.Write(Screen, points, x + 7 + inner - PixelFont.Width(points), y, Look.Accent);
            }
            y += 11;
            int bottom = Screen.H - 62;
            List<Line> story = Story(soul);
            int shown = 0;
            if (story.Count == 0)
            {
                Paragraph(Text(NoStory), x + 7, y, inner, Look.White);
            }
            foreach (Line line in story)
            {
                if (y + 9 > bottom)
                {
                    PixelFont.Write(Screen, Replace("hell_card_more", (story.Count - shown).ToString()), x + 7, y, Look.Soft);
                    break;
                }
                Screen.Fill(x + 8, y + 2, 3, 3, line.Color);
                PixelFont.Write(Screen, PixelFont.Fit(line.Text, inner - 8), x + 15, y, Look.White);
                y += 9;
                shown++;
            }

            int by = Screen.H - 56;
            Screen.Fill(x + 7, by, inner, 1, Look.Edge);
            Foot(soul, x + 7, by + 4, inner);
        }

        protected virtual uint RemarkColor => Look.Accent;

        protected int Paragraph(string text, int x, int y, int width, uint color)
        {
            foreach (string line in PixelFont.Wrap(text, width))
            {
                PixelFont.Write(Screen, line, x, y, color);
                y += 9;
            }
            return y;
        }

        /// <summary>A button on the card.</summary>
        protected void Action(string key, int x, int y, int width, uint color, Action click)
        {
            bool over = _mouseX >= x && _mouseX < x + width && _mouseY >= y && _mouseY < y + 13;
            Screen.Fill(x, y, width, 13, over ? Look.Hot : Look.Ink);
            Screen.Frame(x, y, width, 13, over ? Look.White : Pic.Mix(color, Look.Ink, 90));
            string text = PixelFont.Fit(Text(key), width - 4);
            PixelFont.Write(Screen, text, x + (width - PixelFont.Width(text)) / 2, y + 3, over ? Look.White : color);
            _buttons.Add(new Button { X = x, Y = y, W = width, H = 13, Click = click });
        }

        protected void Deselect()
        {
            Selected = null;
        }

        private void Portrait(Soul soul, int x, int y)
        {
            var small = new Pic(17, 21);
            Body(soul, small);
            const int scale = 2;
            for (int yy = 0; yy < 43; yy++)
            {
                for (int xx = 0; xx < 35; xx++)
                {
                    Screen.Set(x + xx, y + yy, small.P[Math.Min(small.H - 1, yy / scale) * small.W + Math.Min(small.W - 1, xx / scale)]);
                }
            }
        }

        protected static string TraitKey(string trait)
        {
            return trait[0] == '@' ? "hell_way_" + trait.Substring(1) : "hell_trait_" + trait;
        }
    }
}
