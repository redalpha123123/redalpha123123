using System;
using System.Collections.Generic;
using UnityEngine;

namespace HellBelow
{
    /// <summary>Turns a dying person into a soul for one of the two books. Only copies: the game reuses its people after death.</summary>
    internal static class SoulMaker
    {
        private static readonly uint[] HairColors =
        {
            Pic.Rgb(44, 30, 24), Pic.Rgb(74, 46, 28), Pic.Rgb(118, 72, 36), Pic.Rgb(168, 112, 52), Pic.Rgb(214, 172, 92),
            Pic.Rgb(150, 62, 30), Pic.Rgb(30, 28, 34), Pic.Rgb(96, 58, 40)
        };

        public static Soul From(Actor actor, Life life, Verdict verdict, Grace grace, float points, int cause, double now)
        {
            ActorData data = actor.data;
            var soul = new Soul
            {
                Id = data.id,
                Name = NameOf(actor),
                AssetId = actor.asset.id,
                Female = actor.isSexFemale(),
                Rank = actor.isKing() ? Rank.King : actor.isCityLeader() ? Rank.Leader : actor.isWarrior() ? Rank.Warrior : Rank.Commoner,
                Favorite = actor.isFavorite(),
                Age = life.Age,
                Kills = data.kills,
                Level = data.level,
                Cause = cause,
                DiedAt = now,
                Points = points,
                Worst = verdict.Worst,
                Grace = grace,
                Skin = Skin(actor),
                Hair = Hair(data.id, life.Age),
                Cloth = Pic.Rgb(138, 128, 118),
                X = actor.current_tile == null ? data.x : actor.current_tile.pos.x,
                Y = actor.current_tile == null ? data.y : actor.current_tile.pos.y,
                PhenotypeIndex = data.phenotype_index,
                PhenotypeShade = data.phenotype_shade,
                Head = data.head
            };
            Array.Copy(life.Deeds, soul.Deeds, life.Deeds.Length);
            Belonging(actor, soul);
            soul.Killer = Killer(actor, (AttackType)cause, cause);
            soul.Traits = TraitText(actor, life, verdict, grace);
            return soul;
        }

        private static string NameOf(Actor actor)
        {
            string name = actor.getName();
            return string.IsNullOrEmpty(name) ? string.Empty : name;
        }

        private static void Belonging(Actor actor, Soul soul)
        {
            if (actor.hasKingdom())
            {
                Kingdom kingdom = actor.kingdom;
                if (kingdom.isCiv())
                {
                    soul.Kingdom = kingdom.name ?? string.Empty;
                    soul.KingdomId = kingdom.getID();
                }
                ColorAsset color = kingdom.getColor();
                if (color != null)
                {
                    soul.Cloth = From32(color.getColorMain32());
                }
            }
            if (actor.hasCity())
            {
                soul.City = actor.city.name ?? string.Empty;
                soul.CityId = actor.city.getID();
            }
            soul.SubspeciesId = actor.hasSubspecies() ? actor.subspecies.getID() : -1L;
            soul.CultureId = actor.hasCulture() ? actor.culture.getID() : -1L;
            soul.LanguageId = actor.hasLanguage() ? actor.language.getID() : -1L;
            soul.ReligionId = actor.hasReligion() ? actor.religion.getID() : -1L;
            soul.ClanId = actor.hasClan() ? actor.clan.getID() : -1L;
        }

        /// <summary>Only for deaths where somebody else had a hand in it. Otherwise the game may still remember an old fight.</summary>
        private static string Killer(Actor actor, AttackType type, int cause)
        {
            if (cause > (int)AttackType.Smile || type != AttackType.Weapon && type != AttackType.Eaten && type != AttackType.Explosion
                && type != AttackType.Other && type != AttackType.Fire && type != AttackType.Acid)
            {
                return string.Empty;
            }
            BaseSimObject by = actor.attackedBy;
            if (by == null || by.isRekt() || !by.isActor() || by.a == null || by.a.data == null || by.a == actor)
            {
                return string.Empty;
            }
            if (IsNamed(by.a))
            {
                return NameOf(by.a);
            }
            return string.Empty;
        }

        private static bool IsNamed(Actor actor)
        {
            return Crimes.IsPerson(actor) || !string.IsNullOrEmpty(actor.data.name);
        }

        /// <summary>All traits of the person, and what no trait stands for, marked with @: the sins of a whole life, or its good sides.</summary>
        private static string TraitText(Actor actor, Life life, Verdict verdict, Grace grace)
        {
            var parts = new List<string>();
            foreach (ActorTrait trait in actor.getTraits())
            {
                parts.Add(trait.id);
            }
            foreach (Charge charge in grace == Grace.None ? verdict.Charges : verdict.Merits)
            {
                if (charge.Trait != null && charge.Trait[0] == '@')
                {
                    parts.Add(charge.Trait);
                }
            }
            if (grace != Grace.None)
            {
                if (life.Picked)
                {
                    parts.Add(Soul.Picked);
                }
            }
            else if (verdict.Bad <= 0f)
            {
                // The habits stay on the list for a pardon, but nobody was damned for them.
                parts.Add(Soul.Pure);
            }
            return string.Join(",", parts.ToArray());
        }

        private static uint From32(Color32 color)
        {
            return Pic.Rgb(color.r, color.g, color.b);
        }

        private static uint Skin(Actor actor)
        {
            try
            {
                PhenotypeAsset phenotype = AssetManager.phenotype_library.getAssetByPhenotypeIndex(actor.data.phenotype_index);
                if (phenotype != null && phenotype.colors != null && phenotype.colors.Length > 0)
                {
                    return From32(phenotype.colors[Mathf.Clamp(actor.data.phenotype_shade, 0, phenotype.colors.Length - 1)]);
                }
            }
            catch (Exception)
            {
                // Some kinds have no skin colours at all.
            }
            return Pic.Rgb(226, 178, 142);
        }

        private static uint Hair(long id, int age)
        {
            uint color = HairColors[(int)(Math.Abs(id * 7919L) % HairColors.Length)];
            return age >= 55 ? Pic.Mix(color, Pic.Rgb(214, 210, 204), Math.Min(230, 90 + (age - 55) * 8)) : color;
        }
    }
}
