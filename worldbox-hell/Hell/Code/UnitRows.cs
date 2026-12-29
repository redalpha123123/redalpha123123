using System;
using System.Collections.Generic;
using System.Globalization;

namespace HellBelow
{
    /// <summary>Two lines in the window of a person: how much they have sinned, and where they go after death.</summary>
    internal static class UnitRows
    {
        private const string TooltipId = "hell_sins";
        private const string Bad = "#FF8686";
        private const string Good = "#95DD5D";
        private const string Warn = "#F3961F";

        public static void AddAssets()
        {
            AssetManager.tooltips.add(new TooltipAsset { id = TooltipId, callback = ShowSins });
        }

        /// <summary>An error in here would leave the whole window empty, so nothing gets out.</summary>
        public static void Add(UnitWindow window)
        {
            try
            {
                Actor actor = window.actor;
                if (actor.isRekt())
                {
                    return;
                }
                if (Escaped(actor, window) || !Crimes.IsJudged(actor) && !Crimes.IsPicked(actor))
                {
                    return;
                }
                Verdict verdict = Crimes.Weigh(actor);
                float left = verdict.Deciding(Settings.Strictness);
                string sins = verdict.Bad <= 0f ? Texts.Get("hell_no_sins") : Points(left);
                window.showStatRow("hell_sin", sins, left < 1f ? Good : Bad, MetaType.None, -1L, false, "hell/sin", TooltipId,
                    () => new TooltipData { actor = actor });
                string fate = Fate(actor, verdict, out string color);
                window.showStatRow("hell_fate", fate, color, MetaType.None, -1L, false, "hell/fate");
            }
            catch (Exception e)
            {
                HellMod.Problem("The sins could not be shown in the window", e);
            }
        }

        private static bool Escaped(Actor actor, UnitWindow window)
        {
            actor.data.get(HellGate.SoulKey, out string inside);
            Soul soul = HellBook.Unpack(inside);
            if (soul == null)
            {
                return false;
            }
            window.showStatRow("hell_escaped_from", Texts.Circle(soul.Circle), Bad, MetaType.None, -1L, false, "hell/hell");
            return true;
        }

        private static string Fate(Actor actor, Verdict verdict, out string color)
        {
            if (Undying.Has(actor))
            {
                color = Good;
                return Texts.Get("hell_fate_undying");
            }
            if (verdict.Damned)
            {
                color = Bad;
                return Texts.Get("hell_fate_hell", Texts.Circle(CircleOf(verdict)));
            }
            color = Good;
            if (verdict.Safe)
            {
                return Texts.Get("hell_fate_chosen");
            }
            switch (verdict.Grace)
            {
                case Grace.Chosen: return Texts.Get("hell_fate_blessed");
                case Grace.Innocent: return Texts.Get("hell_fate_child");
                case Grace.Good: return Texts.Get("hell_fate_heaven");
            }
            color = Warn;
            bool near = verdict.Deciding(Settings.Strictness) >= SinBook.Limit(Settings.Strictness) * 0.6f;
            return Texts.Get(near ? "hell_fate_near" : "hell_fate_rest");
        }

        /// <summary>Where a damned person would land.</summary>
        public static int CircleOf(Verdict verdict)
        {
            return new Soul { Points = verdict.Deciding(Settings.Strictness), Worst = verdict.Worst }.Circle;
        }

        /// <summary>Always rounded down, so that nobody seems to have reached the limit who has not.</summary>
        public static string Points(float points)
        {
            return Math.Floor(points).ToString(CultureInfo.InvariantCulture);
        }

        private static void ShowSins(Tooltip tooltip, string type, TooltipData data)
        {
            if (data == null || data.actor.isRekt())
            {
                return;
            }
            tooltip.name.text = Texts.Get("hell_sin");
            Verdict verdict = Crimes.Weigh(data.actor);
            int lines = 0;
            var shown = new HashSet<string>();
            foreach (Charge charge in verdict.Charges)
            {
                string key = Key(charge);
                // One habit can feed more than one sin.
                if (!shown.Add(key))
                {
                    continue;
                }
                if (++lines > 10)
                {
                    break;
                }
                tooltip.addLineText(key, charge.Times > 1 ? "x" + charge.Times : Texts.Circle((int)charge.Sin + 1), Bad);
            }
            if (verdict.Good >= 1f)
            {
                tooltip.addLineText("hell_good_deeds", "-" + Points(verdict.Good), Good);
            }
        }

        private static string Key(Charge charge)
        {
            if (charge.Trait == null)
            {
                return "hell_deed_" + (int)charge.Deed;
            }
            return charge.Trait[0] == '@' ? "hell_way_" + charge.Trait.Substring(1) : "hell_trait_" + charge.Trait;
        }
    }
}
