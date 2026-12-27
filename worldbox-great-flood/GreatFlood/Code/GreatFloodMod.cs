using System;
using HarmonyLib;
using NeoModLoader.api;

namespace GreatFlood
{
    /// <summary>Entry point. NeoModLoader builds this mod from source when the game starts.</summary>
    public class GreatFloodMod : BasicMod<GreatFloodMod>
    {
        private bool _ready;
        private bool _uiFailed;

        protected override void OnModLoad()
        {
            Texts.AddAssets();
            FloodWater.AddAssets();
            FloodDirector.AddAssets();
            Ark.AddAssets();
            FloodUi.AddPowers();
            Patches.Apply(new Harmony("redalpha.greatflood"));
            MapBox.on_world_loaded = (Action)Delegate.Combine(MapBox.on_world_loaded, new Action(FloodDirector.WorldLoaded));
            _ready = true;
            LogInfo("Great Flood is ready.");
        }

        private void Update()
        {
            if (!_ready || _uiFailed)
            {
                return;
            }
            try
            {
                FloodUi.TryBuild();
            }
            catch (Exception e)
            {
                _uiFailed = true;
                LogError("The Great Flood tab could not be built: " + e);
            }
        }
    }
}
