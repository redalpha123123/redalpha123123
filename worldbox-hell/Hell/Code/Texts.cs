using UnityEngine;

namespace HellBelow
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
                id = "hell_news_bad",
                group = "disasters",
                path_icon = "ui/Icons/hell/hell",
                color = Toolbox.color_log_warning,
                locale_id = "hell_news_title",
                text_replacer = Fill
            });
            _good = AssetManager.world_log_library.add(new WorldLogAsset
            {
                id = "hell_news_good",
                group = "disasters",
                path_icon = "ui/Icons/hell/heaven",
                color = Toolbox.color_log_good,
                locale_id = "hell_news_title",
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

        public static string Circle(int circle)
        {
            return Get("hell_circle_" + circle);
        }

        /// <summary>A part of Heaven, by the grace that leads there.</summary>
        public static string Part(int part)
        {
            return Get("heaven_part_" + part);
        }

        public static void Tip(string key, params object[] values)
        {
            WorldTip.showNow(Get(key, values), false, "top", 4f);
        }

        /// <summary>
        /// A line in the event feed on the right of the screen. It is only shown, not written into the world's
        /// history, because saved lines of a mod break the history window once the mod is gone.
        /// </summary>
        public static void News(string key, bool good, Vector2? place, params object[] values)
        {
            if (HistoryHud.instance == null)
            {
                return;
            }
            var message = new WorldLogMessage(good ? _good : _bad, Get(key, values));
            if (place.HasValue)
            {
                message.x = (int)place.Value.x;
                message.y = (int)place.Value.y;
            }
            HistoryHud.instance.newHistory(message);
        }

        /// <summary>The same line in the feed and as a tip in the middle of the screen, for the big moments.</summary>
        public static void BigNews(string key, bool good, Vector2? place, params object[] values)
        {
            Tip(key, values);
            News(key, good, place, values);
        }
    }
}
