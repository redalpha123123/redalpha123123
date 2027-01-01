using System;
using System.Reflection;
using ai;
using ai.behaviours;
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
            Hook(harmony, AccessTools.Method(typeof(Actor), "die"), nameof(BeforeDie), null, Priority.Last);
            // whoever cannot die
            Hook(harmony, AccessTools.Method(typeof(Actor), "getHit"), nameof(BeforeHit), nameof(AfterHit), Priority.Last);
            Hook(harmony, AccessTools.Method(typeof(Actor), "checkDeath"), nameof(BeforeCheckDeath), null, Priority.Last);
            Hook(harmony, AccessTools.Method(typeof(Actor), "checkNaturalDeath"), nameof(BeforeOldAge), null);
            Hook(harmony, AccessTools.Method(typeof(Actor), "updateNutritionDecay"), nameof(BeforeHunger), null);
            Hook(harmony, AccessTools.Method(typeof(Actor), "checkDeathOutsideMap"), nameof(BeforeEdge), null);
            Hook(harmony, AccessTools.Method(typeof(ActionLibrary), "turnIntoDemon"), nameof(BeforeTurning), null);
            Hook(harmony, AccessTools.Method(typeof(ActionLibrary), "turnIntoMetamorph"), nameof(BeforeTurning), null);
            Hook(harmony, AccessTools.Method(typeof(BaseSimObject), "canAttackTarget"), null, nameof(AfterCanAttack));
            Hook(harmony, AccessTools.Method(typeof(City), "updateConquest"), nameof(BeforeConquest), null);
            Hook(harmony, AccessTools.Method(typeof(City), "addCapturePoints", new[] { typeof(Kingdom), typeof(int) }), nameof(BeforeTowerHolds), null);
            Hook(harmony, AccessTools.Method(typeof(Actor), "addTrait", new[] { typeof(ActorTrait), typeof(bool) }), nameof(BeforeTrait), null);
            Hook(harmony, AccessTools.Method(typeof(BehConsumeActorTarget), "execute"), null, nameof(AfterBite));
            Hook(harmony, AccessTools.Method(typeof(BehConsumeActorsBloodTarget), "execute"), null, nameof(AfterBite));
            Hook(harmony, AccessTools.Method(typeof(BehAttackActorHuntingTarget), "execute"), null, nameof(AfterBite));
            Hook(harmony, AccessTools.Method(typeof(WorldBehaviourActions), "getRandomActorForReaper"), null, nameof(AfterReaperChoice));
            Hook(harmony, AccessTools.Method(typeof(BabyHelper), "isMetaLimitsReached"), null, nameof(AfterBirthLimit));
            Hook(harmony, AccessTools.Method(typeof(BabyHelper), "traitsInherit"), null, nameof(AfterInherit));
            Hook(harmony, AccessTools.Method(typeof(BabyHelper), "traitsClone"), null, nameof(AfterCopied));
            Hook(harmony, AccessTools.Method(typeof(Subspecies), "newSpecies"), null, nameof(AfterNewPeople));
            // good and bad deeds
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

        private static void Hook(Harmony harmony, MethodInfo target, string before, string after, int priority = Priority.Normal)
        {
            string name = target == null ? before ?? after : target.DeclaringType.Name + "." + target.Name;
            try
            {
                if (target == null)
                {
                    throw new MissingMethodException(name);
                }
                harmony.Patch(target,
                    before == null ? null : new HarmonyMethod(typeof(Patches), before) { priority = priority },
                    after == null ? null : new HarmonyMethod(typeof(Patches), after) { priority = priority });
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

        /// <summary>Runs after the same hook of other mods. When one of them saves somebody, nobody has died.</summary>
        private static bool BeforeDie(Actor __instance, AttackType pType, bool pCountDeath, bool __runOriginal)
        {
            if (!__runOriginal)
            {
                return false;
            }
            try
            {
                if (Undying.Refuses(__instance, pType))
                {
                    return false;
                }
                Reaper.Died(__instance, pType, pCountDeath);
            }
            catch (Exception e)
            {
                HellMod.Problem("A soul could not be judged", e);
            }
            return true;
        }

        // ---- whoever cannot die ----

        private static void BeforeHit(Actor __instance, ref float pDamage, bool pSkipIfShake)
        {
            if (Undying.Has(__instance))
            {
                Undying.Soften(__instance, ref pDamage, pSkipIfShake);
            }
        }

        private static void AfterHit(Actor __instance, BaseSimObject pAttacker)
        {
            if (pAttacker != null && Undying.Has(__instance))
            {
                try
                {
                    Undying.Hit(__instance, pAttacker);
                }
                catch (Exception e)
                {
                    HellMod.Problem("Somebody could not fall down", e);
                }
            }
        }

        private static void BeforeCheckDeath(Actor __instance)
        {
            if (!__instance.hasHealth() && Undying.Has(__instance))
            {
                Undying.Mend(__instance);
            }
        }

        private static bool BeforeOldAge(Actor __instance, ref bool __result)
        {
            if (!Undying.Has(__instance))
            {
                return true;
            }
            __result = false;
            return false;
        }

        private static void BeforeHunger(Actor __instance, ref bool pDoStarvationDamage)
        {
            if (pDoStarvationDamage && Undying.Has(__instance))
            {
                pDoStarvationDamage = false;
            }
        }

        private static bool BeforeEdge(Actor __instance)
        {
            return !Undying.BackFromTheEdge(__instance);
        }

        private static bool BeforeTurning(BaseSimObject pTarget)
        {
            return pTarget == null || !pTarget.isActor() || !Undying.Has(pTarget.a);
        }

        private static void AfterCanAttack(BaseSimObject __instance, BaseSimObject pTarget, ref bool __result)
        {
            if (__result && (Undying.IsDown(pTarget) || Undying.IsDown(__instance)))
            {
                __result = false;
            }
        }

        private static bool BeforeConquest(Actor pActor)
        {
            return !Undying.IsDown(pActor);
        }

        /// <summary>
        /// A watch tower holds its city as long as one warrior of the city is alive, and it gives ten points at once. It must not
        /// hold a city where every warrior lies on the ground.
        /// </summary>
        private static bool BeforeTowerHolds(City __instance, Kingdom pKingdom, int pValue)
        {
            return pValue < 10 || pKingdom != __instance.kingdom || !Undying.NobodyStands(__instance);
        }

        /// <summary>Only a rain of traits throws out what does not fit. All other illnesses are refused by the game itself.</summary>
        private static void BeforeTrait(Actor __instance, ActorTrait pTrait, ref bool pRemoveOpposites)
        {
            if (pRemoveOpposites && Undying.KeepsOut(__instance, pTrait))
            {
                pRemoveOpposites = false;
            }
        }

        private static void AfterBite(Actor pActor, ref BehResult __result)
        {
            Undying.Bitten(pActor, ref __result);
        }

        private static void AfterReaperChoice(ref Actor __result)
        {
            if (Undying.Has(__result))
            {
                __result = null;
            }
        }

        private static void AfterBirthLimit(Actor pActor, ref bool __result)
        {
            if (!__result && (Undying.TooMany(pActor) || HellGate.TooMany(pActor)))
            {
                __result = true;
            }
        }

        private static void AfterInherit(Actor pActorTarget, Actor pParent1, Actor pParent2)
        {
            Try("A child could not inherit", () => Undying.Born(pActorTarget, pParent1, pParent2));
        }

        private static void AfterCopied(Actor pActorTarget, Actor pParent1)
        {
            Try("A child could not inherit", () => Undying.Copied(pActorTarget, pParent1));
        }

        private static void AfterNewPeople(Subspecies __instance)
        {
            Try("A new people could not be checked", () => Undying.NewPeople(__instance));
        }

        // ---- good and bad deeds ----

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
