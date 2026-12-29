namespace HellBelow
{
    /// <summary>What only Heaven has, as pixel art: children, wings, halos, doves and toys.</summary>
    internal static class HeavenArt
    {
        public static readonly uint Gold = Pic.Rgb(255, 208, 84);
        public static readonly uint Bright = Pic.Rgb(255, 244, 190);

        // H hair, S skin, E eye, C clothes, D belt and shadow, L legs
        private static readonly Stencil ChildStand = new Stencil(0, 0,
            "..HHH..",
            ".HHHHH.",
            ".HSSSS.",
            ".HSESE.",
            "..SSS..",
            ".CCCCC.",
            ".SCCCS.",
            "..CCC..",
            "..L.L..");

        private static readonly Stencil ChildRunA = new Stencil(0, 0,
            "..HHH..",
            ".HHHHH.",
            ".HSSSS.",
            ".HSESE.",
            "..SSS..",
            ".CCCCS.",
            ".SCCC..",
            "..CCCL.",
            ".L.....");

        private static readonly Stencil ChildRunB = new Stencil(0, 0,
            "..HHH..",
            ".HHHHH.",
            ".HSSSS.",
            ".HSESE.",
            "..SSS..",
            "..CCC..",
            "..CSC..",
            "..CCC..",
            "...LL..");

        private static readonly Stencil ChildUp = new Stencil(0, 0,
            "S.HHH.S",
            "SHHHHHS",
            "SHSSSSS",
            ".HSESE.",
            ".CSSSC.",
            "..CCC..",
            "..CCC..",
            "..CCC..",
            "..L.L..");

        private static readonly Stencil ChildSit = new Stencil(0, 0,
            "S.HHH.S",
            "SHHHHHS",
            "SHSSSSS",
            ".HSESE.",
            ".CSSSC.",
            "..CCC..",
            "..CCCLL",
            "..CCC.L");

        // Wings on the left side of the body. The right side is the same, mirrored.
        private static readonly Stencil[] BigWings =
        {
            new Stencil(-1, 0,
                "WW.......",
                "WWWW.....",
                "WWWWWW...",
                ".WWWWWWW.",
                ".wWWWWWWW",
                "..wwWWWWW",
                "...wwWWWW",
                ".....wwWW"),
            new Stencil(-1, 0,
                ".........",
                "..WWWWW..",
                "WWWWWWWW.",
                "WWWWWWWWW",
                "wWWwWWWWW",
                ".ww.wwWWW",
                "......wWW",
                "........."),
            new Stencil(-1, 0,
                ".........",
                ".........",
                "....WWWW.",
                "..WWWWWWW",
                ".WWWWWWWW",
                "WWWWWwWWW",
                "WWWw..wWW",
                "Ww......."),
        };

        private static readonly Stencil[] SmallWings =
        {
            new Stencil(-1, 0,
                "W....",
                "WWW..",
                ".WWWW",
                ".wWWW",
                "..wwW"),
            new Stencil(-1, 0,
                ".....",
                ".WWW.",
                "WWWWW",
                "wWwWW",
                "..w.W"),
            new Stencil(-1, 0,
                ".....",
                "..WWW",
                ".WWWW",
                ".WWWW",
                ".Ww..")
        };

        private static readonly Stencil[] Doves =
        {
            new Stencil(-1, 0,
                "..W.....",
                "..WW....",
                "..WWWWK.",
                "wWWWWWWO",
                "..wWWw.."),
            new Stencil(-1, 0,
                "........",
                "........",
                "..WWWWK.",
                "wWWWWWWO",
                "..WWw..."),
            new Stencil(-1, 0,
                "........",
                "........",
                "..WWWWK.",
                "wWWWWWWO",
                "..WWWw.."),
        };

        private static readonly uint[] Feathers = MakeFeathers(Pic.Rgb(255, 255, 255), Pic.Rgb(196, 206, 236));
        private static readonly uint[] GoldenFeathers = MakeFeathers(Pic.Rgb(255, 246, 214), Pic.Rgb(238, 192, 96));

        private static uint[] MakeFeathers(uint light, uint shade)
        {
            var colors = new uint[128];
            colors['W'] = light;
            colors['w'] = shade;
            colors['K'] = Pic.Rgb(40, 40, 60);
            colors['O'] = Pic.Rgb(250, 160, 60);
            return colors;
        }

        /// <summary>The body for one pose. Children have their own, smaller ones.</summary>
        public static Stencil Of(Pose pose, bool child)
        {
            if (!child)
            {
                return HellArt.Of(pose);
            }
            switch (pose)
            {
                case Pose.WalkA: return ChildRunA;
                case Pose.WalkB: return ChildRunB;
                case Pose.ArmsUpA:
                case Pose.ArmsUpB: return ChildUp;
                case Pose.CrawlA:
                case Pose.CrawlB: return ChildSit;
                default: return ChildStand;
            }
        }

        /// <summary>Everybody wears a long, light robe. A little of the colour of their old kingdom stays in it.</summary>
        public static uint[] RobeColors(uint skin, uint hair, uint cloth, Grace grace)
        {
            uint white = Pic.Rgb(255, 255, 255);
            uint[] colors = HellArt.SoulColors(skin, hair, cloth, Pic.Rgb(255, 244, 224), 26);
            uint robe = grace == Grace.Innocent ? Pic.Mix(white, cloth, 176) : grace == Grace.Good ? Pic.Mix(white, cloth, 104) : Pic.Mix(Pic.Rgb(255, 250, 232), cloth, 34);
            colors['C'] = robe;
            colors['D'] = grace == Grace.Chosen ? Pic.Rgb(236, 180, 60) : Pic.Mix(robe, Pic.Rgb(110, 120, 170), 90);
            colors['L'] = grace == Grace.Innocent ? Pic.Mix(colors['S'], Pic.Rgb(120, 80, 60), 60) : Pic.Mix(robe, Pic.Rgb(120, 130, 180), 54);
            colors['E'] = Pic.Rgb(52, 48, 84);
            return colors;
        }

        /// <summary>A thin shadow around a body, so that light clothes stand out from white clouds.</summary>
        public static uint[] Outline(uint c)
        {
            var colors = new uint[128];
            foreach (char part in "HSECDLM")
            {
                colors[part] = c;
            }
            return colors;
        }

        /// <summary>Two wings behind a body. The beat goes from 0 to 1 and starts again.</summary>
        public static void Wings(Pic pic, int left, int right, int y, bool big, bool golden, float beat, int solid)
        {
            Stencil[] frames = big ? BigWings : SmallWings;
            int step = (int)(beat * 4f) & 3;
            Stencil wing = frames[step == 3 ? 1 : step];
            uint[] colors = golden ? GoldenFeathers : Feathers;
            wing.Paint(pic, left - wing.W + 1, y, false, colors, solid);
            wing.Paint(pic, right, y, true, colors, solid);
        }

        public static void Halo(Pic pic, int cx, int y)
        {
            pic.Fill(cx - 2, y - 1, 5, 1, Bright);
            pic.Set(cx - 3, y, Gold);
            pic.Set(cx + 3, y, Gold);
            pic.Fill(cx - 2, y + 1, 5, 1, Gold);
        }

        public static void Dove(Pic pic, int x, int y, bool flip, float time)
        {
            int step = (int)(time * 9f) & 3;
            Stencil dove = Doves[step == 3 ? 1 : step];
            dove.Paint(pic, x - dove.W / 2, y - dove.H / 2, flip, Feathers);
        }

        public static void Balloon(Pic pic, int x, int y, uint color)
        {
            pic.Line(x, y + 4, x, y + 13, Pic.Rgb(150, 150, 170));
            pic.Ellipse(x, y, 3.4f, 4f, color);
            pic.Set(x - 1, y - 2, Pic.Mix(color, Pic.Rgb(255, 255, 255), 190));
            pic.Set(x, y + 4, Pic.Shade(color, 70));
        }

        public static void Kite(Pic pic, int handX, int handY, int x, int y, uint color, float time)
        {
            pic.Line(handX, handY, x, y, Pic.Rgb(170, 170, 190));
            pic.Poly(color, x, y - 6, x + 5, y, x, y + 7, x - 5, y);
            pic.Poly(Pic.Mix(color, Pic.Rgb(255, 255, 255), 120), x, y - 6, x + 5, y, x, y);
            for (int i = 1; i < 5; i++)
            {
                pic.Fill(x + (int)System.Math.Round(System.Math.Sin(time * 5f + i) * 2.0), y + 6 + i * 2, 2, 1, i % 2 == 0 ? color : Bright);
            }
        }

        /// <summary>A soft white cloud that drifts through the picture.</summary>
        public static Pic Wisp(int kind)
        {
            var pic = new Pic(70 + kind * 22, 26);
            var dice = new Dice(31 + kind * 7);
            uint shade = Pic.Rgb(226, 232, 250), light = Pic.Rgb(255, 255, 255);
            int count = 7 + kind * 2;
            for (int pass = 0; pass < 2; pass++)
            {
                var same = dice;
                for (int i = 0; i < count; i++)
                {
                    float along = (i + 0.5f) / count, tall = 1f - System.Math.Abs(along - 0.5f) * 1.5f;
                    float r = 4f + 8f * tall * same.Range(0.7f, 1.1f);
                    pic.Ellipse(8f + along * (pic.W - 16f), 18f - r * 0.4f - pass * 1.6f, r * 1.5f, r * (pass == 0 ? 0.95f : 0.8f), pass == 0 ? shade : light);
                }
            }
            for (int x = 0; x < pic.W; x++)
            {
                for (int y = 21; y < pic.H; y++)
                {
                    pic.P[y * pic.W + x] = 0u;
                }
            }
            return pic;
        }
    }
}
