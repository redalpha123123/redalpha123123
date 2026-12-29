using System;
using HellBelow;

/// <summary>Paints the icons of the mod. Written to PNG files by "dotnet run --project tests -- icons Hell".</summary>
internal static class Icons
{
    public static readonly string[] Names = { "hell", "enter", "weigh", "drag", "forgive", "gate", "judgement", "options", "sin", "fate", "heaven", "choose", "raise", "undying", "undying_people", "angel" };

    private static readonly uint Line = Pic.Rgb(28, 10, 14);
    private static readonly uint Red = Pic.Rgb(206, 44, 34);
    private static readonly uint DarkRed = Pic.Rgb(130, 22, 24);
    private static readonly uint Orange = Pic.Rgb(255, 132, 36);
    private static readonly uint Yellow = Pic.Rgb(255, 214, 92);
    private static readonly uint Bone = Pic.Rgb(238, 224, 196);
    private static readonly uint Gold = Pic.Rgb(240, 186, 62);
    private static readonly uint DarkGold = Pic.Rgb(168, 112, 32);
    private static readonly uint Sky = Pic.Rgb(190, 232, 255);
    private static readonly uint White = Pic.Rgb(255, 255, 255);
    private static readonly uint Cloud = Pic.Rgb(206, 220, 246);
    private static readonly uint Stone = Pic.Rgb(104, 88, 98);

    public static Pic Paint(string name)
    {
        var pic = new Pic(32, 32);
        switch (name)
        {
            case "hell": DevilHead(pic, 16, 18); break;
            case "enter": Eye(pic); break;
            case "weigh": Scales(pic); break;
            case "drag": Hand(pic); break;
            case "forgive": Halo(pic); break;
            case "gate": Gate(pic); break;
            case "judgement": Hammer(pic); break;
            case "options": Gear(pic); break;
            case "sin": Fire(pic, 16, 28, 1f); break;
            case "fate": Skull(pic, 16, 14); break;
            case "heaven": Heaven(pic); break;
            case "choose": Star(pic); break;
            case "raise": Rise(pic); break;
            case "undying": Shield(pic); Heart(pic, 16, 15, 1f); break;
            case "undying_people": People(pic); break;
            case "angel": Angel(pic); break;
            default: throw new ArgumentException(name);
        }
        return Outline(pic);
    }

    /// <summary>The picture shown in the mod list.</summary>
    public static Pic Cover()
    {
        // an angel in the sky on one side, a devil in the fire on the other
        var pic = new Pic(64, 64);
        for (int y = 0; y < 64; y++)
        {
            for (int x = 0; x < 64; x++)
            {
                double d = Math.Sqrt((x - 48) * (x - 48) + (y - 40) * (y - 40)) / 44.0;
                uint fire = Pic.Mix(Pic.Rgb(255, 120, 34), Pic.Rgb(36, 6, 12), (int)(256 * Math.Min(1.0, d)));
                uint sky = Pic.Mix(Pic.Rgb(96, 170, 240), Pic.Rgb(255, 236, 180), y * 4);
                int edge = 32 + (int)Math.Round(Math.Sin(y * 0.35) * 1.5);
                pic.Set(x, y, x < edge ? sky : x == edge ? Yellow : fire);
            }
        }
        for (int i = 0; i < 5; i++)
        {
            int tall = 10 + i * 53 % 17;
            pic.Poly(i % 2 == 0 ? Red : Orange, 34 + i * 7, 64, 38 + i * 7, 64 - tall, 43 + i * 7, 64);
        }
        for (int i = 0; i < 4; i++)
        {
            pic.Ellipse(3 + i * 8, 58 - (i & 1) * 3, 7, 6, Cloud);
            pic.Ellipse(3 + i * 8, 60 - (i & 1) * 3, 6.5f, 5.5f, White);
        }
        pic.Draw(Paint("forgive"), 0, 14);
        pic.Draw(Paint("hell"), 32, 16);
        pic.Frame(0, 0, 64, 64, DarkGold);
        return pic;
    }

    private static Pic Outline(Pic pic)
    {
        var done = new Pic(pic.W, pic.H);
        for (int y = 0; y < pic.H; y++)
        {
            for (int x = 0; x < pic.W; x++)
            {
                uint c = pic.Get(x, y);
                if (c >> 24 == 0)
                {
                    bool near = Has(pic, x - 1, y) || Has(pic, x + 1, y) || Has(pic, x, y - 1) || Has(pic, x, y + 1);
                    c = near ? Line : 0u;
                }
                done.P[y * pic.W + x] = c;
            }
        }
        return done;
    }

    private static bool Has(Pic pic, int x, int y)
    {
        return x >= 0 && y >= 0 && x < pic.W && y < pic.H && pic.P[y * pic.W + x] >> 24 != 0;
    }

    private static void DevilHead(Pic pic, int cx, int cy)
    {
        for (int side = -1; side <= 1; side += 2)
        {
            pic.Poly(Bone, cx + side * 4, cy - 6, cx + side * 9, cy - 3, cx + side * 13, cy - 9, cx + side * 12, cy - 16, cx + side * 9, cy - 10, cx + side * 5, cy - 9);
            pic.Poly(DarkRed, cx + side * 9, cy - 1, cx + side * 14, cy - 4, cx + side * 10, cy + 5);
        }
        pic.Ellipse(cx, cy, 10, 9, Red);
        pic.Poly(Red, cx - 8, cy + 3, cx + 8, cy + 3, cx + 2, cy + 12, cx - 2, cy + 12);
        pic.Ellipse(cx - 3, cy - 4, 4, 2, Pic.Rgb(232, 84, 58));
        pic.Poly(Yellow, cx - 7, cy - 3, cx - 1, cy + 1, cx - 6, cy + 2);
        pic.Poly(Yellow, cx + 7, cy - 3, cx + 1, cy + 1, cx + 6, cy + 2);
        pic.Fill(cx - 4, cy, 1, 2, Line);
        pic.Fill(cx + 4, cy, 1, 2, Line);
        pic.Fill(cx - 5, cy + 5, 11, 2, Line);
        for (int i = -4; i <= 4; i += 2)
        {
            pic.Set(cx + i, cy + 5, White);
        }
        pic.Poly(DarkRed, cx - 2, cy + 8, cx + 3, cy + 8, cx, cy + 13);
    }

    private static void Eye(Pic pic)
    {
        Fire(pic, 16, 30, 1.05f);
        pic.Ellipse(16, 18, 13, 8, Line);
        pic.Ellipse(16, 18, 11, 6, Bone);
        pic.Ellipse(16, 18, 4.6f, 5.6f, Red);
        pic.Ellipse(16, 18, 1.4f, 4.8f, Line);
        pic.Set(14, 15, White);
    }

    private static void Scales(Pic pic)
    {
        pic.Fill(15, 5, 3, 22, Gold);
        pic.Fill(10, 26, 13, 3, DarkGold);
        pic.Line(4, 11, 28, 6, Gold);
        pic.Line(4, 12, 28, 7, DarkGold);
        pic.Line(4, 12, 1, 20, DarkGold);
        pic.Line(4, 12, 8, 20, DarkGold);
        pic.Line(27, 7, 24, 15, DarkGold);
        pic.Line(27, 7, 30, 15, DarkGold);
        pic.Poly(Gold, 0, 20, 10, 20, 7, 24, 3, 24);
        pic.Poly(Gold, 22, 15, 32, 15, 29, 19, 25, 19);
        Fire(pic, 5, 21, 0.4f);
        pic.Ellipse(27, 12, 2, 2, Sky);
        pic.Ellipse(16, 5, 2, 2, Yellow);
    }

    private static void Hand(Pic pic)
    {
        pic.Ellipse(16, 27, 14, 4, Orange);
        pic.Ellipse(16, 27, 12, 3, Line);
        pic.Poly(Red, 12, 28, 21, 28, 22, 17, 20, 13, 11, 13, 10, 17);
        pic.Poly(DarkRed, 18, 28, 21, 28, 22, 17, 20, 13, 18, 13);
        for (int i = 0; i < 4; i++)
        {
            int x = 9 + i * 4;
            pic.Poly(Red, x, 14, x + 3, 14, x + 3 + (i - 1), 5 + (i == 0 || i == 3 ? 2 : 0), x + (i - 1), 5 + (i == 0 || i == 3 ? 2 : 0));
            pic.Fill(x + (i - 1), 3 + (i == 0 || i == 3 ? 2 : 0), 2, 2, Bone);
        }
        pic.Poly(Red, 10, 19, 5, 13, 3, 15, 9, 23);
        pic.Fill(3, 11, 2, 3, Bone);
    }

    private static void Halo(Pic pic)
    {
        // wings, a white soul and a ring of light
        for (int side = -1; side <= 1; side += 2)
        {
            pic.Poly(Pic.Rgb(214, 232, 246), 16 + side * 4, 17, 16 + side * 15, 9, 16 + side * 14, 17, 16 + side * 11, 22, 16 + side * 4, 23);
            pic.Poly(White, 16 + side * 4, 16, 16 + side * 13, 9, 16 + side * 11, 15, 16 + side * 5, 19);
        }
        pic.Poly(White, 12, 16, 21, 16, 23, 29, 10, 29);
        pic.Ellipse(16, 13, 4.5f, 4.5f, White);
        pic.Set(14, 13, Line);
        pic.Set(18, 13, Line);
        pic.Ellipse(16, 5, 7, 2.6f, Yellow);
        pic.Ellipse(16, 5, 4.4f, 1.1f, 0u);
    }

    private static void Gate(Pic pic)
    {
        pic.Ellipse(16, 13, 11, 10, Stone);
        pic.Fill(5, 13, 23, 16, Stone);
        pic.Fill(5, 13, 2, 16, Pic.Rgb(146, 126, 132));
        pic.Ellipse(16, 14, 7, 7, DarkRed);
        pic.Fill(9, 14, 15, 15, DarkRed);
        Fire(pic, 16, 29, 0.78f);
        pic.Poly(Bone, 8, 6, 3, 1, 4, 9);
        pic.Poly(Bone, 25, 6, 30, 1, 29, 9);
        pic.Fill(3, 28, 27, 2, Pic.Rgb(70, 56, 64));
    }

    private static void Hammer(Pic pic)
    {
        // a trumpet of light would be kinder, so it is a burning gavel
        for (int i = -1; i <= 1; i++)
        {
            pic.Line(5 + i, 27, 17 + i, 14, i == 1 ? DarkGold : Pic.Rgb(150, 92, 48));
        }
        pic.Poly(Red, 11, 9, 18, 2, 28, 12, 21, 19);
        pic.Poly(DarkRed, 13, 11, 23, 21, 21, 19, 11, 9);
        pic.Line(13, 7, 23, 17, Yellow);
        pic.Line(16, 4, 26, 14, Yellow);
        Fire(pic, 24, 9, 0.3f);
        pic.Fill(14, 27, 15, 3, Stone);
        pic.Fill(17, 24, 9, 3, Pic.Rgb(146, 126, 132));
    }

    private static void Heaven(Pic pic)
    {
        // golden gates on a cloud, with light behind them
        pic.Ellipse(16, 14, 11, 11, Yellow);
        pic.Ellipse(16, 14, 8, 8, White);
        foreach (int x in new[] { 6, 24 })
        {
            pic.Fill(x, 9, 4, 17, White);
            pic.Fill(x + 3, 9, 1, 17, Cloud);
            pic.Fill(x - 1, 7, 6, 2, Gold);
            pic.Ellipse(x + 1.5f, 5, 2, 2, White);
        }
        for (int x = 11; x < 24; x += 3)
        {
            int top = 8 + Math.Abs(x - 17) / 2;
            pic.Fill(x, top, 1, 26 - top, Gold);
            pic.Set(x, top - 1, DarkGold);
        }
        pic.Fill(10, 14, 14, 1, DarkGold);
        for (int i = 0; i < 6; i++)
        {
            pic.Ellipse(4 + i * 5, 27 - (i & 1), 4.5f, 3.4f, i % 2 == 0 ? White : Cloud);
        }
    }

    private static void Star(Pic pic)
    {
        var points = new float[20];
        for (int i = 0; i < 10; i++)
        {
            double angle = -Math.PI / 2.0 + i * Math.PI / 5.0, r = i % 2 == 0 ? 13.0 : 5.6;
            points[i * 2] = 16f + (float)(Math.Cos(angle) * r);
            points[i * 2 + 1] = 18f + (float)(Math.Sin(angle) * r);
        }
        pic.Poly(Gold, points);
        for (int i = 0; i < 20; i++)
        {
            points[i] = i % 2 == 0 ? 16f + (points[i] - 16f) * 0.62f : 18f + (points[i] - 18f) * 0.62f;
        }
        pic.Poly(Yellow, points);
        pic.Ellipse(15, 16, 2, 2, White);
        pic.Ellipse(16, 3, 7, 2.4f, White);
        pic.Ellipse(16, 3, 4.6f, 1f, 0u);
    }

    private static void Rise(Pic pic)
    {
        // a soul with wings in a beam of light
        pic.Poly(Yellow, 11, 0, 21, 0, 28, 28, 4, 28);
        pic.Poly(Pic.Rgb(255, 242, 180), 13, 0, 19, 0, 23, 28, 9, 28);
        pic.Ellipse(16, 28, 12, 3, Gold);
        for (int side = -1; side <= 1; side += 2)
        {
            pic.Poly(White, 16 + side * 3, 14, 16 + side * 13, 7, 16 + side * 12, 13, 16 + side * 8, 18, 16 + side * 3, 19);
            pic.Line(16 + side * 4, 18, 16 + side * 11, 13, Cloud);
        }
        pic.Poly(White, 13, 13, 19, 13, 21, 24, 11, 24);
        pic.Fill(16, 14, 1, 10, Cloud);
        pic.Ellipse(16, 10, 3.6f, 3.6f, Pic.Rgb(250, 214, 184));
        pic.Set(15, 10, Line);
        pic.Set(18, 10, Line);
        pic.Fill(13, 4, 7, 1, Gold);
    }

    /// <summary>A golden shield. With the heart on it: whoever has this cannot die.</summary>
    private static void Shield(Pic pic)
    {
        pic.Poly(DarkGold, 16, 1, 29, 5, 28, 18, 23, 26, 16, 31, 9, 26, 4, 18, 3, 5);
        pic.Poly(Gold, 16, 3, 27, 7, 26, 17, 21, 24, 16, 28, 11, 24, 6, 17, 5, 7);
        pic.Poly(Yellow, 16, 3, 16, 28, 11, 24, 6, 17, 5, 7);
    }

    private static void Heart(Pic pic, int cx, int cy, float size)
    {
        foreach (bool dark in new[] { true, false })
        {
            uint c = dark ? DarkRed : Red;
            float r = size * (dark ? 5f : 4f), wide = size * (dark ? 9f : 7.6f);
            pic.Ellipse(cx - 4f * size, cy - 2f * size, r, r, c);
            pic.Ellipse(cx + 4f * size, cy - 2f * size, r, r, c);
            pic.Poly(c, cx - wide, cy, cx + wide, cy, cx, cy + size * (dark ? 10f : 8f));
        }
        pic.Ellipse(cx - 5f * size, cy - 3.5f * size, 1.4f * size, 1.2f * size, White);
    }

    private static void People(Pic pic)
    {
        uint skin = Pic.Rgb(244, 200, 164);
        var clothes = new[] { Pic.Rgb(84, 132, 214), Pic.Rgb(96, 176, 90), Pic.Rgb(214, 98, 70) };
        for (int i = 0; i < 3; i++)
        {
            // the one in the middle stands in front
            int x = i == 0 ? 7 : i == 1 ? 25 : 16, y = i == 2 ? 22 : 20;
            pic.Ellipse(x, y + 9, 6, 6, clothes[i]);
            pic.Ellipse(x, y, 4.4f, 4.4f, Line);
            pic.Ellipse(x, y, 3.6f, 3.6f, skin);
            pic.Fill(x - 3, y - 3, 7, 2, i == 1 ? Bone : i == 0 ? Pic.Rgb(96, 60, 36) : Pic.Rgb(196, 134, 52));
            pic.Set(x - 1, y, Line);
            pic.Set(x + 1, y, Line);
        }
        Heart(pic, 16, 7, 0.72f);
        pic.Fill(0, 31, 32, 1, 0u);
    }

    private static void Angel(Pic pic)
    {
        for (int side = -1; side <= 1; side += 2)
        {
            pic.Poly(Cloud, 16 + side * 5, 16, 16 + side * 15, 5, 16 + side * 15, 16, 16 + side * 12, 24, 16 + side * 5, 27);
            pic.Poly(White, 16 + side * 5, 15, 16 + side * 14, 6, 16 + side * 13, 14, 16 + side * 10, 19, 16 + side * 5, 22);
            pic.Line(16 + side * 6, 20, 16 + side * 13, 13, Cloud);
        }
        pic.Poly(White, 11, 20, 21, 20, 24, 31, 8, 31);
        pic.Fill(13, 23, 7, 2, Gold);
        pic.Fill(16, 25, 1, 6, Cloud);
        pic.Ellipse(16, 14, 6.4f, 6.4f, Gold);
        pic.Ellipse(16, 15.5f, 5f, 4.8f, Pic.Rgb(250, 214, 184));
        pic.Fill(11, 9, 11, 3, Gold);
        pic.Fill(14, 15, 1, 2, Line);
        pic.Fill(18, 15, 1, 2, Line);
        pic.Ellipse(16, 4, 7, 2.6f, Yellow);
        pic.Ellipse(16, 4, 4.6f, 1.1f, 0u);
    }

    private static void Gear(Pic pic)
    {
        for (int i = 0; i < 8; i++)
        {
            double a = i * Math.PI / 4.0;
            pic.Ellipse(16 + (float)Math.Cos(a) * 11f, 16 + (float)Math.Sin(a) * 11f, 3, 3, Stone);
        }
        pic.Ellipse(16, 16, 11, 11, Stone);
        pic.Ellipse(16, 16, 8.5f, 8.5f, Pic.Rgb(70, 56, 64));
        Fire(pic, 16, 23, 0.55f);
    }

    private static void Fire(Pic pic, int x, int foot, float size)
    {
        void Flame(uint c, float s, float shift)
        {
            pic.Poly(c, x - 8 * s, foot, x - 11 * s, foot - 9 * s, x - 7 * s, foot - 15 * s, x - 5 * s, foot - 11 * s, x + shift, foot - 26 * s,
                x + 5 * s, foot - 14 * s, x + 8 * s, foot - 18 * s, x + 11 * s, foot - 8 * s, x + 8 * s, foot);
        }
        Flame(Red, size, -1f * size);
        Flame(Orange, size * 0.76f, 1f * size);
        Flame(Yellow, size * 0.44f, 0f);
    }

    private static void Skull(Pic pic, int cx, int cy)
    {
        pic.Ellipse(cx, cy, 10, 9, Bone);
        pic.Fill(cx - 6, cy + 6, 13, 8, Bone);
        pic.Fill(cx + 4, cy + 6, 3, 8, Pic.Rgb(204, 184, 156));
        pic.Ellipse(cx - 4, cy + 1, 3, 3, Line);
        pic.Ellipse(cx + 5, cy + 1, 3, 3, Line);
        pic.Fill(cx - 4, cy + 1, 2, 2, Orange);
        pic.Fill(cx + 4, cy + 1, 2, 2, Orange);
        pic.Fill(cx, cy + 5, 2, 2, Line);
        for (int i = -4; i <= 5; i += 3)
        {
            pic.Fill(cx + i, cy + 10, 1, 4, Line);
        }
    }
}
