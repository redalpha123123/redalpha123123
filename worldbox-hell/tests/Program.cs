using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text.Json;
using HellBelow;

/// <summary>
/// Checks the rules of sin and the book of souls, and paints pictures of the Hell screen. Run it from anywhere:
///   dotnet run --project tests                    all checks
///   dotnet run --project tests -- pictures out    also paints every circle, list and card into the folder "out"
///   dotnet run --project tests -- icons Hell      also paints the icons of the mod
/// </summary>
internal static class Program
{
    private static int _failed;
    private static int _passed;

    private static int Main(string[] args)
    {
        Rules();
        Book();
        Damaged();
        Crowd();
        Texts();
        Typing();
        Screen();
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
        Check(lazy.Damned && lazy.Worst == Sin.Sloth, "a wasted life leads to Sloth");
        idle.Births = 2;
        Check(!SinBook.Judge(idle, Strictness.Fair).Damned, "parents did not waste their life");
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
        Check(SinBook.Sentence(100f, 1f) == -1, "a hundred points are for ever");
        Check(SinBook.Sentence(10f, 0f) == -1, "the setting for ever works");
        Check(SinBook.Sentence(20f, 1f) == 100, "twenty points are a hundred years");
        Verdict mixed = SinBook.Judge(saint, Strictness.Fair);
        Check(mixed.Deciding(Strictness.Fair) == mixed.Total && mixed.Deciding(Strictness.Merciless) == mixed.Bad && mixed.Total < mixed.Bad, "the number that decides");
        var small = new Soul { SentenceYears = -1, Points = 12f, Worst = Sin.Greed };
        Check(small.Circle == 3 && small.Eternal, "with the setting for ever, small sinners stay in their own circle");
        Check(new Soul { SentenceYears = -1, Points = 100f, Worst = Sin.Greed }.Circle == HellBook.Pit, "the worst go to the Pit");
        Check(SinBook.Sentence(0f, 1f) == 10, "nobody stays less than ten years");
        Check(SinBook.Sentence(99.9f, 3f) > SinBook.Sentence(50f, 3f), "more sins, more years");
    }

    internal static HellBook Sample(int souls, int seed, double now)
    {
        var random = new Random(seed);
        string[] first = { "Bork", "Ylva", "Tamsin", "Oleg", "Rurik", "Hilda", "Mirek", "Zora", "Ansel", "Brunhilde", "Ïrsa", "Kåre", "Доброслав", "Wu" };
        string[] last = { "", "", " the Cruel", " Ironhand", " of the Hill", " Blackwood" };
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
                SentenceYears = SinBook.Sentence(verdict.Total, 1f),
                Skin = Pic.Rgb(random.Next(120, 250), random.Next(90, 200), random.Next(70, 160)),
                Hair = Pic.Rgb(random.Next(20, 220), random.Next(20, 160), random.Next(10, 90)),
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
        book.Released = 12;
        book.Pardoned = 3;
        book.Nameless[4] = 77;
        string text = book.Encode();
        Console.WriteLine($"300 souls take {text.Length / 1024.0:0.0} KB in the save file.");
        HellBook back = HellBook.Decode(text);
        Check(back != null && back.Souls.Count == 300, "all souls come back from the save file");
        Check(back.Judged == 5000 && back.Released == 12 && back.Pardoned == 3 && back.Damned == 300 && back.Nameless[4] == 77, "the numbers come back");
        Check(back.Souls[3].Name == "Strange name with | ; , : \" signs", "strange names do not break the file");
        bool same = true;
        for (int i = 0; i < 300; i++)
        {
            Soul a = book.Souls[i], b = back.Souls[i];
            same &= a.Id == b.Id && a.Rank == b.Rank && a.Age == b.Age && a.Kingdom == b.Kingdom && a.City == b.City && a.Killer == b.Killer
                && a.Cause == b.Cause && Math.Abs(a.DiedAt - b.DiedAt) < 0.02 && a.SentenceYears == b.SentenceYears && a.Worst == b.Worst
                && a.Skin == b.Skin && a.Hair == b.Hair && a.Cloth == b.Cloth && a.X == b.X && a.Y == b.Y && a.Demon == b.Demon
                && a.Fugitive == b.Fugitive && a.Favorite == b.Favorite && a.Female == b.Female && a.Traits == b.Traits
                && a.Deeds.SequenceEqual(b.Deeds) && a.KingdomId == b.KingdomId && a.Head == b.Head && a.Circle == b.Circle;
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
        var runaway = new Soul { Id = 5, SentenceYears = 40, DiedAt = 0 };
        run.Add(runaway);
        run.Remove(runaway);
        run.TakeBack(runaway, 60 * 100);
        run.Tick(60 * 100);
        Check(run.Souls.Count == 1 && run.Damned == 1 && runaway.Fugitive && runaway.YearsLeft(60 * 100) == 25, "running away costs 25 years");

        var time = new HellBook();
        var released = new List<Soul>();
        time.OnReleased = released.Add;
        time.Add(new Soul { Id = 1, SentenceYears = 10, DiedAt = 600 });
        time.Add(new Soul { Id = 2, SentenceYears = -1, DiedAt = 600 });
        time.Tick(600 + 9.9 * 60);
        Check(released.Count == 0, "nobody leaves early");
        time.Tick(600 + 10 * 60);
        Check(released.Count == 1 && released[0].Id == 1 && time.Released == 1, "a sentence ends");
        time.Tick(600 + 100000 * 60.0);
        Check(time.Souls.Count == 1 && time.Souls[0].Demon, "nobody leaves the Pit, but they change");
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
        Check(book.CountForever() == counts[HellBook.Pit], "with normal sentences only the Pit is for ever");
        var ever = new HellBook();
        for (int i = 0; i < HellBook.MostSouls + 1; i++)
        {
            ever.Add(new Soul { Id = i, SentenceYears = -1, Points = 12f, Worst = Sin.Sloth });
        }
        ever.Tick(60 * 100000);
        Check(ever.CountForever() == ever.Count && ever.Count == HellBook.MostSouls + 1, "for ever stays for ever, also without a name");
        Console.WriteLine($"A full Hell takes {book.Encode().Length / 1024.0:0} KB. Circles: {string.Join(" ", counts)}");
        var watch = Stopwatch.StartNew();
        for (int i = 0; i < 100; i++)
        {
            book.Tick(50000 + i);
        }
        Console.WriteLine($"100 ticks of a full Hell: {watch.ElapsedMilliseconds} ms");
        long before = book.Released;
        book.Tick(50000 + 60 * 2000);
        Check(book.Count < 5000 && book.Released > before, "the forgotten leave too");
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
            var life = new Life { Traits = { trait } };
            if (SinBook.Judge(life, Strictness.Fair).Bad > 0f)
            {
                Check(texts.ContainsKey("hell_trait_" + trait), "text for trait " + trait);
            }
        }
        for (int i = 0; i <= 19; i++)
        {
            Check(texts.ContainsKey("hell_cause_" + i), "text for cause of death " + i);
        }
        foreach (KeyValuePair<string, string> pair in texts)
        {
            Check(PixelFont.Width(pair.Value) > 0 && !PixelFont.Plain(pair.Value).Contains('?') || pair.Value.Contains('?'), "the font can write " + pair.Key);
        }
        foreach (string key in texts.Keys.Where(k => k.StartsWith("hell_deed_") || k.StartsWith("hell_trait_") || k.StartsWith("hell_way_")))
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
        Dictionary<string, string> texts = Locale();
        var missing = new HashSet<string>();
        var scene = new HellScene
        {
            Text = key =>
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
            }
        };
        scene.Resize(w, h);
        scene.Open(book, now);
        return scene;
    }

    private static void Screen()
    {
        const double now = 20000;
        HellBook book = Sample(500, 21, now);
        HellScene scene = Make(book, 480, 270, now);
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
        Console.WriteLine($"Painting the land: {watch.ElapsedMilliseconds} ms in {steps} steps, the longest {longest:0} ms");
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
        Console.WriteLine($"2000 wild frames with 500 souls: {watch.ElapsedMilliseconds / 2000.0:0.0} ms each");
        Check(true, "the screen survives wild clicking");
        HellScene empty = Make(new HellBook(), 480, 270, 0);
        while (!empty.Ready)
        {
            empty.Prepare();
        }
        for (int i = 0; i < 50; i++)
        {
            empty.Update(0.03f, 0);
            empty.Render();
        }
        Check(true, "an empty Hell can be shown");
        Dictionary<string, string> texts = Locale();
        foreach (string key in new[] { "hell_screen_empty", "hell_screen_empty_2" })
        {
            Check(PixelFont.Width(texts[key]) <= 316, "the smallest screen has room for " + key + ": " + PixelFont.Width(texts[key]));
        }
        List<Charge> none = scene.Charges(new Soul { Traits = "greedy,lustful," + Soul.Pure });
        List<Charge> some = scene.Charges(new Soul { Traits = "greedy,lustful,@hoard" });
        Check(none.Count == 0 && some.Count == 3, "the card of an innocent soul lists no sins");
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
        scene.Select(book.Worst(1)[0]);
        Run(100);
        Save(scene.Screen, Path.Combine(folder, "card_worst.png"));
        Soul king = book.Souls.First(s => s.Rank == Rank.King && !s.Eternal);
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
        var strip = new Pic(8 * 70, 4 * 78);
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
            strip.Draw(Icons.Paint(Icons.Names[i]), i * 40 + 4, 240);
        }
        strip.Draw(Icons.Cover(), 470, 236);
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

    private static void Click(HellScene scene, string tab)
    {
        // the tabs sit in the upper right corner
        int x = scene.Screen.W - 5 - PixelFont.Width("X") - 8 - 5 - PixelFont.Width("Newest") - 8 - 5 - 8;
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
