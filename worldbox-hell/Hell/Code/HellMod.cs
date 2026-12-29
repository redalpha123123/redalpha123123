using System;
using HarmonyLib;
using NeoModLoader.api;
using UnityEngine;

namespace HellBelow
{
    /// <summary>Entry point. NeoModLoader builds this mod from source when the game starts.</summary>
    public class HellMod : BasicMod<HellMod>
    {
        private const int MostErrors = 12;

        private static int _errors;
        private bool _ready;
        private bool _uiFailed;

        protected override void OnModLoad()
        {
            Texts.AddAssets();
            Undying.AddAssets();
            HellUi.AddPowers();
            UnitRows.AddAssets();
            Patches.Apply(new Harmony("redalpha.hell"));
            Crimes.WatchPlots();
            MapBox.on_world_loaded = (Action)Delegate.Combine(MapBox.on_world_loaded, new Action(Underworld.WorldLoaded));
            _ready = true;
            LogInfo("Hell is ready.");
        }

        private void Update()
        {
            if (!_ready)
            {
                return;
            }
            if (!_uiFailed)
            {
                try
                {
                    HellUi.TryBuild();
                }
                catch (Exception e)
                {
                    _uiFailed = true;
                    LogError("The Hell tab could not be built: " + e);
                }
            }
            try
            {
                MapArt.Frame(Time.deltaTime);
                HellUi.Frame();
            }
            catch (Exception e)
            {
                Problem("Drawing on the map failed", e);
                MapArt.Clear();
            }
        }

        private void LateUpdate()
        {
            if (!_ready)
            {
                return;
            }
            try
            {
                HellView.Frame();
            }
            catch (Exception e)
            {
                Problem("The view into Hell failed", e);
                HellView.Close();
            }
        }

        /// <summary>Writes an error to the log, but stops before the same trouble fills the whole file.</summary>
        internal static void Problem(string what, Exception e)
        {
            _errors++;
            if (_errors <= MostErrors)
            {
                LogError(what + ": " + e + (_errors == MostErrors ? "\nNo more errors are written until the next start." : string.Empty));
            }
        }
    }
}
