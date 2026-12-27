using System;

namespace HellBelow
{
    /// <summary>A sprite drawn with letters. Every letter is a colour that is filled in when it is painted.</summary>
    internal sealed class Stencil
    {
        public readonly int W;
        public readonly int H;
        public readonly byte[] Cells;
        /// <summary>Where the head starts, for crowns and helmets. Less than zero: no head.</summary>
        public readonly int HeadX;
        public readonly int HeadY;

        public Stencil(int headX, int headY, params string[] rows)
        {
            W = rows[0].Length;
            H = rows.Length;
            HeadX = headX;
            HeadY = headY;
            Cells = new byte[W * H];
            for (int y = 0; y < H; y++)
            {
                if (rows[y].Length != W)
                {
                    throw new ArgumentException("Row " + y + " of a sprite has the wrong length: " + rows[y]);
                }
                for (int x = 0; x < W; x++)
                {
                    Cells[y * W + x] = (byte)rows[y][x];
                }
            }
        }

        public void Paint(Pic pic, int x, int y, bool flip, uint[] colors, int solid = 256)
        {
            for (int row = 0; row < H; row++)
            {
                int py = y + row;
                if ((uint)py >= (uint)pic.H)
                {
                    continue;
                }
                for (int column = 0; column < W; column++)
                {
                    uint c = colors[Cells[row * W + (flip ? W - 1 - column : column)]];
                    if (c == 0u)
                    {
                        continue;
                    }
                    int px = x + column;
                    if ((uint)px >= (uint)pic.W)
                    {
                        continue;
                    }
                    int i = py * pic.W + px;
                    pic.P[i] = solid >= 256 ? c : Pic.Mix(pic.P[i], c, solid);
                }
            }
        }

        public bool Covers(int x, int y, int px, int py)
        {
            return px >= x - 1 && px <= x + W && py >= y - 1 && py <= y + H;
        }
    }

    internal enum Pose
    {
        Stand,
        WalkA,
        WalkB,
        ArmsUpA,
        ArmsUpB,
        CrawlA,
        CrawlB,
        PushA,
        PushB,
        CarryA,
        CarryB,
        Strike,
        Sunk
    }

    /// <summary>Everybody who lives in Hell, as pixel art.</summary>
    internal static class HellArt
    {
        // H hair, S skin, E eye, C clothes, D belt and shadow, L legs, M mouth
        private static readonly Stencil[] Souls =
        {
            // Stand
            new Stencil(1, 0,
                "..HHHH...",
                ".HHHHHH..",
                ".HHSSSS..",
                ".HSSESE..",
                "..SSSSS..",
                "...SMM...",
                "..CCCCC..",
                ".SCCCCCS.",
                ".SCCCCCS.",
                "..DDDDD..",
                "..LL.LL..",
                "..LL.LL.."),
            // WalkA
            new Stencil(1, 0,
                "..HHHH...",
                ".HHHHHH..",
                ".HHSSSS..",
                ".HSSESE..",
                "..SSSSS..",
                "...SMM...",
                "..CCCCC..",
                ".SCCCCSS.",
                ".SCCCCC..",
                "..DDDDD..",
                ".LLL.LLL.",
                ".L.....L."),
            // WalkB
            new Stencil(1, 0,
                "..HHHH...",
                ".HHHHHH..",
                ".HHSSSS..",
                ".HSSESE..",
                "..SSSSS..",
                "...SMM...",
                "..CCCCC..",
                "..CSCCC..",
                "..CSCCC..",
                "..DDDDD..",
                "...LLL...",
                "...L.L..."),
            // ArmsUpA
            new Stencil(1, 1,
                "S.......S",
                "S.HHHH..S",
                "SHHHHHH.S",
                "SHHSSSS.S",
                ".SSSESES.",
                ".CSSMSSC.",
                "..CSMSC..",
                "..CCCCC..",
                "..CCCCC..",
                "..DDDDD..",
                "..LL.LL..",
                ".LL...LL."),
            // ArmsUpB
            new Stencil(1, 1,
                ".........",
                ".SHHHH.S.",
                ".HHHHHHS.",
                ".HHSSSSS.",
                ".SSSESES.",
                ".CSSMSSC.",
                "..CSMSC..",
                "..CCCCC..",
                "..CCCCC..",
                "..DDDDD..",
                "..LL.LL..",
                "..LL.LL.."),
            // CrawlA
            new Stencil(8, 0,
                ".........HHHH.",
                "........HHHHHH",
                "........HHSSSS",
                "...CCCCCCSSESE",
                "..DCCCCCCSSSSS",
                ".LLDCCCSCCSMM.",
                "LL.LL.S....S..",
                "L...LSS...SS.."),
            // CrawlB
            new Stencil(8, 0,
                ".........HHHH.",
                "........HHHHHH",
                "........HHSSSS",
                "...CCCCCCSSESE",
                "..DCCCCCCSSSSS",
                "..LDCCCSCCSMM.",
                ".LLL...S..S...",
                ".L.LL.SS.SS..."),
            // PushA
            new Stencil(2, 1,
                "...........",
                "...HHHH....",
                "..HHHHHH...",
                "..HHSSSS...",
                "..HSSESE...",
                "...SSSSS...",
                "..CCSMM....",
                "..CCCCSSSSS",
                "..CCCCC....",
                ".DDDDSSSSS.",
                ".LL.LLL....",
                "LL....LL..."),
            // PushB
            new Stencil(2, 1,
                "...........",
                "...HHHH....",
                "..HHHHHH...",
                "..HHSSSS...",
                "..HSSESE...",
                "...SSSSS...",
                "..CCSMM....",
                "..CCCCSSSSS",
                "..CCCCC....",
                ".DDDDSSSSS.",
                "..LLLL.....",
                "..LL.LL...."),
            // CarryA
            new Stencil(2, 2,
                "SS.......SS",
                ".SS.....SS.",
                "..SHHHHSS..",
                "..HHHHHHS..",
                "..HHSSSS...",
                "..HSSESE...",
                "...SSSSS...",
                "...CSMMC...",
                "...CCCCC...",
                "...DDDDD...",
                "..LLL.LL...",
                "..L....LL.."),
            // CarryB
            new Stencil(2, 2,
                "SS.......SS",
                ".SS.....SS.",
                "..SHHHHSS..",
                "..HHHHHHS..",
                "..HHSSSS...",
                "..HSSESE...",
                "...SSSSS...",
                "...CSMMC...",
                "...CCCCC...",
                "...DDDDD...",
                "....LLL....",
                "....LL.L..."),
            // Strike
            new Stencil(1, 1,
                "...........",
                "..HHHH.....",
                ".HHHHHH....",
                ".HHSSSS....",
                ".HSSESE.SS.",
                "..SSSSSSSS.",
                "..CSMMSS...",
                "..CCCCC....",
                ".SSCCC.....",
                "..DDDDD....",
                ".LLL.LLL...",
                ".L.....LL.."),
            // Sunk: only what looks out of ice, mud or lava
            new Stencil(1, 1,
                "S.......S",
                "SSHHHH.SS",
                ".SHHHHHS.",
                ".HHSSSS..",
                ".HSSESE..",
                "..SMMSS..",
                "..CCCCC..",
                "..CCCCC..")
        };

        private static readonly Stencil Crown = new Stencil(0, 0,
            "Y.Y.Y.",
            "YYYYYY");

        private static readonly Stencil Helmet = new Stencil(0, 0,
            "..II..",
            ".IIII.",
            "IIIIII",
            "II....");

        private static readonly Stencil Band = new Stencil(0, 0,
            "BBBBBB");

        private static readonly Stencil[] Demons =
        {
            new Stencil(-1, 0,
                "...W......W......",
                "...WW....WW......",
                "...WRRRRRRW......",
                "....RRRRRR....T.T",
                "....RYRRYR....T.T",
                ".G..RRRRRR..G.TTT",
                ".GG..RWWR..GG..T.",
                "GGGGRRRRRRGGGG.T.",
                "GGGRRRRRRRRGGG.T.",
                "GG.RRPPPPRR.GRRT.",
                "G..RRPPPPRRRRR.T.",
                "...RRRPPRRR....T.",
                "...RrRRRRr.....T.",
                "....rrrrrr.....T.",
                "....RR..RR.....T.",
                "....RR...RR....T.",
                "...rrr...rrr...T."),
            new Stencil(-1, 0,
                "...W......W......",
                "...WW....WW......",
                "...WRRRRRRW......",
                "....RRRRRR....T.T",
                "....RYRRYR....T.T",
                "GG..RRRRRR..GGTTT",
                "GGG..RWWR..GGG.T.",
                ".GGGRRRRRRGGG..T.",
                "..GRRRRRRRRG...T.",
                "...RRPPPPRR..RRT.",
                "...RRPPPPRRRRR.T.",
                "...RRRPPRRR....T.",
                "...RrRRRRr.....T.",
                "....rrrrrr.....T.",
                ".....RRRR......T.",
                "....RR.RR......T.",
                "...rrr.rrr.....T.")
        };

        private static Stencil Build(string[] rows)
        {
            int width = 0;
            foreach (string row in rows)
            {
                width = Math.Max(width, row.Length);
            }
            for (int i = 0; i < rows.Length; i++)
            {
                rows[i] = rows[i].PadRight(width, '.');
            }
            return new Stencil(-1, 0, rows);
        }

        public static Stencil Of(Pose pose)
        {
            return Souls[(int)pose];
        }

        public static Stencil Demon(int frame)
        {
            return Demons[frame & 1];
        }

        public static Stencil Hound(int frame)
        {
            return HoundFrames[frame & 1];
        }

        private static readonly Stencil[] HoundFrames =
        {
            Build(new[]
            {
                "............K..K",
                "............KKKK",
                "K...........KYKKK",
                ".K..KKKKKKKKKKKOO",
                "..KKKKKKKKKKKKWO",
                "..KKKKKKKKKKKKK",
                "...KKKKKKKKKK",
                "..KKK.KK.KK.KKK",
                ".KK....KKK....KK",
                ".K......K......K"
            }),
            Build(new[]
            {
                "............K..K",
                ".K..........KKKK",
                "K...........KYKKK",
                "K...KKKKKKKKKKKOO",
                ".KKKKKKKKKKKKKWO",
                "..KKKKKKKKKKKKK",
                "...KKKKKKKKKK",
                "...KKKK...KKKK",
                "....KKK...KKK",
                "....K.K...K.K"
            })
        };

        private static uint[] Palette()
        {
            return new uint[128];
        }

        public static uint[] SoulColors(uint skin, uint hair, uint cloth, uint tint, int strength)
        {
            uint[] colors = Palette();
            skin = Pic.Mix(skin, tint, strength);
            cloth = Pic.Mix(Pic.Shade(cloth, 80), tint, strength);
            colors['S'] = skin;
            colors['H'] = Pic.Mix(hair, tint, strength / 2);
            colors['E'] = Pic.Rgb(20, 8, 10);
            colors['M'] = Pic.Shade(skin, 45);
            colors['C'] = cloth;
            colors['D'] = Pic.Shade(cloth, 60);
            colors['L'] = Pic.Mix(Pic.Shade(cloth, 45), Pic.Rgb(40, 24, 24), 90);
            return colors;
        }

        public static uint[] DemonColors(uint body)
        {
            uint[] colors = Palette();
            colors['R'] = body;
            colors['r'] = Pic.Shade(body, 60);
            colors['P'] = Pic.Mix(body, Pic.Rgb(255, 150, 90), 90);
            colors['G'] = Pic.Shade(body, 45);
            colors['W'] = Pic.Rgb(236, 220, 190);
            colors['Y'] = Pic.Rgb(255, 236, 90);
            colors['T'] = Pic.Rgb(60, 52, 60);
            return colors;
        }

        public static readonly uint[] HoundColors = MakeHound();
        private static readonly uint[] HatColors = MakeHats();

        private static uint[] MakeHound()
        {
            uint[] colors = Palette();
            colors['K'] = Pic.Rgb(34, 20, 26);
            colors['Y'] = Pic.Rgb(255, 60, 30);
            colors['O'] = Pic.Rgb(255, 150, 40);
            colors['W'] = Pic.Rgb(240, 230, 210);
            return colors;
        }

        private static uint[] MakeHats()
        {
            uint[] colors = Palette();
            colors['Y'] = Pic.Rgb(255, 208, 64);
            colors['I'] = Pic.Rgb(150, 152, 162);
            colors['B'] = Pic.Rgb(196, 160, 70);
            return colors;
        }

        public static void Hat(Pic pic, Rank rank, Stencil body, int x, int y, bool flip, int solid)
        {
            if (rank == Rank.Commoner || body.HeadX < 0)
            {
                return;
            }
            Stencil hat = rank == Rank.King ? Crown : rank == Rank.Warrior ? Helmet : Band;
            int hx = flip ? x + body.W - body.HeadX - 6 : x + body.HeadX;
            int hy = rank == Rank.King ? y + body.HeadY - 2 : rank == Rank.Warrior ? y + body.HeadY - 1 : y + body.HeadY + 1;
            hat.Paint(pic, hx, hy, flip, HatColors, solid);
        }

        /// <summary>The three headed hound that guards the gluttons.</summary>
        public static Pic Cerberus(int frame)
        {
            var pic = new Pic(58, 40);
            uint dark = Pic.Rgb(30, 18, 24), fur = Pic.Rgb(52, 32, 40), rim = Pic.Rgb(104, 60, 58);
            int step = frame == 0 ? 0 : 3;
            // legs
            pic.Poly(dark, 10 - step, 39, 14 - step, 39, 18, 24, 11, 24);
            pic.Poly(dark, 33 + step, 39, 37 + step, 39, 38, 24, 31, 24);
            pic.Poly(fur, 16 + step, 39, 20 + step, 39, 22, 24, 15, 24);
            pic.Poly(fur, 28 - step, 39, 32 - step, 39, 35, 24, 28, 24);
            pic.Ellipse(23, 21, 17, 8, rim);
            pic.Ellipse(23, 22, 17, 8, fur);
            pic.Poly(fur, 8, 20, 0, 10 + step, 2, 9 + step, 12, 17);
            Head(pic, 36, 6 + step / 3, dark, rim);
            Head(pic, 42, 13, fur, rim);
            Head(pic, 38, 21 - step / 3, dark, rim);
            return pic;
        }

        private static void Head(Pic pic, int x, int y, uint fur, uint rim)
        {
            pic.Poly(fur, x - 9, y + 9, x + 1, y + 1, x + 2, y + 9, x - 5, y + 15);
            pic.Poly(rim, x, y + 1, x + 1, y - 4, x + 4, y);
            pic.Ellipse(x + 4, y + 4, 5, 4, fur);
            pic.Poly(fur, x + 6, y + 1, x + 14, y + 3, x + 14, y + 5, x + 6, y + 6);
            pic.Poly(fur, x + 5, y + 7, x + 12, y + 8, x + 11, y + 9, x + 4, y + 9);
            pic.Fill(x + 8, y + 6, 5, 1, Pic.Rgb(255, 120, 40));
            pic.Set(x + 12, y + 6, Pic.Rgb(240, 230, 210));
            pic.Set(x + 10, y + 6, Pic.Rgb(240, 230, 210));
            pic.Fill(x + 5, y + 2, 2, 1, Pic.Rgb(255, 60, 30));
        }

        /// <summary>The Devil himself, chest deep in the lake of fire. Four pictures: wings down, up, and roaring.</summary>
        public static Pic Devil(int frame)
        {
            const int w = 230, h = 150;
            var pic = new Pic(w, h);
            int lift = frame == 1 || frame == 2 ? 7 : 0;
            bool roar = frame >= 2;
            uint wing = Pic.Rgb(66, 14, 20), bone = Pic.Rgb(112, 26, 28);
            uint skin = Pic.Rgb(158, 34, 30), dark = Pic.Rgb(98, 18, 24), light = Pic.Rgb(214, 70, 44), glow = Pic.Rgb(255, 140, 60);
            int cx = w / 2;
            for (int side = -1; side <= 1; side += 2)
            {
                // wings
                pic.Poly(wing, cx + side * 20, 78, cx + side * 62, 18 - lift + 7, cx + side * 108, 34 - lift, cx + side * 96, 74, cx + side * 78, 62,
                    cx + side * 72, 96, cx + side * 54, 78, cx + side * 44, 112, cx + side * 22, 104);
                for (int i = 0; i < 2; i++)
                {
                    pic.Line(cx + side * 20, 78 + i, cx + side * 62, 25 - lift + i, bone);
                    pic.Line(cx + side * 62, 25 - lift + i, cx + side * 108, 34 - lift + i, bone);
                    pic.Line(cx + side * 62, 25 - lift + i, cx + side * 96, 74 + i, bone);
                    pic.Line(cx + side * 62, 25 - lift + i, cx + side * 72, 96 + i, bone);
                    pic.Line(cx + side * 62, 25 - lift + i, cx + side * 44, 112 + i, bone);
                }
                // horns
                uint horn = Pic.Rgb(226, 204, 170), hornDark = Pic.Rgb(150, 122, 100);
                pic.Poly(hornDark, cx + side * 10, 38, cx + side * 26, 28, cx + side * 31, 6, cx + side * 22, 22, cx + side * 8, 30);
                pic.Poly(horn, cx + side * 9, 36, cx + side * 23, 27, cx + side * 31, 6, cx + side * 20, 21, cx + side * 7, 30);
                // arms
                pic.Poly(dark, cx + side * 28, 84, cx + side * 50, 96, cx + side * 56, 124, cx + side * 62, 149, cx + side * 44, 149, cx + side * 40, 122, cx + side * 26, 106);
                pic.Poly(skin, cx + side * 28, 82, cx + side * 46, 94, cx + side * 52, 122, cx + side * 56, 149, cx + side * 46, 149, cx + side * 42, 120, cx + side * 26, 102);
                // shoulders with spikes
                pic.Ellipse(cx + side * 31, 86, 13, 11, skin);
                pic.Ellipse(cx + side * 30, 83, 9, 6, light);
                pic.Poly(horn, cx + side * 28, 76, cx + side * 38, 64, cx + side * 36, 78);
                pic.Poly(horn, cx + side * 38, 80, cx + side * 50, 72, cx + side * 43, 86);
                // chains
                for (int i = 0; i < 9; i++)
                {
                    int lx = cx + side * (52 + i * 6), ly = 120 + i * 3 + (i % 2);
                    pic.Frame(lx - 2, ly - 1, 5, 4, i % 2 == 0 ? Pic.Rgb(120, 116, 126) : Pic.Rgb(82, 78, 90));
                }
                pic.Fill(cx + side * 49 - 6, 117, 13, 6, Pic.Rgb(98, 94, 106));
                pic.Fill(cx + side * 49 - 6, 117, 13, 1, Pic.Rgb(156, 152, 164));
            }
            // body
            pic.Poly(dark, cx - 34, 84, cx + 34, 84, cx + 30, 149, cx - 30, 149);
            pic.Poly(skin, cx - 30, 80, cx + 30, 80, cx + 25, 149, cx - 25, 149);
            pic.Ellipse(cx - 12, 92, 13, 10, light);
            pic.Ellipse(cx + 12, 92, 13, 10, light);
            pic.Ellipse(cx - 12, 90, 12, 8, skin);
            pic.Ellipse(cx + 12, 90, 12, 8, skin);
            pic.Fill(cx, 82, 1, 60, dark);
            for (int i = 0; i < 3; i++)
            {
                pic.Fill(cx - 14, 108 + i * 12, 29, 1, dark);
                pic.Fill(cx - 13, 109 + i * 12, 12, 2, light);
                pic.Fill(cx + 2, 109 + i * 12, 12, 2, light);
            }
            // a burning mark on the chest
            for (int i = 0; i < 5; i++)
            {
                double a = -Math.PI / 2 + i * Math.PI * 4 / 5, b = -Math.PI / 2 + (i + 1) * Math.PI * 4 / 5;
                pic.Line(cx + (float)Math.Cos(a) * 9, 97 + (float)Math.Sin(a) * 9, cx + (float)Math.Cos(b) * 9, 97 + (float)Math.Sin(b) * 9, glow);
            }
            // neck and head
            pic.Fill(cx - 11, 62, 23, 20, dark);
            pic.Fill(cx - 9, 62, 19, 20, skin);
            int jaw = roar ? 6 : 0;
            pic.Ellipse(cx, 42, 18, 17, dark);
            pic.Ellipse(cx, 41, 17, 16, skin);
            pic.Poly(skin, cx - 14, 46, cx + 14, 46, cx + 8, 68 + jaw, cx, 72 + jaw, cx - 8, 68 + jaw);
            pic.Poly(light, cx - 9, 28, cx + 9, 28, cx + 6, 36, cx - 6, 36);
            // brow, eyes, nose
            pic.Poly(dark, cx - 15, 37, cx - 2, 43, cx - 2, 46, cx - 15, 41);
            pic.Poly(dark, cx + 15, 37, cx + 2, 43, cx + 2, 46, cx + 15, 41);
            pic.Poly(Pic.Rgb(255, 230, 90), cx - 13, 43, cx - 4, 47, cx - 11, 48);
            pic.Poly(Pic.Rgb(255, 230, 90), cx + 13, 43, cx + 4, 47, cx + 11, 48);
            pic.Fill(cx - 9, 45, 2, 3, Pic.Rgb(190, 30, 10));
            pic.Fill(cx + 8, 45, 2, 3, Pic.Rgb(190, 30, 10));
            pic.Fill(cx - 2, 50, 2, 2, dark);
            pic.Fill(cx + 1, 50, 2, 2, dark);
            // mouth
            pic.Poly(Pic.Rgb(40, 4, 8), cx - 10, 55, cx + 10, 55, cx + 7, 59 + jaw, cx - 7, 59 + jaw);
            if (roar)
            {
                pic.Poly(glow, cx - 6, 59, cx + 6, 59, cx + 4, 63, cx - 4, 63);
            }
            for (int i = -9; i <= 9; i += 3)
            {
                pic.Fill(cx + i, 55, 1, 2, Pic.Rgb(244, 232, 206));
                if (Math.Abs(i) < 7)
                {
                    pic.Fill(cx + i + 1, 58 + jaw, 1, 1, Pic.Rgb(244, 232, 206));
                }
            }
            // beard
            pic.Poly(Pic.Rgb(44, 12, 18), cx - 5, 66 + jaw, cx + 5, 66 + jaw, cx, 80 + jaw);
            // light from below, as from the lava
            for (int y = 90; y < h; y++)
            {
                for (int x = 0; x < w; x++)
                {
                    uint c = pic.P[y * w + x];
                    if (c != 0u)
                    {
                        int power = (y - 90) * 100 / 60;
                        pic.P[y * w + x] = Pic.AddLight(c, power, power * 2 / 5, 0);
                    }
                }
            }
            return pic;
        }

        /// <summary>The big round boulder that the greedy push.</summary>
        public static Pic Boulder(int size, bool gold)
        {
            var pic = new Pic(size, size);
            float r = size / 2f - 0.5f;
            uint a = gold ? Pic.Rgb(150, 98, 24) : Pic.Rgb(58, 48, 54), b = gold ? Pic.Rgb(226, 166, 44) : Pic.Rgb(92, 80, 86),
                c = gold ? Pic.Rgb(255, 224, 110) : Pic.Rgb(134, 120, 122);
            pic.Ellipse(r, r, r, r, a);
            pic.Ellipse(r - 0.5f, r - 0.5f, r - 1f, r - 1f, b);
            pic.Ellipse(r - r / 3f, r - r / 3f, r / 3f, r / 3f, c);
            var dice = new Dice(size);
            for (int i = 0; i < size; i++)
            {
                int x = dice.Int(size), y = dice.Int(size);
                if (pic.Get(x, y) >> 24 != 0)
                {
                    pic.Set(x, y, a);
                }
            }
            return pic;
        }
    }
}
