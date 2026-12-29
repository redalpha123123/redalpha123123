using System;
using System.Collections.Generic;
using NeoModLoader.utils;
using UnityEngine;

namespace HellBelow
{
    /// <summary>
    /// Angels, a people of its own. They live like the other civilised peoples of the game: they found cities and kingdoms,
    /// have children and go to war. They hover over the ground, and they are born with the trait Can't Die.
    /// </summary>
    internal static class Angels
    {
        public const string Id = "heaven_angel";

        private const string Human = "human";
        private const string Nomads = "nomads_heaven_angel";
        private const string Icon = "hell/angel";
        private const string Color = "#FFF3C4";

        /// <summary>False when something went wrong. Then there is no button for them.</summary>
        public static bool Ready { get; private set; }

        public static void AddAssets()
        {
            // The game looks for the pictures while the people are added, so they come first.
            AngelSprites.Build(AssetManager.actor_library.get(Human), Id);
            AddNames();
            AddKingdoms();
            AddPeople();
            AddPower();
            Ready = true;
        }

        // ---- names ----

        private static void AddNames()
        {
            // The game puts a name together from the parts behind the line. M is for men only, F for women only.
            Names("unit", "01M2F/341M2F|0:adna aza cama cassi ezeki gabri hani ithuri jophi micha muri nathani ori puri ragu rami rapha"
                + " remi sachi samu sari sera uri vehu zadki zeru;1:el;2:ela ella elle;3:a aba ada ana cala dara ela ha ila isa ja jera"
                + " ka la ma na ora sa seri ta uva za;4:bi di hi ki li mi ni ri si thi vi zi");
            Names("city", "01|0:alba astra aura caeli celes elysi empyr glori halo hosan jubi luce lumi para puri sancta sera sola"
                + " stella vesper;1:dale fall gard gate haven heim hold mont rest rise spire stead vale ward");
            Names("clan", "01|0:bright dawn day ever gold high holy light moon morning pure silver sky star sun true white;"
                + "1:bell feather flame halo harp heart herald plume shield song sword voice watch wing");
            Names("kingdom", "3_4/4_5_6/3_4_5_6|3:bright eternal golden heavenly holy radiant silver white;"
                + "4:choir court crown host realm throne;5:of;6:dawn glory grace hope light mercy morning peace stars");
            Names("culture", "01|0:alb astr caelest elys empyr lumin sanct seraph sol stell;1:an ean ian ic ine");
            Names("religion", "0_1_2|0:light path song vow way word;1:of;2:dawn glory grace hope mercy morning peace stars");
            AssetManager.name_sets.add(new NameSetAsset
            {
                id = Id + "_set",
                unit = Id + "_unit",
                city = Id + "_city",
                clan = Id + "_clan",
                family = Id + "_clan",
                kingdom = Id + "_kingdom",
                culture = Id + "_culture",
                language = Id + "_culture",
                religion = Id + "_religion"
            });
        }

        private static void Names(string what, string recipe)
        {
            var names = new NameGeneratorAsset { id = Id + "_" + what };
            names.addOnomastic(recipe);
            AssetManager.name_generator.add(names);
        }

        // ---- kingdoms ----

        /// <summary>Every people needs two entries: one for those who still wander about, one for its real kingdoms.</summary>
        private static void AddKingdoms()
        {
            KingdomLibrary library = AssetManager.kingdoms;
            KingdomAsset nomads = library.clone(Nomads, "$TEMPLATE_NOMAD$");
            nomads.group_main = true;
            nomads.default_kingdom_color = ColorAsset.tryMakeNewColorAsset(Color);
            nomads.setIcon("ui/Icons/" + Icon);
            nomads.addTag(Id);
            nomads.addTag("good");
            nomads.addTag("sliceable");
            nomads.addFriendlyTag(Id);
            // The other peoples like whoever is good. It has to go both ways, or chance decides who attacks whom. Kingdoms
            // only fight when they are at war.
            nomads.addFriendlyTag("civ");
            AssetLinker.LinkKingdomAsset(nomads);

            KingdomAsset kingdom = library.clone(Id, Nomads);
            kingdom.group_main = true;
            kingdom.clearKingdomColor();
            kingdom.setIcon("ui/Icons/" + Icon);
            kingdom.civ = true;
            kingdom.mobs = false;
            AssetLinker.LinkKingdomAsset(kingdom);

            // The game has made these for its own peoples long before mods are loaded.
            World.world.kingdoms_wild.newWildKingdom(nomads);
            World.world.kingdoms_wild.newWildKingdom(kingdom);
        }

        // ---- the people ----

        private static void AddPeople()
        {
            ActorAssetLibrary library = AssetManager.actor_library;
            ActorAsset angel = library.clone(Id, Human);
            angel.name_locale = Id;
            angel.power_id = Id;
            angel.icon = Icon;
            angel.color_hex = Color;
            angel.kingdom_id_wild = Nomads;
            angel.kingdom_id_civilization = Id;
            angel.name_template_sets = new[] { Id + "_set" };
            angel.name_taxonomic_kingdom = "mythoria";
            angel.name_taxonomic_phylum = "lux";
            angel.name_taxonomic_class = "alata";
            angel.name_taxonomic_order = "caelestia";
            angel.name_taxonomic_family = "seraphidae";
            angel.name_taxonomic_genus = "angelus";
            angel.name_taxonomic_species = "immortalis";
            angel.addPreferredColors("white", "yellow", "cyan");

            // An angel stays an angel.
            angel.zombie_auto_asset = false;
            angel.can_turn_into_zombie = false;
            angel.can_turn_into_mush = false;
            angel.can_turn_into_tumor = false;
            angel.can_turn_into_ice_one = false;
            angel.can_turn_into_demon_in_age_of_chaos = false;

            library.t = angel;
            library.clearPhenotypes();
            library.addPhenotype("skin_pale");
            library.addPhenotype("skin_light");
            library.addPhenotype("skin_dark");
            library.addPhenotype("skin_mixed");

            angel.genome_parts.Clear();
            angel.addGenome(("health", 120f), ("stamina", 200f), ("mutation", 1f), ("lifespan", 500f), ("damage", 16f), ("speed", 18f),
                ("offspring", 3f), ("diplomacy", 4f), ("warfare", 3f), ("stewardship", 4f), ("intelligence", 5f));
            angel.addSubspeciesTrait("hovering");
            angel.addSubspeciesTrait("long_lifespan");
            // Without this a part of them could split off as a new kind of creature.
            angel.addSubspeciesTrait("pure");

            // The copy still holds the pictures of the original.
            angel.texture_asset = null;
            AssetLinker.LinkActorAsset(angel);
            Own(AssetManager.subspecies_traits, angel.default_subspecies_traits, angel);
            Own(AssetManager.culture_traits, angel.default_culture_traits, angel);
            Own(AssetManager.language_traits, angel.default_language_traits, angel);
            Own(AssetManager.religion_traits, angel.default_religion_traits, angel);
            Own(AssetManager.clan_traits, angel.default_clan_traits, angel);
        }

        /// <summary>The text of a trait shows which peoples have it.</summary>
        private static void Own<T>(BaseTraitLibrary<T> library, List<string> traits, ActorAsset people) where T : BaseTrait<T>
        {
            if (traits == null)
            {
                return;
            }
            foreach (string id in traits)
            {
                T trait = library.get(id);
                if (trait == null)
                {
                    continue;
                }
                trait.default_for_actor_assets = trait.default_for_actor_assets ?? new List<ActorAsset>();
                trait.default_for_actor_assets.Add(people);
            }
        }

        private static void AddPower()
        {
            GodPower power = AssetManager.powers.clone(Id, "$template_spawn_actor$");
            power.name = Id;
            power.actor_asset_id = Id;
            power.path_icon = Icon;
            power.tester_enabled = false;
        }
    }

    /// <summary>
    /// Reads the figures of a people from the game, gives them wings and halos, and hands them back to the game under the
    /// path of the new people.
    /// </summary>
    internal static class AngelSprites
    {
        private const string Folder = "actors/species/civs/";
        private const string Child = "child";

        private static readonly string[] AllHeads =
        {
            "heads_male", "heads_female", "head_king", "head_warrior", "head_old_male", "head_old_female"
        };

        private static readonly Dictionary<Texture2D, Color32[]> Read = new Dictionary<Texture2D, Color32[]>();

        public static void Build(ActorAsset people, string id)
        {
            string from = Folder + people.id + "/";
            string to = Folder + id + "/";
            var bodies = new List<string> { "king", "leader", Child };
            bodies.AddRange(people.skin_citizen_male);
            bodies.AddRange(people.skin_citizen_female);
            bodies.AddRange(people.skin_warrior);
            foreach (string name in bodies)
            {
                Add(from + name, to + name, sprites => Bodies(sprites, name == Child));
            }
            foreach (string name in AllHeads)
            {
                Add(from + name, to + name, Heads);
            }
            Read.Clear();
        }

        private static void Add(string from, string to, Func<Sprite[], Sprite[]> paint)
        {
            Sprite[] sprites = SpriteTextureLoader.getSpriteList(from);
            if (sprites == null || sprites.Length == 0)
            {
                return;
            }
            Sprite[] made;
            try
            {
                made = paint(sprites);
            }
            catch (Exception e)
            {
                // An angel without wings is better than none, because worlds with angels need them.
                HellMod.Problem("No wings for " + to, e);
                made = sprites;
            }
            SpriteTextureLoader._cached_sprite_list[to] = made;
        }

        private static Sprite[] Bodies(Sprite[] sprites, bool child)
        {
            var named = new Dictionary<string, Sprite>();
            foreach (Sprite sprite in sprites)
            {
                named[sprite.name] = sprite;
            }
            var made = new List<Sprite>();
            foreach (Sprite sprite in sprites)
            {
                string name = sprite.name;
                if (IsMark(name))
                {
                    continue;
                }
                int w = (int)sprite.rect.width;
                int h = (int)sprite.rect.height;
                int frame = char.IsDigit(name[name.Length - 1]) ? name[name.Length - 1] - '0' : 0;
                uint[] body = AngelArt.Body(Cut(sprite), w, h, frame, name.StartsWith("swim"), child);
                Sprite angel = Make(name, body, w + 2 * AngelArt.Side, h + AngelArt.Top,
                    new Vector2(sprite.pivot.x + AngelArt.Side, sprite.pivot.y));
                made.Add(angel);
                // Small marks beside every frame tell the game where the head and the weapon go. They move along.
                foreach (string end in new[] { "_head", "_item" })
                {
                    if (!named.TryGetValue(name + end, out Sprite mark))
                    {
                        continue;
                    }
                    Rect at = mark.rect;
                    at.x += AngelArt.Side - sprite.rect.x;
                    at.y -= sprite.rect.y;
                    Sprite moved = Sprite.Create(angel.texture, at, new Vector2(mark.pivot.x / at.width, mark.pivot.y / at.height),
                        1f, 0, SpriteMeshType.FullRect);
                    moved.name = mark.name;
                    made.Add(moved);
                }
            }
            return made.ToArray();
        }

        private static bool IsMark(string name)
        {
            return name.EndsWith("_head") || name.EndsWith("_item");
        }

        private static Sprite[] Heads(Sprite[] sprites)
        {
            var made = new Sprite[sprites.Length];
            for (int i = 0; i < sprites.Length; i++)
            {
                Sprite sprite = sprites[i];
                int w = (int)sprite.rect.width;
                int h = (int)sprite.rect.height;
                made[i] = Make(sprite.name, AngelArt.Head(Cut(sprite), w, h), w + 2 * AngelArt.HeadSide, h + AngelArt.HeadTop,
                    new Vector2(sprite.pivot.x + AngelArt.HeadSide, sprite.pivot.y));
            }
            return made;
        }

        /// <summary>The pixels of one sprite out of its sheet.</summary>
        private static uint[] Cut(Sprite sprite)
        {
            Texture2D sheet = sprite.texture;
            if (!Read.TryGetValue(sheet, out Color32[] pixels))
            {
                pixels = sheet.GetPixels32();
                Read[sheet] = pixels;
            }
            int left = (int)sprite.rect.x;
            int bottom = (int)sprite.rect.y;
            int w = (int)sprite.rect.width;
            int h = (int)sprite.rect.height;
            var cut = new uint[w * h];
            for (int y = 0; y < h; y++)
            {
                for (int x = 0; x < w; x++)
                {
                    Color32 c = pixels[(bottom + y) * sheet.width + left + x];
                    cut[y * w + x] = (uint)c.a << 24 | (uint)c.b << 16 | (uint)c.g << 8 | c.r;
                }
            }
            return cut;
        }

        private static Sprite Make(string name, uint[] pixels, int w, int h, Vector2 pivot)
        {
            var colors = new Color32[pixels.Length];
            for (int i = 0; i < pixels.Length; i++)
            {
                uint c = pixels[i];
                colors[i] = new Color32((byte)c, (byte)(c >> 8), (byte)(c >> 16), (byte)(c >> 24));
            }
            var texture = new Texture2D(w, h, TextureFormat.RGBA32, false)
            {
                filterMode = FilterMode.Point,
                wrapMode = TextureWrapMode.Clamp,
                name = "angel_" + name
            };
            texture.SetPixels32(colors);
            // The game reads the pixels again when it puts body, head and colours together.
            texture.Apply(false, false);
            Sprite sprite = Sprite.Create(texture, new Rect(0f, 0f, w, h), new Vector2(pivot.x / w, pivot.y / h), 1f, 0, SpriteMeshType.FullRect);
            sprite.name = name;
            return sprite;
        }
    }
}
