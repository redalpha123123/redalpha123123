using System;
using NeoModLoader.General;
using NeoModLoader.General.UI.Tab;
using NeoModLoader.ui;
using UnityEngine;
using UnityEngine.UI;

namespace HellBelow
{
    /// <summary>The tab with its buttons, and the powers that need a click on the map.</summary>
    internal static class HellUi
    {
        private const string TabId = "hell_tab";
        private const string Icons = "ui/Icons/hell/";
        private const string WeighId = "hell_weigh";
        private const string ChooseId = "heaven_choose";
        private const string RaiseId = "heaven_raise";
        private const string DragId = "hell_drag";
        private const string ForgiveId = "hell_forgive";
        private const string UndyingId = "hell_undying";
        private const string UndyingPeopleId = "hell_undying_people";

        private static bool _built;
        private static PowersTab _tab;
        private static float _nextClick;
        private static WorldTile _light;
        private static float _lightUntil;

        public static void AddPowers()
        {
            Click(WeighId, "hell/weigh", true, Weigh);
            Click(ChooseId, "hell/choose", true, Choose);
            Click(RaiseId, "hell/raise", true, Raise);
            Click(DragId, "hell/drag", true, Drag);
            Click(HellGate.PowerId, "hell/gate", false, HellGate.Clicked);
            Click(UndyingId, "hell/undying", true, MakeUndying);
            Click(UndyingPeopleId, "hell/undying_people", true, MakePeopleUndying);
            AssetManager.powers.add(new GodPower
            {
                id = ForgiveId,
                name = ForgiveId,
                path_icon = "hell/forgive",
                show_tool_sizes = true,
                hold_action = true,
                unselect_when_window = true,
                tester_enabled = false,
                click_brush_action = (pTile, pPower) => Forgive(pTile, pPower)
            });
        }

        private static void Click(string id, string icon, bool showNearest, Func<WorldTile, bool> action)
        {
            AssetManager.powers.add(new GodPower
            {
                id = id,
                name = id,
                path_icon = icon,
                unselect_when_window = true,
                set_used_camera_drag_on_long_move = true,
                show_close_actor = showNearest,
                tester_enabled = false,
                click_action = (pTile, pPower) =>
                {
                    // With Shift held the game clicks in every frame.
                    if (Time.unscaledTime < _nextClick)
                    {
                        return false;
                    }
                    _nextClick = Time.unscaledTime + 0.25f;
                    try
                    {
                        return action(pTile);
                    }
                    catch (Exception e)
                    {
                        HellMod.Problem("Power " + id + " failed", e);
                        return false;
                    }
                }
            });
        }

        /// <summary>Builds the tab once the game's own buttons exist. Called every frame until it has worked.</summary>
        public static void TryBuild()
        {
            if (_built || CanvasMain.instance == null || PowerTabController.instance == null)
            {
                return;
            }
            _built = true;
            _tab = TabManager.CreateTab(TabId, "hell_tab", "hell_tab_description", Icon("hell"));
            if (_tab.parentObj == null)
            {
                _tab.parentObj = _tab.transform.parent.parent.gameObject;
            }
            // The game fills every column from top to bottom.
            Simple("hell_enter", "enter", HellView.OpenHell);
            Simple("heaven_enter", "heaven", HellView.OpenHeaven);
            Line(1);
            Power(WeighId, "weigh");
            Power(ForgiveId, "forgive");
            Power(ChooseId, "choose");
            Power(RaiseId, "raise");
            Line(2);
            Power(UndyingId, "undying");
            Power(UndyingPeopleId, "undying_people");
            if (Angels.Ready)
            {
                Power(Angels.Id, "angel");
            }
            Line(3);
            Power(DragId, "drag");
            Power(HellGate.PowerId, "gate");
            Simple("hell_judgement", "judgement", Judgement.Pressed);
            Simple("hell_options", "options", () => ModConfigureWindow.ShowWindow(HellMod.Instance.GetConfig()));
            _tab._children = -1;
        }

        /// <summary>The game's divine light goes out again unless it is asked for in every frame.</summary>
        public static void Frame()
        {
            if (_light == null)
            {
                return;
            }
            if (Time.unscaledTime > _lightUntil || !Underworld.WorldReady)
            {
                _light = null;
                return;
            }
            World.world.fx_divine_light.playOn(_light);
        }

        // ---- powers ----

        /// <summary>The person closest to the mouse. A cow next to them does not get in the way.</summary>
        private static Actor PersonAt()
        {
            Actor near = World.world.getActorNearCursor();
            if (!near.isRekt() && Crimes.IsPerson(near))
            {
                return near;
            }
            Vector2 mouse = World.world.getMousePos();
            float best = MapBox.isRenderMiniMap() ? 64f : 9f;
            Actor found = null;
            foreach (Actor actor in World.world.units.getSimpleList())
            {
                if (actor.isRekt() || !Crimes.IsPerson(actor) || actor.isInsideSomething())
                {
                    continue;
                }
                float distance = (actor.current_position - mouse).sqrMagnitude;
                if (distance < best)
                {
                    best = distance;
                    found = actor;
                }
            }
            return found;
        }

        private static bool Weigh(WorldTile tile)
        {
            Underworld.Ensure();
            Actor actor = PersonAt();
            if (actor == null)
            {
                Texts.Tip("hell_tip_no_person");
                return false;
            }
            if (!Crimes.IsJudged(actor) && !Crimes.IsPicked(actor))
            {
                Texts.Tip("hell_tip_not_judged");
                return false;
            }
            MusicBox.playSoundUI("event:/SFX/UI/Counter");
            Verdict verdict = Crimes.Weigh(actor);
            string name = actor.coloredName;
            if (Undying.Has(actor))
            {
                Texts.Tip("hell_tip_weigh_undying", name);
                return true;
            }
            string sins = UnitRows.Points(verdict.Deciding(Settings.Strictness));
            if (verdict.Damned)
            {
                Texts.Tip("hell_tip_weigh_damned", name, sins, Texts.Circle(UnitRows.CircleOf(verdict)));
                return true;
            }
            if (verdict.Safe)
            {
                Texts.Tip("heaven_tip_weigh_chosen", name);
                return true;
            }
            switch (verdict.Grace)
            {
                case Grace.Chosen:
                    Texts.Tip("heaven_tip_weigh_blessed", name);
                    break;
                case Grace.Innocent:
                    Texts.Tip("heaven_tip_weigh_child", name);
                    break;
                case Grace.Good:
                    Texts.Tip("heaven_tip_weigh_good", name);
                    break;
                default:
                    Texts.Tip("hell_tip_weigh_rest", name, sins);
                    break;
            }
            return true;
        }

        /// <summary>Picks a person for Heaven, whatever they do from now on. A second click takes it back.</summary>
        private static bool Choose(WorldTile tile)
        {
            Underworld.Ensure();
            Actor actor = PersonAt();
            if (actor == null)
            {
                Texts.Tip("hell_tip_no_person");
                return false;
            }
            bool pick = !Crimes.IsPicked(actor);
            if (!pick && HotkeyLibrary.many_mod.isHolding())
            {
                // With Shift held the game clicks again and again, and that must not undo what it has just done.
                return false;
            }
            Crimes.Pick(actor, pick);
            Texts.Tip(pick ? "heaven_tip_chosen" : Crimes.Weigh(actor).Safe ? "heaven_tip_still_chosen" : "heaven_tip_not_chosen", actor.coloredName);
            if (pick)
            {
                Bless(actor);
            }
            else
            {
                MusicBox.playSoundUI("event:/SFX/UI/NoPoint");
            }
            return true;
        }

        private static void Bless(Actor actor)
        {
            Vector2 place = actor.current_position;
            _light = actor.current_tile;
            _lightUntil = Time.unscaledTime + 0.8f;
            MusicBox.playSound("event:/SFX/DROPS/DropBlessing", place.x, place.y, true);
        }

        /// <summary>Gives one creature the trait Can't Die. A second click takes it back.</summary>
        private static bool MakeUndying(WorldTile tile)
        {
            Actor actor = World.world.getActorNearCursor();
            if (actor.isRekt())
            {
                Texts.Tip("hell_tip_no_creature");
                return false;
            }
            if (!Undying.CanHave(actor))
            {
                Texts.Tip("hell_tip_not_undying");
                return false;
            }
            bool give = !Undying.Has(actor);
            if (!give && HotkeyLibrary.many_mod.isHolding())
            {
                return false;
            }
            if (give)
            {
                Undying.Give(actor);
                Bless(actor);
            }
            else
            {
                Undying.Take(actor);
                MusicBox.playSoundUI("event:/SFX/UI/NoPoint");
            }
            actor.startColorEffect(ActorColorEffect.White);
            Texts.Tip(give ? "hell_tip_undying_on" : "hell_tip_undying_off", actor.coloredName);
            return true;
        }

        /// <summary>The same for every creature of a kind, and for all who are born later.</summary>
        private static bool MakePeopleUndying(WorldTile tile)
        {
            Actor actor = World.world.getActorNearCursor();
            if (actor.isRekt())
            {
                Texts.Tip("hell_tip_no_creature");
                return false;
            }
            if (!Undying.CanHave(actor) || !actor.hasSubspecies())
            {
                Texts.Tip("hell_tip_not_undying");
                return false;
            }
            bool give = !Undying.HasWholeKind(actor.asset);
            if (!give && HotkeyLibrary.many_mod.isHolding())
            {
                return false;
            }
            int count = Undying.SetWholeKind(actor.asset, give);
            if (give)
            {
                Bless(actor);
            }
            else
            {
                MusicBox.playSoundUI("event:/SFX/UI/NoPoint");
            }
            Texts.Tip(give ? "hell_tip_people_on" : "hell_tip_people_off", actor.asset.getTranslatedName(), count.ToString());
            return true;
        }

        private static bool Raise(WorldTile tile)
        {
            Underworld.Ensure();
            Actor actor = PersonAt();
            if (actor == null)
            {
                Texts.Tip("hell_tip_no_person");
                return false;
            }
            string name = actor.coloredName;
            if (!Reaper.Take(actor, Reaper.Raised))
            {
                Texts.Tip(Undying.Has(actor) ? "hell_tip_undying" : "heaven_tip_protected", name);
                return false;
            }
            Texts.Tip("heaven_tip_raised", name);
            return true;
        }

        private static bool Drag(WorldTile tile)
        {
            Underworld.Ensure();
            Actor actor = PersonAt();
            if (actor == null)
            {
                Texts.Tip("hell_tip_no_person");
                return false;
            }
            if (actor.isBaby())
            {
                Texts.Tip("hell_tip_child");
                return false;
            }
            string name = actor.coloredName;
            Vector2 place = actor.current_position;
            if (!Reaper.Take(actor, Reaper.Dragged))
            {
                Texts.Tip(Undying.Has(actor) ? "hell_tip_undying" : "hell_tip_protected", name);
                return false;
            }
            MusicBox.playSound("event:/SFX/OTHER/WilhelmScream", place.x, place.y, true);
            World.world.startShake(0.2f, 0.01f, 0.15f, true);
            return true;
        }

        private static bool Forgive(WorldTile tile, string power)
        {
            try
            {
                Underworld.Ensure();
                World.world.loopWithBrush(tile, Config.current_brush_data, new PowerActionWithID(ForgiveTile), power);
                World.world.fx_divine_light.playOn(tile);
            }
            catch (Exception e)
            {
                HellMod.Problem("Forgiving failed", e);
            }
            return true;
        }

        private static bool ForgiveTile(WorldTile tile, string power)
        {
            tile.doUnits(actor =>
            {
                if (Crimes.IsPerson(actor))
                {
                    Crimes.Forgive(actor);
                }
            });
            return true;
        }

        // ---- buttons ----

        private static Sprite Icon(string name)
        {
            Sprite sprite = SpriteTextureLoader.getSprite(Icons + name);
            return sprite != null ? sprite : SpriteTextureLoader.getSprite("ui/Icons/iconFire");
        }

        private static void Simple(string id, string icon, Action action)
        {
            Add(PowerButtonCreator.CreateSimpleButton(id, () => Run(id, action), Icon(icon)));
        }

        private static void Power(string id, string icon)
        {
            Add(PowerButtonCreator.CreateGodPowerButton(id, Icon(icon)));
        }

        private static void Add(PowerButton button)
        {
            if (button == null)
            {
                return;
            }
            PowerButtonCreator.AddButtonToTab(button, _tab);
            if (button.icon != null)
            {
                button.icon.preserveAspect = true;
            }
        }

        /// <summary>A thin gap between two groups of buttons, laid out by the game like its own.</summary>
        private static void Line(int number)
        {
            var gap = new GameObject("_space_half_" + number, typeof(RectTransform));
            gap.transform.SetParent(_tab.transform, false);
            gap.transform.localScale = Vector3.one;
        }

        private static void Run(string id, Action action)
        {
            // Dragging the bar sideways also ends in a click.
            if (ScrollRectExtended.isAnyDragged())
            {
                return;
            }
            try
            {
                action();
            }
            catch (Exception e)
            {
                HellMod.Problem("Button " + id + " failed", e);
            }
        }
    }
}
