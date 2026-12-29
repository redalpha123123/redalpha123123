using System;
using NeoModLoader.General;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.UI;

namespace HellBelow
{
    /// <summary>
    /// Puts the picture of the Hell or the Heaven screen over the game and hands it the mouse. It is no window of the game,
    /// because the world would stop while one is open.
    /// </summary>
    internal static class HellView
    {
        private const float PictureHeight = 270f;
        private const float FrameSeconds = 1f / 30f;

        private static HellScene _hell;
        private static HeavenScene _heaven;
        /// <summary>The one of the two that is on the screen, or was last.</summary>
        private static SoulScene _scene;
        private static GameObject _root;
        private static Canvas _canvas;
        private static RawImage _image;
        private static Texture2D _texture;
        private static Color32[] _colors;
        private static int _shownW;
        private static int _shownH;
        private static float _time;
        private static float _wheel;
        private static bool _paused;
        private static bool _closeAsked;
        private static Action _after;

        /// <summary>While this is true the game's own keys and clicks are held back.</summary>
        public static bool IsOpen { get; private set; }

        private static bool CanOpen()
        {
            return Underworld.WorldReady && CanvasMain.instance != null && !SaveManager.isLoadingSaveAnimationActive()
                && !(World.world.transition_screen != null && World.world.transition_screen.modeIn)
                && !(World.world.tutorial != null && World.world.tutorial.isActive())
                && !ControllableUnit.isControllingUnit() && !World.world.stack_effects.isLocked()
                && !Config.lockGameControls && !Config.isDraggingItem();
        }

        private static bool MustClose()
        {
            MapBox world = World.world;
            return world == null || !Config.game_loaded || SmoothLoader.isLoading() || SaveManager.isLoadingSaveAnimationActive()
                || world.transition_screen != null && world.transition_screen.modeIn
                || world.tutorial != null && world.tutorial.isActive()
                || ScrollWindow.isWindowActive() || ControllableUnit.isControllingUnit();
        }

        public static void OpenHell()
        {
            Open(false);
        }

        public static void OpenHeaven()
        {
            Open(true);
        }

        private static void Open(bool heaven)
        {
            if (IsOpen)
            {
                return;
            }
            if (ScrollWindow.isAnimationActive())
            {
                ScrollWindow.finishAnimations();
            }
            if (ScrollWindow.isWindowActive())
            {
                ScrollWindow.hideAllEvent(false);
            }
            Underworld.Ensure();
            if (!CanOpen())
            {
                Texts.Tip("hell_tip_busy");
                return;
            }
            Build();
            LetGoOfTheMap();
            Enter(heaven);
            _after = null;
            _closeAsked = false;
            _time = FrameSeconds;
            _wheel = 0f;
            _root.SetActive(true);
            IsOpen = true;
            if (Settings.PauseWhileWatching && !Config.paused)
            {
                Config.paused = true;
                _paused = true;
            }
            MusicBox.playSoundUI("event:/SFX/UI/WindowWhoosh");
        }

        private static void Enter(bool heaven)
        {
            _scene = heaven ? (SoulScene)_heaven : _hell;
            Resize();
            _scene.Resize(_shownW, _shownH);
            _scene.Open(heaven ? Underworld.Heaven : Underworld.Book, Underworld.Now);
        }

        /// <summary>From one screen straight to the other.</summary>
        private static void Cross(bool heaven)
        {
            Enter(heaven);
            _wheel = 0f;
            MusicBox.playSoundUI("event:/SFX/UI/WindowWhoosh");
        }

        /// <summary>Ends everything the mouse was doing on the map, the way a window of the game does.</summary>
        private static void LetGoOfTheMap()
        {
            MapBox world = World.world;
            PowerButton button = world.selected_buttons.selectedButton;
            if (button != null && button.godPower != null && button.godPower.unselect_when_window)
            {
                world.selected_buttons.unselectAll();
            }
            world.player_control.square_selection_started = false;
            world.player_control.square_selection_position_current = new Vector2(-1f, -1f);
            world.magnet.dropPickedUnits();
            world.move_camera.clearTouches();
            world.move_camera._move_velocity = Vector2.zero;
            Tooltip.blockTooltips(0.1f);
            if (EventSystem.current != null)
            {
                EventSystem.current.SetSelectedGameObject(null);
            }
        }

        public static void Close()
        {
            if (!IsOpen)
            {
                return;
            }
            IsOpen = false;
            if (_root != null)
            {
                _root.SetActive(false);
            }
            if (_paused)
            {
                Config.paused = false;
                _paused = false;
            }
            Tooltip.hideTooltipNow();
            if (World.world != null && World.world.player_control != null)
            {
                // The click that closed the screen must not also hit the map.
                World.world.player_control.controls_lock_timer = 0.3f;
            }
        }

        /// <summary>The painted lands take a few megabytes. They are given back with the world.</summary>
        public static void Release()
        {
            _hell?.Drop();
            _heaven?.Drop();
            if (_texture != null)
            {
                UnityEngine.Object.Destroy(_texture);
                _texture = null;
                _colors = null;
                _shownW = _shownH = 0;
            }
        }

        // ---- building ----

        private static void Build()
        {
            if (_hell == null)
            {
                _hell = new HellScene
                {
                    Text = Texts.Get,
                    OnClose = () => _closeAsked = true,
                    OnClick = Click,
                    OnOther = () => _after = () => Cross(true),
                    OnPardon = soul => _after = () => Comeback.Pardon(soul),
                    OnFreeDemon = soul => _after = () => Comeback.SetLoose(soul)
                };
                _heaven = new HeavenScene
                {
                    Text = Texts.Get,
                    OnClose = () => _closeAsked = true,
                    OnClick = Click,
                    OnOther = () => _after = () => Cross(false),
                    OnPardon = soul => _after = () => Comeback.BringBack(soul)
                };
            }
            if (_root != null)
            {
                return;
            }
            _root = new GameObject("Hell View", typeof(Canvas), typeof(GraphicRaycaster));
            UnityEngine.Object.DontDestroyOnLoad(_root);
            _canvas = _root.GetComponent<Canvas>();
            _canvas.renderMode = RenderMode.ScreenSpaceOverlay;
            _canvas.sortingOrder = Order();
            var child = new GameObject("Picture", typeof(RectTransform), typeof(RawImage));
            child.transform.SetParent(_root.transform, false);
            var rect = child.GetComponent<RectTransform>();
            rect.anchorMin = Vector2.zero;
            rect.anchorMax = Vector2.one;
            rect.offsetMin = Vector2.zero;
            rect.offsetMax = Vector2.zero;
            _image = child.GetComponent<RawImage>();
            _image.raycastTarget = true;
            _image.color = Color.white;
            _root.SetActive(false);
        }

        private static void Click()
        {
            MusicBox.playSoundUI("event:/SFX/UI/YesPoint");
        }

        /// <summary>Above the buttons and windows of the game, below its tooltips if there is room.</summary>
        private static int Order()
        {
            CanvasMain main = CanvasMain.instance;
            int below = 24;
            if (main.canvas_ui != null)
            {
                below = Math.Max(below, main.canvas_ui.sortingOrder);
            }
            if (main.canvas_windows != null)
            {
                below = Math.Max(below, main.canvas_windows.sortingOrder);
            }
            int tips = main.canvas_tooltip == null ? below + 2 : main.canvas_tooltip.sortingOrder;
            return tips - 1 > below ? tips - 1 : below + 1;
        }

        private static void Resize()
        {
            int scale = Math.Max(1, (int)Math.Round(Screen.height / PictureHeight));
            int w = Mathf.Clamp((Screen.width + scale - 1) / scale, 320, 1100), h = Mathf.Clamp((Screen.height + scale - 1) / scale, 200, 540);
            if (_texture != null && w == _shownW && h == _shownH)
            {
                return;
            }
            _shownW = w;
            _shownH = h;
            _scene.Resize(w, h);
            if (_texture != null)
            {
                UnityEngine.Object.Destroy(_texture);
            }
            _texture = new Texture2D(w, h, TextureFormat.RGBA32, false)
            {
                filterMode = FilterMode.Point,
                wrapMode = TextureWrapMode.Clamp
            };
            _colors = new Color32[w * h];
            _image.texture = _texture;
        }

        // ---- every frame ----

        public static void Frame()
        {
            if (!IsOpen)
            {
                return;
            }
            if (MustClose())
            {
                Close();
                return;
            }
            if (Input.GetKeyDown(KeyCode.Escape) || Input.GetMouseButtonDown(3))
            {
                MusicBox.playSoundUI("event:/SFX/UI/WindowClose");
                if (!_scene.Back())
                {
                    Close();
                    return;
                }
            }
            Resize();
            _wheel += Input.mouseScrollDelta.y;
            _time += Time.unscaledDeltaTime;
            Pointer(out int x, out int y);
            bool held = Input.GetMouseButton(0);
            if (!_scene.Ready)
            {
                _scene.Prepare();
            }
            // Quick clicks may fall between two pictures, so the button is looked at in every frame.
            _scene.Mouse(x, y, held, 0f, Time.unscaledDeltaTime);
            if (_time >= FrameSeconds)
            {
                float step = Math.Min(0.1f, _time);
                _time = 0f;
                if (_wheel != 0f)
                {
                    _scene.Mouse(x, y, held, _wheel, step);
                    _wheel = 0f;
                }
                _scene.Update(step, Underworld.Now);
                _scene.Render();
                Show();
            }
            if (_closeAsked)
            {
                _closeAsked = false;
                MusicBox.playSoundUI("event:/SFX/UI/WindowClose");
                Close();
            }
            Action after = _after;
            _after = null;
            after?.Invoke();
        }

        private static void Pointer(out int x, out int y)
        {
            Vector3 mouse = Input.mousePosition;
            x = (int)(mouse.x * _shownW / Math.Max(1, Screen.width));
            y = _shownH - 1 - (int)(mouse.y * _shownH / Math.Max(1, Screen.height));
        }

        private static void Show()
        {
            uint[] from = _scene.Screen.P;
            int w = _shownW, h = _shownH;
            for (int y = 0; y < h; y++)
            {
                int source = (h - 1 - y) * w, target = y * w;
                for (int x = 0; x < w; x++)
                {
                    uint c = from[source + x];
                    _colors[target + x] = new Color32((byte)c, (byte)(c >> 8), (byte)(c >> 16), 255);
                }
            }
            _texture.SetPixels32(_colors);
            _texture.Apply(false, false);
        }
    }
}
