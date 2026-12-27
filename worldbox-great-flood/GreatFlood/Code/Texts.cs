using UnityEngine;

namespace GreatFlood
{
    /// <summary>Translated texts, short tips on the screen and lines in the game's event feed.</summary>
    internal static class Texts
    {
        private static WorldLogAsset _bad;
        private static WorldLogAsset _good;

        public static void AddAssets()
        {
            _bad = AssetManager.world_log_library.add(new WorldLogAsset
            {
                id = "great_flood_news_bad",
                group = "disasters",
                path_icon = "ui/Icons/great_flood/flood",
                color = Toolbox.color_log_warning,
                locale_id = "great_flood_news",
                text_replacer = Fill
            });
            _good = AssetManager.world_log_library.add(new WorldLogAsset
            {
                id = "great_flood_news_good",
                group = "disasters",
                path_icon = "ui/Icons/great_flood/rainbow",
                color = Toolbox.color_log_good,
                locale_id = "great_flood_news",
                text_replacer = Fill
            });
        }

        private static void Fill(WorldLogMessage pMessage, ref string pText)
        {
            pText = pMessage.special1;
        }

        public static string Get(string key)
        {
            return LocalizedTextManager.getText(key);
        }

        public static string Get(string key, params object[] values)
        {
            string text = Get(key);
            for (int i = 0; i < values.Length; i++)
            {
                text = text.Replace("{" + i + "}", values[i].ToString());
            }
            return text;
        }

        public static void Tip(string key, params object[] values)
        {
            WorldTip.showNow(Get(key, values), false, "top", 3.5f);
        }

        /// <summary>
        /// A line in the event feed on the right of the screen, and a tip. It is only shown, not written into the
        /// world's history, because saved lines of a mod break the history window once the mod is gone.
        /// </summary>
        public static void News(string key, bool good, Vector3? place, params object[] values)
        {
            string text = Get(key, values);
            WorldTip.showNow(text, false, "top", 4.5f);
            if (HistoryHud.instance == null)
            {
                return;
            }
            var message = new WorldLogMessage(good ? _good : _bad, text);
            if (place.HasValue)
            {
                message.x = (int)place.Value.x;
                message.y = (int)place.Value.y;
            }
            HistoryHud.instance.newHistory(message);
        }
    }
}
