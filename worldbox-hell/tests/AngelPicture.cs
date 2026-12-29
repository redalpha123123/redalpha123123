using HellBelow;

/// <summary>
/// Shows what the wings and halos look like. The figures here are drawn for this picture only. In the game, the mod puts
/// its wings on the game's own figures.
/// </summary>
internal static class AngelPicture
{
    // s skin, t skin in the shade, c cloth, d cloth in the shade, h hair, b boot
    private static readonly string[][] Bodies =
    {
        new[] { "..........", "..........", "..........", "...scct...", "..sscct...", "..t.ccdt..", "....ccd...", "....ddd...", "....s.s...", "....b.b..." },
        new[] { "..........", "...scct...", "..sccct...", ".s..ccdt..", "....ccd...", "....ddd...", "...s...s..", "..b....b..", "..........", ".........." },
        new[] { "..........", "..........", "...scct...", ".ssccctt..", "....ccd...", "....ddd...", "...s..s...", "...b...b..", "..........", ".........." },
        new[] { "..........", "..........", "..........", "...scct...", "..sccctt..", "....ccd...", "....ccd...", "....ddd...", "...s..s...", "...b...b.." }
    };
    private static readonly string[] Head = { "hhhh", "hsst", "hsst", ".sst" };
    private static readonly int[] Neck = { 7, 9, 8, 7 };

    public static Pic Paint()
    {
        var pic = new Pic(118, 62);
        var grain = new Grain(7);
        for (int y = 0; y < pic.H; y++)
        {
            for (int x = 0; x < pic.W; x++)
            {
                pic.Set(x, y, Pic.Shade(Pic.Rgb(104, 158, 74), 96 + (grain.At(x, y) & 7)));
            }
        }
        for (int i = 0; i < 4; i++)
        {
            Angel(pic, 5 + i * 28, 28, i, Pic.Hex(0xF6E7A8), Pic.Hex(0xD9BE6C), i % 2 == 0 ? Pic.Hex(0xE8C15A) : Pic.Hex(0x7A4A26), true);
            Angel(pic, 5 + i * 28, 57, i, Pic.Hex(0x4A86DE), Pic.Hex(0x2F5DA8), i % 2 == 0 ? Pic.Hex(0x3A2A20) : Pic.Hex(0xA8642C), i < 2);
        }
        return pic;
    }

    private static void Angel(Pic pic, int left, int foot, int frame, uint cloth, uint shade, uint hair, bool holy)
    {
        uint[] body = Read(Bodies[frame], cloth, shade, hair);
        uint[] head = Read(Head, cloth, shade, hair);
        int w = 10, h = 10, headWide = 4, headHigh = 4;
        int x = left + AngelArt.Side, headX = 3;
        if (holy)
        {
            body = AngelArt.Body(body, w, h, frame, false, false);
            w += 2 * AngelArt.Side;
            h += AngelArt.Top;
            x -= AngelArt.Side;
            head = AngelArt.Head(head, headWide, headHigh);
            headWide += 2 * AngelArt.HeadSide;
            headHigh += AngelArt.HeadTop;
            headX -= AngelArt.HeadSide;
        }
        Put(pic, body, w, h, x, foot);
        Put(pic, head, headWide, headHigh, left + AngelArt.Side + headX, foot - Neck[frame]);
    }

    private static uint[] Read(string[] rows, uint cloth, uint shade, uint hair)
    {
        int w = rows[0].Length;
        var read = new uint[w * rows.Length];
        for (int row = 0; row < rows.Length; row++)
        {
            for (int x = 0; x < w; x++)
            {
                uint c = 0u;
                switch (rows[row][x])
                {
                    case 's': c = Pic.Hex(0xFFDCBE); break;
                    case 't': c = Pic.Hex(0xE6B48E); break;
                    case 'c': c = cloth; break;
                    case 'd': c = shade; break;
                    case 'h': c = hair; break;
                    case 'b': c = Pic.Hex(0x4A3020); break;
                }
                read[(rows.Length - 1 - row) * w + x] = c;
            }
        }
        return read;
    }

    private static void Put(Pic pic, uint[] pixels, int w, int h, int left, int foot)
    {
        for (int y = 0; y < h; y++)
        {
            for (int x = 0; x < w; x++)
            {
                uint c = pixels[y * w + x];
                if (c != 0u)
                {
                    pic.Set(left + x, foot - 1 - y, c);
                }
            }
        }
    }
}
