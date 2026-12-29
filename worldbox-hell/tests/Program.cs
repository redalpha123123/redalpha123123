using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text.Json;
using HellBelow;

/// <summary>
/// Checks the rules of sin and the books of souls, and paints pictures of Hell and Heaven. Run it from anywhere:
///   dotnet run --project tests                    all checks
///   dotnet run --project tests -- pictures out    also paints every place, list and card into the folder "out"
///   dotnet run --project tests -- icons Hell      also paints the icons of the mod
/// </summary>
internal static class Program
{
    private static int _failed;
    private static int _passed;

    private static int Main(string[] args)
    {
        Rules();
        Graces();
        Book();
        Damaged();
        Crowd();
        Texts();
        Typing();
        Journeys();
        Full();
        Screen();
        Wings();
        if (args.Length > 1 && args[0] == "pictures")
        {
            Pictures(args[1]);
        }
        if (args.Length > 1 && args[0] == "icons")
        {
            string icons = Path.Combine(args[1], "GameResources", "ui", "Icons", "hell");
            Directory.CreateDirectory(icons);
            foreach (string name in Icons.Names)
            {
                Save(Icons.Paint(name), Path.Combine(icons, name + ".png"), 1, true);
            }
            Save(Icons.Cover(), Path.Combine(args[1], "icon.png"), 4, true);
        }
        Console.WriteLine(_failed == 0 ? $"All {_passed} checks passed." : $"{_failed} of {_failed + _passed} checks FAILED.");
        return _failed == 0 ? 0 : 1;
    }

    private static void Check(bool ok, string what)
    {
        if (ok)
        {
            _passed++;
            return;
        }
        _failed++;
        Console.WriteLine("FAILED: " + what);
    }

    private static Life With(params (Deed deed, int times)[] deeds)
    {
        var life = new Life { Age = 30, Births = 0, Level = 3, YearsSinceSin = 0f };
        foreach ((Deed deed, int times) in deeds)
        {
            life.Deeds[(int)deed] = times;
        }
        return life;
    }

    private static void Rules()
    {
        Verdict clean = SinBook.Judge(With(), Strictness.Merciless);
        Check(!clean.Damned && clean.Bad == 0f, "a clean life never goes to Hell, not even when Hell is merciless");
        Check(SinBook.Judge(With((Deed.Murder, 1)), Strictness.Fair).Damned, "one murder is enough for a fair Hell");
        Check(SinBook.Judge(With((Deed.Murder, 1)), Strictness.Fair).Worst == Sin.Wrath, "a murderer goes to Wrath");
        Check(!SinBook.Judge(With((Deed.WarKill, 1)), Strictness.Fair).Damned, "one kill in a war is forgiven by a fair Hell");
        Check(SinBook.Judge(With((Deed.WarKill, 1)), Strictness.Merciless).Damned, "a merciless Hell takes everybody with any sin");
        Check(SinBook.Judge(With((Deed.Theft, 2)), Strictness.Fair).Worst == Sin.Greed, "thieves go to Greed");
        Check(SinBook.Judge(With((Deed.StartedWar, 2)), Strictness.Fair).Worst == Sin.Pride, "warmongers go to Pride");
        Check(SinBook.Judge(With((Deed.Rebellion, 1)), Strictness.Fair).Worst == Sin.Envy, "traitors go to Envy");
        Check(SinBook.Judge(With((Deed.AteFlesh, 1)), Strictness.Fair).Worst == Sin.Gluttony, "cannibals go to Gluttony");

        Life lustful = With();
        lustful.Traits.Add("lustful");
        Check(!SinBook.Judge(lustful, Strictness.Fair).Damned, "a weakness alone is not enough");
        lustful.Births = 3;
        Verdict affairs = SinBook.Judge(lustful, Strictness.Fair);
        Check(affairs.Damned && affairs.Worst == Sin.Lust, "too many affairs lead to Lust");

        Life idle = With();
        idle.Age = 60;
        idle.Level = 1;
        Verdict lazy = SinBook.Judge(idle, Strictness.Fair);
        Check(!lazy.Damned && lazy.Grace == Grace.None && lazy.Bad > 0f, "a wasted life alone breaks no law, but it is no way to Heaven either");
        idle.Traits.Add("greedy");
        lazy = SinBook.Judge(idle, Strictness.Fair);
        Check(lazy.Damned && lazy.Worst == Sin.Sloth, "a wasted life with a bad habit leads to Sloth");
        idle.Traits.Clear();
        idle.Births = 2;
        Check(SinBook.Judge(idle, Strictness.Fair).Grace == Grace.Good, "parents did not waste their life");
        idle.Births = 0;
        idle.Deeds[(int)Deed.Gift] = 5;
        Check(SinBook.Judge(idle, Strictness.Fair).Charges.Exists(c => c.Trait == "@idle"), "a few gifts do not make up for a wasted life");

        Life miser = With();
        miser.Wealth = 600;
        Check(SinBook.Judge(miser, Strictness.Fair).Worst == Sin.Greed && SinBook.Judge(miser, Strictness.Fair).Damned, "misers go to Greed");
        miser.Ruler = true;
        Check(SinBook.Judge(miser, Strictness.Merciless).Bad == 0f, "the taxes of a small kingdom are no sin");
        miser.Wealth = 5000;
        Verdict hoarder = SinBook.Judge(miser, Strictness.Fair);
        Check(hoarder.Bad > 0f && !hoarder.Damned, "a peaceful king is not damned for his treasure alone");
        miser.Deeds[(int)Deed.TookCity] = 1;
        Verdict conqueror = SinBook.Judge(miser, Strictness.Fair);
        Check(conqueror.Damned && conqueror.Worst == Sin.Pride, "a rich conqueror goes to Pride");
        Life poor = With();
        poor.Wealth = 150;
        Check(SinBook.Judge(poor, Strictness.Merciless).Bad == 0f, "a few savings are no sin");
        Life placed = With((Deed.Murder, 1));
        placed.Traits.Add("miracle_born");
        Check(SinBook.Judge(placed, Strictness.Fair).Good == 0f, "people put down by the player get nothing for it");
        Life hunter = With();
        hunter.Meals = 12;
        hunter.Kills = 9;
        hunter.MealsNeeded = 3f;
        Check(SinBook.Judge(hunter, Strictness.Merciless).Bad == 0f, "a hunter is no glutton");
        Life berries = With();
        berries.Meals = 11;
        berries.MealsNeeded = 5.7f;
        Check(SinBook.Judge(berries, Strictness.Merciless).Bad == 0f, "living on berries is no sin");
        berries.Traits.Add("gluttonous");
        Check(SinBook.Judge(berries, Strictness.Fair).Charges.Exists(c => c.Trait == "@feast"), "but gluttons are watched more closely");
        Life eater = With();
        eater.Meals = 60;
        eater.MealsNeeded = 10f;
        Check(SinBook.Judge(eater, Strictness.Fair).Worst == Sin.Gluttony && SinBook.Judge(eater, Strictness.Fair).Damned, "overeating leads to Gluttony");
        eater.MealsNeeded = 55f;
        Check(!SinBook.Judge(eater, Strictness.Merciless).Damned, "eating enough is no sin");

        Life sorry = With((Deed.Theft, 2));
        Check(SinBook.Judge(sorry, Strictness.Fair).Damned, "two thefts are enough");
        sorry.YearsSinceSin = 50f;
        Check(!SinBook.Judge(sorry, Strictness.Fair).Damned, "old sins weigh less");
        Life saint = With((Deed.Theft, 2), (Deed.Gift, 6), (Deed.WroteBook, 1));
        Check(!SinBook.Judge(saint, Strictness.Fair).Damned, "good deeds count against the bad ones");
        Check(SinBook.Judge(saint, Strictness.Merciless).Damned, "but a merciless Hell does not care");

        for (int i = 0; i < SinBook.DeedCount; i++)
        {
            Weight weight = SinBook.Of((Deed)i);
            Check(weight.Points != 0f && weight.Most > 0f, "deed " + (Deed)i + " has a weight");
        }
        Verdict mixed = SinBook.Judge(saint, Strictness.Fair);
        Check(mixed.Deciding(Strictness.Fair) == mixed.Total && mixed.Deciding(Strictness.Merciless) == mixed.Bad && mixed.Total < mixed.Bad, "the number that decides");
        Check(new Soul { Points = 12f, Worst = Sin.Greed }.Circle == 3, "small sinners stay in the circle of their worst sin");
        Check(new Soul { Points = 100f, Worst = Sin.Greed }.Circle == HellBook.Pit, "the worst go to the Pit");
        Check(new Soul { Points = 500f, Grace = Grace.Good }.Circle == 2, "a good soul is never in the Pit");
    }

    /// <summary>Who goes to Heaven.</summary>
    private static void Graces()
    {
        Grace Of(Life life, Strictness strictness = Strictness.Fair)
        {
            return SinBook.Judge(life, strictness).Grace;
        }
        Life WithTrait(string trait, params (Deed deed, int times)[] deeds)
        {
            Life life = With(deeds);
            life.Traits.Add(trait);
            return life;
        }
        Check(Of(With()) == Grace.Good, "a clean life leads to Heaven");
        Check(Of(With((Deed.Theft, 1), (Deed.WroteBook, 3))) == Grace.None, "a thief broke the law, however good the rest was");
        Check(!SinBook.Judge(With((Deed.Theft, 1)), Strictness.Fair).Damned, "but one theft is not enough for Hell either");
        Check(Of(With((Deed.WarKill, 2))) == Grace.None && Of(With((Deed.WarKill, 2), (Deed.Friendship, 4))) == Grace.Good, "a soldier has to make up for the war");
        Check(Of(With((Deed.Murder, 1))) == Grace.None, "a murderer does not go to Heaven");
        Check(Of(WithTrait("greedy")) == Grace.None && Of(WithTrait("honest")) == Grace.Good, "a bad habit has to be made up for");
        Life chosen = With((Deed.Murder, 9));
        chosen.Picked = true;
        Verdict safe = SinBook.Judge(chosen, Strictness.Merciless);
        Check(safe.Grace == Grace.Chosen && !safe.Damned, "whoever the player picked goes to Heaven, whatever they did");
        Check(Of(WithTrait("chosen_one", (Deed.Murder, 2)), Strictness.Merciless) == Grace.Chosen, "a chosen one goes to Heaven");
        Check(Of(WithTrait("blessed")) == Grace.Chosen && Of(WithTrait("blessed", (Deed.Murder, 9))) == Grace.None, "a blessing helps, but not a mass murderer");
        Life child = WithTrait("evil", (Deed.Murder, 1));
        child.Child = true;
        Verdict innocent = SinBook.Judge(child, Strictness.Merciless);
        Check(innocent.Grace == Grace.Innocent && !innocent.Damned, "children always go to Heaven");
        child.Picked = true;
        Check(Of(child) == Grace.Innocent, "chosen children are with the other children");
        Check(safe.Safe && !SinBook.Judge(WithTrait("blessed"), Strictness.Fair).Safe, "the blessed can still fall");
        foreach (Strictness strictness in new[] { Strictness.Merciful, Strictness.Fair, Strictness.Strict, Strictness.Merciless })
        {
            var random = new Random(77);
            bool never = true, adds = true;
            for (int i = 0; i < 3000; i++)
            {
                var life = new Life { Age = random.Next(1, 90), Births = random.Next(5), Level = random.Next(1, 9), Wealth = random.Next(400), Picked = random.Next(20) == 0, Child = random.Next(9) == 0 };
                life.Deeds[random.Next(SinBook.DeedCount)] = random.Next(4);
                life.Deeds[random.Next(SinBook.DeedCount)] = random.Next(9);
                life.Traits.Add(SinBook.KnownTraits.ElementAt(random.Next(SinBook.KnownTraits.Count())));
                Verdict verdict = SinBook.Judge(life, strictness);
                never &= !verdict.Damned || verdict.Grace == Grace.None;
                adds &= Math.Abs(verdict.Merits.Sum(m => m.Points) - verdict.Good) < 0.01f && Math.Abs(verdict.Charges.Sum(c => c.Points) - verdict.Bad) < 0.01f;
            }
            Check(never, "nobody goes to both places: " + strictness);
            Check(adds, "the lists add up: " + strictness);
        }
        Check(SinBook.IsVice("evil") && !SinBook.IsVice("honest") && !SinBook.IsVice("unknown"), "good and bad habits");
    }

    /// <summary>Heaven with some people in it.</summary>
    private static HellBook Blessed(int souls, int seed, double now)
    {
        var random = new Random(seed);
        var book = new HellBook(HellBook.MostBlessed);
        foreach (Soul soul in Sample(souls, seed, now).Souls)
        {
            soul.Grace = (Grace)(random.Next(9) == 0 ? 3 : random.Next(3) == 0 ? 1 : 2);
            soul.Deeds[(int)Deed.WroteBook] = random.Next(3);
            soul.Deeds[(int)Deed.Friendship] = random.Next(5);
            soul.Deeds[(int)Deed.Healed] = random.Next(4);
            soul.Traits = soul.Grace == Grace.Innocent ? "honest" : "honest,peaceful,strong," + Soul.Family + (soul.Grace == Grace.Chosen ? "," + Soul.Picked : "");
            for (int i = 0; i < SinBook.DeedCount; i++)
            {
                soul.Deeds[i] = SinBook.IsBad((Deed)i) ? 0 : soul.Deeds[i];
            }
            soul.Age = soul.Grace == Grace.Innocent ? random.Next(1, 12) : soul.Age;
            soul.Rank = soul.Grace == Grace.Innocent ? Rank.Commoner : soul.Rank;
            soul.Points = random.Next(0, 20);
            soul.Demon = soul.Fugitive = false;
            soul.Killer = "";
            soul.Cause = 11;
            book.Add(soul);
        }
        return book;
    }

    internal static HellBook Sample(int souls, int seed, double now)
    {
        var random = new Random(seed);
        string[] first = { "Bork", "Ylva", "Tamsin", "Oleg", "Rurik", "Hilda", "Mirek", "Zora", "Ansel", "Brunhilde", "Ïrsa", "Kåre", "Доброслав", "Wu" };
        string[] last = { "", "", " the Cruel", " Ironhand", " of the Hill", " Blackwood" };
        int[] skins = { 0xF6CFA8, 0xE8B48C, 0xD49A70, 0xB07850, 0x8A5A3C, 0xFADCC0 };
        int[] hairs = { 0x2C1E18, 0x4A2E1C, 0x764824, 0xA87034, 0xD6AC5C, 0x963E1E, 0xBEBAB4 };
        string[] traits = { "greedy", "lustful", "bloodlust", "deceitful", "ambitious", "gluttonous", "evil", "pyromaniac", "savage" };
        var book = new HellBook();
        for (int i = 0; i < souls; i++)
        {
            var life = new Life { Age = random.Next(16, 90), Births = random.Next(0, 5), Level = random.Next(1, 9), Kills = random.Next(0, 6) };
            for (int k = random.Next(1, 4); k > 0; k--)
            {
                life.Deeds[random.Next(0, 14)] += random.Next(1, 4);
            }
            for (int k = random.Next(0, 3); k > 0; k--)
            {
                string trait = traits[random.Next(traits.Length)];
                if (!life.Traits.Contains(trait))
                {
                    life.Traits.Add(trait);
                }
            }
            if (i % 5 == 0)
            {
                life = new Life { Age = 70, Level = 1 };
            }
            if (i % 7 == 0)
            {
                life = new Life { Age = 40, Births = 5, Traits = { "lustful" } };
            }
            if (i % 9 == 1)
            {
                life = new Life { Age = 40, Meals = 80, MealsNeeded = 20, Births = 1, Traits = { "gluttonous" } };
            }
            Verdict verdict = SinBook.Judge(life, Strictness.Merciless);
            var soul = new Soul
            {
                Id = 1000 + i,
                Name = first[random.Next(first.Length)] + last[random.Next(last.Length)],
                Female = random.Next(2) == 0,
                Rank = (Rank)(random.Next(12) == 0 ? 3 : random.Next(8) == 0 ? 2 : random.Next(3) == 0 ? 1 : 0),
                Favorite = random.Next(30) == 0,
                Age = life.Age,
                Kills = life.Kills,
                Kingdom = random.Next(6) == 0 ? "" : "Nordmark",
                City = random.Next(4) == 0 ? "" : "Stonebridge",
                Killer = random.Next(3) == 0 ? "Oleg Ironhand" : "",
                Cause = new[] { 1, 9, 11, 12, 16, 18, 100 }[random.Next(7)],
                DiedAt = now - random.Next(0, 9000),
                Points = verdict.Total,
                Worst = verdict.Worst,
                Skin = Pic.Hex(skins[random.Next(skins.Length)]),
                Hair = Pic.Hex(hairs[random.Next(hairs.Length)]),
                Cloth = Pic.Rgb(random.Next(40, 230), random.Next(40, 230), random.Next(40, 230)),
                X = random.Next(200),
                Y = random.Next(200),
                Demon = random.Next(25) == 0,
                Fugitive = random.Next(20) == 0,
                Traits = string.Join(",", verdict.Charges.Where(c => c.Trait != null).Select(c => c.Trait).Distinct())
            };
            Array.Copy(life.Deeds, soul.Deeds, life.Deeds.Length);
            book.Add(soul);
        }
        return book;
    }

    private static void Book()
    {
        HellBook book = Sample(300, 5, 20000);
        book.Souls[3].Name = "Strange\nname\u001fwith | ; , : \" signs";
        book.Judged = 5000;
        book.Pardoned = 3;
        book.Nameless[4] = 77;
        book.Souls[9].Grace = Grace.Chosen;
        string text = book.Encode();
        Console.WriteLine($"300 souls take {text.Length / 1024.0:0.0} KB in the save file.");
        HellBook back = HellBook.Decode(text);
        Check(back != null && back.Souls.Count == 300, "all souls come back from the save file");
        Check(back.Judged == 5000 && back.Pardoned == 3 && back.Arrived == 300 && back.Nameless[4] == 77, "the numbers come back");
        Check(back.Souls[3].Name == "Strange name with | ; , : \" signs", "strange names do not break the file");
        bool same = true;
        for (int i = 0; i < 300; i++)
        {
            Soul a = book.Souls[i], b = back.Souls[i];
            same &= a.Id == b.Id && a.Rank == b.Rank && a.Age == b.Age && a.Kingdom == b.Kingdom && a.City == b.City && a.Killer == b.Killer
                && a.Cause == b.Cause && Math.Abs(a.DiedAt - b.DiedAt) < 0.02 && a.Worst == b.Worst
                && a.Skin == b.Skin && a.Hair == b.Hair && a.Cloth == b.Cloth && a.X == b.X && a.Y == b.Y && a.Demon == b.Demon
                && a.Fugitive == b.Fugitive && a.Favorite == b.Favorite && a.Female == b.Female && a.Traits == b.Traits
                && a.Deeds.SequenceEqual(b.Deeds) && a.KingdomId == b.KingdomId && a.Head == b.Head && a.Circle == b.Circle && a.Grace == b.Grace;
        }
        Check(same, "every field of every soul comes back");
        Check(back.Encode() == HellBook.Decode(back.Encode()).Encode(), "saving twice gives the same file");

        string plain = "=" + Convert.ToBase64String(System.Text.Encoding.UTF8.GetBytes(Unpacked(text)));
        Check(HellBook.Decode(plain) != null && HellBook.Decode(plain).Encode() == text, "a file that was not packed can be read too");
        Soul one = book.Souls[7];
        Soul worn = HellBook.Unpack(HellBook.Pack(one));
        Check(worn != null && worn.Name == one.Name && worn.Deeds.SequenceEqual(one.Deeds) && worn.Traits == one.Traits, "a soul fits into a demon and comes out again");
        Check(HellBook.Unpack(null) == null && HellBook.Unpack("x") == null, "a demon without a soul is fine");
        var run = new HellBook();
        var runaway = new Soul { Id = 5, DiedAt = 0 };
        run.Add(runaway);
        run.Remove(runaway);
        run.TakeBack(runaway);
        Check(run.Souls.Count == 1 && run.Arrived == 1 && runaway.Fugitive, "a runaway is not counted twice");

        // A save file of version 1.0.0: souls had a sentence there, and no grace at the end.
        string[] lines = Unpacked(text).Split('\n');
        for (int i = 0; i < lines.Length; i++)
        {
            string[] fields = lines[i].Split('\u001f');
            if (fields.Length > 33)
            {
                fields[12] = "120";
                lines[i] = string.Join("\u001f", fields.Take(33));
            }
        }
        string[] top = lines[0].Split('\u001f');
        top[2] = "42";
        top[5] = "18000.5";
        lines[0] = string.Join("\u001f", top);
        HellBook old = HellBook.Decode("=" + Convert.ToBase64String(System.Text.Encoding.UTF8.GetBytes(string.Join("\n", lines))));
        Check(old != null && old.Souls.Count == 300 && old.Arrived == 300 && old.Nameless[4] == 77 && old.Souls.All(s => s.Grace == Grace.None), "worlds from version 1.0.0 can be read");
        old?.Tick(1e9);
        Check(old != null && old.Count == 377, "and their souls stay for ever too");

        var time = new HellBook();
        var changed = new List<Soul>();
        time.OnDemon = changed.Add;
        time.Add(new Soul { Id = 1, Points = 20f, DiedAt = 600 });
        time.Add(new Soul { Id = 2, Points = 150f, DiedAt = 600 });
        time.Tick(600 + 149.9 * 60);
        Check(changed.Count == 0, "it takes 150 years to become a demon");
        time.Tick(600 + 100000 * 60.0);
        time.Tick(600 + 100001 * 60.0);
        Check(time.Souls.Count == 2 && changed.Count == 1 && time.Souls[1].Demon && !time.Souls[0].Demon, "nobody ever leaves Hell, and only the Pit makes demons");
    }

    private static string Unpacked(string text)
    {
        using var packed = new MemoryStream(Convert.FromBase64String(text));
        using var deflate = new DeflateStream(packed, CompressionMode.Decompress);
        using var reader = new StreamReader(deflate);
        return reader.ReadToEnd();
    }

    private static void Damaged()
    {
        Check(HellBook.Decode(null) == null && HellBook.Decode("") == null, "no text gives no book");
        Check(HellBook.Decode("this is not a book") == null, "nonsense gives no book");
        string text = Sample(40, 3, 5000).Encode();
        var random = new Random(9);
        int threw = 0;
        for (int i = 0; i < 400; i++)
        {
            char[] broken = text.ToCharArray();
            for (int k = 0; k < 3; k++)
            {
                broken[random.Next(broken.Length)] = "ABCDwxyz0123+/="[random.Next(15)];
            }
            try
            {
                HellBook.Decode(i % 2 == 0 ? new string(broken) : text.Substring(0, random.Next(text.Length)));
            }
            catch (Exception e)
            {
                threw++;
                Console.WriteLine(e.GetType().Name);
            }
        }
        Check(threw == 0, "a damaged save file never throws");
    }

    private static void Crowd()
    {
        HellBook book = Sample(5000, 11, 50000);
        Check(book.Souls.Count <= HellBook.MostSouls && book.Count == 5000, "a full Hell forgets names but no souls: " + book.Count);
        var counts = new int[HellBook.CircleCount];
        book.CountAll(counts);
        Check(counts.Sum() == 5000, "the circles add up");
        book.Tick(1e9);
        Check(book.Count == 5000, "for ever stays for ever, also without a name");
        HellBook heaven = Blessed(1100, 12, 50000);
        Check(heaven.Souls.Count <= HellBook.MostBlessed && heaven.Count == 1100, "a full Heaven forgets names but no souls");
        heaven.CountAll(counts);
        Check(counts[0] == 0 && counts[1] + counts[2] + counts[3] == 1100, "everybody in Heaven is in one of its parts");
        Check(HellBook.Decode(heaven.Encode(), HellBook.MostBlessed).Encode() == heaven.Encode(), "Heaven comes back from the save file");
        Console.WriteLine($"A full Heaven takes {heaven.Encode().Length / 1024.0:0} KB.");
        book.CountAll(counts);
        Console.WriteLine($"A full Hell takes {book.Encode().Length / 1024.0:0} KB. Circles: {string.Join(" ", counts)}");
        var watch = Stopwatch.StartNew();
        for (int i = 0; i < 100; i++)
        {
            book.Tick(50000 + i);
        }
        Console.WriteLine($"100 ticks of a full Hell: {watch.ElapsedMilliseconds} ms");
        Check(book.Nameless.All(n => n >= 0), "no circle drops below zero");
    }

    private static Dictionary<string, string> Locale()
    {
        return JsonSerializer.Deserialize<Dictionary<string, string>>(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "en.json")));
    }

    private static void Texts()
    {
        Dictionary<string, string> texts = Locale();
        for (int i = 0; i < SinBook.DeedCount; i++)
        {
            Check(texts.ContainsKey("hell_deed_" + i), "text for deed " + (Deed)i);
        }
        foreach (string trait in SinBook.KnownTraits)
        {
            Check(texts.ContainsKey("hell_trait_" + trait), "text for trait " + trait);
        }
        for (int i = 0; i <= 19; i++)
        {
            Check(texts.ContainsKey("hell_cause_" + i), "text for cause of death " + i);
        }
        foreach (KeyValuePair<string, string> pair in texts)
        {
            Check(PixelFont.Width(pair.Value) > 0 && !PixelFont.Plain(pair.Value).Contains('?') || pair.Value.Contains('?'), "the font can write " + pair.Key);
        }
        foreach (string key in texts.Keys.Where(k => k.StartsWith("hell_deed_") || k.StartsWith("hell_trait_") || k.StartsWith("hell_way_") || k.StartsWith("heaven_card_")))
        {
            Check(PixelFont.Width(texts[key]) <= 176 - 14 - 8 - 12, "fits on the card: " + texts[key] + " " + PixelFont.Width(texts[key]));
        }
    }

    private static void Typing()
    {
        Check(PixelFont.Plain("Ïrsa Kåre Ðor Łuk") == "Irsa Kare Dor Luk", "accents become plain letters: " + PixelFont.Plain("Ïrsa Kåre Ðor Łuk"));
        Check(PixelFont.Wrap("one two three four five six", 40).Count > 1, "long lines wrap");
        Check(PixelFont.Wrap("Averyveryveryverylongnamewithoutspaces", 40).Count >= 1, "words that are too long do not hang");
        Check(PixelFont.Width(PixelFont.Fit("Averyveryveryverylongnamewithoutspaces", 60)) <= 60, "long names are cut");
        Check(PixelFont.Wrap("", 40) != null, "an empty text is fine");
    }

    private static HellScene Make(HellBook book, int w, int h, double now)
    {
        return Make(new HellScene(), book, w, h, now);
    }

    private static T Make<T>(T scene, HellBook book, int w, int h, double now) where T : SoulScene
    {
        Dictionary<string, string> texts = Locale();
        var missing = new HashSet<string>();
        scene.Text = key =>
        {
            if (texts.TryGetValue(key, out string text))
            {
                return text;
            }
            if (missing.Add(key))
            {
                Check(false, "missing text " + key);
            }
            return key;
        };
        scene.OnOther = () => { };
        scene.Resize(w, h);
        scene.Open(book, now);
        return scene;
    }

    /// <summary>Somebody who has just died arrives and settles, and somebody who comes back to life leaves.</summary>
    private static void Journeys()
    {
        var caves = new HellCaves();
        var hell = new HellFigures(caves);
        Travel(hell, Sample(20, 3, 6000), new Soul { Id = 1, Points = 20f, Worst = Sin.Pride, DiedAt = 6000 }, HellCaves.Height, dt => hell.Update(dt, 0, HellCaves.Height, 0, HellCaves.Width), "Hell");
        var land = new HeavenLand();
        for (int grace = 1; grace <= 3; grace++)
        {
            var heaven = new HeavenFigures(land);
            Travel(heaven, Blessed(20, 3, 6000), new Soul { Id = 1, Grace = (Grace)grace, DiedAt = 6000 }, HeavenLand.Height, dt => heaven.Update(dt, 0, HeavenLand.Height, 0, HeavenLand.Width), "Heaven " + (Grace)grace);
        }
    }

    private static void Travel(SoulCrowd crowd, HellBook book, Soul soul, float height, Action<float> update, string where)
    {
        const double now = 6000;
        crowd.Sync(book, now, null);
        book.Add(soul);
        crowd.Sync(book, now, null);
        Figure figure = crowd.All.Find(f => f.Soul == soul);
        Check(figure != null && figure.Act == Act.Arrive, "a new soul comes from outside: " + where);
        bool inside = true;
        for (int i = 0; i < 900; i++)
        {
            update(0.033f);
            if (i % 20 == 0)
            {
                crowd.Sync(book, now, null);
            }
            if (i > 300)
            {
                inside &= crowd.All.TrueForAll(f => f.X > -20f && f.X < 1120f && f.Y > 0f && f.Y < height + 10f);
            }
        }
        Check(figure.Act == Act.Stay && figure.Circle == soul.Circle, "it lands in its own place: " + where + " " + figure.Act + " " + figure.X + " " + figure.Y);
        Check(inside && crowd.All.Count == book.Count, "everybody stays inside: " + where);
        book.Remove(soul);
        crowd.Sync(book, now, null);
        Check(figure.Act == Act.Leave, "it leaves when it comes back to life: " + where);
        for (int i = 0; i < 120; i++)
        {
            update(0.033f);
        }
        crowd.Sync(book, now, null);
        Check(!crowd.All.Contains(figure), "and is gone then: " + where);
    }

    /// <summary>What happens to the people on the screen when a place is full.</summary>
    private static void Full()
    {
        var hell = new HellFigures(new HellCaves());
        var book = new HellBook();
        for (int i = 0; i < HellBook.MostSouls; i++)
        {
            book.Add(new Soul { Id = i, Points = 12f, Worst = (Sin)(i % 7), DiedAt = i });
        }
        hell.Sync(book, 9000, null);
        for (int i = 0; i < 400; i++)
        {
            book.Add(new Soul { Id = 5000 + i, Points = 12f, Worst = (Sin)(i % 7), DiedAt = 9000 + i });
            hell.Sync(book, 9000 + i, null);
        }
        Check(book.Count == 1600 && hell.All.TrueForAll(f => f.Act != Act.Leave), "nobody flies out of Hell because a name is forgotten");
        Check(hell.All.Exists(f => f.Soul == null) && hell.All.TrueForAll(f => f.Soul == null || book.Souls.Contains(f.Soul)), "they stay without a name");

        Soul bad = new Soul { Id = 9999, Points = 200f, DiedAt = 9400 };
        book.Add(bad);
        hell.Sync(book, 9400, null);
        Figure pit = hell.All.Find(f => f.Soul == bad);
        book.Tick(9400 + 151 * 60);
        hell.Sync(book, 9400 + 151 * 60, null);
        Check(bad.Demon && pit.Demon && pit.Colors['R'] != 0u, "a soul that turns into a demon can be seen");

        var heaven = new HeavenFigures(new HeavenLand());
        var blessed = new HellBook(HellBook.MostBlessed);
        for (int i = 0; i < 300; i++)
        {
            blessed.Add(new Soul { Id = i, Grace = Grace.Innocent, DiedAt = i % 50 });
        }
        heaven.Sync(blessed, 1000, null);
        int most = 0;
        for (int i = 0; i < 60; i++)
        {
            var before = new HashSet<Soul>(heaven.All.Select(f => f.Soul));
            blessed.Add(new Soul { Id = 1000 + i, Grace = Grace.Innocent, DiedAt = 1000 + i });
            heaven.Sync(blessed, 1000 + i, null);
            most = Math.Max(most, before.Count(s => !heaven.All.Exists(f => f.Soul == s)));
        }
        Check(most <= 1, "one new child does not chase the others away: " + most);
        Soul hidden = blessed.Souls.First(s => !heaven.All.Exists(f => f.Soul == s));
        heaven.Sync(blessed, 1060, hidden);
        Check(heaven.All.Exists(f => f.Soul == hidden), "whoever is picked from a list is there");
        blessed.Add(new Soul { Id = 7, Grace = Grace.Good, Points = 20f });
        blessed.Add(new Soul { Id = 8, Grace = Grace.Good, Points = 5f, Kills = 60, Rank = Rank.Warrior });
        blessed.Add(new Soul { Id = 9, Grace = Grace.Chosen, Points = 1f });
        Check(string.Join(",", blessed.Best(3).Select(s => s.Id)) == "9,7,8", "the best people are the chosen and the good, not the fighters");
    }

    private static void Screen()
    {
        const double now = 20000;
        HellScene hell = Make(Sample(500, 21, now), 480, 270, now);
        Wild(hell, Sample(500, 21, now), now, "Hell");
        Wild(Make(new HeavenScene(), Blessed(500, 22, now), 480, 270, now), Blessed(500, 22, now), now, "Heaven");
        foreach (SoulScene empty in new SoulScene[] { Make(new HellBook(), 480, 270, 0), Make(new HeavenScene(), new HellBook(), 480, 270, 0) })
        {
            while (!empty.Ready)
            {
                empty.Prepare();
            }
            for (int i = 0; i < 50; i++)
            {
                empty.Update(0.03f, 0);
                empty.Render();
            }
        }
        Check(true, "an empty Hell and an empty Heaven can be shown");
        Dictionary<string, string> texts = Locale();
        foreach (string key in new[] { "hell_screen_empty", "hell_screen_empty_2", "heaven_screen_empty", "heaven_screen_empty_2" })
        {
            Check(PixelFont.Width(texts[key]) <= 316, "the smallest screen has room for " + key + ": " + PixelFont.Width(texts[key]));
        }
        List<Charge> none = hell.Charges(new Soul { Traits = "greedy,lustful," + Soul.Pure });
        List<Charge> some = hell.Charges(new Soul { Traits = "greedy,lustful,@hoard" });
        Check(none.Count == 0 && some.Count == 3, "the card of an innocent soul lists no sins");
    }

    /// <summary>Opens a screen and clicks around in it at random.</summary>
    private static void Wild(SoulScene scene, HellBook book, double now, string name)
    {
        scene.Open(book, now);
        var watch = Stopwatch.StartNew();
        double longest = 0;
        int steps = 0;
        while (!scene.Ready)
        {
            var one = Stopwatch.StartNew();
            scene.Prepare();
            scene.Update(0.02f, now);
            scene.Render();
            longest = Math.Max(longest, one.Elapsed.TotalMilliseconds);
            if (++steps > 200)
            {
                Check(false, "the land gets ready");
                return;
            }
        }
        Console.WriteLine($"Painting {name}: {watch.ElapsedMilliseconds} ms in {steps} steps, the longest {longest:0} ms");
        var random = new Random(4);
        watch.Restart();
        for (int i = 0; i < 2000; i++)
        {
            scene.Update(0.033f, now + i);
            scene.Mouse(random.Next(-20, 500), random.Next(-20, 290), random.Next(3) > 0, random.Next(9) == 0 ? random.Next(-2, 3) : 0f, 0.033f);
            if (random.Next(50) == 0)
            {
                scene.Back();
            }
            if (random.Next(80) == 0)
            {
                scene.Select(book.Souls[random.Next(book.Souls.Count)]);
            }
            if (random.Next(100) == 0 && book.Souls.Count > 5)
            {
                book.Remove(book.Souls[random.Next(book.Souls.Count)]);
            }
            if (random.Next(300) == 0)
            {
                scene.Resize(random.Next(300, 900), random.Next(200, 400));
            }
            scene.Render();
        }
        Console.WriteLine($"2000 wild frames in {name} with 500 souls: {watch.ElapsedMilliseconds / 2000.0:0.0} ms each");
        Check(true, name + " survives wild clicking");
    }

    /// <summary>Wings and halos are painted onto the figures of the game, so nothing of a figure may get lost.</summary>
    private static void Wings()
    {
        // The game replaces these with the colours of the kingdom, of the skin and of lit windows.
        var taken = new HashSet<uint>(new[]
        {
            0xFF00FF, 0xDE00DE, 0xA700A7, 0x7F007F, 0x580058, 0x00EFEF, 0x00DBDB, 0x00BCBC, 0x009E9E, 0x007777,
            0xB8FF96, 0x00FF00, 0x00AF00, 0x4A831F, 0xFFD800
        }.Select(Pic.Hex));
        const int size = 10;
        var figure = new uint[size * size];
        for (int i = 0; i < figure.Length; i++)
        {
            figure[i] = i % 3 == 0 ? Pic.Rgb(i, 0, 0) : 0u;
        }
        int wide = size + 2 * AngelArt.Side;
        int high = size + AngelArt.Top;
        for (int kind = 0; kind < 4; kind++)
        {
            for (int frame = 0; frame < 4; frame++)
            {
                uint[] angel = AngelArt.Body(figure, size, size, frame, kind > 1, kind % 2 == 1);
                string what = "angel, kind " + kind + ", frame " + frame;
                Check(angel.Length == wide * high, what + ": the picture has the right size");
                bool whole = true;
                bool even = true;
                int wing = 0;
                for (int y = 0; y < high; y++)
                {
                    for (int x = 0; x < wide; x++)
                    {
                        uint c = angel[y * wide + x];
                        bool inside = x >= AngelArt.Side && x < AngelArt.Side + size && y < size;
                        uint old = inside ? figure[y * size + x - AngelArt.Side] : 0u;
                        whole &= old == 0u || c == old;
                        if (!inside)
                        {
                            wing += c != 0u ? 1 : 0;
                            even &= c == angel[y * wide + wide - 1 - x];
                        }
                        Check(old != 0u || !taken.Contains(c), what + ": no colour that the game replaces");
                    }
                }
                Check(whole, what + ": the figure stays in front of the wings");
                Check(even, what + ": both wings are the same");
                Check(wing > 6, what + ": the wings can be seen beside the figure");
            }
        }
        for (int w = 2; w <= 6; w++)
        {
            var head = new uint[w * 4];
            Array.Fill(head, Pic.Rgb(9, 9, 9));
            uint[] holy = AngelArt.Head(head, w, 4);
            int headWide = w + 2 * AngelArt.HeadSide;
            int headHigh = 4 + AngelArt.HeadTop;
            Check(holy.Length == headWide * headHigh, "a head has the right size");
            Check(Enumerable.Range(0, headWide).All(x => holy[(headHigh - 1) * headWide + x] != 0u && !taken.Contains(holy[(headHigh - 1) * headWide + x])),
                "the halo is there");
            Check(Enumerable.Range(0, headWide).All(x => holy[(headHigh - 2) * headWide + x] == 0u), "the halo floats above the head");
            Check(holy.Count(c => c == Pic.Rgb(9, 9, 9)) == w * 4, "the head stays as it was");
        }
    }

    private static void Pictures(string folder)
    {
        Directory.CreateDirectory(folder);
        const double now = 20000;
        HellBook book = Sample(420, 8, now);
        HellScene scene = Make(book, 480, 270, now);
        while (!scene.Ready)
        {
            scene.Prepare();
        }
        void Run(int frames)
        {
            for (int i = 0; i < frames; i++)
            {
                scene.Update(0.033f, now);
            }
            scene.Render();
        }
        Run(120);
        Save(scene.Screen, Path.Combine(folder, "top.png"));
        for (int circle = 1; circle <= 8; circle++)
        {
            scene.GoTo(circle);
            Run(150);
            Save(scene.Screen, Path.Combine(folder, "circle" + circle + ".png"));
        }
        scene.Select(book.Top(1)[0]);
        Run(100);
        Save(scene.Screen, Path.Combine(folder, "card_worst.png"));
        Soul king = book.Souls.First(s => s.Rank == Rank.King && s.Circle != HellBook.Pit);
        scene.Select(king);
        Run(100);
        Save(scene.Screen, Path.Combine(folder, "card_king.png"));
        scene.Back();
        Click(scene, "Worst");
        Run(30);
        Save(scene.Screen, Path.Combine(folder, "list.png"));
        scene.Back();
        scene.Resize(860, 360);
        scene.GoTo(3);
        Run(150);
        Save(scene.Screen, Path.Combine(folder, "wide3.png"));
        scene.GoTo(8);
        Run(150);
        Save(scene.Screen, Path.Combine(folder, "wide8.png"));
        Sky(folder, now);
        Save(AngelPicture.Paint(), Path.Combine(folder, "angels.png"), 8);
        var strip = new Pic(8 * 70, 6 * 78);
        strip.Fill(0, 0, strip.W, strip.H, Pic.Rgb(92, 140, 62));
        for (int i = 0; i < MapPics.DragFrames; i++)
        {
            strip.Draw(MapPics.Drag(i), i % 16 * 34, i / 16 * 40);
        }
        for (int i = 0; i < 8; i++)
        {
            strip.Draw(MapPics.Gate(i, 1f), i * 70, 80);
            strip.Draw(MapPics.Gate(i, i / 7f), i * 70, 156);
        }
        for (int i = 0; i < Icons.Names.Length; i++)
        {
            strip.Draw(Icons.Paint(Icons.Names[i]), i * 34 + 4, 240);
        }
        strip.Draw(Icons.Cover(), 490, 236);
        for (int i = 0; i < MapPics.RiseFrames; i++)
        {
            // the light is see-through
            Pic rise = MapPics.Rise(i);
            for (int k = 0; k < rise.P.Length; k++)
            {
                strip.Blend(i % 16 * 35 + k % rise.W, 312 + i / 16 * 78 + k / rise.W, rise.P[k], (int)(rise.P[k] >> 24) + 1);
            }
        }
        Save(strip, Path.Combine(folder, "map.png"), 3);
        HellScene empty = Make(new HellBook(), 480, 270, 0);
        empty.Render();
        while (!empty.Ready)
        {
            empty.Prepare();
        }
        for (int i = 0; i < 60; i++)
        {
            empty.Update(0.033f, 0);
        }
        empty.Render();
        Save(empty.Screen, Path.Combine(folder, "empty.png"));
        Click(empty, "Worst");
        empty.Update(0.033f, 0);
        empty.Render();
        Save(empty.Screen, Path.Combine(folder, "empty_list.png"));
    }

    private static void Sky(string folder, double now)
    {
        HellBook book = Blessed(420, 9, now);
        HeavenScene scene = Make(new HeavenScene(), book, 480, 270, now);
        scene.Render();
        Save(scene.Screen, Path.Combine(folder, "heaven_loading.png"));
        while (!scene.Ready)
        {
            scene.Prepare();
        }
        void Run(int frames, string name)
        {
            for (int i = 0; i < frames; i++)
            {
                scene.Update(0.033f, now);
            }
            scene.Render();
            Save(scene.Screen, Path.Combine(folder, "heaven_" + name + ".png"));
        }
        for (int part = 0; part < 5; part++)
        {
            scene.GoTo(part);
            Run(150, "part" + part);
        }
        foreach (Grace grace in new[] { Grace.Innocent, Grace.Good, Grace.Chosen })
        {
            scene.Select(book.Souls.First(s => s.Grace == grace && s.Name.Length > 6));
            Run(100, "card" + (int)grace);
        }
        scene.Select(book.Souls.First(s => s.Rank == Rank.King));
        Run(100, "card_king");
        scene.Back();
        Click(scene, "Best");
        Run(30, "list");
        scene.Back();
        scene.GoTo(2);
        Soul late = Blessed(1, 5, now).Souls[0];
        late.DiedAt = now;
        book.Add(late);
        Run(80, "arriving");
        scene.Resize(860, 360);
        scene.GoTo(1);
        Run(150, "wide1");
        scene.GoTo(3);
        Run(150, "wide3");
    }

    private static void Click(SoulScene scene, string tab)
    {
        // the tabs sit in the upper right corner
        int x = scene.Screen.W - 5 - PixelFont.Width("X") - 8 - 5 - PixelFont.Width("Newest") - 8 - 5 - 8
            - PixelFont.Width(scene is HellScene ? "Heaven" : "Hell") - 8 - 5;
        scene.Mouse(x, 6, false, 0f, 0.03f);
        scene.Render();
        scene.Mouse(x, 6, true, 0f, 0.03f);
        scene.Mouse(x, 6, false, 0f, 0.03f);
    }

    private static void Save(Pic pic, string path, int scale = 2, bool clear = false)
    {
        using var raw = new MemoryStream();
        for (int y = 0; y < pic.H * scale; y++)
        {
            raw.WriteByte(0);
            for (int x = 0; x < pic.W * scale; x++)
            {
                uint c = pic.P[y / scale * pic.W + x / scale];
                raw.WriteByte((byte)c);
                raw.WriteByte((byte)(c >> 8));
                raw.WriteByte((byte)(c >> 16));
                if (clear)
                {
                    raw.WriteByte((byte)(c >> 24));
                }
            }
        }
        using var packed = new MemoryStream();
        using (var zlib = new ZLibStream(packed, CompressionLevel.Fastest, true))
        {
            raw.Position = 0;
            raw.CopyTo(zlib);
        }
        using var file = File.Create(path);
        file.Write(new byte[] { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A });
        var head = new List<byte>();
        head.AddRange(Four(pic.W * scale));
        head.AddRange(Four(pic.H * scale));
        head.AddRange(new byte[] { 8, (byte)(clear ? 6 : 2), 0, 0, 0 });
        Chunk(file, "IHDR", head.ToArray());
        Chunk(file, "IDAT", packed.ToArray());
        Chunk(file, "IEND", new byte[0]);
    }

    private static byte[] Four(int value)
    {
        return new[] { (byte)(value >> 24), (byte)(value >> 16), (byte)(value >> 8), (byte)value };
    }

    private static void Chunk(Stream file, string type, byte[] data)
    {
        byte[] name = System.Text.Encoding.ASCII.GetBytes(type);
        file.Write(Four(data.Length));
        file.Write(name);
        file.Write(data);
        uint crc = 0xFFFFFFFF;
        foreach (byte b in name.Concat(data))
        {
            crc ^= b;
            for (int k = 0; k < 8; k++)
            {
                crc = (crc & 1) != 0 ? 0xEDB88320u ^ crc >> 1 : crc >> 1;
            }
        }
        file.Write(Four((int)(crc ^ 0xFFFFFFFF)));
    }
}
