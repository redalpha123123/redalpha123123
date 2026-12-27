using System;
using NeoModLoader.General;
using NeoModLoader.General.UI.Tab;
using NeoModLoader.ui;
using UnityEngine;
using UnityEngine.UI;

namespace GreatFlood
{
    /// <summary>The Great Flood tab with its buttons.</summary>
    internal static class FloodUi
    {
        public const string ArkPowerId = "great_flood_place_ark";
        private const string TabId = "great_flood_tab";
        private const string Icons = "ui/Icons/great_flood/";

        private static bool _built;
        private static PowersTab _tab;

        public static void AddPowers()
        {
            AssetManager.powers.add(new GodPower
            {
                id = Tsunami.PowerId,
                name = Tsunami.PowerId,
                path_icon = "great_flood/tsunami",
                unselect_when_window = true,
                set_used_camera_drag_on_long_move = true,
                tester_enabled = false,
                click_action = (pTile, pPower) => Tsunami.Start(pTile)
            });
            AssetManager.powers.add(new GodPower
            {
                id = ArkPowerId,
                name = ArkPowerId,
                path_icon = "great_flood/ark",
                unselect_when_window = true,
                set_used_camera_drag_on_long_move = true,
                tester_enabled = false,
                click_action = (pTile, pPower) => PlaceArk(pTile)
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
            _tab = TabManager.CreateTab(TabId, "great_flood_tab", "great_flood_tab_description", Icon("flood"));
            if (_tab.parentObj == null)
            {
                _tab.parentObj = _tab.transform.parent.parent.gameObject;
            }
            Simple("great_flood_start", "flood", () => FloodDirector.Begin());
            Simple("great_flood_recede", "recede", () => FloodDirector.Recede(false));
            Power(ArkPowerId, "ark");
            Simple("great_flood_find_ark", "find_ark", FloodDirector.FindArk);
            Line(1);
            Simple("great_flood_raise", "raise", () => FloodDirector.ChangeLevel(1));
            Simple("great_flood_lower", "lower", () => FloodDirector.ChangeLevel(-1));
            Simple("great_flood_drain", "drain", () => FloodDirector.Recede(true));
            Power(Tsunami.PowerId, "tsunami");
            Line(2);
            Simple("great_flood_options", "options", () => ModConfigureWindow.ShowWindow(GreatFloodMod.Instance.GetConfig()));
            _tab._children = -1;
        }

        private static bool PlaceArk(WorldTile tile)
        {
            if (!FloodDirector.WorldReady || tile == null)
            {
                return false;
            }
            if (FloodDirector.Active && FloodDirector.Phase != FloodPhase.Omen && FloodDirector.Phase != FloodPhase.Manual)
            {
                Texts.Tip("great_flood_tip_ark_at_sea");
                return false;
            }
            if ((!tile.Type.ground && !tile.Type.ocean) || tile.Type.lava)
            {
                Texts.Tip("great_flood_tip_ark_place");
                return false;
            }
            return Ark.PlaceAt(tile, true) != null;
        }

        private static Sprite Icon(string name)
        {
            Sprite sprite = SpriteTextureLoader.getSprite(Icons + name);
            return sprite != null ? sprite : SpriteTextureLoader.getSprite("ui/Icons/iconRain");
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
            try
            {
                action();
            }
            catch (Exception e)
            {
                GreatFloodMod.LogError("Button " + id + " failed: " + e);
            }
        }
    }
}
