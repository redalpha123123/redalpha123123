using System;
using System.Collections.Generic;
using UnityEngine;

namespace HellBelow
{
    /// <summary>Judgement Day: everybody alive is weighed, a few at a time, and the guilty go down on the spot. Children and the chosen have nothing to fear.</summary>
    internal static class Judgement
    {
        private const float ConfirmSeconds = 5f;

        private static readonly List<long> Waiting = new List<long>();
        private static float _armedUntil;
        private static int _next;
        private static int _damned;
        private static int _spared;
        private static int _perTick;

        public static bool Running => Waiting.Count > 0;

        public static void Forget()
        {
            Waiting.Clear();
            _armedUntil = 0f;
        }

        /// <summary>The first press only asks. The second one within a few seconds begins.</summary>
        public static void Pressed()
        {
            Underworld.Ensure();
            if (!Underworld.WorldReady)
            {
                return;
            }
            if (Running)
            {
                Texts.Tip("hell_tip_judgement_running");
                return;
            }
            if (Time.unscaledTime > _armedUntil)
            {
                _armedUntil = Time.unscaledTime + ConfirmSeconds;
                MusicBox.playSoundUI("event:/SFX/UI/NoPoint");
                Texts.Tip("hell_tip_judgement_confirm");
                return;
            }
            _armedUntil = 0f;
            Begin();
        }

        private static void Begin()
        {
            foreach (Actor actor in World.world.units.getSimpleList())
            {
                if (!actor.isRekt() && Crimes.IsJudged(actor) && !actor.isBaby())
                {
                    Waiting.Add(actor.getID());
                }
            }
            if (Waiting.Count == 0)
            {
                Texts.Tip("hell_tip_judgement_nobody");
                return;
            }
            _next = 0;
            _damned = 0;
            _spared = 0;
            // About ten seconds at normal speed, whether it is a village or an empire.
            _perTick = Math.Max(1, Waiting.Count / 500);
            EffectsLibrary.spawn("fx_thunder_flash");
            World.world.startShake(0.5f, 0.02f, 0.5f, true);
            Texts.BigNews("hell_news_judgement", false, null);
        }

        public static void Tick()
        {
            if (!Running)
            {
                return;
            }
            // One soul every other tick in small worlds, so that it can be watched.
            if (Waiting.Count < 250 && Time.frameCount % Math.Max(1, 500 / Math.Max(1, Waiting.Count)) != 0)
            {
                return;
            }
            for (int i = 0; i < _perTick && _next < Waiting.Count; i++)
            {
                Actor actor = World.world.units.get(Waiting[_next++]);
                if (actor.isRekt() || !Crimes.IsJudged(actor))
                {
                    continue;
                }
                if (Crimes.Weigh(actor).Damned && Reaper.Take(actor, Reaper.Judged))
                {
                    _damned++;
                }
                else
                {
                    _spared++;
                }
            }
            if (_next >= Waiting.Count)
            {
                Waiting.Clear();
                Texts.BigNews("hell_news_judgement_end", false, null, _damned, _spared);
            }
        }
    }
}
