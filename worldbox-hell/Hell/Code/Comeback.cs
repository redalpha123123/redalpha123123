using UnityEngine;

namespace HellBelow
{
    /// <summary>What the two big buttons on a soul's card do.</summary>
    internal static class Comeback
    {
        /// <summary>Gives the soul its life back.</summary>
        public static void Pardon(Soul soul)
        {
            HellBook book = Underworld.Book;
            if (!book.Souls.Contains(soul))
            {
                return;
            }
            Actor actor = Reaper.Revive(soul);
            HellView.Close();
            if (actor == null)
            {
                Texts.Tip("hell_tip_no_place", soul.Name);
                return;
            }
            book.Remove(soul);
            book.Pardoned++;
            Vector2 place = actor.current_position;
            MusicBox.playSound("event:/SFX/DROPS/DropBlessing", place.x, place.y);
            Texts.Tip("hell_tip_pardoned", soul.Name);
            Texts.News("hell_news_pardoned", true, place, soul.Name);
            World.world.locatePosition(new Vector3(place.x, place.y, 0f));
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
