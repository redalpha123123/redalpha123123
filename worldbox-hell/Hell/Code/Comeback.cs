using System;
using UnityEngine;

namespace HellBelow
{
    /// <summary>What the big buttons on a soul's card do.</summary>
    internal static class Comeback
    {
        /// <summary>Gives a soul from Hell its life back.</summary>
        public static void Pardon(Soul soul)
        {
            if (Return(Underworld.Book, soul, "hell_tip_pardoned", "hell_news_pardoned") != null)
            {
                Underworld.Book.Pardoned++;
            }
        }

        /// <summary>The same for a soul from Heaven. Whoever was picked for Heaven stays picked.</summary>
        public static void BringBack(Soul soul)
        {
            Actor actor = Return(Underworld.Heaven, soul, "heaven_tip_back", "heaven_news_back");
            if (actor != null && Array.IndexOf(soul.TraitList(), Soul.Picked) >= 0)
            {
                Crimes.Pick(actor, true);
            }
        }

        private static Actor Return(HellBook book, Soul soul, string tip, string news)
        {
            if (!book.Souls.Contains(soul))
            {
                return null;
            }
            Actor actor = Reaper.Revive(soul);
            HellView.Close();
            if (actor == null)
            {
                Texts.Tip("hell_tip_no_place", soul.Name);
                return null;
            }
            book.Remove(soul);
            Vector2 place = actor.current_position;
            MusicBox.playSound("event:/SFX/DROPS/DropBlessing", place.x, place.y);
            Texts.Tip(tip, soul.Name);
            Texts.News(news, true, place, soul.Name);
            World.world.locatePosition(new Vector3(place.x, place.y, 0f));
            return actor;
        }

        /// <summary>Sends the soul up as a demon with its old name. No gate pulls this one back.</summary>
        public static void SetLoose(Soul soul)
        {
            if (!Underworld.Book.Souls.Contains(soul))
            {
                return;
            }
            WorldTile tile = Reaper.FindGround(null, soul.X, soul.Y);
            Actor demon = tile == null ? null : HellGate.SpawnDemon(tile, soul);
            HellView.Close();
            if (demon == null)
            {
                Texts.Tip("hell_tip_no_place", soul.Name);
                return;
            }
            Vector2 place = demon.current_position;
            MusicBox.playSound("event:/SFX/EXPLOSIONS/ExplosionLightningStrike", place.x, place.y);
            Texts.Tip("hell_tip_freed", soul.Name);
            Texts.News("hell_news_escaped", false, place, soul.Name);
            World.world.locatePosition(new Vector3(place.x, place.y, 0f));
        }
    }
}
