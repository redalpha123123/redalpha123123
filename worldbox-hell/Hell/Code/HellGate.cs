using System;
using System.Collections.Generic;
using System.Globalization;
using UnityEngine;

namespace HellBelow
{
    /// <summary>A gate on the map. For one year demons and escaped souls climb out, then it shuts and pulls them back.</summary>
    internal static class HellGate
    {
        public const string PowerId = "hell_gate";
        /// <summary>On a demon: the whole soul that wears this body, as text.</summary>
        public const string SoulKey = "hell_soul";
        private const string GuestKey = "hell_gate_guest";
        private const string DemonId = "demon";

        private const double OpenSeconds = 60.0;
        private const double RiseSeconds = 2.5;
        private const double SpawnEvery = 2.6;
        private const int MostDemons = 16;
        private const int MostSouls = 6;
        private const double BreakoutPause = 1800.0;

        private static bool _open;
        private static int _x;
        private static int _y;
        private static double _since;
        private static double _until;
        private static double _nextGuest;
        private static int _guests;
        private static int _souls;
        private static long _subspecies = -1L;
        private static double _nextBreakout;

        public static bool IsOpen => _open;

        // ---- save files ----

        public static string Store()
        {
            return !_open ? null : string.Join(";", new[]
            {
                _x.ToString(CultureInfo.InvariantCulture), _y.ToString(CultureInfo.InvariantCulture),
                _since.ToString("0.##", CultureInfo.InvariantCulture), _until.ToString("0.##", CultureInfo.InvariantCulture),
                _guests.ToString(CultureInfo.InvariantCulture), _souls.ToString(CultureInfo.InvariantCulture)
            });
        }

        public static void Load(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return;
            }
            string[] parts = text.Split(';');
            if (parts.Length < 6)
            {
                return;
            }
            _x = int.Parse(parts[0], CultureInfo.InvariantCulture);
            _y = int.Parse(parts[1], CultureInfo.InvariantCulture);
            _since = double.Parse(parts[2], CultureInfo.InvariantCulture);
            _until = double.Parse(parts[3], CultureInfo.InvariantCulture);
            _guests = int.Parse(parts[4], CultureInfo.InvariantCulture);
            _souls = int.Parse(parts[5], CultureInfo.InvariantCulture);
            WorldTile tile = World.world.GetTile(_x, _y);
            if (tile == null)
            {
                return;
            }
            _nextGuest = Underworld.Now + 1.0;
            _open = true;
            MapArt.PlaceGate(tile.posV3);
        }

        public static void Forget()
        {
            _open = false;
            _subspecies = -1L;
            _nextBreakout = 0.0;
            MapArt.GateRisen = -1f;
        }

        // ---- opening and closing ----

        public static bool Clicked(WorldTile tile)
        {
            Underworld.Ensure();
            if (!Underworld.WorldReady || tile == null)
            {
                return false;
            }
            if (_open)
            {
                Texts.Tip("hell_tip_gate_open");
                return false;
            }
            if (!Reaper.IsGoodGround(tile))
            {
                Texts.Tip("hell_tip_gate_land");
                return false;
            }
            Open(tile, "hell_news_gate");
            if (WorldLawLibrary.world_law_peaceful_monsters.isEnabled())
            {
                Texts.Tip("hell_tip_peaceful");
            }
            return true;
        }

        private static void Open(WorldTile tile, string news)
        {
            _x = tile.x;
            _y = tile.y;
            _since = Underworld.Now;
            _until = _since + OpenSeconds;
            _nextGuest = _since + RiseSeconds;
            _guests = 0;
            _souls = 0;
            _open = true;
            MapArt.PlaceGate(tile.posV3);
            MapArt.GateRisen = 0f;
            Scorch(4);
            MusicBox.playSound("event:/SFX/EXPLOSIONS/ExplosionForce", tile, true);
            if (MapArt.OnScreen(tile.posV3))
            {
                World.world.startShake(0.8f, 0.02f, 0.3f, true);
            }
            Texts.BigNews(news, false, tile.posV3);
        }

        private static void Close()
        {
            _open = false;
            MapArt.GateRisen = -1f;
            int back = 0;
            World.world.units.checkContainer();
            foreach (Actor actor in new List<Actor>(World.world.units.getSimpleList()))
            {
                if (actor.isRekt() || actor.asset.id != DemonId)
                {
                    continue;
                }
                actor.data.get(GuestKey, out int guest);
                if (guest == 0)
                {
                    continue;
                }
                Vector2 place = actor.current_position;
                actor.data.get(SoulKey, out string inside);
                Soul soul = HellBook.Unpack(inside);
                if (soul != null)
                {
                    actor.data.removeString(SoulKey);
                    Underworld.Return(soul, place);
                }
                else if (Settings.Effects)
                {
                    MapArt.Leave(place, new Soul());
                }
                Reaper.Vanish(actor);
                back++;
            }
            WorldTile tile = World.world.GetTile(_x, _y);
            if (tile != null)
            {
                EffectsLibrary.spawnAtTile("fx_cast_ground_red", tile, 0.3f);
                MusicBox.playSound("event:/SFX/EXPLOSIONS/ExplosionForce", tile, true);
            }
            Texts.News("hell_news_gate_closed", true, new Vector2(_x, _y), back);
        }

        // ---- time ----

        public static void Tick()
        {
            double now = Underworld.Now;
            if (!_open)
            {
                if (Settings.Breakouts)
                {
                    MaybeBreakOut(now);
                }
                return;
            }
            if (now >= _until || now < _since)
            {
                Close();
                return;
            }
            double left = _until - now;
            MapArt.GateRisen = (float)Math.Min(1.0, Math.Min((now - _since) / RiseSeconds, left / RiseSeconds));
            if (now >= _nextGuest && left > 8.0)
            {
                _nextGuest = now + SpawnEvery;
                LetOut();
            }
        }

        /// <summary>The gate shines at night. Needs to be called in every step, because the game forgets lights at once.</summary>
        public static void Shine()
        {
            if (_open && !MapBox.isRenderMiniMap())
            {
                World.world.stack_effects.light_blobs.Add(new LightBlobData { position = new Vector2(_x + 0.5f, _y + 2.5f), radius = 4f });
            }
        }

        private static void MaybeBreakOut(double now)
        {
            if (_nextBreakout <= 0.0 || now < _nextBreakout - BreakoutPause * 2.0)
            {
                _nextBreakout = now + BreakoutPause;
            }
            if (now < _nextBreakout)
            {
                return;
            }
            _nextBreakout = now + BreakoutPause;
            if (Underworld.Book.Count < 150)
            {
                return;
            }
            WorldTile tile = Reaper.AnyGround();
            if (tile != null)
            {
                Open(tile, "hell_news_gate_self");
            }
        }

        // ---- who comes out ----

        private static void LetOut()
        {
            WorldTile tile = Doorstep(_x, _y);
            if (tile == null)
            {
                return;
            }
            // Every third one is somebody with a name, as long as Hell has somebody to give.
            Soul soul = null;
            if (_souls < MostSouls && _guests % 3 == 1)
            {
                // Those who have never been out go first.
                foreach (Soul candidate in Underworld.Book.Top(HellBook.MostSouls))
                {
                    if (!candidate.Fugitive)
                    {
                        soul = candidate;
                        break;
                    }
                    soul = soul ?? candidate;
                }
            }
            if (soul == null && _guests - _souls >= MostDemons)
            {
                return;
            }
            Actor demon = SpawnDemon(tile, soul);
            if (demon == null)
            {
                return;
            }
            demon.data.set(GuestKey, 1);
            _guests++;
            if (soul != null)
            {
                _souls++;
                Texts.News("hell_news_escaped", false, tile.posV3, soul.Name);
            }
        }

        /// <summary>The young of a demon from the gate have to go back with it.</summary>
        public static void Inherit(Actor parent, Actor child)
        {
            if (parent.data == null || child.data == null)
            {
                return;
            }
            parent.data.get(GuestKey, out int guest);
            if (guest != 0)
            {
                child.data.set(GuestKey, 1);
            }
        }

        private static WorldTile Doorstep(int x, int y)
        {
            for (int i = 0; i < 20; i++)
            {
                WorldTile tile = World.world.GetTile(x + Randy.randomInt(-2, 3), y + Randy.randomInt(-3, 0));
                if (tile != null && tile.Type.ground && !tile.Type.block && !tile.Type.liquid)
                {
                    return tile;
                }
            }
            return World.world.GetTile(x, y);
        }

        /// <summary>A demon, and when a soul is given, that soul inside it. The soul then leaves the book.</summary>
        public static Actor SpawnDemon(WorldTile tile, Soul soul)
        {
            // All demons belong to one kind, otherwise every gate would found a new one.
            Subspecies kind = _subspecies < 0L ? null : World.world.subspecies.get(_subspecies);
            if (kind.isRekt())
            {
                kind = null;
            }
            Actor demon = World.world.units.createNewUnit(DemonId, tile, pSubspecies: kind, pAdultAge: true);
            if (demon == null)
            {
                return null;
            }
            if (demon.hasSubspecies())
            {
                _subspecies = demon.subspecies.getID();
            }
            demon.setTransformed();
            if (soul != null)
            {
                demon.setName(soul.Name, false);
                demon.data.custom_name = true;
                demon.data.favorite = soul.Favorite;
                demon.data.set(SoulKey, HellBook.Pack(soul));
                Underworld.Book.Remove(soul);
            }
            EffectsLibrary.spawnAtTile("fx_cast_ground_red", tile, 0.12f);
            return demon;
        }

        /// <summary>A demon with a soul inside was killed. The soul falls right back.</summary>
        public static void Caught(Soul soul, Vector2 place)
        {
            if (soul == null)
            {
                return;
            }
            Underworld.Return(soul, place);
            Texts.News("hell_news_caught", true, place, soul.Name);
        }

        private static void Scorch(int radius)
        {
            for (int x = -radius; x <= radius; x++)
            {
                for (int y = -radius; y <= radius; y++)
                {
                    WorldTile tile = x * x + y * y > radius * radius ? null : World.world.GetTile(_x + x, _y + y);
                    if (tile != null && !tile.Type.liquid)
                    {
                        tile.setBurned();
                    }
                }
            }
        }
    }
}
