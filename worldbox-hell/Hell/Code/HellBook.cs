using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Text;

namespace HellBelow
{
    internal enum Rank
    {
        Commoner = 0,
        Warrior = 1,
        Leader = 2,
        King = 3
    }

    /// <summary>Why somebody is in Heaven. The number is stored in save files and is also the part of Heaven they live in.</summary>
    internal enum Grace
    {
        /// <summary>Not in Heaven.</summary>
        None = 0,
        /// <summary>Died as a child.</summary>
        Innocent = 1,
        /// <summary>Did more good than bad and never broke the law.</summary>
        Good = 2,
        /// <summary>Blessed, a chosen one, or picked by the player.</summary>
        Chosen = 3
    }

    /// <summary>One dead person in Hell or in Heaven: who they were and what they did.</summary>
    internal sealed class Soul
    {
        public long Id;
        public string Name = string.Empty;
        public string AssetId = "human";
        public bool Female;
        public Rank Rank;
        public bool Favorite;
        public int Age;
        public int Kills;
        public string Kingdom = string.Empty;
        public string City = string.Empty;
        public string Killer = string.Empty;
        /// <summary>The game's own number for the cause of death.</summary>
        public int Cause;
        /// <summary>World time of death in seconds. A year has 60.</summary>
        public double DiedAt;
        public float Points;
        public Sin Worst;
        public Grace Grace;
        public uint Skin = 0xFFBAD6F5;
        public uint Hair = 0xFF2A3A55;
        public uint Cloth = 0xFF8A8A8A;
        public int X;
        public int Y;
        public long KingdomId = -1L;
        public long CityId = -1L;
        public long SubspeciesId = -1L;
        public long CultureId = -1L;
        public long LanguageId = -1L;
        public long ReligionId = -1L;
        public long ClanId = -1L;
        /// <summary>Has suffered so long that nothing human is left.</summary>
        public bool Demon;
        /// <summary>Has already climbed out of Hell once and was sent back.</summary>
        public bool Fugitive;
        public readonly int[] Deeds = new int[SinBook.DeedCount];
        public string Traits = string.Empty;
        /// <summary>The book was too full for this name. The soul is still there, without it. Not stored.</summary>
        public bool Forgotten;
        public int PhenotypeIndex;
        public int PhenotypeShade;
        public int Head = -1;
        public int Level = 1;

        /// <summary>In the list of traits of somebody who was dragged down without a sin to their name.</summary>
        public const string Pure = "@pure";

        /// <summary>In the list of traits of somebody in Heaven who had children, and of somebody the player picked.</summary>
        public const string Family = "@family";
        public const string Picked = "@picked";

        /// <summary>
        /// In Hell 1 to 7 for the seven sins, and 8 for the Pit at the very bottom where only the worst go.
        /// In Heaven the part of Heaven they live in.
        /// </summary>
        public int Circle => Grace != Grace.None ? (int)Grace : Points >= SinBook.PitPoints ? HellBook.Pit : (int)Worst + 1;

        public int YearsThere(double now)
        {
            return (int)Math.Max(0.0, (now - DiedAt) / HellBook.SecondsPerYear);
        }

        /// <summary>Who is worth remembering when there are too many souls for every single name.</summary>
        public float Fame => Points + (Favorite ? 1000f : 0f) + (int)Rank * 40f + (Demon ? 60f : 0f) + (Grace == Grace.Chosen ? 200f : 0f) + (Grace == Grace.None ? Math.Min(60, Kills) : 0);

        public string[] TraitList()
        {
            return Traits.Length == 0 ? new string[0] : Traits.Split(',');
        }
    }

    /// <summary>
    /// Everybody in Hell, with the numbers around them. Heaven is a second book of the same kind.
    /// Nobody ever leaves by waiting. Knows nothing about the game or the screen.
    /// </summary>
    internal sealed class HellBook
    {
        public const double SecondsPerYear = 60.0;
        public const int Pit = 8;
        public const int CircleCount = 9;
        public const int MostSouls = 1200;
        public const int MostBlessed = 600;
        public const int DemonYears = 150;
        private const char Field = '\u001f';
        private const char Line = '\n';

        public readonly List<Soul> Souls = new List<Soul>();
        /// <summary>Souls whose names are forgotten, by circle.</summary>
        public readonly int[] Nameless = new int[CircleCount];
        /// <summary>How many came here in all the years.</summary>
        public long Arrived;
        public long Pardoned;
        public long Judged;

        /// <summary>Raised when somebody has burned in the Pit for so long that only a demon is left.</summary>
        public Action<Soul> OnDemon;

        /// <summary>How many names the book keeps.</summary>
        private readonly int _most;

        public HellBook(int most = MostSouls)
        {
            _most = most;
        }

        public int Count
        {
            get
            {
                int count = Souls.Count;
                foreach (int nameless in Nameless)
                {
                    count += nameless;
                }
                return count;
            }
        }

        public int CountIn(int circle)
        {
            int count = Nameless[circle];
            foreach (Soul soul in Souls)
            {
                if (soul.Circle == circle)
                {
                    count++;
                }
            }
            return count;
        }

        public void CountAll(int[] into)
        {
            Array.Copy(Nameless, into, CircleCount);
            foreach (Soul soul in Souls)
            {
                into[soul.Circle]++;
            }
        }

        public Soul Find(long id)
        {
            foreach (Soul soul in Souls)
            {
                if (soul.Id == id)
                {
                    return soul;
                }
            }
            return null;
        }

        public void Add(Soul soul)
        {
            Souls.Add(soul);
            Arrived++;
            if (Souls.Count > _most)
            {
                ForgetSome();
            }
        }

        /// <summary>A runaway is back. Nobody counts twice.</summary>
        public void TakeBack(Soul soul)
        {
            soul.Fugitive = true;
            Souls.Add(soul);
            if (Souls.Count > _most)
            {
                ForgetSome();
            }
        }

        /// <summary>One soul as a line of text, for the body it wears while it walks the earth again.</summary>
        public static string Pack(Soul soul)
        {
            var text = new StringBuilder();
            Write(text, soul);
            return text.ToString();
        }

        /// <summary>The other way round. Null when the text is damaged.</summary>
        public static Soul Unpack(string text)
        {
            return string.IsNullOrEmpty(text) ? null : Read(text.Split(Field));
        }

        /// <summary>Drops the least known tenth of the names. They stay where they are as nameless souls.</summary>
        private void ForgetSome()
        {
            var byFame = new List<Soul>(Souls);
            byFame.Sort((a, b) => a.Fame.CompareTo(b.Fame));
            var gone = new HashSet<Soul>();
            for (int i = 0; i < _most / 10; i++)
            {
                gone.Add(byFame[i]);
                byFame[i].Forgotten = true;
                Nameless[byFame[i].Circle]++;
            }
            Souls.RemoveAll(gone.Contains);
        }

        public bool Remove(Soul soul)
        {
            return Souls.Remove(soul);
        }

        /// <summary>Turns the oldest souls in the Pit into demons.</summary>
        public void Tick(double now)
        {
            foreach (Soul soul in Souls)
            {
                if (!soul.Demon && soul.Circle == Pit && soul.YearsThere(now) >= DemonYears)
                {
                    soul.Demon = true;
                    OnDemon?.Invoke(soul);
                }
            }
        }

        /// <summary>The souls that are most worth remembering.</summary>
        public List<Soul> Top(int count)
        {
            return First(count, (a, b) => b.Fame.CompareTo(a.Fame));
        }

        /// <summary>The worst sinners, or the best people in Heaven.</summary>
        public List<Soul> Best(int count)
        {
            return First(count, (a, b) => a.Grace == Grace.Chosen != (b.Grace == Grace.Chosen) ? b.Grace.CompareTo(a.Grace) : b.Points.CompareTo(a.Points));
        }

        public List<Soul> Newest(int count)
        {
            return First(count, (a, b) => b.DiedAt.CompareTo(a.DiedAt));
        }

        /// <summary>Equal souls always come in the same order, or the list would jump around.</summary>
        private List<Soul> First(int count, Comparison<Soul> compare)
        {
            var sorted = new List<Soul>(Souls);
            sorted.Sort((a, b) =>
            {
                int order = compare(a, b);
                order = order != 0 ? order : a.DiedAt.CompareTo(b.DiedAt);
                return order != 0 ? order : a.Id.CompareTo(b.Id);
            });
            if (sorted.Count > count)
            {
                sorted.RemoveRange(count, sorted.Count - count);
            }
            return sorted;
        }

        // ---- save files ----

        public string Encode()
        {
            var text = new StringBuilder();
            // The two zeros stood for released souls and their clock when Hell still let people go.
            text.Append("1").Append(Field).Append(Arrived).Append(Field).Append('0').Append(Field).Append(Pardoned)
                .Append(Field).Append(Judged).Append(Field).Append('0');
            foreach (int nameless in Nameless)
            {
                text.Append(Field).Append(nameless);
            }
            foreach (Soul soul in Souls)
            {
                text.Append(Line);
                Write(text, soul);
            }
            return Squeeze(Encoding.UTF8.GetBytes(text.ToString()));
        }

        /// <summary>Packs the text small. Where the system cannot do that, it stays big and starts with an equals sign.</summary>
        private static string Squeeze(byte[] raw)
        {
            try
            {
                return Deflate(raw);
            }
            catch (Exception)
            {
                return "=" + Convert.ToBase64String(raw);
            }
        }

        private static string Deflate(byte[] raw)
        {
            using (var packed = new MemoryStream())
            {
                using (var deflate = new DeflateStream(packed, CompressionMode.Compress, true))
                {
                    deflate.Write(raw, 0, raw.Length);
                }
                return Convert.ToBase64String(packed.ToArray());
            }
        }

        /// <summary>Reads a stored Hell. A damaged soul is skipped, a damaged whole gives null.</summary>
        public static HellBook Decode(string text, int most = MostSouls)
        {
            if (string.IsNullOrEmpty(text))
            {
                return null;
            }
            string plain;
            try
            {
                if (text[0] == '=')
                {
                    plain = Encoding.UTF8.GetString(Convert.FromBase64String(text.Substring(1)));
                }
                else
                {
                    plain = Inflate(text);
                }
            }
            catch (Exception)
            {
                return null;
            }
            string[] lines = plain.Split(Line);
            HellBook book = ReadHead(lines[0].Split(Field), most);
            if (book == null)
            {
                return null;
            }
            for (int i = 1; i < lines.Length; i++)
            {
                Soul soul = Read(lines[i].Split(Field));
                if (soul != null)
                {
                    book.Souls.Add(soul);
                }
            }
            return book;
        }

        private static string Inflate(string text)
        {
            using (var packed = new MemoryStream(Convert.FromBase64String(text)))
            using (var deflate = new DeflateStream(packed, CompressionMode.Decompress))
            using (var reader = new StreamReader(deflate, Encoding.UTF8))
            {
                return reader.ReadToEnd();
            }
        }

        private static HellBook ReadHead(string[] head, int most)
        {
            if (head.Length < 6 || head[0] != "1")
            {
                return null;
            }
            try
            {
                var book = new HellBook(most)
                {
                    Arrived = Long(head[1]),
                    Pardoned = Long(head[3]),
                    Judged = Long(head[4])
                };
                for (int i = 0; i < CircleCount && 6 + i < head.Length; i++)
                {
                    book.Nameless[i] = (int)Clamp(Long(head[6 + i]), 0, 1000000);
                }
                return book;
            }
            catch (Exception)
            {
                return null;
            }
        }

        private static string Clean(string value)
        {
            return string.IsNullOrEmpty(value) ? string.Empty : value.Replace(Field, ' ').Replace(Line, ' ').Replace('\r', ' ');
        }

        private static void Write(StringBuilder text, Soul s)
        {
            int flags = (s.Female ? 1 : 0) | (s.Favorite ? 2 : 0) | (s.Demon ? 4 : 0) | (s.Fugitive ? 8 : 0);
            var deeds = new StringBuilder();
            for (int i = 0; i < s.Deeds.Length; i++)
            {
                if (s.Deeds[i] > 0)
                {
                    deeds.Append(deeds.Length > 0 ? "," : string.Empty).Append(i).Append(':').Append(s.Deeds[i]);
                }
            }
            object[] fields =
            {
                s.Id, Clean(s.Name), Clean(s.AssetId), flags, (int)s.Rank, s.Age, s.Kills, Clean(s.Kingdom), Clean(s.City),
                Clean(s.Killer), s.Cause, Number(s.DiedAt), -1, Number(s.Points), (int)s.Worst, s.Skin, s.Hair, s.Cloth,
                s.X, s.Y, s.KingdomId, s.CityId, s.SubspeciesId, s.CultureId, s.LanguageId, s.ReligionId, s.ClanId,
                deeds, Clean(s.Traits), s.PhenotypeIndex, s.PhenotypeShade, s.Head, s.Level, (int)s.Grace
            };
            for (int i = 0; i < fields.Length; i++)
            {
                if (i > 0)
                {
                    text.Append(Field);
                }
                text.Append(fields[i]);
            }
        }

        private static Soul Read(string[] f)
        {
            if (f.Length < 33)
            {
                return null;
            }
            try
            {
                int flags = (int)Long(f[3]);
                var soul = new Soul
                {
                    Id = Long(f[0]),
                    Name = f[1],
                    AssetId = f[2],
                    Female = (flags & 1) != 0,
                    Favorite = (flags & 2) != 0,
                    Demon = (flags & 4) != 0,
                    Fugitive = (flags & 8) != 0,
                    Rank = (Rank)Clamp(Long(f[4]), 0, 3),
                    Age = (int)Long(f[5]),
                    Kills = (int)Long(f[6]),
                    Kingdom = f[7],
                    City = f[8],
                    Killer = f[9],
                    Cause = (int)Long(f[10]),
                    DiedAt = Real(f[11]),
                    Points = (float)Real(f[13]),
                    Worst = (Sin)Clamp(Long(f[14]), 0, SinBook.SinCount - 1),
                    Skin = (uint)Long(f[15]),
                    Hair = (uint)Long(f[16]),
                    Cloth = (uint)Long(f[17]),
                    X = (int)Long(f[18]),
                    Y = (int)Long(f[19]),
                    KingdomId = Long(f[20]),
                    CityId = Long(f[21]),
                    SubspeciesId = Long(f[22]),
                    CultureId = Long(f[23]),
                    LanguageId = Long(f[24]),
                    ReligionId = Long(f[25]),
                    ClanId = Long(f[26]),
                    Traits = f[28],
                    PhenotypeIndex = (int)Long(f[29]),
                    PhenotypeShade = (int)Long(f[30]),
                    Head = (int)Long(f[31]),
                    Level = (int)Long(f[32]),
                    // Older worlds do not have it.
                    Grace = f.Length > 33 ? (Grace)Clamp(Long(f[33]), 0, 3) : Grace.None
                };
                foreach (string pair in f[27].Split(','))
                {
                    int colon = pair.IndexOf(':');
                    if (colon <= 0)
                    {
                        continue;
                    }
                    long deed = Long(pair.Substring(0, colon));
                    if (deed >= 0 && deed < SinBook.DeedCount)
                    {
                        soul.Deeds[deed] = (int)Long(pair.Substring(colon + 1));
                    }
                }
                return soul;
            }
            catch (Exception)
            {
                return null;
            }
        }

        private static long Clamp(long value, long min, long max)
        {
            return value < min ? min : value > max ? max : value;
        }

        private static string Number(double value)
        {
            return value.ToString("0.##", CultureInfo.InvariantCulture);
        }

        private static long Long(string value)
        {
            return long.Parse(value, NumberStyles.Integer, CultureInfo.InvariantCulture);
        }

        private static double Real(string value)
        {
            return double.Parse(value, NumberStyles.Float, CultureInfo.InvariantCulture);
        }
    }
}
