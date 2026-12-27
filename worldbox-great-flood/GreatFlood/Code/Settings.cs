using NeoModLoader.api;

namespace GreatFlood
{
    /// <summary>The player's choices from the mod's settings window, with safe values when one is missing.</summary>
    internal static class Settings
    {
        private const string Group = "great_flood_settings";

        public static int Height => Number("great_flood_height", FloodHeight.Peaks, 0, 3);
        public static bool UseArk => Switch("great_flood_use_ark", true);
        public static int Pairs => Number("great_flood_pairs", 1, 1, 5);
        public static bool AutoRecede => Switch("great_flood_auto_recede", true);
        public static bool Merciless => Switch("great_flood_merciless", true);
        public static bool Regrow => Switch("great_flood_regrow", true);

        /// <summary>Stretches or shortens every part of the flood.</summary>
        public static float LengthFactor
        {
            get
            {
                switch (Number("great_flood_length", 1, 0, 2))
                {
                    case 0: return 0.5f;
                    case 2: return 2f;
                    default: return 1f;
                }
            }
        }

        private static ModConfigItem Find(string id)
        {
            ModConfig config = GreatFloodMod.Instance == null ? null : GreatFloodMod.Instance.GetConfig();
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
                return item == null ? fallback : UnityEngine.Mathf.Clamp(item.IntVal, min, max);
            }
            catch (System.Exception)
            {
                return fallback;
            }
        }
    }
}
