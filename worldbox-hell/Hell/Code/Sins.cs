using System;
using System.Collections.Generic;

namespace HellBelow
{
    /// <summary>The seven deadly sins, from the lightest circle to the heaviest one.</summary>
    internal enum Sin
    {
        Lust = 0,
        Gluttony = 1,
        Greed = 2,
        Sloth = 3,
        Envy = 4,
        Pride = 5,
        Wrath = 6
    }

    /// <summary>Things a person does in life that are written down. The number is stored in save files, so never reorder.</summary>
    internal enum Deed
    {
        Murder = 0,
        KinSlaying = 1,
        ChildKilling = 2,
        WarKill = 3,
        KilledStranger = 4,
        Regicide = 5,
        Theft = 6,
        Rebellion = 7,
        StartedWar = 8,
        BrokeAlliance = 9,
        TookCity = 10,
        RazedCity = 11,
        DarkRite = 12,
        AteFlesh = 13,
        Gift = 14,
        MadePeace = 15,
        WroteBook = 16,
        Friendship = 17,
        WreckedHouse = 18,
        Healed = 19,
        SlewMonster = 20
    }

    /// <summary>What a deed or a trait weighs. Good things have a negative weight and no sin of their own.</summary>
    internal readonly struct Weight
    {
        public readonly Sin Sin;
        public readonly float Points;
        public readonly float Most;

        public Weight(Sin sin, float points, float most)
        {
            Sin = sin;
            Points = points;
            Most = most;
        }

        public bool Good => Points < 0f;
    }

    internal enum Strictness
    {
        Merciful = 0,
        Fair = 1,
        Strict = 2,
        Merciless = 3
    }

    /// <summary>Everything the judge needs to know about a life, without touching the game.</summary>
    internal sealed class Life
    {
        public readonly int[] Deeds = new int[SinBook.DeedCount];
        public readonly List<string> Traits = new List<string>();
        public int Age;
        public int Births;
        public int Level = 1;
        public int Kills;
        public int Renown;
        public int Wealth;
        public int Meals;
        /// <summary>How many meals a body of this kind and age needs.</summary>
        public float MealsNeeded;
        public bool Ruler;
        /// <summary>Years since the last bad deed. Old sins weigh less.</summary>
        public float YearsSinceSin;
        /// <summary>Too young to sin. Children always go to Heaven.</summary>
        public bool Child;
        /// <summary>The player picked this one for Heaven.</summary>
        public bool Picked;

        /// <summary>Nothing the chosen do can keep them out of Heaven.</summary>
        public bool Chosen => Picked || Traits.Contains("chosen_one");
    }

    /// <summary>One line on a soul's list of sins: a deed done some times, or a trait (Trait is set then).</summary>
    internal readonly struct Charge
    {
        public readonly Deed Deed;
        public readonly string Trait;
        public readonly int Times;
        public readonly float Points;
        public readonly Sin Sin;

        public Charge(Deed deed, string trait, int times, float points, Sin sin)
        {
            Deed = deed;
            Trait = trait;
            Times = times;
            Points = points;
            Sin = sin;
        }
    }

    internal sealed class Verdict
    {
        public readonly float[] Points = new float[SinBook.SinCount];
        public readonly List<Charge> Charges = new List<Charge>();
        /// <summary>The good side of the list, with the points as positive numbers.</summary>
        public readonly List<Charge> Merits = new List<Charge>();
        public float Bad;
        public float Good;
        public Sin Worst;
        public bool Damned;
        /// <summary>Why this person goes to Heaven. None when they do not.</summary>
        public Grace Grace;
        /// <summary>One of the chosen. Nothing can keep them out of Heaven.</summary>
        public bool Safe;

        /// <summary>What is left after the good deeds are taken off.</summary>
        public float Total => Math.Max(0f, Bad - Good);

        /// <summary>The number that decides. A merciless Hell does not care about good deeds.</summary>
        public float Deciding(Strictness strictness)
        {
            return strictness == Strictness.Merciless ? Bad : Total;
        }
    }

    /// <summary>The rules: what counts as a sin, how heavy it is, and who goes to Hell.</summary>
    internal static class SinBook
    {
        public const int SinCount = 7;
        public const int DeedCount = 21;

        /// <summary>From here on a soul falls all the way down into the Pit.</summary>
        public const float PitPoints = 100f;

        private static readonly Weight[] Deeds = BuildDeeds();
        private static readonly Dictionary<string, Weight[]> Traits = BuildTraits();

        private static Weight[] BuildDeeds()
        {
            var w = new Weight[DeedCount];
            w[(int)Deed.Murder] = new Weight(Sin.Wrath, 20f, 200f);
            w[(int)Deed.KinSlaying] = new Weight(Sin.Wrath, 40f, 200f);
            w[(int)Deed.ChildKilling] = new Weight(Sin.Wrath, 25f, 200f);
            w[(int)Deed.WarKill] = new Weight(Sin.Wrath, 2f, 60f);
            w[(int)Deed.KilledStranger] = new Weight(Sin.Wrath, 10f, 150f);
            w[(int)Deed.Regicide] = new Weight(Sin.Envy, 25f, 100f);
            w[(int)Deed.Theft] = new Weight(Sin.Greed, 6f, 90f);
            w[(int)Deed.Rebellion] = new Weight(Sin.Envy, 20f, 80f);
            w[(int)Deed.StartedWar] = new Weight(Sin.Pride, 15f, 120f);
            w[(int)Deed.BrokeAlliance] = new Weight(Sin.Envy, 12f, 60f);
            w[(int)Deed.TookCity] = new Weight(Sin.Pride, 8f, 80f);
            w[(int)Deed.RazedCity] = new Weight(Sin.Pride, 15f, 120f);
            w[(int)Deed.DarkRite] = new Weight(Sin.Pride, 25f, 100f);
            w[(int)Deed.AteFlesh] = new Weight(Sin.Gluttony, 12f, 60f);
            w[(int)Deed.Gift] = new Weight(Sin.Greed, -0.5f, 3f);
            w[(int)Deed.MadePeace] = new Weight(Sin.Wrath, -8f, 24f);
            w[(int)Deed.WroteBook] = new Weight(Sin.Sloth, -3f, 9f);
            w[(int)Deed.Friendship] = new Weight(Sin.Envy, -1f, 5f);
            w[(int)Deed.WreckedHouse] = new Weight(Sin.Wrath, 4f, 48f);
            w[(int)Deed.Healed] = new Weight(Sin.Pride, -1f, 10f);
            w[(int)Deed.SlewMonster] = new Weight(Sin.Sloth, -1f, 10f);
            return w;
        }

        private static Dictionary<string, Weight[]> BuildTraits()
        {
            return new Dictionary<string, Weight[]>
            {
                { "evil", new[] { new Weight(Sin.Wrath, 9f, 9f), new Weight(Sin.Pride, 8f, 8f), new Weight(Sin.Envy, 5f, 5f) } },
                { "psychopath", new[] { new Weight(Sin.Wrath, 8f, 8f) } },
                { "bloodlust", new[] { new Weight(Sin.Wrath, 8f, 8f) } },
                { "savage", new[] { new Weight(Sin.Wrath, 4f, 4f) } },
                { "pyromaniac", new[] { new Weight(Sin.Wrath, 6f, 6f) } },
                { "hotheaded", new[] { new Weight(Sin.Wrath, 4f, 4f) } },
                { "kingslayer", new[] { new Weight(Sin.Envy, 6f, 6f) } },
                { "deceitful", new[] { new Weight(Sin.Envy, 9f, 9f) } },
                { "paranoid", new[] { new Weight(Sin.Envy, 6f, 6f) } },
                { "ambitious", new[] { new Weight(Sin.Pride, 9f, 9f) } },
                { "thief", new[] { new Weight(Sin.Greed, 8f, 8f) } },
                { "greedy", new[] { new Weight(Sin.Greed, 7f, 7f) } },
                { "golden_tooth", new[] { new Weight(Sin.Greed, 2f, 2f) } },
                { "gluttonous", new[] { new Weight(Sin.Gluttony, 8f, 8f) } },
                { "fat", new[] { new Weight(Sin.Gluttony, 4f, 4f) } },
                { "flesh_eater", new[] { new Weight(Sin.Gluttony, 8f, 8f) } },
                { "lustful", new[] { new Weight(Sin.Lust, 7f, 7f) } },
                { "blessed", new[] { new Weight(Sin.Pride, -30f, 30f) } },
                { "chosen_one", new[] { new Weight(Sin.Pride, -12f, 12f) } },
                { "healing_aura", new[] { new Weight(Sin.Pride, -8f, 8f) } },
                { "sunblessed", new[] { new Weight(Sin.Pride, -4f, 4f) } },
                { "pacifist", new[] { new Weight(Sin.Wrath, -10f, 10f) } },
                { "peaceful", new[] { new Weight(Sin.Wrath, -6f, 6f) } },
                { "honest", new[] { new Weight(Sin.Envy, -6f, 6f) } },
                { "content", new[] { new Weight(Sin.Greed, -4f, 4f) } }
            };
        }

        public static Weight Of(Deed deed)
        {
            return Deeds[(int)deed];
        }

        public static bool IsBad(Deed deed)
        {
            return !Deeds[(int)deed].Good;
        }

        public static IEnumerable<string> KnownTraits => Traits.Keys;

        public static bool IsVice(string trait)
        {
            return Traits.TryGetValue(trait, out Weight[] weights) && !weights[0].Good;
        }

        /// <summary>What no law allows. War and conquest are sins, but a soldier or a king does not break the law with them.</summary>
        public static bool IsCrime(Deed deed)
        {
            switch (deed)
            {
                case Deed.Murder:
                case Deed.KinSlaying:
                case Deed.ChildKilling:
                case Deed.KilledStranger:
                case Deed.Regicide:
                case Deed.Theft:
                case Deed.Rebellion:
                case Deed.BrokeAlliance:
                case Deed.DarkRite:
                case Deed.AteFlesh:
                    return true;
                default:
                    return false;
            }
        }

        public static bool ObeyedTheLaw(Life life)
        {
            for (int i = 0; i < DeedCount; i++)
            {
                if (life.Deeds[i] > 0 && IsCrime((Deed)i))
                {
                    return false;
                }
            }
            return true;
        }

        /// <summary>Heaven is for the chosen, for children, and for good people who never broke the law.</summary>
        private static Grace GraceOf(Life life, Verdict verdict)
        {
            if (life.Child)
            {
                // Chosen or not, children are with the other children.
                return Grace.Innocent;
            }
            if (life.Chosen)
            {
                return Grace.Chosen;
            }
            if (verdict.Damned)
            {
                return Grace.None;
            }
            if (life.Traits.Contains("blessed"))
            {
                return Grace.Chosen;
            }
            return verdict.Good >= verdict.Bad && ObeyedTheLaw(life) ? Grace.Good : Grace.None;
        }

        /// <summary>How many points send a person to Hell.</summary>
        public static float Limit(Strictness strictness)
        {
            switch (strictness)
            {
                case Strictness.Merciful: return 25f;
                case Strictness.Strict: return 5f;
                case Strictness.Merciless: return 0.5f;
                default: return 10f;
            }
        }

        public static Verdict Judge(Life life, Strictness strictness)
        {
            var verdict = new Verdict();
            // Regret: every ten years without a new sin take a tenth off the old deeds, down to a half.
            float regret = Math.Max(0.5f, 1f - Math.Max(0f, life.YearsSinceSin) / 100f);
            for (int i = 0; i < DeedCount; i++)
            {
                int times = life.Deeds[i];
                if (times <= 0)
                {
                    continue;
                }
                Weight weight = Deeds[i];
                float points = Math.Min(weight.Most, Math.Abs(weight.Points) * times);
                if (weight.Good)
                {
                    Merit(verdict, new Charge((Deed)i, null, times, points, weight.Sin));
                }
                else
                {
                    Charge(verdict, new Charge((Deed)i, null, times, points * regret, weight.Sin));
                }
            }
            foreach (string trait in life.Traits)
            {
                if (!Traits.TryGetValue(trait, out Weight[] weights))
                {
                    continue;
                }
                foreach (Weight weight in weights)
                {
                    if (weight.Good)
                    {
                        Merit(verdict, new Charge(Deed.Murder, trait, 1, -weight.Points, weight.Sin));
                    }
                    else
                    {
                        Charge(verdict, new Charge(Deed.Murder, trait, 1, weight.Points, weight.Sin));
                    }
                }
            }
            JudgeWayOfLife(life, verdict);
            verdict.Charges.Sort((a, b) => b.Points.CompareTo(a.Points));
            verdict.Merits.Sort((a, b) => b.Points.CompareTo(a.Points));
            float most = -1f;
            for (int i = 0; i < SinCount; i++)
            {
                // On a tie the heavier circle wins.
                if (verdict.Points[i] > 0f && verdict.Points[i] >= most)
                {
                    most = verdict.Points[i];
                    verdict.Worst = (Sin)i;
                }
            }
            verdict.Damned = !life.Chosen && !life.Child && verdict.Bad > 0f && verdict.Deciding(strictness) >= Limit(strictness);
            verdict.Safe = life.Chosen;
            verdict.Grace = GraceOf(life, verdict);
            return verdict;
        }

        /// <summary>Sins that nobody notices while they happen: hoarding, overeating, too many beds, a wasted life.</summary>
        private static void JudgeWayOfLife(Life life, Verdict verdict)
        {
            // Taxes make every ruler rich, so for them it takes a real treasure.
            if (life.Wealth >= (life.Ruler ? 1000 : 200))
            {
                float points = life.Ruler ? Math.Min(8f, 2f + life.Wealth / 500f) : Math.Min(12f, 2f + life.Wealth / 75f);
                Charge(verdict, new Charge(Deed.Murder, "@hoard", 1, points, Sin.Greed));
            }
            // The game counts a meal for every animal a hunter kills. Berries and herbs fill less, so most people need more meals.
            int meals = Math.Max(0, life.Meals - life.Kills);
            float enough = life.Traits.Contains("gluttonous") || life.Traits.Contains("fat") ? 1.5f : 2.5f;
            if (meals >= 8 && meals > life.MealsNeeded * enough)
            {
                float points = Math.Min(12f, 4f + 2f * meals / Math.Max(1f, life.MealsNeeded));
                Charge(verdict, new Charge(Deed.Murder, "@feast", 1, points, Sin.Gluttony));
            }
            if (life.Births >= 2 && life.Traits.Contains("lustful"))
            {
                Charge(verdict, new Charge(Deed.Murder, "@affairs", 1, Math.Min(12f, life.Births * 1.5f), Sin.Lust));
            }
            else if (life.Births > 0)
            {
                Merit(verdict, new Charge(Deed.Murder, Soul.Family, 1, Math.Min(6f, life.Births * 1.5f), Sin.Lust));
            }
            bool idle = life.Age >= 45 && life.Births == 0 && life.Kills == 0 && life.Level <= 2 && !life.Ruler
                && life.Deeds[(int)Deed.WroteBook] == 0 && life.Deeds[(int)Deed.Gift] <= 10;
            if (idle)
            {
                // Not enough for Hell on its own: laziness breaks no law. Together with a bad habit it is.
                float points = Math.Min(9f, 5f + (life.Age - 45) * 0.2f);
                Charge(verdict, new Charge(Deed.Murder, "@idle", 1, points, Sin.Sloth));
            }
        }

        private static void Merit(Verdict verdict, Charge merit)
        {
            verdict.Merits.Add(merit);
            verdict.Good += merit.Points;
        }

        private static void Charge(Verdict verdict, Charge charge)
        {
            verdict.Charges.Add(charge);
            verdict.Points[(int)charge.Sin] += charge.Points;
            verdict.Bad += charge.Points;
        }
    }
}
