using System;
using System.Globalization;

namespace HellBelow
{
    /// <summary>Holds the Hell that belongs to the loaded world, stores it in the save file and moves its time on.</summary>
    internal static class Underworld
    {
        private const string BookKey = "redalpha_hell";
        private const string GateKey = "redalpha_hell_gate";

        private static MapStats _world;
        private static float _second;
        private static double _nextNews;

        public static HellBook Book { get; private set; } = new HellBook();

        public static bool WorldReady => Config.game_loaded && World.world != null && World.world.map_stats != null && !SmoothLoader.isLoading();

        /// <summary>World time in seconds. A year has sixty.</summary>
        public static double Now => World.world.map_stats == null ? 0.0 : World.world.getCurWorldTime();

        // ---- the life of a world ----

        /// <summary>The mod may be ready later than the first world, so everybody asks for the right book first.</summary>
        public static void Ensure()
        {
            if (WorldReady && !ReferenceEquals(_world, World.world.map_stats))
            {
                WorldLoaded();
            }
        }

        public static void WorldLoaded()
        {
            Forget();
            try
            {
                _world = World.world.map_stats;
                SaveCustomData data = _world?.custom_data;
                if (data == null)
                {
                    return;
                }
                data.get(BookKey, out string text);
                if (!string.IsNullOrEmpty(text))
                {
                    HellBook book = HellBook.Decode(text);
                    if (book != null)
                    {
                        Use(book);
                    }
                    else
                    {
                        // Made by a newer version or damaged. It stays in the save file under another name.
                        data.set(BookKey + "_unread", text);
                        HellMod.LogWarning("The Hell in this save file could not be read. This world starts with an empty one.");
                    }
                }
                data.get(GateKey, out string gate);
                HellGate.Load(gate);
            }
            catch (Exception e)
            {
                // An error here must never reach the game: it would throw the player's world away.
                HellMod.Problem("Hell could not be loaded with the world", e);
            }
        }

        public static void Forget()
        {
            _world = null;
            _second = 0f;
            _nextNews = 0.0;
            try
            {
                HellView.Close();
                HellView.Release();
                MapArt.Clear();
                HellGate.Forget();
                Judgement.Forget();
                Crimes.Forget();
            }
            catch (Exception e)
            {
                HellMod.Problem("Hell could not be cleared", e);
            }
            Use(new HellBook());
        }

        private static void Use(HellBook book)
        {
            book.OnDemon = soul =>
            {
                if (Settings.News && (soul.Favorite || soul.Rank >= Rank.Leader))
                {
                    Texts.News("hell_news_demon", false, null, soul.Name);
                }
            };
            book.OnReleased = soul =>
            {
                if (Settings.News && (soul.Favorite || soul.Rank == Rank.King))
                {
                    Texts.News("hell_news_released", true, null, soul.Name);
                }
            };
            Book = book;
        }

        /// <summary>Puts Hell into the world's own data, just before the game writes that to disk.</summary>
        public static void Save()
        {
            MapStats stats = World.world == null ? null : World.world.map_stats;
            if (stats == null || !ReferenceEquals(stats, _world))
            {
                return;
            }
            // Somebody who left Hell in this very moment is no longer in the book, so the game has to know them already.
            World.world.units.checkContainer();
            if (stats.custom_data == null)
            {
                stats.custom_data = new SaveCustomData();
            }
            bool empty = Book.Count == 0 && Book.Judged == 0 && Book.Damned == 0;
            string text = empty ? null : Book.Encode();
            if (string.IsNullOrEmpty(text))
            {
                stats.custom_data.removeString(BookKey);
            }
            else
            {
                stats.custom_data.set(BookKey, text);
            }
            string gate = HellGate.Store();
            if (gate == null)
            {
                stats.custom_data.removeString(GateKey);
            }
            else
            {
                stats.custom_data.set(GateKey, gate);
            }
        }

        // ---- time ----

        public static void Tick(float elapsed)
        {
            Ensure();
            if (!WorldReady || World.world.isPaused())
            {
                return;
            }
            Judgement.Tick();
            HellGate.Tick();
            _second += elapsed;
            if (_second < 1f)
            {
                return;
            }
            _second = 0f;
            Book.Tick(Now);
        }

        // ---- souls ----

        /// <summary>A person has just died. Decides whether the soul goes to Hell and writes it into the book.</summary>
        /// <param name="cause">The game's cause of death, or one of the mod's own numbers.</param>
        /// <param name="guiltyOrNot">Hell takes this one without asking.</param>
        public static Soul Judge(Actor actor, int cause, bool guiltyOrNot)
        {
            Ensure();
            Life life = Crimes.LifeOf(actor);
            Verdict verdict = SinBook.Judge(life, Settings.Strictness);
            Book.Judged++;
            if (!verdict.Damned && !guiltyOrNot)
            {
                return null;
            }
            float points = verdict.Deciding(Settings.Strictness);
            Soul soul = SoulMaker.From(actor, life, verdict, points, cause, Now);
            if (verdict.Bad <= 0f)
            {
                // Innocent people have no sin to sort them by, so they are spread over the circles.
                soul.Worst = (Sin)(Math.Abs(soul.Id) % SinBook.SinCount);
            }
            Book.Add(soul);
            Announce(soul, actor);
            return soul;
        }

        private static void Announce(Soul soul, Actor actor)
        {
            if (Settings.Effects)
            {
                MapArt.Drag(actor.current_position, soul);
            }
            if (!Settings.News)
            {
                return;
            }
            string key;
            if (soul.Favorite)
            {
                key = "hell_news_favorite";
            }
            else if (Judgement.Running)
            {
                return;
            }
            else if (Book.Damned == 1)
            {
                key = "hell_news_first";
            }
            else if (soul.Rank == Rank.King)
            {
                key = soul.Female ? "hell_news_queen" : "hell_news_king";
            }
            else if (soul.Rank == Rank.Leader)
            {
                key = "hell_news_leader";
            }
            else if (soul.Points >= 60f)
            {
                key = "hell_news_sinner";
            }
            else
            {
                return;
            }
            double real = UnityEngine.Time.unscaledTime;
            if (!soul.Favorite && soul.Rank != Rank.King && real < _nextNews)
            {
                return;
            }
            _nextNews = real + 12.0;
            Texts.News(key, false, actor.current_position, soul.Name, Sentence(soul));
        }

        /// <summary>"Wrath, 120 years" or "The Pit, forever".</summary>
        public static string Sentence(Soul soul)
        {
            return Sentence(soul.Circle, soul.SentenceYears);
        }

        public static string Sentence(int circle, int years)
        {
            return Texts.Circle(circle) + ", "
                + (years < 0 ? Texts.Get("hell_card_ever") : Texts.Get("hell_years", years.ToString(CultureInfo.InvariantCulture)));
        }

        /// <summary>Somebody who got out of Hell died again or was pulled back.</summary>
        public static void Return(Soul soul, UnityEngine.Vector2 place)
        {
            Ensure();
            Book.TakeBack(soul, Now);
            if (Settings.Effects)
            {
                MapArt.Drag(place, soul);
            }
        }
    }
}
