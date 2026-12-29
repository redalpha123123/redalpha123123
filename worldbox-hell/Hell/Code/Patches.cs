using System;
using System.Reflection;
using ai;
using HarmonyLib;
using UnityEngine;

namespace HellBelow
{
    /// <summary>The places where the mod listens to the game. None of them may ever let an error out into it.</summary>
    internal static class Patches
    {
        public static void Apply(Harmony harmony)
        {
            // the world
            Hook(harmony, AccessTools.Method(typeof(MapBox), "updateSimulation"), null, nameof(AfterSimulation));
            Hook(harmony, AccessTools.Method(typeof(MapBox), "clearWorld"), nameof(BeforeClearWorld), null);
            Hook(harmony, AccessTools.Method(typeof(SavedMap), "create"), nameof(BeforeSave), null);
            // life and death
            Hook(harmony, AccessTools.Method(typeof(Actor), "die"), nameof(BeforeDie), null);
            Hook(harmony, AccessTools.Method(typeof(Actor), "newKillAction"), nameof(BeforeKill), null);
            Hook(harmony, AccessTools.Method(typeof(Actor), "stealActionFrom"), nameof(BeforeSteal), null);
            Hook(harmony, AccessTools.Method(typeof(Actor), "tryToStealItems"), null, nameof(AfterStealItems));
            Hook(harmony, AccessTools.Method(typeof(Actor), "tryToAcceptGift"), null, nameof(AfterGiftTaken));
            Hook(harmony, AccessTools.Method(typeof(BehFinishTalk), "makeGift"), nameof(BeforeGift), nameof(AfterGift));
            Hook(harmony, AccessTools.Method(typeof(BabyMaker), "makeBaby"), null, nameof(AfterBaby));
            Hook(harmony, AccessTools.Method(typeof(Actor), "setBestFriend"), null, nameof(AfterFriend));
            Hook(harmony, AccessTools.Method(typeof(BookManager), "generateNewBook"), null, nameof(AfterBook));
            Hook(harmony, AccessTools.Method(typeof(ActionLibrary), "castCure"), null, nameof(AfterHeal));
            Hook(harmony, AccessTools.Method(typeof(ActionLibrary), "castBloodRain"), null, nameof(AfterHeal));
            Hook(harmony, AccessTools.Method(typeof(City), "joinAnotherKingdom"), nameof(BeforeCityTaken), null);
            Hook(harmony, AccessTools.Method(typeof(Kingdom), "increaseHappinessFromDestroyingCity"), null, nameof(AfterCityRazed));
            Hook(harmony, AccessTools.Method(typeof(Building), "getHit"), nameof(BeforeBuildingHit), nameof(AfterBuildingHit));
            Hook(harmony, AccessTools.Method(typeof(BaseSystemData), "cloneCustomDataFrom"), null, nameof(AfterClone));
            Hook(harmony, AccessTools.Method(typeof(ActorTool), "copyUnitToOtherUnit"), null, nameof(AfterNewBody));
            // windows and keys
            Hook(harmony, AccessTools.Method(typeof(UnitWindow), "showStatsRows"), null, nameof(AfterUnitRows));
            Hook(harmony, AccessTools.Method(typeof(HotkeyLibrary), "checkHotKeyActions"), nameof(BeforeHotkeys), null);
            Hook(harmony, AccessTools.Method(typeof(PlayerControl), "isPointerOverUIObject"), nameof(BeforePointer), null);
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
                HellMod.LogError("Could not hook into " + name + ". A game update may have changed it. " + e.Message);
            }
        }

        private static void Try(string what, Action action)
        {
            try
            {
                action();
            }
            catch (Exception e)
            {
                HellMod.Problem(what, e);
            }
        }

        // ---- the world ----

        private static void AfterSimulation(float pElapsed)
        {
            try
            {
                Underworld.Tick(pElapsed);
                HellGate.Shine();
            }
            catch (Exception e)
            {
                HellMod.Problem("A moment in Hell went wrong", e);
            }
        }

        private static void BeforeClearWorld()
        {
            Try("Hell could not be cleared", Underworld.Forget);
        }

        private static void BeforeSave()
        {
            // A Hell that cannot be stored must never stop the player from saving the world.
            Try("Hell could not be saved with the world", Underworld.Save);
        }

        // ---- life and death ----

        private static void BeforeDie(Actor __instance, AttackType pType, bool pCountDeath)
        {
            try
            {
                Reaper.Died(__instance, pType, pCountDeath);
            }
            catch (Exception e)
            {
                HellMod.Problem("A soul could not be judged", e);
            }
        }

        private static void BeforeKill(Actor __instance, Actor pDeadUnit, Kingdom pPrevKingdom, AttackType pAttackType)
        {
            try
            {
                Crimes.Killed(__instance, pDeadUnit, pPrevKingdom, pAttackType);
            }
            catch (Exception e)
            {
                HellMod.Problem("A kill could not be written down", e);
            }
        }

        private static void BeforeSteal(Actor __instance, Actor pTarget)
        {
            Try("A theft could not be written down", () => Crimes.Stole(__instance, pTarget));
        }

        private static void AfterStealItems(Actor __instance, bool __result)
        {
            if (__result)
            {
                Try("A theft could not be written down", () => Crimes.NoteTheft(__instance));
            }
        }

        // A gift is some money, a thing, or both at once. It counts once.
        private static bool _thingGiven;

        private static void AfterGiftTaken(bool __result)
        {
            _thingGiven |= __result;
        }

        private static void BeforeGift(Actor pTarget, out int __state)
        {
            _thingGiven = false;
            __state = pTarget == null || pTarget.data == null ? int.MaxValue : pTarget.data.money;
        }

        private static void AfterGift(Actor pActor, Actor pTarget, int __state)
        {
            if (_thingGiven || pTarget != null && pTarget.data != null && pTarget.data.money > __state)
            {
                Try("A gift could not be written down", () => Crimes.Note(pActor, Deed.Gift));
            }
            _thingGiven = false;
        }

        private static void AfterBaby(Actor pParent1, Actor __result)
        {
            if (pParent1 != null && __result != null)
            {
                Try("A young demon could not be marked", () => HellGate.Inherit(pParent1, __result));
            }
        }

        private static void AfterFriend(Actor __instance, bool pNew)
        {
            if (pNew)
            {
                Try("A friendship could not be written down", () => Crimes.Note(__instance, Deed.Friendship));
            }
        }

        private static void AfterBook(Actor pActor, Book __result)
        {
            if (__result != null)
            {
                Try("A book could not be written down", () => Crimes.Note(pActor, Deed.WroteBook));
            }
        }

        private static void AfterHeal(BaseSimObject pSelf, BaseSimObject pTarget, bool __result)
        {
            if (__result && pSelf != null && pSelf != pTarget && pSelf.isActor())
            {
                Try("A healing could not be written down", () => Crimes.Note(pSelf.a, Deed.Healed));
            }
        }

        private static void BeforeCityTaken(City __instance, Kingdom pNewSetKingdom, bool pCaptured)
        {
            if (pCaptured && pNewSetKingdom != null && pNewSetKingdom != __instance.kingdom)
            {
                Try("A conquest could not be written down", () =>
                {
                    if (pNewSetKingdom.hasKing())
                    {
                        Crimes.Note(pNewSetKingdom.king, Deed.TookCity);
                    }
                });
            }
        }

        private static void AfterCityRazed(Kingdom __instance)
        {
            Try("A razed city could not be written down", () =>
            {
                if (__instance.hasKing())
                {
                    Crimes.Note(__instance.king, Deed.RazedCity);
                }
            });
        }

        private static void BeforeBuildingHit(Building __instance, BaseSimObject pAttacker, out bool __state)
        {
            // Called very often, so it leaves as early as it can.
            __state = pAttacker != null && pAttacker.isActor() && __instance.hasHealth()
                && __instance.kingdom != null && __instance.kingdom.isCiv();
        }

        private static void AfterBuildingHit(Building __instance, BaseSimObject pAttacker, bool __state)
        {
            if (__state && !__instance.hasHealth())
            {
                Try("A broken house could not be written down", () => Crimes.Note(pAttacker.a, Deed.WreckedHouse));
            }
        }

        /// <summary>A copy of a person has not done what the original did.</summary>
        private static void AfterClone(BaseSystemData __instance)
        {
            Try("A copied person could not be cleaned", () => Crimes.Clean(__instance));
        }

        private static void AfterNewBody(Actor pParent, Actor pCloneTarget)
        {
            Try("A new body could not be marked", () => Crimes.NewBody(pParent, pCloneTarget));
        }

        // ---- windows and keys ----

        private static void AfterUnitRows(UnitWindow __instance)
        {
            UnitRows.Add(__instance);
        }

        private static bool BeforeHotkeys(HotkeyLibrary __instance)
        {
            if (!HellView.IsOpen)
            {
                return true;
            }
            __instance.runModKeyCheck = true;
            return false;
        }

        private static bool BeforePointer(ref bool __result)
        {
            if (!HellView.IsOpen)
            {
                return true;
            }
            __result = true;
            return false;
        }
    }
}
