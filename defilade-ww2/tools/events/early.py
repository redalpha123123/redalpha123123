"""September 1939 to June 1941: from Poland to the eve of Barbarossa."""
from common import *

EAST_POLAND = ["wilno", "glebokie", "novogrudok", "grodno", "bialystok", "brest_litovsk", "pinsk_marshes", "luck", "lwow", "tarnopol", "stanislawow"]
WEST = ["FRA", "GBR", "CAN", "AUS", "NZL", "ZAF", "IND"]

ev("sov_poland", "SOV", "The secret protocol", """
On 23 August Molotov and Ribbentrop signed a pact in Moscow. Its secret protocol divides eastern Europe, and everything east of the rivers Narew,
Vistula and San falls to us. The Germans are deep inside Poland and Berlin asks when the Red Army will move. The Polish army has almost nothing left
on our side of the country.""", [
    opt("Cross the border and take eastern Poland", 96, fx("cede", regions=EAST_POLAND, frm=["POL", "DEU"], to="SOV", for_good=True),
        support(-15, "POL"), stability(-10, "POL"), then("pol_east"), flag("partition"),
        after="The Red Army meets little resistance. Wilno, Lwow and Brest are ours, and at Brest Soviet and German officers draw the line together."),
    opt("Stay behind the border", 4, stability(-3), supply(400), after="Berlin is angry, but the army keeps its strength for later."),
], frm=week(1939, 9, 3), to=week(1939, 11, 1), when=[war("DEU", "POL"), peace("SOV", "POL"), peace("SOV", "DEU")])

ev("pol_east", "POL", "Attacked from both sides", """
Soviet troops crossed the eastern border at dawn and Moscow says that the Polish state no longer exists. There is no plan for a war on two fronts.
The Romanian border is still open, and the French and British governments promise to take in every soldier who reaches them.""", [
    opt("Fight on in the cities", 60, support(12), men(250), after="Warsaw, Modlin and the garrisons that are still in contact get one order: hold."),
    opt("Send what we can through Romania", 40, support(-5), men(400, "FRA"), men(300, "GBR"),
        after="Tens of thousands of soldiers and airmen cross the bridges. Many of them will fight again in France, in Britain and in Italy."),
], chain=True)

ev("fra_saar", "FRA", "The promise to Poland", """
We told Warsaw that the bulk of our army would attack within fifteen days of mobilisation. Germany's best divisions are in Poland and the Westwall is thinly held.
General Gamelin wants to push a few kilometres into the Saar and then return to the Maginot Line. A real offensive would cost a great deal, and it could shorten the war.""", [
    opt("Return to the Maginot Line", 92, support(-3), stability(2), after="Patrols, loudspeakers and football behind the lines: the newspapers call it the phoney war."),
    opt("Attack the Rhineland with everything", 8, fx("wake", a="DEU", b=WEST), support(5), fx("shock", of="DEU", add=-0.1, in_=["DEU"]),
        after="The great attack in the west begins. There will be no phoney war."),
], frm=week(1939, 9, 2), to=week(1939, 9, 4), when=[war("DEU", "FRA"), alive("POL")])

ev("jpn_nomonhan", "JPN", "Defeat at Nomonhan", """
General Zhukov's tanks have encircled and destroyed the 23rd Division on the Mongolian border. The Kwantung Army wants revenge, the navy wants to turn south to the oil of the Indies,
and the ambassador in Moscow says that a ceasefire can be had this week.""", [
    opt("Accept the ceasefire", 95, stability(3), fx("truce", a="JPN", b="SOV", turns=80), flag("strike_south"),
        after="The border stays where Moscow wants it. In Tokyo the plans for a war against the Soviet Union go into a drawer."),
    opt("Reinforce the Kwantung Army", 5, support(3), supply(-600), fx("armies", n=2, kind="inf", regions=["hailar", "tsitsihar"]),
        after="Fresh divisions leave for Manchuria. Moscow notes every train."),
], frm=week(1939, 9, 2), to=week(1939, 10, 2), when=[peace("JPN", "SOV")])

ev("jpn_quagmire", "JPN", "A war of one month", """
The army told the Emperor that China would be beaten in one month. That was more than two years ago. We hold the ports, the railways and the big cities. Behind them the country goes on for ever,
and every village can hide a man with a rifle. Chungking sits behind the gorges of the Yangtze and does not negotiate.""", [
    opt("Hold what we have and save our strength", 97, *[fx("quiet", a=y, b=x, turns=215) for y in ("JPN", "MAN", "MEN") for x in ("CHI", "CCP")], supply(600), stability(2),
        after="The front settles down between Ichang and Changsha. Small offensives, burnt villages and partisans: it will stay like this for years."),
    opt("March on Chungking", 3, supply(1200), support(4), after="The long columns march into the mountains, away from their railways."),
], frm=week(1939, 10, 1), to=week(1940, 6, 1), when=[war("JPN", "CHI"), alive("CHI")])

ev("sov_baltic_bases", "SOV", "Treaties of mutual assistance", """
The foreign ministers of Estonia, Latvia and Lithuania have been called to Moscow one after the other. Stalin asks them for naval bases and airfields for the length of the war.
They know what happened to Poland and they have no allies.""", [
    opt("Station the Red Army in the Baltic states", 95, flag("baltic_bases"), stability(1), after="All three sign. Soviet garrisons move into Paldiski, Liepaja and the airfields around them."),
    opt("Leave them alone for now", 5, stability(1), after="The ministers go home with a trade agreement."),
], frm=week(1939, 10, 1), to=week(1939, 12, 1), when=[alive("EST"), alive("LVA"), alive("LTU")])

ev("sov_finland", "SOV", "The border at Leningrad", """
Leningrad lies thirty-two kilometres from Finland. We offered the Finns land in Karelia twice the size of what we asked for, and Helsinki said no.
The staff in Leningrad promises a campaign of two weeks. Finland has few tanks and hardly any anti-tank guns, but the forests are deep and winter is here.""", [
    opt("Attack Finland", 92, fx("wars", a="SOV", b="FIN"), flag("winter_war"), support(-4), fx("edge", of="SOV", mult=0.45, turns=15, in_=["FIN", "SOV"], why="Not trained for the forest and the snow"), fx("edge", of="FIN", mult=1.3, turns=16, why="At home in the snow"), then("fin_winter_war"), then("sov_mannerheim_line", 4),
        after="Shells fall on Finnish villages and bombs on Helsinki. The League of Nations expels the Soviet Union."),
    opt("Accept the Finnish answer", 8, stability(-2), after="The garrison of Leningrad is strengthened instead."),
], frm=week(1939, 11, 4), to=week(1940, 1, 1), when=[alive("FIN"), peace("SOV", "FIN"), bloc("FIN", ""), peace("SOV", "DEU")])

ev("fin_winter_war", "FIN", "Alone in the snow", """
The Red Army has crossed the border along its whole length. Marshal Mannerheim has 300,000 men, many of them in their own coats, and ammunition for a few weeks.
Newspapers all over the world write about Finland, and volunteers are reporting in Stockholm, London and Budapest.""", [
    opt("Let them come and cut their columns apart", 70, support(20), men(200), supply(500), fx("shock", of="SOV", add=-0.35, in_=["SOV", "FIN"]),
        after="Ski patrols cut the roads behind the Soviet divisions at Suomussalmi. The Finns call it a motti: a pile of wood, ready for chopping."),
    opt("Ask Sweden and the West for help", 30, support(12), supply(1200), fx("armies", n=1, kind="inf", regions=["oulu", "lapland"]),
        after="Trains full of rifles, guns and volunteers arrive from the west through Tornio."),
], chain=True)

ev("sov_mannerheim_line", "SOV", "The Mannerheim Line", """
The promised two weeks are over. Whole divisions are cut off in the forests, tanks burn from bottles filled with petrol, and it is forty degrees below zero. Khrushchev will remember a dinner at which Marshal Voroshilov smashes a dish of roast pig and blames Stalin for shooting the good generals.
General Timoshenko wants to stop, bring up heavy guns and train the infantry on a copy of the Finnish bunkers.""", [
    opt("Stop and prepare properly", 92, fx("quiet", a="SOV", b="FIN", turns=8), supply(-600), men(600), after="For a month only patrols and guns are busy. In February the shelling of the Karelian isthmus can be heard in Leningrad."),
    opt("Go on attacking", 8, support(-4), fx("shock", of="SOV", add=-0.1, in_=["FIN", "SOV"]), after="The next division marches down the same road between the same trees."),
], chain=True, when=[war("SOV", "FIN"), alive("FIN")])

ev("sov_moscow_peace", "SOV", "The price of the Winter War", """
The war in Finland has cost far more than anyone in the Kremlin will admit. The Mannerheim Line is cracking at last, but London and Paris talk of sending troops through Norway.
Helsinki asks for terms. We could end it now with the Karelian isthmus and Vyborg in our hands.""", [
    opt("Offer peace for Karelia", 95, then("fin_moscow_peace"), after="Molotov hands the Finnish delegation a map with a thick line on it."),
    opt("No talks. On to Helsinki", 5, support(-5), stability(-3), after="The offensive goes on."),
], frm=week(1940, 3, 1), to=week(1940, 6, 1), when=[war("SOV", "FIN"), alive("FIN"), hasnt("grand_alliance")])

ev("fin_moscow_peace", "FIN", "The terms of Moscow", """
Moscow wants the Karelian isthmus with Viipuri, the land around Lake Ladoga and a base at Hanko. 400,000 people would have to leave their homes.
The army still holds, but it has no reserves left. Mannerheim advises us to sign while there is an army to sign for.""", [
    opt("Sign the peace", 96, fx("return", of="FIN", frm=["SOV"]), fx("cede", regions=["viipuri", "sortavala"], to="SOV"), {"do": "peace", "a": "FIN", "b": "SOV"},
        fx("truce", a="FIN", b="SOV", turns=60), stability(5), support(10), flag("moscow_peace"),
        after="The flags are at half-mast, but Finland is free. Nobody in the country believes that this is the end of it."),
    opt("Refuse", 4, support(8), stability(-5), after="The guns on the isthmus open fire again."),
], chain=True, when=[war("SOV", "FIN")])

ev("gbr_graf_spee", "GBR", "The Battle of the River Plate", """
The German pocket battleship Admiral Graf Spee has sunk nine merchant ships. Three cruisers under Commodore Harwood found it off Uruguay, and after a fight that nearly destroyed the Exeter
it ran into Montevideo with damage. The Germans must leave within days. They do not know how few ships are waiting for them outside.""", [
    opt("Spread the rumour that a battle fleet is waiting", 85, fx("fleet", of="DEU", add=-2), support(5),
        after="The captain believes it. He blows up his ship in the estuary, sends his crew ashore and shoots himself."),
    opt("Send every ship within reach to the Plate", 15, fx("fleet", of="DEU", add=-2), supply(-300), support(3), after="The Graf Spee never reaches the open sea again."),
], frm=week(1939, 12, 2), to=week(1940, 1, 1), when=[war("DEU", "GBR")])

ev("deu_norway", "DEU", "Exercise Weser", """
Our steel depends on iron ore from Sweden, and in winter it comes through the Norwegian port of Narvik. The British want to mine the way.
Admiral Raeder proposes to take Denmark and Norway in one day, from Copenhagen to Narvik, with almost the whole fleet at sea under the nose of the Royal Navy.""", [
    opt("Take Denmark and Norway", 94, fx("wars", a="DEU", b="DNK"), fx("fall", of="DNK", by="DEU"), fx("wars", a="DEU", b="NOR"),
        fx("ashore", of="DEU", regions=["oslo", "kristiansand", "bergen", "trondheim", "narvik"], kind="mtn"), fx("fleet", of="DEU", add=-6), flag("weser"),
        then("gbr_norway"), then("gbr_iceland", 5),
        after="Denmark gives up after six hours. In the Oslofjord the old guns of Oscarsborg sink the cruiser Bluecher, and the King of Norway escapes north."),
    opt("Leave the north alone", 6, fx("industry", of="DEU", add=-0.04), stability(1), after="The ore keeps coming, for as long as the British allow it."),
], frm=week(1940, 4, 2), to=week(1940, 8, 1), when=[alive("NOR"), alive("DNK"), peace("DEU", "NOR"), peace("DEU", "DNK"), war("DEU", "GBR")])

ev("gbr_norway", "GBR", "Norway asks for help", """
The Norwegian army is fighting in the valleys north of Oslo and the King refuses to give in. The Navy has caught the German destroyers in the fjord at Narvik and sunk all ten of them.
Troops that were meant for France could be in Norway within days.""", [
    opt("Land at Narvik", 65, fx("fleet", of="DEU", add=-4), fx("ashore", of="GBR", regions=["narvik"], kind="inf"), fx("armies", of="NOR", n=1, kind="gar", regions=["tromso", "narvik"]),
        after="British, French and Polish troops go ashore in the snow above the Arctic Circle."),
    opt("Keep the army for France", 35, fx("fleet", of="DEU", add=-4), support(-4), after="The Navy does what it can. The House of Commons is furious."),
], chain=True, when=[alive("NOR"), war("DEU", "NOR")])

ev("gbr_iceland", "GBR", "The island in the middle of the ocean", """
Denmark is occupied and Iceland is without protection. A German base there would sit across every convoy from America. The Icelanders want to stay neutral and will protest,
but nobody expects them to shoot.""", [
    opt("Occupy Iceland and the Faroes", 95, fx("annex", of="ISL", by="GBR", how="occupied"), fx("cede", regions=["faroe_islands"], to="GBR"), fx("fleet", add=1),
        after="Royal Marines land at Reykjavik. The government protests, and then asks the people to treat the soldiers as guests."),
    opt("Respect their neutrality", 5, stability(1), after="The Admiralty is not pleased."),
], chain=True, when=[alive("ISL"), war("DEU", "GBR")])

ev("deu_yellow", "DEU", "Case Yellow", """
The attack in the west has been put off twenty-nine times. General Manstein has a plan that the General Staff calls madness: the Low Countries are only the bait,
and seven armoured divisions go through the forests of the Ardennes, over the Meuse at Sedan and straight on to the Channel. If the French look at the Ardennes in time, the tanks will be stuck
on four narrow roads.""", [
    opt("Through the Ardennes to the Channel", 98, fx("wake", a="DEU", b=WEST), fx("wars", a="DEU", b="LUX"), fx("wars", a="DEU", b="BEL"), fx("wars", a="DEU", b="NLD"),
        fx("shock", of="FRA", add=-0.4, in_=["FRA", "BEL", "LUX", "NLD"]), fx("shock", of="GBR", add=-0.25, in_=["FRA", "BEL"]), fx("shock", of="BEL", add=-0.3), fx("shock", of="NLD", add=-0.4),
        fx("edge", of="FRA", mult=0.55, turns=12, why="The front is broken and the best divisions are cut off"), fx("edge", of="GBR", mult=0.65, turns=12, in_=["FRA", "BEL", "NLD", "LUX"], why="Cut off in Flanders"),
        fx("edge", of="NLD", mult=0.6, turns=8, why="Taken by surprise"), fx("edge", of="BEL", mult=0.7, turns=8, why="Taken by surprise"), fx("edge", mult=1.2, turns=12, why="The initiative is ours"),
        supply(2500), flag("yellow"), then("gbr_churchill"),
        after="Paratroopers land on the roof of Fort Eben-Emael, and the best Allied divisions march into Belgium, exactly as Manstein expected."),
    opt("The old plan: the main blow through Belgium", 2, fx("wake", a="DEU", b=WEST), fx("wars", a="DEU", b="LUX"), fx("wars", a="DEU", b="BEL"), fx("wars", a="DEU", b="NLD"),
        supply(1500), flag("yellow"), then("gbr_churchill"), after="It is 1914 again, and the French have been waiting for it."),
    opt("Not this year", 0, stability(-6), supply(1200), *[fx("quiet", a="DEU", b=x, turns=44) for x in WEST], after="The generals are relieved. The western powers build tanks and aircraft without being disturbed."),
], frm=week(1940, 5, 2), to=week(1940, 9, 1), when=[war("DEU", "FRA"), alive("FRA"), peace("DEU", "BEL"), dead("POL")])

ev("gbr_dunkirk", "GBR", "Operation Dynamo", """
The German tanks have reached the Channel behind our backs. 400,000 British, French and Belgian soldiers are standing with their backs to the sea around Dunkirk, and the harbour is burning.
Admiral Ramsay has destroyers, ferries, fishing boats and pleasure steamers. The Admiralty hopes to save 45,000 men in two days.""", [
    opt("Send everything that floats", 92, fx("evacuate", who=["GBR", "CAN", "AUS", "NZL", "IND", "ZAF"], lands=["FRA", "BEL", "NLD", "LUX"], men=0.15, arms=0.7), fx("fleet", add=-2), support(10), supply(-400),
        after="In nine days 338,000 men come home, a third of them French, without their guns and trucks. Churchill reminds the House of Commons that wars are not won by evacuations."),
    opt("Hold the bridgehead", 8, support(4), fx("shock", of="GBR", add=0.15, in_=["FRA", "BEL"]), after="The harbour is under fire day and night, and the ring closes a little every day."),
], frm=week(1940, 5, 3), to=week(1940, 7, 2), when=[war("DEU", "GBR"), either(holds("lille", "DEU"), holds("amiens", "DEU"), holds("rouen", "DEU"), holds("paris", "DEU"))])

ev("gbr_churchill", "GBR", "A new Prime Minister", """
Chamberlain has lost the confidence of the House and resigns on the day the Germans march into the Low Countries. Lord Halifax would be the choice of the King and of most Conservatives.
He would like to hear what terms Hitler would offer. Winston Churchill, First Lord of the Admiralty, would not.""", [
    opt("Churchill", 96, fx("head", name="Winston Churchill", title="Prime Minister"), support(15), stability(5),
        after="He tells the House that he has nothing to offer but blood, toil, tears and sweat."),
    opt("Lord Halifax", 4, fx("head", name="Edward Wood, Lord Halifax", title="Prime Minister"), support(-15), stability(3), flag("halifax"),
        after="The new Prime Minister sends a cautious note to the Italian ambassador."),
], chain=True)

ev("ita_enters", "ITA", "A few thousand dead", """
France is collapsing. The Duce told the army that he needs only a few thousand dead so that he can sit at the peace table as a man who has fought.
Marshal Badoglio answers that the soldiers do not even have enough shirts. The Mediterranean, Tunisia, Egypt and Nice are within reach, or so it seems from the balcony of the Palazzo Venezia.""", [
    opt("Declare war", 92, fx("enter", to="AXIS", words="Italy enters the war at Germany's side"), support(5), flag("italy_in"), after="The crowd on the square cheers. The rest of the country is silent."),
    opt("Stay out and sell to both sides", 8, fx("leave"), fx("industry", add=0.1), stability(5), after="Berlin is disappointed. Italian merchants are not."),
], frm=week(1940, 6, 1), to=week(1941, 6, 1), when=[bloc("THIS", "AXIS"), peace("ITA", "GBR"), war("DEU", "GBR"), either(has("fallen_FRA"), share("FRA", "<", 0.72))])

ev("gbr_alone", "GBR", "Alone", """
France has signed an armistice. Hitler lets it be known through Sweden and the Vatican that he would leave the Empire alone if we leave the continent to him.
Most of the army is back from the beaches, without its tanks and guns. Between them and us there are twenty miles of sea, the Navy, and the pilots of Fighter Command.""", [
    opt("We shall never surrender", 97, support(20), stability(5), men(300), fx("armies", n=2, kind="mil", regions=["kent", "southampton", "east_anglia"]),
        after="A million and a half men report for the Home Guard. The Prime Minister speaks of the finest hour."),
    opt("Ask for his terms", 3, fx("leave"), support(-30), stability(-15), flag("britain_out"), after="The guns fall silent. In Washington and Moscow they start to calculate again."),
], frm=week(1940, 6, 1), to=week(1941, 6, 1), when=[has("fallen_FRA"), war("DEU", "GBR")])

ev("gbr_mers_el_kebir", "GBR", "The French fleet", """
The modern battleships of France lie at Oran, and the armistice says that they will be disarmed under German and Italian control. Admiral Darlan has given his word that they will never fight for Germany.
If he is wrong, or if somebody else decides, the Mediterranean is lost.""", [
    opt("Give them six hours, then open fire", 80, fx("fleet", of="VIC", add=-9), support(4), fx("truce", a="VIC", b="GBR", turns=100),
        after="1,297 French sailors die at Mers-el-Kebir at the hands of their former ally. The world understands that Britain means to go on."),
    opt("Trust Darlan's word", 20, stability(2), after="The ships stay in port, for now."),
], frm=week(1940, 6, 4), to=week(1940, 10, 1), when=[alive("VIC"), holds("oran", "VIC")])

ev("sov_baltic_annex", "SOV", "The Baltic states", """
While the world looks at Paris, our garrisons stand inside the Baltic states and almost half a million more men wait at their borders. New governments with the right names have been prepared.
They would ask to be taken into the Soviet Union, and nobody in Berlin will object.""", [
    opt("Take in Estonia, Latvia and Lithuania", 96, *[f for c in ("EST", "LVA", "LTU") for f in (fx("annex", of=c, by="SOV"), fx("cede", core=c, to="SOV", for_good=True))], stability(-1), men(150),
        after="Three elections with one list each, three requests, three new Soviet republics. Tens of thousands are deported to Siberia."),
    opt("The bases are enough", 4, stability(2), after="The three governments stay in office, and stay careful."),
], frm=week(1940, 6, 3), to=week(1941, 3, 1), when=[has("baltic_bases"), alive("EST"), alive("LVA"), alive("LTU"), peace("SOV", "DEU")])

ev("sov_bessarabia", "SOV", "An ultimatum to Bucharest", """
Romania took Bessarabia from us in 1918 and we never recognised it. Her protector France is beaten, and Germany has agreed to look away.
The ultimatum gives King Carol four days to leave Bessarabia and northern Bukovina.""", [
    opt("Send the ultimatum", 96, then("rou_bessarabia"), after="Thirty-two divisions stand ready on the Dniester."),
    opt("Leave Romania alone", 4, stability(1), after="The file goes back to the archive."),
], frm=week(1940, 6, 4), to=week(1941, 3, 1), when=[alive("ROU"), peace("SOV", "ROU"), holds("chisinau", "ROU"), peace("SOV", "DEU")])

ev("rou_bessarabia", "ROU", "Four days", """
Moscow demands Bessarabia and northern Bukovina, and our troops are to be gone in four days. Berlin and Rome advise us to give way.
The army could hold the Dniester for a week or two, and then Hungary and Bulgaria would come for the rest.""", [
    opt("Give way", 96, fx("cede", regions=["chisinau", "izmail", "cernauti"], to="SOV", for_good=True), support(10), stability(-12), after="The columns move west with whatever fits on a cart."),
    opt("Fight", 4, fx("wars", a="SOV", b="ROU"), support(20), after="Romania is at war with the Soviet Union, and nobody comes to help."),
], chain=True, when=[holds("chisinau")])

ev("hun_vienna", "HUN", "The Vienna award", """
Transylvania belonged to the crown of Hungary for most of a thousand years, until the treaty of Trianon. Romania is weak and isolated, and Ribbentrop and Ciano offer to draw a new border in the Belvedere palace in Vienna.
We would get the northern half with Kolozsvar. Everyone knows that Berlin will ask for something in return.""", [
    opt("Take northern Transylvania", 95, fx("cede", regions=["cluj"], to="HUN", for_good=True), stability(8), support(6), stability(-10, "ROU"), support(8, "ROU"), flag("vienna"),
        after="Regent Horthy rides into Kolozsvar on a white horse. In Bucharest the King has to go."),
    opt("Refuse a gift from Hitler", 5, stability(-5), after="The Regent's advisers shake their heads."),
], frm=week(1940, 8, 4), to=week(1941, 3, 1), when=[holds("cluj", "ROU"), peace("HUN", "ROU"), alive("DEU"), has("fallen_FRA")])

ev("bgr_dobruja", "BGR", "Southern Dobruja", """
Romania is giving away land in every direction and wants at least one quiet border. With German mediation, southern Dobruja could be ours again by treaty.
Hitler, Stalin and Churchill all agree that it is fair, which does not happen often.""", [
    opt("Sign the treaty of Craiova", 97, fx("cede", regions=["south_dobruja"], to="BGR", for_good=True), stability(6), after="It is the only border change arranged by Berlin that outlives the war."),
    opt("Wait", 3, after="Nothing changes."),
], frm=week(1940, 9, 1), to=week(1941, 3, 1), when=[holds("south_dobruja", "ROU"), peace("BGR", "ROU")])

ev("deu_britain", "DEU", "The sky over England", """
Goering promises that the Luftwaffe will break the Royal Air Force in four weeks. Without control of the air nobody can cross the Channel, and the Navy has river barges instead of landing craft.
Every bomber we lose over England will be missing in the east.""", [
    opt("Break the Royal Air Force", 60, supply(-900), odds=[
        (0.75, "In September Fighter Command is still flying. The invasion is put off, and then put off for good.", support(12, "GBR"), support(-4)),
        (0.25, "The airfields of the south are craters and the Admiralty moves its ships north. For a few weeks the Channel is almost open.", fx("fleet", of="GBR", add=-14), stability(-10, "GBR"), fx("fleet", add=4))]),
    opt("Bomb the cities", 28, supply(-700), support(8, "GBR"), fx("industry", of="GBR", add=-0.04),
        after="London burns for fifty-seven nights in a row. People sleep in the Underground and go to work in the morning."),
    opt("Save the Luftwaffe", 12, supply(400), after="The bombers stay on the ground, and the British breathe again."),
], frm=week(1940, 8, 2), to=week(1940, 11, 1), when=[war("DEU", "GBR"), has("fallen_FRA")])

ev("usa_destroyers", "USA", "Fifty old destroyers", """
Churchill asks for fifty destroyers from the last war. The convoys have almost no escorts left. In return Britain offers leases for bases from Newfoundland to Trinidad.
Congress would never agree, but the Attorney General thinks that the President can do it alone.""", [
    opt("Trade the destroyers for bases", 95, fx("fleet", of="GBR", add=4), fx("fleet", add=1), support(4), after="The crews hand over the ships with full pantries."),
    opt("Stay strictly neutral", 5, stability(3), support(-4), after="The isolationists in the Senate are satisfied."),
], frm=week(1940, 9, 1), to=week(1941, 2, 1), when=[war("DEU", "GBR"), peace("USA", "DEU")])

ev("jpn_tripartite", "JPN", "The Tripartite Pact", """
Germany has beaten France and the Netherlands, and their colonies in Asia have lost their mother countries. Berlin and Rome offer a pact: whoever attacks one of us will have to fight all three.
It is meant for the United States. Admiral Yamamoto warns that it will bring the war it is supposed to prevent.""", [
    opt("Sign in Berlin", 94, fx("pact", a="AXIS", b="SPHERE"), support(4), flag("tripartite"), after="The three flags hang side by side in the Reich Chancellery and all over Tokyo."),
    opt("Keep our hands free", 6, stability(-3), after="The army is furious, the navy is relieved."),
], frm=week(1940, 9, 4), to=week(1941, 6, 1), when=[alive("DEU"), has("fallen_FRA")])

NORTH_INDOCHINA = ["hanoi", "vinh", "cao_bang", "dien_bien_phu", "luang_prabang"]
SOUTH_INDOCHINA = ["hue_and_da_nang", "savannakhet", "vientiane", "kontum", "nha_trang", "saigon", "phnom_penh", "siem_reap", "mekong_delta"]

ev("jpn_indochina", "JPN", "The road to Kunming", """
American and British supplies for Chiang Kai-shek roll from the port of Haiphong to Kunming. France cannot defend Indochina any more, and the government in Vichy would let us in
if we leave the colonial administration in place.""", [
    opt("Occupy northern Indochina", 95, fx("cede", regions=NORTH_INDOCHINA, frm=["VIC", "FRA"], to="JPN"), supply(-600, "CHI"), support(5, "USA"),
        after="The trains to Kunming stop. Washington bans the export of scrap iron to Japan."),
    opt("Bomb the railway instead", 5, supply(-200, "CHI"), after="The Chinese repair it every night."),
], frm=week(1940, 9, 4), to=week(1941, 4, 1), when=[alive("CHI"), war("JPN", "CHI"), either(holds("hanoi", "VIC"), holds("hanoi", "FRA")), has("fallen_FRA")])

ev("ita_greece", "ITA", "He will learn from the newspapers", """
Hitler has sent troops to Romania without a word to us. The Duce wants to pay him back in the same coin: from Albania to Athens in two weeks.
The generals in Tirana ask for twenty divisions and have eight. The rains in the mountains have begun.""", [
    opt("Invade Greece", 90, fx("wars", a="ITA", b="GRC"), support(20, "GRC"), men(200, "GRC"), fx("edge", of="ITA", mult=0.6, turns=26, in_=["GRC", "ALB"], why="Rain, mud and mountains"), fx("edge", of="GRC", mult=1.25, turns=24, why="The whole country is behind the army"), after="Prime Minister Metaxas is woken at three in the morning, reads the ultimatum and says no."),
    opt("Not in the winter", 10, stability(3), after="The divisions stay in Albania and dry their boots."),
], frm=week(1940, 10, 4), to=week(1941, 6, 1), when=[war("ITA", "GBR"), alive("GRC"), peace("ITA", "GRC"), holds("tirana", "ITA")])

ev("esp_hendaye", "ESP", "The train at Hendaye", """
Hitler has come to the French border to win us for the war. He wants to take Gibraltar and offers little else. The country is starving after three years of civil war,
and the wheat we are short of comes over a sea that the British control.""", [
    opt("Ask for so much that he gives up", 97, stability(4), supply(300), after="After nine hours Hitler says that he would rather have several teeth pulled than go through that again."),
    opt("Join the Axis", 3, fx("enter", to="AXIS"), stability(-12), fx("industry", add=-0.1), after="Spanish guns open fire on Gibraltar, and the grain ships turn around."),
], frm=week(1940, 10, 4), to=week(1941, 3, 1), when=[war("DEU", "GBR"), has("fallen_FRA"), bloc("ESP", "")])

for c, name, when, text in [
    ("HUN", "Hungary", week(1940, 11, 3), """Northern Transylvania had its price, and Berlin has named it: Hungary is to join the Tripartite Pact. Prime Minister Teleki fears that we are chaining ourselves to a madman.
Refusing would mean standing alone between Germany and Romania."""),
    ("ROU", "Romania", week(1940, 11, 4), """General Antonescu has ruled since the King had to flee. We have lost a third of the country in one summer and only Germany can protect the rest, or get it back.
In return Berlin wants the oil of Ploiesti and, one day, our army."""),
    ("BGR", "Bulgaria", week(1941, 3, 1), """The Wehrmacht wants to march through to Greece. Tsar Boris has avoided every commitment for a year, but the pontoon bridges over the Danube are already in place.
Thrace and Macedonia are the prize, and no Bulgarian soldier would have to fight in Russia."""),
]:
    ev(c.lower() + "_joins", c, "The Tripartite Pact", text, [
        opt("Join the Axis", 92, fx("enter", to="AXIS"), fx("industry", of="DEU", add=0.04 if c == "ROU" else 0.01), supply(500), after=f"{name} signs. German officers arrive within the week."),
        opt("Stay neutral", 8, stability(-8), support(5), after="Berlin asks again, less politely."),
    ], frm=when, to=week(1941, 12, 1), when=[war("DEU", "GBR"), has("fallen_FRA"), bloc(c, ""), alive("DEU"), peace(c, "DEU")])

ev("deu_rommel", "DEU", "Help for the Duce", """
The British have taken 130,000 Italian prisoners in Libya and stand at El Agheila. If Tripoli falls, Italy could fall with it.
General Rommel is ready to leave with two divisions. His orders would be to hold, and those who know him doubt that he will.""", [
    opt("Send the Afrika Korps", 94, fx("armies", n=3, kind="pz", regions=["tripoli", "misrata", "el_agheila", "ghadames"]), support(4, "ITA"), fx("edge", of="DEU", mult=1.25, turns=70, in_=["LBY", "EGY"], why="The Desert Fox"), fx("edge", of="ITA", mult=1.25, turns=70, in_=["LBY", "EGY"], why="Fighting beside the Afrika Korps"), after="The story goes that his tanks drive around the block in Tripoli several times, so that the British agents count more of them."),
    opt("Italy must manage alone", 6, support(-8, "ITA"), after="The Duce is not amused."),
], frm=week(1941, 2, 2), to=week(1941, 8, 1), when=[war("DEU", "GBR"), war("ITA", "GBR"), bloc("ITA", "AXIS"), holds("tripoli", "ITA")])

ev("usa_lend_lease", "USA", "The arsenal of democracy", """
Britain has run out of dollars. The President compares it to a neighbour's house on fire: you do not first sell him the garden hose, you lend it.
The Lend-Lease bill would let him send arms to any country whose defence is vital to our own.""", [
    opt("Sign the bill", 96, {"do": "aid", "to": "GBR", "supply": 650, "manpower": 0}, {"do": "aid", "to": "CHI", "supply": 180, "manpower": 0}, fx("industry", add=0.08), support(6), flag("lend_lease"),
        after="The factories of Detroit and Pittsburgh go over to three shifts."),
    opt("America first", 4, support(-8), stability(4), after="Churchill sells what is left of Britain's gold."),
], frm=week(1941, 3, 2), to=week(1941, 9, 1), when=[war("DEU", "GBR"), peace("USA", "DEU")])

ev("yug_coup", "YUG", "Better war than the pact", """
The Regent has let his ministers sign the Tripartite Pact in Vienna. Air force officers want to overthrow him tonight and put the seventeen-year-old King Peter on the throne.
In Belgrade people are already in the streets and shout "better war than the pact". German armour stands in Bulgaria, within reach of the border.""", [
    opt("Join the officers", 90, flag("yug_coup"), support(25), stability(-8), then("deu_yugoslavia"), after="Belgrade celebrates. In Berlin Hitler orders the destruction of Yugoslavia as a state that same evening."),
    opt("Keep to the pact", 10, fx("enter", to="AXIS"), stability(-15), after="The Regent stays, and the crowds are dispersed."),
], frm=week(1941, 3, 4), to=week(1941, 8, 1), when=[bloc("YUG", ""), bloc("BGR", "AXIS"), bloc("HUN", "AXIS"), war("DEU", "GBR")])

ev("deu_yugoslavia", "DEU", "Directive No. 25", """
The coup in Belgrade is an insult, and an enemy in our flank just before the greatest campaign of all. The army could strike from Austria, Hungary, Romania and Bulgaria at once.
It would also open the way to Greece, where the Italians have been stuck since the autumn. The attack in the east would have to wait for some weeks.""", [
    opt("Strike Yugoslavia and Greece", 95, fx("wars", a=["DEU", "ITA", "HUN", "BGR"], b="YUG"), fx("wars", a=["DEU", "BGR"], b="GRC"), fx("shock", of="YUG", add=-0.45), fx("shock", of="GRC", add=-0.15),
        fx("edge", of="YUG", mult=0.5, turns=8, why="Half mobilised and bombed on the first day"), fx("edge", of="GRC", mult=0.7, turns=10, why="Attacked in the back"), fx("edge", mult=1.15, turns=8, in_=["YUG", "GRC"], why="Surprise"),
        fx("armies", n=3, kind="mot", regions=["sofia", "timisoara", "styria", "plovdiv"]), supply(800), after="It begins on Palm Sunday with bombs on Belgrade."),
    opt("Accept the new government's promises", 5, stability(-3), after="Yugoslavia declares that it will be neutral."),
], chain=True, when=[alive("YUG"), bloc("YUG", "")])

ev("sov_jpn_pact", "SOV", "Matsuoka in Moscow", """
The Japanese foreign minister is on his way home from Berlin and offers a pact of neutrality. Tokyo wants its back covered while it looks south. We want the same while we look west.
Stalin comes to the station himself to see him off, which he has never done for anybody.""", [
    opt("Sign the pact of neutrality", 97, fx("truce", a="JPN", b="SOV", turns=205), stability(2), flag("neutrality"), after="Stalin embraces the minister on the platform and tells him that they are both Asians."),
    opt("Send him home without a treaty", 3, after="The divisions in the Far East stay where they are."),
], frm=week(1941, 4, 2), to=week(1941, 8, 1), when=[peace("SOV", "JPN"), alive("JPN")])

ev("irq_coup", "IRQ", "The Golden Square", """
Four colonels have put Rashid Ali al-Gailani into power. The Regent has fled to the British, and the British are landing Indian troops in Basra. German and Italian aircraft could reach Mosul through Syria.
The oil of Kirkuk drives the Mediterranean Fleet.""", [
    opt("Close the oil valves and attack Habbaniya", 75, fx("leave", to="AXIS"), fx("wars", a="GBR", b="IRQ"), support(15), supply(300), fx("ashore", of="IND", regions=["basra"], kind="inf"), fx("armies", of="GBR", n=2, kind="mot", regions=["amman", "jerusalem"]), after="Iraqi guns stand on the plateau above the British airfield."),
    opt("Honour the treaty with Britain", 25, stability(-8), after="The colonels are sent to distant garrisons."),
], frm=week(1941, 4, 4), to=week(1941, 8, 1), when=[bloc("IRQ", "ALLIES"), war("DEU", "GBR"), has("fallen_FRA")])

ev("gbr_syria", "GBR", "The French in the Levant", """
Vichy has let German aircraft use the airfields of Syria. General de Gaulle is sure that the garrison will come over to him as soon as he appears. General Wavell is not so sure and has few troops to spare.""", [
    opt("March into Syria and Lebanon", 90, fx("cede", core="SYR", frm=["VIC"], to="GBR"), supply(-500), fx("fleet", of="VIC", add=-1), after="It takes five weeks, and Frenchmen fight Frenchmen. Indian, Australian, British and Free French troops take Damascus together."),
    opt("Leave it alone", 10, stability(-1), after="The airfields stay in Vichy's hands."),
], frm=week(1941, 6, 1), to=week(1942, 3, 1), when=[alive("VIC"), holds("damascus", "VIC"), war("DEU", "GBR")])

ev("gbr_bismarck", "GBR", "Sink the Bismarck", """
Germany's new battleship Bismarck has broken out into the Atlantic. In the Denmark Strait it needed eight minutes to blow up the Hood, the pride of the Navy. Three of her 1,418 men survived.
Now the Bismarck runs for Brest with an oil leak, and every ship between Gibraltar and Iceland is looking for it.""", [
    opt("Strip the convoys of their escorts and hunt it down", 90, fx("fleet", add=-4), fx("fleet", of="DEU", add=-4), support(6), after="An old Swordfish biplane hits the rudder. The Bismarck can only turn in circles until the battleships come in the morning."),
    opt("Protect the convoys first", 10, fx("fleet", add=-3), support(-5), after="The Bismarck reaches Brest."),
], frm=week(1941, 5, 3), to=week(1941, 8, 1), when=[war("DEU", "GBR")])

ev("gbr_compass", "GBR", "A raid for five days", """
The Italians have dug themselves in at Sidi Barrani with more than twice as many men as we can feed in the desert. General O'Connor has 36,000 men and found a gap between their camps.
He proposes a raid of five days. If it goes well, nobody has told him where to stop.""", [
    opt("Let O'Connor go", 92, fx("edge", mult=1.5, turns=12, in_=["LBY", "EGY", "ETH", "ERI", "SOM"], why="Operation Compass"), fx("edge", of="ITA", mult=0.55, turns=12, in_=["LBY", "EGY", "ETH", "ERI", "SOM"], why="Surprised in their camps"),
        fx("shock", of="ITA", add=-0.3, in_=["LBY", "EGY"]), support(4), after="In ten weeks two divisions take 130,000 prisoners. Anthony Eden says that never has so much been surrendered by so many to so few."),
    opt("Keep the army at the Nile", 8, supply(400), after="The tanks stay near Cairo, and the Italians build a road."),
], frm=week(1940, 12, 2), to=week(1941, 6, 1), when=[war("ITA", "GBR"), either(holds("tobruk", "ITA"), holds("sidi_barrani", "ITA")), alive("ITA")])
