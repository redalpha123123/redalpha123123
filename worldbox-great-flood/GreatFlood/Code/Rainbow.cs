using UnityEngine;

namespace GreatFlood
{
    /// <summary>The rainbow that stands over the Ark when the waters are gone.</summary>
    internal static class Rainbow
    {
        private const float Fade = 4f;
        private const float Widest = 110f;

        private static SpriteRenderer _renderer;
        private static float _left;
        private static float _total;

        public static void Show(Vector3 place, float seconds)
        {
            Sprite sprite = SpriteTextureLoader.getSprite("effects/great_flood_rainbow");
            if (sprite == null)
            {
                return;
            }
            if (_renderer == null)
            {
                var holder = new GameObject("GreatFloodRainbow");
                holder.transform.SetParent(World.world.transform);
                _renderer = holder.AddComponent<SpriteRenderer>();
                _renderer.sortingLayerName = "EffectsTop";
            }
            _renderer.sprite = sprite;
            float width = Mathf.Clamp(Mathf.Min(MapBox.width, MapBox.height) * 0.45f, 30f, Widest);
            float scale = width / sprite.bounds.size.x;
            _renderer.transform.position = new Vector3(place.x, place.y - 2f, 0f);
            _renderer.transform.localScale = new Vector3(scale, scale, 1f);
            _renderer.gameObject.SetActive(true);
            _total = seconds;
            _left = seconds;
            Paint();
        }

        public static void Update(float elapsed)
        {
            if (_left <= 0f)
            {
                return;
            }
            _left -= elapsed;
            if (_left <= 0f)
            {
                Hide();
                return;
            }
            Paint();
        }

        public static void Hide()
        {
            _left = 0f;
            if (_renderer != null)
            {
                _renderer.gameObject.SetActive(false);
            }
        }

        private static void Paint()
        {
            float alpha = Mathf.Min(1f, Mathf.Min(_total - _left, _left) / Fade);
            _renderer.color = new Color(1f, 1f, 1f, Mathf.Clamp01(alpha) * 0.75f);
        }
    }
}
