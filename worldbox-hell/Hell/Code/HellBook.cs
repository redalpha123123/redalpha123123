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

    /// <summary>One damned person: who they were, what they did and how long they stay.</summary>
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
        public int SentenceYears;
        public float Points;
        public Sin Worst;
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
        public int PhenotypeIndex;
        public int PhenotypeShade;
        public int Head = -1;
        public int Level = 1;

        public bool Eternal => SentenceYears < 0;

        /// <summary>In the list of traits of somebody who was dragged down without a sin to their name.</summary>
        public const string Pure = "@pure";

        /// <summary>1 to 7 for the seven sins, 8 for the Pit at the very bottom. Only the worst go there, even when everybody stays for ever.</summary>
        public int Circle => Eternal && Points >= SinBook.EternalPoints ? HellBook.Pit : (int)Worst + 1;

        public float YearsServed(double now)
        {
            return (float)Math.Max(0.0, (now - DiedAt) / HellBook.SecondsPerYear);
        }

        public int YearsLeft(double now)
        {
            return Eternal ? -1 : Math.Max(0, (int)Math.Ceiling(SentenceYears - YearsServed(now)));
        }

        /// <summary>Who is worth remembering when Hell gets too full for every single name.</summary>
        public float Fame => Points + (Favorite ? 1000f : 0f) + (int)Rank * 40f + (Demon ? 60f : 0f) + Math.Min(60, Kills);

        public string[] TraitList()
        {
            return Traits.Length == 0 ? new string[0] : Traits.Split(',');
        }
    }

    /// <summary>Everybody in Hell, with the numbers around them. Knows nothing about the game or the screen.</summary>
    internal sealed class HellBook
    {
        public const double SecondsPerYear = 60.0;
        public const int Pit = 8;
        public const int CircleCount = 9;
        public const int MostSouls = 1200;
        public const int DemonYears = 150;
        private const char Field = '\u001f';
        private const char Line = '\n';

        public readonly List<Soul> Souls = new List<Soul>();
        /// <summary>Souls whose names Hell has forgotten, by circle.</summary>
        public readonly int[] Nameless = new int[CircleCount];
        public long Damned;
        public long Released;
        public long Pardoned;
        public long Judged;
        private double _lastFade;

        /// <summary>Raised for every soul that has served its time.</summary>
        public Action<Soul> OnReleased;
        public Action<Soul> OnDemon;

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

        /// <summary>Everybody who never gets out, in whatever circle they are.</summary>
        public int CountForever()
        {
            int count = Nameless[Pit];
            foreach (Soul soul in Souls)
            {
                if (soul.Eternal)
                {
                    count++;
                }
            }
            return count;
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
            Damned++;
            if (Souls.Count > MostSouls)
            {
                ForgetSome();
            }
        }

        /// <summary>A runaway is back. Nobody counts twice, but running away costs another 25 years.</summary>
        public void TakeBack(Soul soul, double now)
        {
            if (!soul.Eternal)
            {
                soul.SentenceYears = Math.Max(soul.SentenceYears, (int)soul.YearsServed(now)) + 25;
            }
            soul.Fugitive = true;
            Souls.Add(soul);
            if (Souls.Count > MostSouls)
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

        /// <summary>Drops the least known tenth of the names. They stay in Hell as nameless souls.</summary>
        private void ForgetSome()
        {
            var byFame = new List<Soul>(Souls);
            byFame.Sort((a, b) => a.Fame.CompareTo(b.Fame));
            var gone = new HashSet<Soul>();
            for (int i = 0; i < MostSouls / 10; i++)
            {
                gone.Add(byFame[i]);
                // The nameless leave the seven circles little by little. Whoever has to stay for ever is counted in the Pit.
                Nameless[byFame[i].Eternal ? Pit : byFame[i].Circle]++;
            }
            Souls.RemoveAll(gone.Contains);
        }

        public bool Remove(Soul soul)
        {
            return Souls.Remove(soul);
        }

        /// <summary>Lets out who has served the sentence and turns the oldest souls into demons.</summary>
        public void Tick(double now)
        {
            for (int i = Souls.Count - 1; i >= 0; i--)
            {
                Soul soul = Souls[i];
                if (soul.Eternal)
                {
                    if (!soul.Demon && soul.YearsServed(now) >= DemonYears)
                    {
                        soul.Demon = true;
                        OnDemon?.Invoke(soul);
                    }
                    continue;
                }
                if (soul.YearsServed(now) >= soul.SentenceYears)
                {
                    Souls.RemoveAt(i);
                    Released++;
                    OnReleased?.Invoke(soul);
                }
            }
            // The nameless leave little by little: about one in twenty every ten years. Nobody leaves the Pit.
            if (now < _lastFade)
            {
                _lastFade = now;
            }
            while (now - _lastFade >= 10 * SecondsPerYear)
            {
                _lastFade += 10 * SecondsPerYear;
                for (int circle = 1; circle < Pit; circle++)
                {
                    int leaving = (Nameless[circle] + 19) / 20;
                    Nameless[circle] -= leaving;
                    Released += leaving;
                }
                if (IsQuiet())
                {
                    _lastFade = now;
                }
            }
        }

        private bool IsQuiet()
        {
            for (int circle = 1; circle < Pit; circle++)
            {
                if (Nameless[circle] > 0)
                {
                    return false;
                }
            }
            return true;
        }

        public List<Soul> Worst(int count)
        {
            var sorted = new List<Soul>(Souls);
            sorted.Sort((a, b) => b.Fame.CompareTo(a.Fame));
            if (sorted.Count > count)
            {
                sorted.RemoveRange(count, sorted.Count - count);
            }
            return sorted;
        }

        public List<Soul> Newest(int count)
        {
            var sorted = new List<Soul>(Souls);
            sorted.Sort((a, b) => b.DiedAt.CompareTo(a.DiedAt));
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
            text.Append("1").Append(Field).Append(Damned).Append(Field).Append(Released).Append(Field).Append(Pardoned)
                .Append(Field).Append(Judged).Append(Field).Append(Number(_lastFade));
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
        public static HellBook Decode(string text)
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
            HellBook book = ReadHead(lines[0].Split(Field));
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

        private static HellBook ReadHead(string[] head)
        {
            if (head.Length < 6 || head[0] != "1")
            {
                return null;
            }
            try
            {
                var book = new HellBook
                {
                    Damned = Long(head[1]),
                    Released = Long(head[2]),
                    Pardoned = Long(head[3]),
                    Judged = Long(head[4]),
                    _lastFade = Real(head[5])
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
                Clean(s.Killer), s.Cause, Number(s.DiedAt), s.SentenceYears, Number(s.Points), (int)s.Worst, s.Skin, s.Hair, s.Cloth,
                s.X, s.Y, s.KingdomId, s.CityId, s.SubspeciesId, s.CultureId, s.LanguageId, s.ReligionId, s.ClanId,
                deeds, Clean(s.Traits), s.PhenotypeIndex, s.PhenotypeShade, s.Head, s.Level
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
                    SentenceYears = (int)Long(f[12]),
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
                    Level = (int)Long(f[32])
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
