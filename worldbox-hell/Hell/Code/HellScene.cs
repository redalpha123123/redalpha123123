using System;
using System.Collections.Generic;

namespace HellBelow
{
    /// <summary>
    /// The whole Hell screen: draws the caves with everybody in them, the lists and the soul card, and answers the mouse.
    /// It paints into a plain picture and knows nothing about the game, so it can be looked at and tested outside of it.
    /// </summary>
    internal sealed class HellScene
    {
        private enum Panel
        {
            None,
            Worst,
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

        private static readonly uint White = Pic.Rgb(250, 236, 214);
        private static readonly uint Soft = Pic.Rgb(206, 178, 156);
        private static readonly uint Fire = Pic.Rgb(255, 172, 66);
        private static readonly uint Red = Pic.Rgb(255, 92, 60);
        private static readonly uint Green = Pic.Rgb(150, 224, 120);
        private static readonly uint Ink = Pic.Rgb(22, 6, 8);
        private static readonly uint Board = Pic.Rgb(38, 14, 18);
        private static readonly uint Edge = Pic.Rgb(150, 66, 40);

        /// <summary>Looks up a text by its key.</summary>
        public Func<string, string> Text = key => key;
        public Action OnClose;
        public Action<Soul> OnPardon;
        public Action<Soul> OnFreeDemon;
        public Action<Soul> OnMoreYears;
        public Action OnClick;

        public Pic Screen { get; private set; }
        public Soul Selected { get; private set; }
        public float CamX;
        public float CamY;
        public bool Ready => _caves != null && _caves.Done;

        private HellBook _book = new HellBook();
        private double _now;
        private HellCaves _caves;
        private HellFigures _figures;
        private float _syncIn;
        private float _speedY;
        private float _speedX;
        private float _goalY = -1f;
        private float _time;
        private int _mouseX = -1;
        private int _mouseY = -1;
        private bool _dragging;
        private bool _pressed;
        private float _dragged;
        private Figure _hover;
        private Panel _panel = Panel.None;
        private readonly List<Button> _buttons = new List<Button>();
        private readonly int[] _counts = new int[HellBook.CircleCount];
        private int _forever;
        private List<Soul> _list = new List<Soul>();
        private int _listScroll;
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

        /// <summary>The open card or list covers this many pixels on the right.</summary>
        private int CardWidth => Math.Min(176, Screen.W / 2);

        public void Open(HellBook book, double now)
        {
            _book = book;
            _now = now;
            Selected = null;
            _panel = Panel.None;
            _hover = null;
            _syncIn = 0f;
            CamY = 0f;
            _goalY = -1f;
            _speedX = _speedY = 0f;
            if (Screen != null)
            {
                CamX = HellCaves.Width / 2f - Screen.W / 2f;
            }
        }

        /// <summary>Lets go of everything big. The next opening paints Hell again.</summary>
        public void Drop()
        {
            _caves = null;
            _figures = null;
            Selected = null;
            _hover = null;
        }

        public void Resize(int w, int h)
        {
            if (Screen != null && Screen.W == w && Screen.H == h)
            {
                return;
            }
            Screen = new Pic(w, h);
            CamX = HellCaves.Width / 2f - w / 2f;
            _shadeX = Shade(w, 90);
            _shadeY = Shade(h, 40);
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

        /// <summary>Paints a piece of the land. Give it one call per frame until Ready is true.</summary>
        public void Prepare()
        {
            if (_caves == null)
            {
                _caves = new HellCaves();
                return;
            }
            if (!_caves.Done)
            {
                _caves.PaintNext();
                return;
            }
        }

        private void MakeActors()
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

        // ---- time ----

        public void Update(float dt, double now)
        {
            _now = now;
            _time += dt;
            if (!Ready || Screen == null)
            {
                return;
            }
            if (_figures == null)
            {
                MakeActors();
            }
            _syncIn -= dt;
            if (_syncIn <= 0f)
            {
                _syncIn = 0.7f;
                _figures.Sync(_book, now);
                _book.CountAll(_counts);
                _forever = _book.CountForever();
                if (Selected != null && !_book.Souls.Contains(Selected))
                {
                    Selected = null;
                }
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
            _figures.Update(dt, CamY, CamY + Screen.H, CamX, CamX + Screen.W);
            _roar -= dt;
            if (_roar < -9f)
            {
                _roar = 1.6f;
            }
        }

        private void ClampCamera()
        {
            float maxX = HellCaves.Width - Screen.W, maxY = HellCaves.Height - Screen.H;
            CamX = maxX <= 0f ? maxX / 2f : Math.Max(0f, Math.Min(maxX, CamX));
            CamY = maxY <= 0f ? maxY / 2f : Math.Max(0f, Math.Min(maxY, CamY));
        }

        public void GoTo(int circle)
        {
            _goalY = Math.Max(0f, HellCaves.TopOf(circle) + HellCaves.HeightOf(circle) / 2f - Screen.H / 2f);
            _goalY = Math.Min(Math.Max(0f, HellCaves.Height - Screen.H), _goalY);
            _speedY = 0f;
        }

        public void Select(Soul soul)
        {
            Selected = soul;
            if (soul == null || _figures == null)
            {
                return;
            }
            GoTo(soul.Circle);
            foreach (Figure figure in _figures.All)
            {
                if (figure.Soul == soul)
                {
                    CamX = figure.X - (Screen.W - CardWidth) / 2f;
                    break;
                }
            }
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
            if (_hover != null && _hover.Soul != null)
            {
                OnClick?.Invoke();
                Selected = _hover.Soul;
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
            _list = _panel == Panel.Worst ? _book.Worst(100) : _book.Newest(100);
        }

        // ---- picture ----

        public void Render()
        {
            if (Screen == null)
            {
                return;
            }
            _buttons.Clear();
            if (!Ready || _figures == null)
            {
                Screen.Fill(0, 0, Screen.W, Screen.H, Pic.Rgb(10, 3, 5));
                string dots = new string('.', 1 + (int)(_time * 3f) % 3);
                PixelFont.Center(Screen, Text("hell_screen_loading") + dots, Screen.W / 2, Screen.H / 2 - 8, Fire, Ink, 2);
                return;
            }
            int camX = (int)Math.Round(CamX), camY = (int)Math.Round(CamY);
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
            Interface(camX, camY);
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
            int drop = (int)(_time * 74f);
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
            int flicker = 82 + (int)(12.0 * Math.Sin(_time * 7.0 + layer)) + (int)(8.0 * Math.Sin(_time * 17.3 + layer * 2));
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
                int sway = (_caves.Noise(x + i * 5, (int)(_time * 190f) + i * 11) - 128) / 50 * i / 5;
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
                float middle = x + (float)Math.Sin(_time * 1.1f + x + up * 3.4f) * (3f + up * 13f) - camX;
                float half = 4f + up * up * 46f + 10f * up;
                int left = (int)(middle - half), right = (int)(middle + half);
                for (int sx = left; sx <= right; sx++)
                {
                    float side = (sx - middle) / half;
                    float around = (float)Math.Asin(Math.Max(-1f, Math.Min(1f, side)));
                    // bands wind up the funnel, and the front turns against the back
                    float front = (float)Math.Sin(around * 1.6f - _time * 8f + high * 0.42f);
                    int rough = _caves.Noise((int)(around * 60f - _time * 210f), high * 5) - 128;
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
            int roof = _caves.Roof(3, x), floor = _caves.Floor(3, x), drop = (int)(_time * 60f);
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
            int frame = _roar > 0f ? (_time * 9f % 2f < 1f ? 2 : 3) : Math.Sin(_time * 1.3f) > 0.0 ? 1 : 0;
            Pic pic = _devil[frame];
            int breath = (int)(Math.Sin(_time * 1.3f) * 2.0);
            Screen.Glow(_big, HellCaves.ShaftX - camX, HellCaves.LakeY - 40 - camY, flicker + 40);
            Screen.Draw(pic, HellCaves.ShaftX - pic.W / 2 - camX, HellCaves.LakeY - 122 + breath - camY);
            if (_roar > 0f)
            {
                int spread = (int)((1.6f - _roar) * 60f);
                Screen.Glow(_lamp, HellCaves.ShaftX - camX, HellCaves.LakeY - 62 + breath - camY, 150);
                _figures.AddSpark(HellCaves.ShaftX, HellCaves.LakeY - 62, (float)Math.Sin(_time * 31f) * (20f + spread), 30f + spread * 0.4f, 0.8f,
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
            int flow = (int)(_time * 9f), rise = (int)(_time * 13f);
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

        private void FindHover(int camX, int camY)
        {
            _hover = null;
            if (_mouseX < 0 || _pressed && _dragged > 3f || OverPanelLast())
            {
                return;
            }
            float best = 15f;
            foreach (Figure figure in _figures.All)
            {
                float dx = figure.X - camX - _mouseX, dy = figure.Y - 7f - camY - _mouseY;
                float distance = Math.Abs(dx) + Math.Abs(dy);
                if (distance < best)
                {
                    best = distance;
                    _hover = figure;
                }
            }
        }

        private bool OverPanelLast()
        {
            return (Selected != null || _panel != Panel.None) && _mouseX >= Screen.W - CardWidth || _mouseX < 24 || _mouseY < 14;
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
                Pic dog = _cerberus[(int)(_time * 4f) & 1];
                Screen.Draw(dog, (int)_figures.CerberusX - dog.W / 2 - camX, _caves.Floor(2, _figures.CerberusX) + 6 - dog.H - camY,
                    _figures.CerberusDir < 0, 0u, 0, 256);
            }
            foreach (Figure figure in _figures.All)
            {
                bool moving = figure.Act == Act.Falling || figure.Act == Act.Landing || figure.Act == Act.Rising;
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
            if (figure.Act == Act.Rising)
            {
                int strength = Math.Max(0, 110 - (int)(figure.Time * 38f));
                Screen.FillBlend(x - 1, Math.Max(0, y - 90), body.W + 2, 90 + body.H, Pic.Rgb(255, 246, 206), strength);
            }
            int solid = figure.Solid;
            bool chosen = figure.Soul != null && figure.Soul == Selected;
            if (chosen || figure == _hover)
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
                int bob = (int)(Math.Sin(_time * 6f) * 2.0), cx = x + body.W / 2, top = y - 7 + bob - (figure.Load == 2 ? 11 : 0);
                Screen.Fill(cx - 3, top - 3, 7, 1, Fire);
                Screen.Fill(cx - 2, top - 2, 5, 1, Fire);
                Screen.Fill(cx - 1, top - 1, 3, 1, Fire);
                Screen.Fill(cx, top, 1, 1, Fire);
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

        private void Interface(int camX, int camY)
        {
            int current = HellCaves.LayerAt(camY + Screen.H / 2f);
            Screen.FillBlend(0, 0, Screen.W, 13, Ink, 190);
            Screen.Fill(0, 13, Screen.W, 1, Edge);
            int x = PixelFont.Write(Screen, Text("hell_screen_title").ToUpperInvariant(), 6, 3, Fire) + 8;
            x = PixelFont.Write(Screen, Replace("hell_screen_souls", Big(_book.Count)), x, 3, White) + 8;
            if (Screen.W >= 420)
            {
                x = PixelFont.Write(Screen, Replace("hell_screen_eternal", Big(_forever)), x, 3, Soft) + 8;
                PixelFont.Write(Screen, Replace("hell_screen_released", Big(_book.Released)), x, 3, Soft);
            }
            int right = Screen.W - 5;
            right = Tab("X", right, false, () => OnClose?.Invoke()) - 5;
            right = Tab(Text("hell_screen_newest"), right, _panel == Panel.Newest && Selected == null, () => Toggle(Panel.Newest)) - 5;
            Tab(Text("hell_screen_worst"), right, _panel == Panel.Worst && Selected == null, () => Toggle(Panel.Worst));

            for (int circle = 1; circle < HellCaves.Layers; circle++)
            {
                int y = 20 + (circle - 1) * 17;
                bool here = circle == current;
                bool over = _mouseX >= 3 && _mouseX < 21 && _mouseY >= y && _mouseY < y + 15;
                Mood mood = HellCaves.Moods[circle];
                Screen.FillBlend(3, y, 18, 15, Ink, 200);
                Screen.Frame(3, y, 18, 15, here ? White : over ? Fire : Pic.Mix(mood.Rim, Ink, 90));
                Emblem(circle, 12, y + 7, here || over ? White : mood.Rim);
                int target = circle;
                _buttons.Add(new Button { X = 3, Y = y, W = 18, H = 15, Click = () => GoTo(target) });
                if (over || here)
                {
                    string text = Text("hell_circle_" + circle) + "  " + Big(_counts[circle]);
                    int width = PixelFont.Width(text);
                    Screen.FillBlend(23, y + 2, width + 6, 11, Ink, 190);
                    PixelFont.Write(Screen, text, 26, y + 4, here ? White : Fire);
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
            if (_book.Count == 0)
            {
                PixelFont.Center(Screen, Text("hell_screen_empty"), Screen.W / 2, Screen.H - 34, White, Ink);
                PixelFont.Center(Screen, Text("hell_screen_empty_2"), Screen.W / 2, Screen.H - 23, Soft, Ink);
            }
            else if (_time < 14f || Selected == null && _panel == Panel.None && _hover == null)
            {
                string hint = Text("hell_screen_hint");
                Screen.FillBlend(4, Screen.H - 13, PixelFont.Width(hint) + 6, 11, Ink, 150);
                PixelFont.Write(Screen, hint, 7, Screen.H - 11, Soft);
            }
            if (_hover != null)
            {
                HoverTip();
            }
        }

        private int Tab(string text, int right, bool active, Action click)
        {
            int width = PixelFont.Width(text) + 8, x = right - width;
            bool over = _mouseX >= x && _mouseX < right && _mouseY >= 0 && _mouseY < 13;
            Screen.Fill(x, 1, width, 11, active ? Pic.Rgb(120, 40, 28) : over ? Pic.Rgb(92, 34, 28) : Board);
            Screen.Frame(x, 1, width, 11, active || over ? Fire : Edge);
            PixelFont.Write(Screen, text, x + 4, 3, active || over ? White : Soft);
            _buttons.Add(new Button { X = x, Y = 0, W = width, H = 13, Click = click });
            return x;
        }

        private void Emblem(int circle, int cx, int cy, uint c)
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

        private void HoverTip()
        {
            Figure f = _hover;
            string name = f.Soul == null ? Text("hell_screen_nameless") : FullName(f.Soul);
            string second = f.Soul == null ? Text("hell_circle_" + f.Circle) : Charges(f.Soul).Count > 0
                ? Text("hell_circle_" + (1 + (int)f.Soul.Worst)) + ", " + Years(f.Soul) : Years(f.Soul);
            int width = Math.Max(PixelFont.Width(name), PixelFont.Width(second)) + 8;
            int x = Math.Max(2, Math.Min(Screen.W - width - 2, _mouseX + 10)), y = Math.Max(16, Math.Min(Screen.H - 26, _mouseY - 24));
            Screen.FillBlend(x, y, width, 23, Ink, 214);
            Screen.Frame(x, y, width, 23, Edge);
            PixelFont.Write(Screen, name, x + 4, y + 3, White);
            PixelFont.Write(Screen, second, x + 4, y + 13, Fire);
        }

        private string FullName(Soul soul)
        {
            string name = soul.Name.Length == 0 ? Text("hell_screen_unknown") : soul.Name;
            return soul.Rank == Rank.King ? Replace(soul.Female ? "hell_rank_queen" : "hell_rank_king", name) : name;
        }

        private string Years(Soul soul)
        {
            return soul.Eternal ? Text("hell_card_ever") : Replace("hell_card_left", soul.YearsLeft(_now).ToString());
        }

        private string Replace(string key, string value)
        {
            return Text(key).Replace("{0}", value);
        }

        private static string Big(long number)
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
            Screen.FillBlend(x, 14, width, Screen.H - 14, Board, 236);
            Screen.Fill(x, 14, 1, Screen.H - 14, Edge);
            Screen.Fill(x + 1, 14, 1, Screen.H - 14, Ink);
        }

        private void List()
        {
            int width = CardWidth, x = Screen.W - width;
            Sheet(x, width);
            PixelFont.Write(Screen, Text(_panel == Panel.Worst ? "hell_list_worst" : "hell_list_newest"), x + 7, 19, Fire);
            const int row = 21;
            int rows = Math.Max(1, (Screen.H - 34) / row);
            _listScroll = Math.Max(0, Math.Min(_listScroll, _list.Count - rows));
            for (int i = 0; i < rows && i + _listScroll < _list.Count; i++)
            {
                Soul soul = _list[i + _listScroll];
                int y = 32 + i * row;
                bool over = _mouseX > x && _mouseY >= y && _mouseY < y + row - 1;
                Screen.FillBlend(x + 4, y, width - 8, row - 1, over ? Pic.Rgb(120, 46, 30) : Ink, over ? 170 : 90);
                uint tint = HellCaves.Moods[soul.Circle].Rim;
                Screen.Fill(x + 4, y, 2, row - 1, tint);
                PixelFont.Write(Screen, PixelFont.Fit((_panel == Panel.Worst ? i + _listScroll + 1 + ". " : string.Empty) + FullName(soul), width - 20), x + 10, y + 2, White);
                PixelFont.Write(Screen, PixelFont.Fit(Text("hell_circle_" + (1 + (int)soul.Worst)) + ", " + Years(soul), width - 20), x + 10, y + 11, tint);
                _buttons.Add(new Button { X = x + 4, Y = y, W = width - 8, H = row - 1, Click = () => Select(soul) });
            }
            if (_list.Count > rows)
            {
                int track = rows * row, knob = Math.Max(8, track * rows / _list.Count);
                Screen.Fill(Screen.W - 3, 32 + (track - knob) * _listScroll / Math.Max(1, _list.Count - rows), 2, knob, Edge);
            }
            if (_list.Count == 0)
            {
                Paragraph(Text("hell_screen_empty"), x + 7, 36, width - 14, Soft);
            }
        }

        private void Card(Soul soul)
        {
            int width = CardWidth, x = Screen.W - width, y = 20, inner = width - 14;
            Sheet(x, width);
            Mood mood = HellCaves.Moods[soul.Circle];
            // portrait, three times as big
            Screen.Fill(x + 7, y, 37, 45, Ink);
            Screen.Frame(x + 7, y, 37, 45, mood.Rim);
            Portrait(soul, x + 8, y + 1);
            int tx = x + 50, tw = width - 57;
            int ty = y;
            foreach (string line in PixelFont.Wrap(FullName(soul), tw))
            {
                if (ty > y + 18)
                {
                    break;
                }
                PixelFont.Write(Screen, PixelFont.Fit(line, tw), tx, ty, White);
                ty += 9;
            }
            string from = soul.City.Length > 0 && soul.Kingdom.Length > 0 && soul.City != soul.Kingdom ? soul.City + ", " + soul.Kingdom
                : soul.Kingdom.Length > 0 ? soul.Kingdom : soul.City;
            if (from.Length > 0)
            {
                PixelFont.Write(Screen, PixelFont.Fit(from, tw), tx, ty, Soft);
                ty += 9;
            }
            if (soul.Demon)
            {
                PixelFont.Write(Screen, PixelFont.Fit(Text("hell_card_demon"), tw), tx, ty, Red);
                ty += 9;
            }
            else if (soul.Fugitive)
            {
                PixelFont.Write(Screen, PixelFont.Fit(Text("hell_card_fugitive"), tw), tx, ty, Red);
                ty += 9;
            }
            y += 50;
            string death = Text("hell_card_died").Replace("{0}", soul.Age.ToString()).Replace("{1}", ((int)(soul.DiedAt / HellBook.SecondsPerYear) + 1).ToString());
            y = Paragraph(death, x + 7, y, inner, Soft);
            string cause = soul.Killer.Length > 0 ? Replace("hell_card_killer", soul.Killer) : Text("hell_cause_" + soul.Cause);
            y = Paragraph(cause, x + 7, y, inner, Soft) + 3;

            Screen.Fill(x + 7, y, inner, 1, Edge);
            y += 4;
            PixelFont.Write(Screen, Text("hell_card_sins"), x + 7, y, Fire);
            string points = Math.Floor(soul.Points).ToString();
            PixelFont.Write(Screen, points, x + 7 + inner - PixelFont.Width(points), y, Fire);
            y += 11;
            int bottom = Screen.H - 62;
            List<Charge> charges = Charges(soul);
            int shown = 0;
            if (charges.Count == 0)
            {
                y = Paragraph(Text("hell_card_no_sins"), x + 7, y, inner, White);
            }
            foreach (Charge charge in charges)
            {
                if (y + 9 > bottom)
                {
                    PixelFont.Write(Screen, Replace("hell_card_more", (charges.Count - shown).ToString()), x + 7, y, Soft);
                    y += 9;
                    break;
                }
                string text = charge.Trait == null ? Text("hell_deed_" + (int)charge.Deed) : Text(TraitKey(charge.Trait));
                if (charge.Times > 1)
                {
                    text += " x" + charge.Times;
                }
                Screen.Fill(x + 8, y + 2, 3, 3, HellCaves.Moods[(int)charge.Sin + 1].Rim);
                PixelFont.Write(Screen, PixelFont.Fit(text, inner - 8), x + 15, y, White);
                y += 9;
                shown++;
            }

            int by = Screen.H - 56;
            Screen.Fill(x + 7, by, inner, 1, Edge);
            by += 4;
            PixelFont.Write(Screen, PixelFont.Fit(soul.Eternal ? Text("hell_card_forever") : Years(soul), inner), x + 7, by, soul.Eternal ? Red : White);
            by += 10;
            Screen.Fill(x + 7, by, inner, 4, Ink);
            int served = soul.Eternal ? inner : (int)(inner * Math.Min(1f, soul.YearsServed(_now) / Math.Max(1, soul.SentenceYears)));
            Screen.Fill(x + 7, by, served, 4, soul.Eternal ? Pic.Rgb(150, 24, 24) : Fire);
            by += 8;
            int half = (inner - 4) / 2;
            Action("hell_card_pardon", x + 7, by, half, Green, () => OnPardon?.Invoke(soul));
            Action("hell_card_free", x + 11 + half, by, inner - half - 4, Red, () => OnFreeDemon?.Invoke(soul));
            by += 15;
            if (!soul.Eternal)
            {
                Action("hell_card_years", x + 7, by, half, Fire, () => OnMoreYears?.Invoke(soul));
            }
            Action("hell_card_back", soul.Eternal ? x + 7 : x + 11 + half, by, soul.Eternal ? inner : inner - half - 4, Soft, () => Selected = null);
        }

        private static string TraitKey(string trait)
        {
            return trait[0] == '@' ? "hell_way_" + trait.Substring(1) : "hell_trait_" + trait;
        }

        private int Paragraph(string text, int x, int y, int width, uint color)
        {
            foreach (string line in PixelFont.Wrap(text, width))
            {
                PixelFont.Write(Screen, line, x, y, color);
                y += 9;
            }
            return y;
        }

        private void Action(string key, int x, int y, int width, uint color, Action click)
        {
            bool over = _mouseX >= x && _mouseX < x + width && _mouseY >= y && _mouseY < y + 13;
            Screen.Fill(x, y, width, 13, over ? Pic.Rgb(104, 40, 28) : Ink);
            Screen.Frame(x, y, width, 13, over ? White : Pic.Mix(color, Ink, 90));
            string text = PixelFont.Fit(Text(key), width - 4);
            PixelFont.Write(Screen, text, x + (width - PixelFont.Width(text)) / 2, y + 3, over ? White : color);
            _buttons.Add(new Button { X = x, Y = y, W = width, H = 13, Click = click });
        }

        private void Portrait(Soul soul, int x, int y)
        {
            var small = new Pic(17, 18);
            Mood mood = HellCaves.Moods[soul.Circle];
            for (int i = 0; i < small.H; i++)
            {
                small.Fill(0, i, small.W, 1, Pic.Mix(mood.Top, mood.Bottom, i * 200 / small.H));
            }
            if (soul.Demon)
            {
                HellArt.Demon((int)(_time * 2f)).Paint(small, 0, 1, false, HellArt.DemonColors(Pic.Mix(Pic.Rgb(150, 26, 60), soul.Cloth, 70)));
            }
            else
            {
                Stencil body = HellArt.Of((int)(_time * 2f) % 5 == 4 ? Pose.ArmsUpB : Pose.Stand);
                body.Paint(small, 4, 4, false, HellArt.SoulColors(soul.Skin, soul.Hair, soul.Cloth, mood.Tint, 24));
                HellArt.Hat(small, soul.Rank, body, 4, 4, false, 256);
            }
            const int scale = 2;
            int left = x + (35 - small.W * scale) / 2, top = y + (43 - small.H * scale) / 2;
            Screen.Fill(x, y, 35, 43, mood.Top);
            for (int yy = 0; yy < small.H; yy++)
            {
                for (int xx = 0; xx < small.W; xx++)
                {
                    Screen.Fill(left + xx * scale, top + yy * scale, scale, scale, small.P[yy * small.W + xx]);
                }
            }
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
