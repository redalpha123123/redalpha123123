using System;

namespace HellBelow
{
    /// <summary>Holds the Hell and the Heaven of the loaded world, stores them in the save file and moves their time on.</summary>
    internal static class Underworld
    {
        private const string BookKey = "redalpha_hell";
        private const string HeavenKey = "redalpha_heaven";
        private const string GateKey = "redalpha_hell_gate";

        private static MapStats _world;
        private static float _second;
        private static double _nextNews;

        public static HellBook Book { get; private set; } = new HellBook();
        public static HellBook Heaven { get; private set; } = new HellBook(HellBook.MostBlessed);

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
                HellBook hell = Load(data, BookKey, HellBook.MostSouls);
                if (hell != null)
                {
                    Use(hell);
                }
                Heaven = Load(data, HeavenKey, HellBook.MostBlessed) ?? Heaven;
                data.get(GateKey, out string gate);
                HellGate.Load(gate);
            }
            catch (Exception e)
            {
                // An error here must never reach the game: it would throw the player's world away.
                HellMod.Problem("Hell could not be loaded with the world", e);
            }
        }

        private static HellBook Load(SaveCustomData data, string key, int most)
        {
            data.get(key, out string text);
            if (string.IsNullOrEmpty(text))
            {
                return null;
            }
            HellBook book = HellBook.Decode(text, most);
            if (book == null)
            {
                // Made by a newer version or damaged. It stays in the save file under another name.
                data.set(key + "_unread", text);
                HellMod.LogWarning("The souls in this save file could not be read (" + key + "). This world starts with none.");
            }
            return book;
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
                Undying.Forget();
                Crimes.Forget();
            }
            catch (Exception e)
            {
                HellMod.Problem("Hell could not be cleared", e);
            }
            Use(new HellBook());
            Heaven = new HellBook(HellBook.MostBlessed);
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
            Book = book;
        }

        /// <summary>Puts Hell and Heaven into the world's own data, just before the game writes that to disk.</summary>
        public static void Save()
        {
            MapStats stats = World.world == null ? null : World.world.map_stats;
            if (stats == null || !ReferenceEquals(stats, _world))
            {
                return;
            }
            // Somebody who came back in this very moment is no longer in the book, so the game has to know them already.
            World.world.units.checkContainer();
            if (stats.custom_data == null)
            {
                stats.custom_data = new SaveCustomData();
            }
            Store(stats.custom_data, BookKey, Book);
            Store(stats.custom_data, HeavenKey, Heaven);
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

        private static void Store(SaveCustomData data, string key, HellBook book)
        {
            string text = book.Arrived == 0 && book.Judged == 0 && book.Count == 0 ? null : book.Encode();
            if (string.IsNullOrEmpty(text))
            {
                data.removeString(key);
            }
            else
            {
                data.set(key, text);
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
            Undying.Tick();
            _second += elapsed;
            if (_second < 1f)
            {
                return;
            }
            _second = 0f;
            Book.Tick(Now);
        }

        // ---- souls ----

        /// <summary>
        /// A person has just died. Sinners go to Hell for ever. The chosen, children and good people who obeyed the law go
        /// to Heaven. Everybody else simply rests, and null comes back.
        /// </summary>
        /// <param name="cause">The game's cause of death, or one of the mod's own numbers.</param>
        /// <param name="forced">The player took this one, so nobody is asked what they deserve.</param>
        public static Soul Judge(Actor actor, int cause, bool forced)
        {
            Ensure();
            Life life = Crimes.LifeOf(actor);
            if (forced && cause == Reaper.Raised)
            {
                life.Picked = true;
            }
            Verdict verdict = SinBook.Judge(life, Settings.Strictness);
            Book.Judged++;
            bool down = verdict.Damned || forced && cause != Reaper.Raised;
            if (!down && verdict.Grace == Grace.None)
            {
                return null;
            }
            Soul soul = SoulMaker.From(actor, life, verdict, down ? Grace.None : verdict.Grace,
                down ? verdict.Deciding(Settings.Strictness) : verdict.Good, cause, Now);
            if (down)
            {
                if (verdict.Bad <= 0f)
                {
                    // Innocent people have no sin to sort them by, so they are spread over the circles.
                    soul.Worst = (Sin)(Math.Abs(soul.Id) % SinBook.SinCount);
                }
                Book.Add(soul);
            }
            else
            {
                Heaven.Add(soul);
            }
            if (Settings.Effects)
            {
                MapArt.Leave(actor.current_position, soul);
            }
            if (Settings.News)
            {
                Announce(soul, actor, down);
            }
            return soul;
        }

        private static void Announce(Soul soul, Actor actor, bool down)
        {
            string key;
            if (soul.Favorite)
            {
                key = "favorite";
            }
            else if (Judgement.Running)
            {
                return;
            }
            else if ((down ? Book : Heaven).Arrived == 1)
            {
                key = "first";
            }
            else if (soul.Rank == Rank.King)
            {
                key = soul.Female ? "queen" : "king";
            }
            else if (soul.Rank == Rank.Leader)
            {
                key = "leader";
            }
            else if (down && soul.Points >= 60f)
            {
                key = "sinner";
            }
            else if (!down && soul.Grace == Grace.Chosen)
            {
                key = "chosen";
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
            Texts.News((down ? "hell_news_" : "heaven_news_") + key, !down, actor.current_position, soul.Name,
                down ? Texts.Circle(soul.Circle) : string.Empty);
        }

        /// <summary>Somebody who got out of Hell died again or was pulled back.</summary>
        public static void Return(Soul soul, UnityEngine.Vector2 place)
        {
            Ensure();
            Book.TakeBack(soul);
            if (Settings.Effects)
            {
                MapArt.Leave(place, soul);
            }
        }
    }
}
