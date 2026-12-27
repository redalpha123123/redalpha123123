using NeoModLoader.api;
using UnityEngine;

namespace HellBelow
{
    /// <summary>The player's choices from the mod's settings window, with safe values when one is missing.</summary>
    internal static class Settings
    {
        private const string Group = "hell_settings";

        public static bool AllPeoples => Number("hell_who", 0, 0, 1) == 1;
        public static Strictness Strictness => (Strictness)Number("hell_strict", 1, 0, 3);
        public static bool Effects => Switch("hell_effects", true);
        public static bool News => Switch("hell_news", true);
        public static bool PauseWhileWatching => Switch("hell_pause", false);
        public static bool Breakouts => Switch("hell_breakout", false);

        /// <summary>Stretches or shortens every sentence. Zero means that nobody ever gets out.</summary>
        public static float LengthFactor
        {
            get
            {
                switch (Number("hell_length", 1, 0, 3))
                {
                    case 0: return 0.3f;
                    case 2: return 3f;
                    case 3: return 0f;
                    default: return 1f;
                }
            }
        }

        private static ModConfigItem Find(string id)
        {
            ModConfig config = HellMod.Instance == null ? null : HellMod.Instance.GetConfig();
            if (config == null)
            {
                return null;
            }
            var group = config[Group];
            return group != null && group.TryGetValue(id, out ModConfigItem item) ? item : null;
        }

        private static bool Switch(string id, bool fallback)
        {
            try
            {
                ModConfigItem item = Find(id);
                return item == null ? fallback : item.BoolVal;
            }
            catch (System.Exception)
            {
                return fallback;
            }
        }

        private static int Number(string id, int fallback, int min, int max)
        {
            try
            {
                ModConfigItem item = Find(id);
                return item == null ? fallback : Mathf.Clamp(item.IntVal, min, max);
            }
            catch (System.Exception)
            {
                return fallback;
            }
        }
    }
}
