using System;
using System.Collections.Generic;
using System.Globalization;
using UnityEngine;

namespace GreatFlood
{
    internal enum FloodPhase
    {
        None = 0,
        Omen = 1,
        Rising = 2,
        Prevail = 3,
        Receding = 4,
        Renewal = 5,
        Manual = 6
    }

    /// <summary>Runs the flood from the first dark clouds to the rainbow, in game time.</summary>
    internal static class FloodDirector
    {
        public const string StormAge = "age_great_flood_storm";
        public const string CalmAge = "age_great_flood_calm";
        private const string StateKey = "great_flood_state";
        private const string MapKey = "great_flood_map";
        private const float HandStep = 0.12f;

        private static float _phaseTime;
        private static float _length = 1f;
        private static float _target;
        private static float _drainSpeed;
        private static float _shoreTimer;
        private static float _nextShore;
        private static int _shoreLeft;
        private static float _nextMapDraw;
        private static int _mapDrawFrame = -1;
        private static float _depthTimer;
        private static float _unitTimer;
        private static float _mercilessTimer;
        private static float _soundTimer;
        private static int _unitAt;
        private static int _landing = -1;
        private static bool _anchored;
        private static int _livingBefore;
        private static string _ageBefore;
        private static float _ageProgress;
        private static bool _agesTaken;
        private static int _errors;

        public static FloodPhase Phase { get; private set; }
        public static FloodWater Water { get; private set; }

        public static bool Active => Phase != FloodPhase.None;

        /// <summary>
        /// While the flood moves over the land, lava stays as it is and the storm does not put it out. What the water
        /// covers comes back as the same lava when the water leaves.
        /// </summary>
        public static bool HoldsLava
        {
            get
            {
                switch (Phase)
                {
                    case FloodPhase.None:
                    case FloodPhase.Renewal:
                        return false;
                    case FloodPhase.Manual:
                        return Water != null && (!Water.Model.Settled || !Mathf.Approximately(Water.Model.Level, _target));
                    default:
                        return true;
                }
            }
        }

        /// <summary>
        /// Lava does not run as long as the land is not whole again: not into the new sea, and not over the shores that
        /// hold it while they are still bare.
        /// </summary>
        public static bool StopsLava => Tsunami.Running || HoldsLava || (Active && Water != null && !Water.Gone);

        /// <summary>From the storm until the Ark opens again nothing may harm it.</summary>
        public static bool ArkIsSafe => Active && Phase != FloodPhase.Manual;

        /// <summary>True when the player chose where the Ark waits and lands. It does not drift then.</summary>
        public static bool ArkAnchored => Active && _anchored;

        public static bool WorldReady => World.world != null && Config.game_loaded && !SmoothLoader.isLoading()
            && World.world.tiles_list != null && World.world.tiles_list.Length > 0;

        public static void AddAssets()
        {
            var storm = new WorldAgeAsset
            {
                id = StormAge,
                particles_rain = true,
                overlay_rain = true,
                overlay_rain_darkness = true,
                era_effect_overlay_alpha = 0.45f,
                cloud_interval = 6f,
                special_effect_interval = 4f,
                global_unfreeze_world = true,
                global_unfreeze_world_mountains = true,
                flag_crops_grow = false,
                grow_vegetation = false,
                bonus_loyalty = -10,
                title_color = Toolbox.makeColor("#5C86C4"),
                path_icon = "ui/Icons/ages/iconAgeTears",
                path_background = "ui/AgeWheel/backgrounds/age_tears_background",
                biomes = new HashSet<string>(),
                clouds = Toolbox.splitStringIntoList("cloud_rain#5", "cloud_lightning#1")
            };
            storm.special_effect_action = (WorldAgeAction)Delegate.Combine(
                new WorldAgeAction(AssetManager.era_library.globalRainAction),
                new WorldAgeAction(AssetManager.era_library.trySpawnThunder));
            var calm = new WorldAgeAsset
            {
                id = CalmAge,
                era_effect_overlay_alpha = 0.2f,
                cloud_interval = 25f,
                global_unfreeze_world = true,
                flag_crops_grow = false,
                title_color = Toolbox.makeColor("#8FC3E8"),
                path_icon = "ui/Icons/ages/iconAgeTears",
                path_background = "ui/AgeWheel/backgrounds/age_tears_background",
                biomes = new HashSet<string>(),
                clouds = Toolbox.splitStringIntoList("cloud_normal#1")
            };
            // Only findable by id: the game never picks them on its own, and the ages window does not list them.
            AssetManager.era_library.dict[StormAge] = storm;
            AssetManager.era_library.dict[CalmAge] = calm;
        }

        // ---- What the player can do ----

        public static bool Begin()
        {
            if (!WorldReady)
            {
                return false;
            }
            if (Phase == FloodPhase.Manual || Phase == FloodPhase.Renewal)
            {
                Texts.Tip(Phase == FloodPhase.Manual ? "great_flood_tip_wait_water" : "great_flood_tip_renewal");
                return false;
            }
            if (Active)
            {
                Texts.Tip("great_flood_tip_running");
                return false;
            }
            Tsunami.RestoreNow();
            _length = Settings.LengthFactor;
            Water = FloodWater.Capture();
            if (Water.Model.LandCount == 0)
            {
                Water = null;
                Texts.Tip("great_flood_tip_no_land");
                return false;
            }
            _target = Water.Model.TargetFor(Settings.Height);
            _livingBefore = CountLiving();
            _drainSpeed = 0f;
            _landing = -1;
            _anchored = false;
            Vector3? place = null;
            if (Settings.UseArk)
            {
                Actor ark = Ark.PlaceNearLife(Water);
                if (ark != null)
                {
                    place = ark.current_tile.posV3;
                    _landing = ChooseLanding(ark.current_tile);
                    Ark.Invite(Settings.Pairs);
                }
            }
            TakeAge(StormAge);
            Go(FloodPhase.Omen);
            MusicBox.playSoundUI("event:/SFX/NATURE/EarthQuake");
            World.world.startShake(0.6f, 0.02f, 1f);
            if (place.HasValue && Ark.InvitedCount > 0)
            {
                Texts.News("great_flood_news_omen_ark", false, place, Ark.InvitedCount);
            }
            else
            {
                Texts.News("great_flood_news_omen", false, null);
            }
            return true;
        }

        /// <summary>Lets the water go down, at the normal pace or in a few seconds.</summary>
        public static void Recede(bool quick)
        {
            switch (Phase)
            {
                case FloodPhase.None:
                    Texts.Tip("great_flood_tip_no_flood");
                    return;
                case FloodPhase.Renewal:
                    Texts.Tip("great_flood_tip_gone");
                    return;
                case FloodPhase.Omen:
                    Ark.LetAllOut();
                    Texts.News("great_flood_news_called_off", true, null);
                    StopRain();
                    Water.DryPits();
                    Finish();
                    return;
                case FloodPhase.Receding:
                    if (!quick)
                    {
                        Texts.Tip("great_flood_tip_receding");
                        return;
                    }
                    break;
            }
            if (Phase == FloodPhase.Manual)
            {
                _target = 0f;
                _drainSpeed = quick ? Mathf.Max(_drainSpeed, Water.Model.Level / 8f) : 0f;
                Texts.Tip(quick ? "great_flood_tip_drain" : "great_flood_tip_receding");
                return;
            }
            if (Phase != FloodPhase.Receding)
            {
                StartReceding();
            }
            if (quick)
            {
                _drainSpeed = Mathf.Max(_drainSpeed, Water.Model.Level / 8f);
                Texts.Tip("great_flood_tip_drain");
            }
        }

        /// <summary>Moves the sea level a step by hand. Works with and without a running flood.</summary>
        public static void ChangeLevel(int direction)
        {
            if (!WorldReady)
            {
                return;
            }
            if (Phase == FloodPhase.Omen)
            {
                Texts.Tip("great_flood_tip_wait");
                return;
            }
            if (Phase == FloodPhase.None || Phase == FloodPhase.Renewal)
            {
                if (direction < 0)
                {
                    Texts.Tip("great_flood_tip_lowest");
                    return;
                }
                if (Phase == FloodPhase.Renewal)
                {
                    Texts.Tip("great_flood_tip_renewal");
                    return;
                }
                Tsunami.RestoreNow();
                Water = FloodWater.Capture();
                if (Water.Model.LandCount == 0)
                {
                    Water = null;
                    Texts.Tip("great_flood_tip_no_land");
                    return;
                }
                _length = 1f;
                _target = 0f;
                _drainSpeed = 0f;
                _landing = -1;
                _anchored = false;
                Go(FloodPhase.Manual);
            }
            else if (Phase == FloodPhase.Receding)
            {
                if (direction < 0)
                {
                    _drainSpeed = Mathf.Max(_drainSpeed, RecedeSpeed) * 1.6f;
                    Texts.Tip("great_flood_tip_receding");
                    return;
                }
                _target = Water.Model.Level;
                Go(FloodPhase.Prevail);
            }
            _drainSpeed = 0f;
            _target = Mathf.Clamp(_target + direction * HandStep, 0f, FloodModel.FullLevel);
            if (_target <= 0f && Phase != FloodPhase.Manual)
            {
                StartReceding();
                return;
            }
            MusicBox.playSoundUI(direction > 0 ? "event:/SFX/NATURE/FillWaterTile" : "event:/SFX/DROPS/DropRain");
            Texts.Tip(direction > 0 ? "great_flood_tip_raise" : "great_flood_tip_lower",
                Mathf.RoundToInt(_target / FloodModel.FullLevel * 100f));
        }

        /// <summary>
        /// Puts the Ark where the player wants it, at any time. Once the sea has come, it drops anchor there with
        /// everybody on board, and that is where it lands. Nobody can see the land below the water, so a tip tells it.
        /// </summary>
        public static bool MoveArk(WorldTile tile)
        {
            if (!WorldReady || tile == null)
            {
                return false;
            }
            int index = tile.data.tile_id;
            // Dry land counts as it is now, because the player may have changed it since the flood began.
            bool covered = Water != null && tile.main_type.ocean;
            TileType ground = covered ? Water.GroundBefore(index) ?? tile.main_type : tile.main_type;
            if (ground.lava || tile.Type.lava)
            {
                Texts.Tip("great_flood_tip_ark_lava");
                return false;
            }
            if ((!ground.ground && !ground.ocean) || (!tile.Type.ground && !tile.Type.ocean))
            {
                Texts.Tip(tile.Type.ocean ? "great_flood_tip_ark_mountain" : "great_flood_tip_ark_place");
                return false;
            }
            bool sailing = Active && Phase != FloodPhase.Omen;
            // After a flood the next Ark may be built in a better place, so only a move without one is for good.
            if (Ark.PlaceAt(tile, !sailing || Phase == FloodPhase.Manual) == null)
            {
                return false;
            }
            if (!sailing)
            {
                if (Phase == FloodPhase.Omen)
                {
                    _landing = ChooseLanding(tile);
                }
                return true;
            }
            _landing = index;
            _anchored = true;
            if (ground.ocean)
            {
                Texts.Tip("great_flood_tip_ark_anchor_sea");
            }
            else if (tile.Type.ocean)
            {
                Texts.Tip("great_flood_tip_ark_anchor", NameOfLand(index));
            }
            else
            {
                Texts.Tip("great_flood_tip_ark_moved", Ark.CountPassengers());
            }
            return true;
        }

        public static void FindArk()
        {
            Actor ark = Ark.Actor;
            if (ark == null)
            {
                Ark.Find(-1L);
                ark = Ark.Actor;
            }
            if (ark == null)
            {
                Texts.Tip("great_flood_tip_no_ark");
                return;
            }
            World.world.locateAndFollow(ark, null, null);
            Texts.Tip("great_flood_tip_ark", Ark.CountPassengers());
        }

        // ---- The course of the flood ----

        /// <summary>Called by the game loop after every step of the simulation.</summary>
        public static void Tick(float elapsed)
        {
            if (_errors > 5 || elapsed <= 0f || World.world.isPaused() || !WorldReady)
            {
                return;
            }
            try
            {
                Tsunami.Update(elapsed);
                Rainbow.Update(elapsed);
                if (Active)
                {
                    Step(elapsed);
                }
            }
            catch (Exception e)
            {
                _errors++;
                GreatFloodMod.LogError("The flood stumbled in phase " + Phase + ": " + e);
                if (_errors > 5)
                {
                    GreatFloodMod.LogError("Too many errors, the flood stops here until another world is loaded.");
                }
            }
            CalmMapDrawing();
        }

        private static void Step(float elapsed)
        {
            _phaseTime += elapsed;
            HoldAge();
            Water.UpdateRegrowth(elapsed);
            MoveWater(elapsed);
            Ark.CareForPassengers(elapsed);
            switch (Phase)
            {
                case FloodPhase.Omen:
                    Ark.UpdateBoarding(elapsed);
                    if (_phaseTime >= Mathf.Max(24f, 40f * _length))
                    {
                        Ark.CloseDoor();
                        Go(FloodPhase.Rising);
                        Texts.News(Ark.CountPassengers() > 0 ? "great_flood_news_rising" : "great_flood_news_rising_no_ark", false, null);
                        MusicBox.playSoundUI("event:/SFX/UNIQUE/SpawnCloud");
                    }
                    break;
                case FloodPhase.Rising:
                    Rumble(elapsed);
                    if (Water.Model.Level >= _target && Water.Model.Settled)
                    {
                        Go(FloodPhase.Prevail);
                        SwitchAge(CalmAge);
                        StopRain();
                        Texts.News("great_flood_news_prevail", false, null, CountLiving());
                    }
                    break;
                case FloodPhase.Prevail:
                    if (!Mathf.Approximately(Water.Model.Level, _target))
                    {
                        // The player is moving the sea. The quiet time starts when it stands still again.
                        _phaseTime = 0f;
                    }
                    else if (_phaseTime >= StillTime && Settings.AutoRecede)
                    {
                        StartReceding();
                    }
                    break;
                case FloodPhase.Receding:
                    if (Water.Model.Level <= 0f && Water.Model.Settled)
                    {
                        Water.DryPits();
                        Go(FloodPhase.Renewal);
                        SwitchAge(null);
                        Actor ark = Ark.Actor;
                        Vector3 place = ark != null ? ark.current_tile.posV3
                            : new Vector3(MapBox.width / 2f, MapBox.height / 2f);
                        Rainbow.Show(place, 45f);
                        MusicBox.playSoundUI("event:/SFX/DROPS/DropBlessing");
                        Texts.News("great_flood_news_rainbow", true, place);
                    }
                    break;
                case FloodPhase.Renewal:
                    bool empty = Ark.LetOneOut(elapsed);
                    if (_phaseTime >= 20f && empty && !Water.Regrowing)
                    {
                        Texts.News("great_flood_news_end", true, null, CountLiving(), _livingBefore);
                        Finish();
                    }
                    break;
                case FloodPhase.Manual:
                    if (_target <= 0f && Water.Gone)
                    {
                        Water.DryPits();
                        Texts.Tip("great_flood_tip_gone");
                        Finish();
                    }
                    break;
            }
            if (Active && Water.Model.Level > 0f)
            {
                WatchUnits(elapsed);
            }
        }

        private static float StillTime => 40f * _length;

        private static float RiseSpeed => Mathf.Max(0.0015f, _target / (100f * _length));

        private static float RecedeSpeed => Mathf.Max(0.0025f, _target / (100f * _length));

        private static void MoveWater(float elapsed)
        {
            FloodModel model = Water.Model;
            float goal = model.Level;
            float speed = 0f;
            switch (Phase)
            {
                case FloodPhase.Rising:
                    goal = _target;
                    speed = RiseSpeed;
                    break;
                case FloodPhase.Prevail:
                    goal = _target;
                    speed = 0.02f;
                    break;
                case FloodPhase.Manual:
                    goal = _target;
                    speed = Mathf.Max(0.02f, _drainSpeed);
                    break;
                case FloodPhase.Receding:
                    goal = 0f;
                    speed = Mathf.Max(RecedeSpeed, _drainSpeed);
                    break;
            }
            // Wait for the shore line when a big map cannot keep up, so that the sea level never runs ahead of it.
            model.Hurry = _drainSpeed > 0f && (Phase == FloodPhase.Receding || Phase == FloodPhase.Manual);
            if (speed > 0f && !model.Behind)
            {
                model.Level = Mathf.MoveTowards(model.Level, goal, speed * elapsed);
            }
            _depthTimer -= elapsed;
            if (_depthTimer <= 0f)
            {
                // At high game speed one step covers more time than the timer, and then more water has to move.
                float passed = 0.1f - _depthTimer;
                _depthTimer = 0.1f;
                Water.MoveDepth(passed);
            }
            // New shore lines make the game work out its islands again, so big maps get them in fewer, larger steps.
            // They are also limited in real time, or high game speeds would do nothing else than count islands.
            _shoreTimer -= elapsed;
            if (_shoreLeft <= 0 && _shoreTimer <= 0f && Time.unscaledTime >= _nextShore)
            {
                float size = model.Bands.Length / 409600f;
                _shoreTimer = Mathf.Lerp(0.45f, 1.25f, size);
                _nextShore = Time.unscaledTime + Mathf.Lerp(0.2f, 0.8f, size);
                _shoreLeft = model.ShoreBudget;
            }
            if (_shoreLeft > 0)
            {
                // One step is spread over a few frames, and the islands wait until all of it is done.
                int part = Mathf.Min(_shoreLeft, Mathf.Max(400, model.ShoreBudget / 8));
                int done = Water.MoveShore(part);
                _shoreLeft = done < part ? 0 : _shoreLeft - done;
                if (_shoreLeft > 0)
                {
                    MapChunkManager chunks = World.world.map_chunk_manager;
                    chunks._timer = Mathf.Max(chunks._timer, elapsed * 1.5f);
                }
            }
        }

        /// <summary>
        /// In the zoomed out view every changed tile makes the game paint a large part of the map again. A few times
        /// a second looks the same and costs far less, so the painting waits a moment while the flood runs.
        /// </summary>
        private static void CalmMapDrawing()
        {
            if (!Active || !MapBox.isRenderMiniMap() || Time.frameCount == _mapDrawFrame)
            {
                return;
            }
            float left = _nextMapDraw - Time.unscaledTime;
            if (left > 0f)
            {
                World.world._redraw_timer = left;
                return;
            }
            _nextMapDraw = Time.unscaledTime + Mathf.Lerp(0f, 0.25f, World.world.tiles_list.Length / 409600f);
            _mapDrawFrame = Time.frameCount;
            World.world._redraw_timer = -1f;
        }

        /// <summary>
        /// Rain clouds live on when the sky changes, and their drops fill dry holes for good. They stop raining at
        /// once and fade away.
        /// </summary>
        private static void StopRain()
        {
            BaseEffectController sky = World.world.stack_effects.get("fx_cloud");
            if (sky == null)
            {
                return;
            }
            List<BaseEffect> clouds = sky.getList();
            for (int i = sky.getActiveIndex() - 1; i >= 0; i--)
            {
                Cloud cloud = clouds[i] as Cloud;
                if (cloud != null && cloud.asset != null && cloud.asset.drop_id == "rain")
                {
                    cloud._timer_action_1 = 1000f;
                    cloud.startToDie();
                }
            }
        }

        private static void StartReceding()
        {
            _target = Mathf.Max(0.05f, Water.Model.Level);
            Go(FloodPhase.Receding);
            SwitchAge(CalmAge);
            StopRain();
            Texts.News(Ark.Actor == null ? "great_flood_news_receding" : "great_flood_news_receding_ark", true, null);
        }

        private static void Finish()
        {
            SwitchAge(null);
            Ark.LetAllOut();
            Go(FloodPhase.None);
            Water = null;
            _landing = -1;
            _anchored = false;
            _shoreLeft = 0;
        }

        private static void Go(FloodPhase phase)
        {
            Phase = phase;
            _phaseTime = 0f;
        }

        private static void Rumble(float elapsed)
        {
            _soundTimer -= elapsed;
            if (_soundTimer <= 0f)
            {
                _soundTimer = Randy.randomFloat(9f, 16f);
                MusicBox.playSoundUI("event:/SFX/UNIQUE/SpawnCloud");
            }
        }

        // ---- Creatures ----

        /// <summary>Sends creatures away from the water, and lets the ones in the open sea lose strength.</summary>
        private static void WatchUnits(float elapsed)
        {
            _unitTimer -= elapsed;
            _mercilessTimer += elapsed;
            if (_unitTimer > 0f)
            {
                return;
            }
            _unitTimer = 0.25f;
            List<Actor> units = World.world.units.getSimpleList();
            bool rising = Phase == FloodPhase.Rising || (Phase == FloodPhase.Manual && _target > Water.Model.Level);
            if (rising && units.Count > 0)
            {
                float near = Water.Model.Level + 0.05f;
                int flee = 8;
                for (int i = Mathf.Min(units.Count, 500); i > 0 && flee > 0; i--)
                {
                    if (_unitAt >= units.Count)
                    {
                        _unitAt = 0;
                    }
                    Actor actor = units[_unitAt++];
                    if (!IsLandCreature(actor) || !actor.current_tile.Type.ground || actor.current_tile.region == null
                        || actor.isTask(Ark.TaskFlee) || Water.ElevationOf(actor.current_tile) > near)
                    {
                        continue;
                    }
                    flee--;
                    actor.cancelAllBeh();
                    actor.setTask(Ark.TaskFlee, true, false, false);
                }
            }
            if (_mercilessTimer < 1f)
            {
                return;
            }
            _mercilessTimer = 0f;
            if (!Settings.Merciless || Phase == FloodPhase.Renewal)
            {
                return;
            }
            for (int i = units.Count - 1; i >= 0; i--)
            {
                if (i >= units.Count)
                {
                    continue;
                }
                Actor actor = units[i];
                if (IsLandCreature(actor) && actor.current_tile.Type.ocean)
                {
                    float damage = Mathf.Max(1f, actor.getMaxHealth() * Randy.randomFloat(0.02f, 0.06f));
                    actor.getHit(damage, false, AttackType.Drowning, null, false, false, false);
                }
            }
        }

        private static bool IsLandCreature(Actor actor)
        {
            return actor != null && actor.isAlive() && actor.current_tile != null && !actor.asset.is_boat && !actor.asset.special
                && !actor.isWaterCreature() && !actor.asset.flying && !actor.isInAir() && !actor.isInsideSomething();
        }

        private static int CountLiving()
        {
            int living = 0;
            foreach (Actor actor in World.world.units.getSimpleList())
            {
                if (actor.isAlive() && !actor.asset.is_boat)
                {
                    living++;
                }
            }
            return living;
        }

        // ---- Where the Ark comes to rest ----

        /// <summary>The tile the Ark should steer for from here, or null while it may still drift.</summary>
        public static WorldTile LandingFor(WorldTile from)
        {
            WorldTile[] tiles = World.world.tiles_list;
            WorldTile landing = _landing >= 0 && _landing < tiles.Length ? tiles[_landing] : null;
            if (ArkAnchored)
            {
                return landing;
            }
            if (Phase == FloodPhase.Prevail)
            {
                // The landing place is high up and falls dry first, so the Ark has to be there before the water sinks.
                if (landing == null || !landing.main_type.ocean)
                {
                    return null;
                }
                float voyage = Toolbox.DistTile(from, landing) / Ark.SailSpeed * 1.5f + 10f;
                return Settings.AutoRecede && StillTime - _phaseTime > voyage ? null : landing;
            }
            if (Phase != FloodPhase.Receding)
            {
                return null;
            }
            if (landing == null || !landing.main_type.ocean)
            {
                _landing = ChooseNearLanding(from);
                landing = _landing >= 0 ? tiles[_landing] : null;
            }
            return landing;
        }

        /// <summary>When the first choice is out of reach: covered land that the Ark can still get to before it falls dry.</summary>
        private static int ChooseNearLanding(WorldTile from)
        {
            FloodModel model = Water.Model;
            float fall = Mathf.Max(RecedeSpeed, _drainSpeed);
            int best = -1;
            float bestScore = float.MinValue;
            for (int i = 0; i < 300; i++)
            {
                int range = 6 + i / 3;
                WorldTile tile = World.world.GetTile(from.x + Randy.randomInt(-range, range + 1), from.y + Randy.randomInt(-range, range + 1));
                if (tile == null || !tile.main_type.ocean || tile.region == null || from.region == null || !tile.isSameIsland(from))
                {
                    continue;
                }
                int index = tile.data.tile_id;
                int band = model.BandOf(index);
                if (band < Band.SoilLow || band > Band.Hills || Water.IsLavaBelow(index))
                {
                    continue;
                }
                float voyage = Toolbox.DistTile(from, tile) / Ark.SailSpeed;
                float left = (model.Level - model.Elevation[index]) / fall;
                if (left < voyage * 1.4f + 2f)
                {
                    continue;
                }
                float score = model.Elevation[index] * 0.5f + (band == Band.Hills ? 0f : 0.5f) - voyage * 0.004f;
                if (score > bestScore)
                {
                    score -= FloodModel.RoughPenalty(Water.RoughAround(index));
                }
                if (score > bestScore)
                {
                    bestScore = score;
                    best = index;
                }
            }
            return best;
        }

        /// <summary>Where the Ark shall land if the player does not move it, see FloodWater.ChooseLanding.</summary>
        private static int ChooseLanding(WorldTile ark)
        {
            return Water.ChooseLanding(ark.data.tile_id, _target,
                tile => tile.region == null || tile.region.island == null ? 0 : tile.region.island.getTileCount(),
                tile => ark.region != null && tile.isSameIsland(ark));
        }

        /// <summary>What lies below the water, in the player's words: the name of the biome, or the kind of ground.</summary>
        private static string NameOfLand(int index)
        {
            TopTileType top = Water.TopBefore(index);
            if (top != null && top.biome_asset != null && !string.IsNullOrEmpty(top.biome_asset.localized_key)
                && LocalizedTextManager.stringExists(top.biome_asset.getLocaleID()))
            {
                return Texts.Get(top.biome_asset.getLocaleID());
            }
            TileType ground = Water.GroundBefore(index);
            if (ground != null && ground.can_be_filled_with_ocean)
            {
                return Texts.Get("great_flood_land_hole");
            }
            int band = Water.Model.BandOf(index);
            return Texts.Get(band >= Band.Hills ? "great_flood_land_hills" : band == Band.Sand ? "great_flood_land_sand"
                : "great_flood_land_soil");
        }

        // ---- The sky ----

        private static void TakeAge(string id)
        {
            WorldAgeAsset now = World.world.era_manager.getCurrentAge();
            if (!_agesTaken)
            {
                _agesTaken = true;
                _ageBefore = now == null || IsOurs(now.id) ? "age_hope" : now.id;
                _ageProgress = Mathf.Min(World.world.map_stats.current_age_progress, 0.99f);
            }
            SetAge(id);
        }

        /// <summary>
        /// The flood's sky lasts as long as the flood. Holding the clock of the ages does that without touching the
        /// player's own pause switch, so a save opened without the mod simply goes on.
        /// </summary>
        private static void HoldAge()
        {
            if (!_agesTaken)
            {
                return;
            }
            WorldAgeAsset now = World.world.era_manager.getCurrentAge();
            if (now != null && IsOurs(now.id))
            {
                World.world.map_stats.current_age_progress = _ageProgress;
            }
        }

        /// <summary>Changes the flood's sky, or with null gives the old age back. An age the player picked meanwhile stays.</summary>
        private static void SwitchAge(string id)
        {
            if (!_agesTaken)
            {
                return;
            }
            WorldAgeAsset now = World.world.era_manager.getCurrentAge();
            bool ours = now != null && IsOurs(now.id);
            if (id != null)
            {
                if (ours && now.id != id)
                {
                    SetAge(id);
                }
                return;
            }
            _agesTaken = false;
            if (ours)
            {
                SetAge(_ageBefore);
            }
        }

        private static void SetAge(string id)
        {
            WorldAgeAsset age = AssetManager.era_library.get(id) ?? AssetManager.era_library.get("age_hope");
            if (age != null)
            {
                World.world.era_manager.setCurrentAge(age, false);
            }
        }

        private static bool IsOurs(string id)
        {
            return id == StormAge || id == CalmAge;
        }

        // ---- Saving and loading ----

        /// <summary>The world is about to be thrown away: forget everything without touching it.</summary>
        public static void Forget()
        {
            Phase = FloodPhase.None;
            Water = null;
            _phaseTime = 0f;
            _landing = -1;
            _anchored = false;
            _agesTaken = false;
            _errors = 0;
            _unitAt = 0;
            _drainSpeed = 0f;
            _shoreLeft = 0;
            Ark.Reset();
            Tsunami.Forget();
            Rainbow.Hide();
        }

        /// <summary>Writes a running flood into the save file, next to the game's own data.</summary>
        public static void Save()
        {
            MapStats stats = World.world.map_stats;
            if (stats.custom_data == null)
            {
                stats.custom_data = new SaveCustomData();
            }
            if (!Active || Water == null)
            {
                stats.custom_data.removeString(StateKey);
                stats.custom_data.removeString(MapKey);
                return;
            }
            FloodModel model = Water.Model;
            string[] parts =
            {
                "1", ((int)Phase).ToString(), Text(_phaseTime), Text(_length), Text(_target), Text(_drainSpeed), Text(model.Level),
                model.P1.ToString(), model.P2.ToString(), model.P3.ToString(), Ark.Id.ToString(), _landing.ToString(),
                _livingBefore.ToString(), _agesTaken ? "1" : "0", _ageBefore ?? string.Empty, Ark.InvitedText(),
                _anchored ? "1" : "0"
            };
            stats.custom_data.set(StateKey, string.Join("|", parts));
            stats.custom_data.set(MapKey, Water.Encode());
        }

        /// <summary>Picks up a flood that was running when this world was saved.</summary>
        public static void WorldLoaded()
        {
            Forget();
            try
            {
                MapStats stats = World.world.map_stats;
                string state = null;
                string map = null;
                if (stats != null && stats.custom_data != null)
                {
                    stats.custom_data.get(StateKey, out state);
                    stats.custom_data.get(MapKey, out map);
                }
                Ark.Find(-1L);
                if (string.IsNullOrEmpty(state) || string.IsNullOrEmpty(map))
                {
                    GiveBackLostAge();
                    return;
                }
                Resume(state.Split('|'), map);
                stats.custom_data.removeString(StateKey);
                stats.custom_data.removeString(MapKey);
            }
            catch (Exception e)
            {
                GreatFloodMod.LogError("The saved flood could not be read: " + e);
                Forget();
                GiveBackLostAge();
            }
        }

        private static void Resume(string[] parts, string map)
        {
            if (parts.Length < 16 || parts[0] != "1")
            {
                GiveBackLostAge();
                return;
            }
            FloodWater water = FloodWater.Load(map, Number(parts[6]), int.Parse(parts[7]), int.Parse(parts[8]), int.Parse(parts[9]));
            if (water == null)
            {
                GreatFloodMod.LogWarning("The saved flood does not fit this map, so it ends here.");
                GiveBackLostAge();
                return;
            }
            Water = water;
            Phase = (FloodPhase)Mathf.Clamp(int.Parse(parts[1]), 1, 6);
            _phaseTime = Number(parts[2]);
            _length = Mathf.Clamp(Number(parts[3]), 0.1f, 10f);
            _target = Mathf.Clamp(Number(parts[4]), 0f, FloodModel.FullLevel);
            _drainSpeed = Mathf.Max(0f, Number(parts[5]));
            Ark.Find(long.Parse(parts[10]));
            _landing = int.Parse(parts[11]);
            _livingBefore = int.Parse(parts[12]);
            _agesTaken = parts[13] == "1";
            _ageBefore = parts[14];
            _ageProgress = Mathf.Min(World.world.map_stats.current_age_progress, 0.99f);
            Ark.SetInvited(parts[15]);
            // Floods saved by version 1.0 do not have this part.
            _anchored = parts.Length > 16 && parts[16] == "1" && _landing >= 0;
            GreatFloodMod.LogInfo("A running flood was loaded, phase " + Phase + ".");
        }

        /// <summary>A world that still has the flood's sky without a flood gets normal weather again.</summary>
        private static void GiveBackLostAge()
        {
            WorldAgeAsset now = World.world.era_manager.getCurrentAge();
            if (now != null && IsOurs(now.id))
            {
                SetAge("age_hope");
            }
        }

        private static string Text(float value)
        {
            return value.ToString("R", CultureInfo.InvariantCulture);
        }

        private static float Number(string text)
        {
            return float.Parse(text, CultureInfo.InvariantCulture);
        }
    }
}
