using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace HellBelow
{
    /// <summary>A small hand made pixel font, 7 pixels high with one row for tails below the line.</summary>
    internal static class PixelFont
    {
        public const int Height = 8;
        private const int Space = 3;

        // One glyph per line: the character, then its rows from top to bottom.
        private const string Source = @"
A .##. #..# #..# #### #..# #..# #..#
B ###. #..# #..# ###. #..# #..# ###.
C .### #... #... #... #... #... .###
D ###. #..# #..# #..# #..# #..# ###.
E #### #... #... ###. #... #... ####
F #### #... #... ###. #... #... #...
G .### #... #... #.## #..# #..# .###
H #..# #..# #..# #### #..# #..# #..#
I ### .#. .#. .#. .#. .#. ###
J ..## ...# ...# ...# ...# #..# .##.
K #..# #..# #.#. ##.. #.#. #..# #..#
L #... #... #... #... #... #... ####
M #...# ##.## #.#.# #.#.# #...# #...# #...#
N #..# ##.# ##.# #.## #.## #..# #..#
O .##. #..# #..# #..# #..# #..# .##.
P ###. #..# #..# ###. #... #... #...
Q .##. #..# #..# #..# #..# #.#. .#.#
R ###. #..# #..# ###. #.#. #..# #..#
S .### #... #... .##. ...# ...# ###.
T ##### ..#.. ..#.. ..#.. ..#.. ..#.. ..#..
U #..# #..# #..# #..# #..# #..# .##.
V #..# #..# #..# #..# #..# .##. .##.
W #...# #...# #...# #.#.# #.#.# ##.## #...#
X #..# #..# .##. .##. .##. #..# #..#
Y #...# #...# .#.#. ..#.. ..#.. ..#.. ..#..
Z #### ...# ..#. .#.. #... #... ####
a .... .... .##. ...# .### #..# .###
b #... #... ###. #..# #..# #..# ###.
c ... ... .## #.. #.. #.. .##
d ...# ...# .### #..# #..# #..# .###
e .... .... .##. #..# #### #... .###
f .## #.. ##. #.. #.. #.. #..
g .... .... .### #..# #..# .### ...# ###.
h #... #... ###. #..# #..# #..# #..#
i # . # # # # #
j .# .. .# .# .# .# .# #.
k #... #... #..# #.#. ##.. #.#. #..#
l #. #. #. #. #. #. .#
m ..... ..... ##.#. #.#.# #.#.# #.#.# #.#.#
n .... .... ###. #..# #..# #..# #..#
o .... .... .##. #..# #..# #..# .##.
p .... .... ###. #..# #..# ###. #... #...
q .... .... .### #..# #..# .### ...# ...#
r ... ... #.# ##. #.. #.. #..
s .... .... .### #... .##. ...# ###.
t .#. .#. ### .#. .#. .#. .##
u .... .... #..# #..# #..# #..# .###
v ... ... #.# #.# #.# #.# .#.
w ..... ..... #...# #.#.# #.#.# #.#.# .#.#.
x ... ... #.# #.# .#. #.# #.#
y .... .... #..# #..# #..# .### ...# ###.
z .... .... #### ..#. .#.. #... ####
0 .##. #..# #.## ##.# #..# #..# .##.
1 .#. ##. .#. .#. .#. .#. ###
2 ###. ...# ...# .##. #... #... ####
3 ###. ...# ...# .##. ...# ...# ###.
4 #..# #..# #..# #### ...# ...# ...#
5 #### #... #... ###. ...# ...# ###.
6 .##. #... #... ###. #..# #..# .##.
7 #### ...# ...# ..#. ..#. .#.. .#..
8 .##. #..# #..# .##. #..# #..# .##.
9 .##. #..# #..# .### ...# ...# .##.
. . . . . . . #
, .. .. .. .. .. .# .# #.
: . . # . . # .
; .. .. .# .. .. .# #.
! # # # # # . #
? ##. ..# ..# .#. .#. ... .#.
' # # . . . . .
"" #.# #.# ... ... ... ... ...
- ... ... ... ### ... ... ...
_ .... .... .... .... .... .... ####
+ ... ... .#. ### .#. ... ...
= ... ... ### ... ### ... ...
( .# #. #. #. #. #. .#
) #. .# .# .# .# .# #.
[ ## #. #. #. #. #. ##
] ## .# .# .# .# .# ##
/ ..# ..# .#. .#. .#. #.. #..
% #..# ...# ..#. ..#. .#.. #... #..#
* ... #.# .#. #.# ... ... ...
# .#.#. .#.#. ##### .#.#. ##### .#.#. .#.#.
& .#.. #.#. #.#. .#.. #.## #.#. .#.#
< ..# .#. #.. #.. #.. .#. ..#
> #.. .#. ..# ..# ..# .#. #..
$ .#. .## #.. .#. ..# ##. .#.
@ .##. #..# #.## #.## #... #... .###
| # # # # # # #
~ .... .... .#.# #.#. .... .... ....
";

        private static readonly Dictionary<char, string[]> Glyphs = Read();

        private static Dictionary<char, string[]> Read()
        {
            var glyphs = new Dictionary<char, string[]>();
            foreach (string raw in Source.Split('\n'))
            {
                string line = raw.Trim('\r', ' ');
                if (line.Length < 3)
                {
                    continue;
                }
                glyphs[line[0]] = line.Substring(2).Split(' ');
            }
            return glyphs;
        }

        // Letters with accents and the plain letters below them. Kept here because the game's text tables differ between systems.
        private const string Accented =
            "ÀÁÂÃÄÅÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝàáâãäåçèéêëìíîïñòóôõöùúûüýÿĀāĂăĄąĆćĈĉĊċČčĎďĒēĔĕĖėĘęĚěĜĝĞğĠġĢģĤĥĨ" +
            "ĩĪīĬĭĮįİĴĵĶķĹĺĻļĽľŃńŅņŇňŌōŎŏŐőŔŕŖŗŘřŚśŜŝŞşŠšŢţŤťŨũŪūŬŭŮůŰűŲųŴŵŶŷŸŹźŻżŽžḀḁḂḃḄḅḆḇḈḉḊḋḌḍḎḏḐḑḒ" +
            "ḓḔḕḖḗḘḙḚḛḜḝḞḟḠḡḢḣḤḥḦḧḨḩḪḫḬḭḮḯḰḱḲḳḴḵḶḷḸḹḺḻḼḽḾḿṀṁṂṃṄṅṆṇṈṉṊṋṌṍṎṏṐṑṒṓṔṕṖṗṘṙṚṛṜṝṞṟṠṡṢṣṤṥṦṧṨṩṪṫṬ" +
            "ṭṮṯṰṱṲṳṴṵṶṷṸṹṺṻṼṽṾṿẀẁẂẃẄẅẆẇẈẉẊẋẌẍẎẏẐẑẒẓẔẕẖẗẘẙẠạẢảẤấẦầẨẩẪẫẬậẮắẰằẲẳẴẵẶặẸẹẺẻẼẽẾếỀềỂểỄễỆệỈỉỊịỌ" +
            "ọỎỏỐốỒồỔổỖỗỘộỚớỜờỞởỠỡỢợỤụỦủỨứỪừỬửỮữỰựỲỳỴỵỶỷỸỹȘșȚțǍǎǏǐǑǒǓǔǕǖǗǘǙǚǛǜ";
        private const string Unaccented =
            "AAAAAACEEEEIIIINOOOOOUUUUYaaaaaaceeeeiiiinooooouuuuyyAaAaAaCcCcCcCcDdEeEeEeEeEeGgGgGgGgHhI" +
            "iIiIiIiIJjKkLlLlLlNnNnNnOoOoOoRrRrRrSsSsSsSsTtTtUuUuUuUuUuUuWwYyYZzZzZzAaBbBbBbCcDdDdDdDdD" +
            "dEeEeEeEeEeFfGgHhHhHhHhHhIiIiKkKkKkLlLlLlLlMmMmMmNnNnNnNnOoOoOoOoPpPpRrRrRrRrSsSsSsSsSsTtT" +
            "tTtTtUuUuUuUuUuVvVvWwWwWwWwWwXxXxYyZzZzZzhtwyAaAaAaAaAaAaAaAaAaAaAaAaEeEeEeEeEeEeEeEeIiIiO" +
            "oOoOoOoOoOoOoOoOoOoOoOoUuUuUuUuUuUuUuYyYyYyYySsTtAaIiOoUuUuUuUuUu";

        /// <summary>Takes accents off and turns unknown signs into question marks.</summary>
        public static string Plain(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return string.Empty;
            }
            bool simple = true;
            foreach (char c in text)
            {
                if (c > 126 || c < 32)
                {
                    simple = false;
                    break;
                }
            }
            if (simple)
            {
                return text;
            }
            var plain = new StringBuilder();
            foreach (char c in text)
            {
                if (CharUnicodeInfo.GetUnicodeCategory(c) == UnicodeCategory.NonSpacingMark)
                {
                    continue;
                }
                switch (c)
                {
                    case 'ß': plain.Append("ss"); break;
                    case 'æ': plain.Append("ae"); break;
                    case 'Æ': plain.Append("Ae"); break;
                    case 'œ': plain.Append("oe"); break;
                    case 'Œ': plain.Append("Oe"); break;
                    case 'ø': plain.Append('o'); break;
                    case 'Ø': plain.Append('O'); break;
                    case 'ł': plain.Append('l'); break;
                    case 'Ł': plain.Append('L'); break;
                    case 'đ': case 'ð': plain.Append('d'); break;
                    case 'Đ': case 'Ð': plain.Append('D'); break;
                    case 'þ': plain.Append("th"); break;
                    case 'Þ': plain.Append("Th"); break;
                    case 'ı': plain.Append('i'); break;
                    case '\u2018': case '\u2019': case '`': case '\u00b4': plain.Append('\''); break;
                    case '\u2013': case '\u2014': plain.Append('-'); break;
                    default:
                        int accent = c > 126 ? Accented.IndexOf(c) : -1;
                        plain.Append(accent >= 0 ? Unaccented[accent] : c >= 32 && c <= 126 ? c : '?');
                        break;
                }
            }
            return plain.ToString();
        }

        public static int Width(string text)
        {
            int width = 0;
            foreach (char c in Plain(text))
            {
                width += Advance(c);
            }
            return width > 0 ? width - 1 : 0;
        }

        private static int Advance(char c)
        {
            return Glyphs.TryGetValue(c, out string[] rows) ? rows[0].Length + 1 : Space;
        }

        /// <summary>Writes a line and gives back where it ended.</summary>
        public static int Write(Pic pic, string text, int x, int y, uint color, int scale = 1)
        {
            foreach (char c in Plain(text))
            {
                if (Glyphs.TryGetValue(c, out string[] rows))
                {
                    for (int row = 0; row < rows.Length; row++)
                    {
                        for (int column = 0; column < rows[row].Length; column++)
                        {
                            if (rows[row][column] == '#')
                            {
                                if (scale == 1)
                                {
                                    pic.Set(x + column, y + row, color);
                                }
                                else
                                {
                                    pic.Fill(x + column * scale, y + row * scale, scale, scale, color);
                                }
                            }
                        }
                    }
                }
                x += Advance(c) * scale;
            }
            return x;
        }

        public static void WriteShadow(Pic pic, string text, int x, int y, uint color, uint shadow, int scale = 1)
        {
            Write(pic, text, x + scale, y + scale, shadow, scale);
            Write(pic, text, x, y, color, scale);
        }

        public static void Center(Pic pic, string text, int cx, int y, uint color, uint shadow, int scale = 1)
        {
            WriteShadow(pic, text, cx - Width(text) * scale / 2, y, color, shadow, scale);
        }

        /// <summary>Cuts a text so that it fits, with two dots at the end.</summary>
        public static string Fit(string text, int width)
        {
            text = Plain(text);
            if (Width(text) <= width)
            {
                return text;
            }
            while (text.Length > 1 && Width(text + "..") > width)
            {
                text = text.Substring(0, text.Length - 1);
            }
            return text.TrimEnd() + "..";
        }

        public static List<string> Wrap(string text, int width)
        {
            var lines = new List<string>();
            foreach (string paragraph in Plain(text ?? string.Empty).Split('\n'))
            {
                string line = string.Empty;
                foreach (string word in paragraph.Split(' '))
                {
                    string longer = line.Length == 0 ? word : line + " " + word;
                    if (Width(longer) > width && line.Length > 0)
                    {
                        lines.Add(line);
                        line = word;
                    }
                    else
                    {
                        line = longer;
                    }
                }
                lines.Add(line);
            }
            return lines;
        }
    }
}
