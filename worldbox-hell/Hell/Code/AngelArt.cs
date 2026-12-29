namespace HellBelow
{
    /// <summary>
    /// Paints wings and a halo onto the small figures of the game. The figures themselves are read from the game while it
    /// starts, so no picture of the game is part of this mod. Colours are stored as in <see cref="Pic"/>, but row 0 is
    /// the bottom, as the game keeps its pictures. None of this knows the game, so it can be tested without it.
    /// </summary>
    internal static class AngelArt
    {
        /// <summary>How much wider and higher a body gets: this much on the left, on the right and on top.</summary>
        public const int Side = 4;
        public const int Top = 4;
        /// <summary>The same for a head.</summary>
        public const int HeadSide = 1;
        public const int HeadTop = 2;

        private const int WingWidth = 5;

        // The left wing, from top to bottom. W is white, w is a light shade, g is a dark shade. The right one is mirrored.
        // None of these colours may be one that the game replaces with the colour of a kingdom or a skin.
        private static readonly string[] Up =
        {
            "W....",
            "Ww...",
            "WWw..",
            "wWWw.",
            "gwWWw",
            ".gwWw",
            "..gww",
            "...gg"
        };
        private static readonly string[] Down =
        {
            "Ww...",
            "WWWw.",
            "wWWWw",
            "gwWWw",
            "gwwww",
            ".gwww",
            "..gg."
        };
        private static readonly string[] SmallUp =
        {
            ".W...",
            ".WWw.",
            ".wWWw",
            "..gww",
            "...gg"
        };
        private static readonly string[] SmallDown =
        {
            ".Ww..",
            ".wWWw",
            ".gwww",
            "..gg."
        };

        /// <summary>The figure bobs up and down while it walks, and so do its wings.</summary>
        private static readonly int[] Bob = { 0, 2, 1, 0 };

        private static readonly uint White = Pic.Rgb(255, 255, 255);
        private static readonly uint Light = Pic.Rgb(226, 232, 244);
        private static readonly uint Dark = Pic.Rgb(178, 190, 214);
        private static readonly uint Gold = Pic.Rgb(255, 226, 122);
        private static readonly uint Shine = Pic.Rgb(255, 244, 196);

        /// <summary>One frame of a body with wings behind it. The result is wider and higher, see Side and Top.</summary>
        public static uint[] Body(uint[] figure, int w, int h, int frame, bool swims, bool child)
        {
            int wide = w + 2 * Side;
            int high = h + Top;
            var made = new uint[wide * high];
            int step = frame & 3;
            bool up = step == 0 || step == 3;
            string[] wing = child ? up ? SmallUp : SmallDown : up ? Up : Down;
            // In the water only the upper part of the body is to be seen.
            int bottom = swims ? 1 : (child ? 2 : 3) + Bob[step];
            int middle = wide / 2;
            Wing(made, wide, high, wing, middle - 3 - WingWidth, bottom, false);
            Wing(made, wide, high, wing, middle + 3, bottom, true);
            Lay(figure, w, h, made, wide, Side);
            return made;
        }

        /// <summary>A head with a halo above it.</summary>
        public static uint[] Head(uint[] head, int w, int h)
        {
            int wide = w + 2 * HeadSide;
            int high = h + HeadTop;
            var made = new uint[wide * high];
            Lay(head, w, h, made, wide, HeadSide);
            for (int x = 0; x < wide; x++)
            {
                made[(high - 1) * wide + x] = x == 0 || x == wide - 1 || wide < 5 ? Gold : Shine;
            }
            return made;
        }

        private static void Wing(uint[] to, int w, int h, string[] rows, int left, int bottom, bool mirrored)
        {
            for (int row = 0; row < rows.Length; row++)
            {
                int y = bottom + rows.Length - 1 - row;
                if (y < 0 || y >= h)
                {
                    continue;
                }
                for (int i = 0; i < WingWidth; i++)
                {
                    char c = rows[row][mirrored ? WingWidth - 1 - i : i];
                    int x = left + i;
                    if (c != '.' && x >= 0 && x < w)
                    {
                        to[y * w + x] = c == 'W' ? White : c == 'w' ? Light : Dark;
                    }
                }
            }
        }

        private static void Lay(uint[] from, int w, int h, uint[] to, int wide, int left)
        {
            for (int y = 0; y < h; y++)
            {
                for (int x = 0; x < w; x++)
                {
                    uint c = from[y * w + x];
                    if (c >> 24 != 0)
                    {
                        to[y * wide + left + x] = c;
                    }
                }
            }
        }
    }
}
