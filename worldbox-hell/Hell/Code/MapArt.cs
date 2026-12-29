using System;
using System.Collections.Generic;
using UnityEngine;

namespace HellBelow
{
    /// <summary>Shows the mod's own small animations on the world map: souls dragged down or rising into the light, and the gate.</summary>
    internal static class MapArt
    {
        private sealed class Show
        {
            public GameObject Body;
            public SpriteRenderer Look;
            public Sprite[] Pictures;
            public float Seconds;
            public float Time;
        }

        private const int MostShows = 24;
        private const float DragSeconds = 1.9f;
        private const float RiseSeconds = 2.4f;
        private const float PersonScale = 0.1f;
        private const float GateScale = 0.11f;

        private static readonly List<Show> Live = new List<Show>();
        private static readonly Stack<Show> Spare = new Stack<Show>();
        private static Sprite[] _drag;
        private static Sprite[] _rise;
        private static Sprite[] _gate;
        private static Sprite[] _gateRising;
        private static GameObject _gateBody;
        private static SpriteRenderer _gateLook;
        private static float _gateTime;
        private static float _nextSound;

        /// <summary>The gate moves out of the ground from 0 to 1. Below 0 there is no gate.</summary>
        public static float GateRisen = -1f;

        /// <summary>Opens the ground under a sinner, or the sky above somebody good. Does nothing when nobody can see it.</summary>
        public static void Leave(Vector2 place, Soul soul)
        {
            if (Live.Count >= MostShows || !OnScreen(place))
            {
                return;
            }
            bool up = soul.Grace != Grace.None;
            Sprite[] pictures = up ? _rise ?? (_rise = MakeAll(MapPics.RiseFrames, MapPics.Rise, 4f)) : _drag ?? (_drag = MakeAll(MapPics.DragFrames, MapPics.Drag, 6.5f));
            Show show = Spare.Count > 0 ? Spare.Pop() : Create("Hell Soul");
            if (show.Body == null)
            {
                show = Create("Hell Soul");
            }
            float scale = PersonScale * (soul.Rank == Rank.King ? 1.5f : soul.Favorite || soul.Rank == Rank.Leader ? 1.25f
                : soul.Grace == Grace.Innocent ? 0.75f : 1f);
            show.Body.transform.position = new Vector3(place.x, place.y, 0f);
            show.Body.transform.localScale = new Vector3(scale, scale, 1f);
            show.Pictures = pictures;
            show.Seconds = up ? RiseSeconds : DragSeconds;
            show.Look.sprite = pictures[0];
            show.Look.enabled = true;
            show.Time = 0f;
            show.Body.SetActive(true);
            Live.Add(show);
            if (Time.unscaledTime >= _nextSound)
            {
                _nextSound = Time.unscaledTime + 1.5f;
                MusicBox.playSound(up ? "event:/SFX/DROPS/DropBlessing" : "event:/SFX/DROPS/DropCurse", place.x, place.y, true);
            }
        }

        private static Sprite[] MakeAll(int count, Func<int, Pic> paint, float foot)
        {
            var sprites = new Sprite[count];
            for (int i = 0; i < count; i++)
            {
                sprites[i] = Make(paint(i), foot);
            }
            return sprites;
        }

        public static void PlaceGate(Vector2 place)
        {
            if (_gate == null)
            {
                _gate = new Sprite[MapPics.GateFrames];
                for (int i = 0; i < _gate.Length; i++)
                {
                    _gate[i] = Make(MapPics.Gate(i, 1f), 8f);
                }
                _gateRising = new Sprite[MapPics.GateOpening];
                for (int i = 0; i < _gateRising.Length; i++)
                {
                    _gateRising[i] = Make(MapPics.Gate(i % MapPics.GateFrames, i / (float)MapPics.GateOpening), 8f);
                }
            }
            if (_gateBody == null)
            {
                Show show = Create("Hell Gate");
                _gateBody = show.Body;
                _gateLook = show.Look;
                _gateLook.sortingOrder = 4;
            }
            _gateBody.transform.position = new Vector3(place.x, place.y, 0f);
            _gateBody.transform.localScale = new Vector3(GateScale, GateScale, 1f);
            _gateTime = 0f;
        }

        /// <summary>Once per drawn picture, so everything looks the same at every game speed.</summary>
        public static void Frame(float dt)
        {
            if (Live.Count == 0 && GateRisen < 0f)
            {
                if (_gateBody != null && _gateBody.activeSelf)
                {
                    _gateBody.SetActive(false);
                }
                return;
            }
            if (World.world == null || !Config.game_loaded)
            {
                Clear();
                return;
            }
            bool far = MapBox.isRenderMiniMap();
            bool still = World.world.isPaused();
            for (int i = Live.Count - 1; i >= 0; i--)
            {
                Show show = Live[i];
                show.Look.enabled = !far;
                if (still)
                {
                    continue;
                }
                show.Time += dt;
                int frame = (int)(show.Time / show.Seconds * show.Pictures.Length);
                if (frame >= show.Pictures.Length)
                {
                    show.Body.SetActive(false);
                    Live.RemoveAt(i);
                    Spare.Push(show);
                }
                else
                {
                    show.Look.sprite = show.Pictures[frame];
                }
            }
            if (_gateBody == null)
            {
                return;
            }
            _gateBody.SetActive(GateRisen >= 0f && !far);
            if (GateRisen < 0f)
            {
                return;
            }
            if (!still)
            {
                _gateTime += dt;
            }
            _gateLook.sprite = GateRisen < 1f
                ? _gateRising[Mathf.Clamp((int)(GateRisen * _gateRising.Length), 0, _gateRising.Length - 1)]
                : _gate[(int)(_gateTime * 7f) % _gate.Length];
        }

        /// <summary>Takes everything off the map, for a new world.</summary>
        public static void Clear()
        {
            foreach (Show show in Live)
            {
                if (show.Body != null)
                {
                    show.Body.SetActive(false);
                    Spare.Push(show);
                }
            }
            Live.Clear();
            GateRisen = -1f;
            if (_gateBody != null)
            {
                _gateBody.SetActive(false);
            }
        }

        public static bool OnScreen(Vector2 place)
        {
            return World.world != null && !MapBox.isRenderMiniMap() && World.world.move_camera.isWithinCameraView(place);
        }

        private static Show Create(string name)
        {
            var show = new Show { Body = new GameObject(name) };
            show.Body.transform.SetParent(World.world.transform, false);
            show.Look = show.Body.AddComponent<SpriteRenderer>();
            show.Look.sortingLayerName = "EffectsTop";
            show.Look.sortingOrder = 5;
            return show;
        }

        /// <summary>Turns a painted picture into a sprite. The foot is where the thing stands, in pixels from the bottom.</summary>
        internal static Sprite Make(Pic pic, float foot)
        {
            var texture = new Texture2D(pic.W, pic.H, TextureFormat.RGBA32, false)
            {
                filterMode = FilterMode.Point,
                wrapMode = TextureWrapMode.Clamp
            };
            var colors = new Color32[pic.W * pic.H];
            for (int y = 0; y < pic.H; y++)
            {
                for (int x = 0; x < pic.W; x++)
                {
                    uint c = pic.P[(pic.H - 1 - y) * pic.W + x];
                    colors[y * pic.W + x] = new Color32((byte)c, (byte)(c >> 8), (byte)(c >> 16), (byte)(c >> 24));
                }
            }
            texture.SetPixels32(colors);
            texture.Apply(false, true);
            return Sprite.Create(texture, new Rect(0f, 0f, pic.W, pic.H), new Vector2(0.5f, foot / pic.H), 1f);
        }
    }
}
