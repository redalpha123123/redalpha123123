using System;
using System.Reflection;
using HarmonyLib;

namespace GreatFlood
{
    /// <summary>The few places where the mod hooks into the game itself.</summary>
    internal static class Patches
    {
        public static void Apply(Harmony harmony)
        {
            Hook(harmony, AccessTools.Method(typeof(MapBox), "updateSimulation"), null, nameof(AfterSimulation));
            Hook(harmony, AccessTools.Method(typeof(MapBox), "clearWorld"), nameof(BeforeClearWorld), null);
            Hook(harmony, AccessTools.Method(typeof(SavedMap), "create"), nameof(BeforeSave), null);
            Hook(harmony, AccessTools.Method(typeof(Actor), "checkDieOnGroundBoat"), nameof(BeforeBoatOnGround), null);
            Hook(harmony, AccessTools.Method(typeof(Actor), "getHit"), nameof(BeforeHit), null);
            Hook(harmony, AccessTools.Method(typeof(WorldBehaviourActionErosion), "updateErosion"), nameof(BeforeErosion), null);
        }

        private static void Hook(Harmony harmony, MethodInfo target, string before, string after)
        {
            string name = target == null ? before ?? after : target.DeclaringType.Name + "." + target.Name;
            try
            {
                if (target == null)
                {
                    throw new MissingMethodException(name);
                }
                harmony.Patch(target,
                    before == null ? null : new HarmonyMethod(typeof(Patches), before),
                    after == null ? null : new HarmonyMethod(typeof(Patches), after));
            }
            catch (Exception e)
            {
                GreatFloodMod.LogError("Could not hook into " + name + ". A game update may have changed it. " + e.Message);
            }
        }

        private static void AfterSimulation(float pElapsed)
        {
            FloodDirector.Tick(pElapsed);
        }

        private static void BeforeClearWorld()
        {
            FloodDirector.Forget();
        }

        private static void BeforeSave()
        {
            try
            {
                FloodDirector.Save();
            }
            catch (Exception e)
            {
                // A flood that cannot be stored must never stop the player from saving the world.
                GreatFloodMod.LogError("The flood could not be saved with the world: " + e);
            }
        }

        /// <summary>Ordinary boats break on land. The Ark is built there.</summary>
        private static bool BeforeBoatOnGround(Actor __instance)
        {
            return __instance.asset.id != Ark.AssetId;
        }

        private static bool BeforeHit(Actor __instance, AttackType pAttackType, BaseSimObject pAttacker)
        {
            if (__instance.asset.id != Ark.AssetId)
            {
                return true;
            }
            if (FloodDirector.ArkIsSafe)
            {
                return false;
            }
            return pAttacker != null || (pAttackType != AttackType.Other && pAttackType != AttackType.Gravity);
        }

        /// <summary>The coast must not crumble while the flood keeps moving it.</summary>
        private static bool BeforeErosion()
        {
            return !FloodDirector.Active;
        }
    }
}
