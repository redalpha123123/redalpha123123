"""June 1941 to the end: Barbarossa, Pearl Harbor, the turn of the tide, victory."""
from common import *

SOV_HOME = ["SOV"]

EAST = ["konigsberg", "suwalki", "warsaw", "lublin", "przemysl", "krakow"]

ev("deu_directive_21", "DEU", "Directive No. 21", """
There are nine copies of the order. "The German armed forces must be prepared to crush Soviet Russia in a quick campaign even before the end of the war against England." The preparations are to be finished by the middle of May.
Every night more trains roll east. The troops are told that they are resting for the landing in England.""", [
    opt("Move the army east", 99, fx("gather", regions=EAST, turns=34), supply(-600), after="By June there are 153 divisions behind the border, and the forests of Poland are full of tanks."),
    opt("Keep it in the west", 1, support(-2), after="The plan goes back into the safe."),
], frm=week(1940, 12, 3), to=week(1941, 5, 1), when=[peace("DEU", "SOV"), alive("SOV"), has("fallen_FRA")])

ev("deu_barbarossa", "DEU", "Operation Barbarossa", """
Three million men stand between the Baltic and the Black Sea. The plan expects the Red Army to be destroyed west of the Dnieper in ten weeks, and winter clothing is planned only for the troops that will stay as occupiers.
Stalin has been warned from London, from Tokyo and by his own spies, and does not believe a word of it. Once it starts there will be a war on two fronts, unless it is over before the snow.""", [
    opt("Attack the Soviet Union", 98, fx("wars", a=["DEU", "ITA", "ROU", "HUN", "SVK"], b="SOV"), fx("shock", of="SOV", add=-0.45, in_=["SOV", "POL", "ROU", "EST", "LVA", "LTU"]), support(25, "SOV"), supply(3500), fx("edge", of="SOV", mult=0.75, turns=23, why="Surprised and without orders"), fx("edge", of="SOV", mult=0.75, turns=66, why="Most of the experienced officers were shot in 1937 and 1938"), fx("edge", mult=1.2, turns=16, in_=["SOV", "POL", "EST", "LVA", "LTU", "ROU"], why="Two years of victories"),
        fx("pact", a="ALLIES", b="COMINTERN"), flag("grand_alliance"), flag("barbarossa"), then("fin_continuation"), then("sov_patriotic"), then("sov_urals", 3), then("gbr_soviet_ally"),
        after="On the first day 1,200 Soviet aircraft are destroyed, most of them on the ground. Behind the front special units begin to murder the Jews of every town they reach, and the plans for the occupied land count on the starvation of millions. Churchill promises the Russians every help he can give."),
    opt("Finish Britain first", 2, stability(-4), fx("yard", add=0.25), fx("truce", a="DEU", b="SOV", turns=40), after="The divisions stay where they are, and the grain trains from Russia keep running."),
], frm=week(1941, 6, 4), to=week(1942, 7, 1), when=[peace("DEU", "SOV"), alive("SOV"), has("fallen_FRA")])

ev("fin_continuation", "FIN", "The war that was only interrupted", """
Germany has attacked the Soviet Union and Soviet bombers have attacked Finnish towns. The lost land in Karelia is waiting behind a border that nobody here has accepted.
Mannerheim does not want to be Hitler's ally. He calls it a separate war, fought at the same time against the same enemy.""", [
    opt("Take Karelia back", 95, fx("enter", to="AXIS", words="Finland fights beside Germany to win back Karelia"), fx("wars", a="FIN", b="SOV"), support(12), men(300), after="The army marches along the roads on which it left in the spring of 1940."),
    opt("Stay neutral this time", 5, stability(5), after="The President tells both sides that Finland has had enough of war."),
], chain=True, when=[bloc("FIN", ""), has("moscow_peace")])

ev("sov_patriotic", "SOV", "Brothers and sisters", """
Stalin has not spoken for eleven days. Whole armies are encircled, the border is lost and the roads are full of refugees. Now he sits in front of a microphone and calls the people his brothers and sisters.
Five million reservists are waiting for rifles.""", [
    opt("Call up everyone", 80, {"do": "posture", "to": "war"}, support(15), men(1500), fx("edge", mult=0.92, turns=22, why="New divisions with a week of training"), fx("armies", n=8, kind="inf", regions=["smolensk", "kiev", "gomel", "velikiye_luki", "bryansk", "kirovograd", "novgorod", "vitebsk"]),
        after="New divisions leave for the front with a week of training."),
    opt("Train them first", 20, {"do": "posture", "to": "war"}, support(8), men(2600), fx("edge", mult=0.98, turns=22, why="The army is being built anew"), fx("armies", n=4, kind="big", regions=["moscow", "kalinin", "tula", "kursk"]), after="The new armies gather in front of Moscow."),
], chain=True, when=[war("SOV", "DEU")])

ev("sov_urals", "SOV", "The factories go east", """
Kharkov, Leningrad, Zaporozhye and the Donets basin make most of our tanks and much of our steel and aluminium, and the Germans are coming closer every day.
1,500 factories could be taken apart and loaded on trains, together with their workers. For months they would produce nothing.""", [
    opt("Move them behind the Urals", 95, supply(-1500), fx("industry", add=0.18), fx("armies", n=2, kind="inf", regions=["moscow"]),
        after="In Chelyabinsk and Sverdlovsk the machines run before the halls have roofs. People call Chelyabinsk Tankograd."),
    opt("Keep them working where they are", 5, supply(1500), stability(-3), after="The tanks drive from the factory gates straight to the front."),
], chain=True, when=[war("SOV", "DEU")])

ev("gbr_soviet_ally", "GBR", "A speech about the devil", """
Germany has attacked the Soviet Union. Churchill has been an enemy of communism all his life. He says that if Hitler invaded hell, he would at least make a favourable reference to the devil in the House of Commons.
Moscow asks for aluminium, rubber, tanks, aircraft, and a second front, now.""", [
    opt("Send convoys to Murmansk and Archangel", 92, {"do": "aid", "to": "SOV", "supply": 260, "manpower": 0}, fx("fleet", add=-1), support(5), after="The first convoy leaves Iceland in August. They call it the worst journey in the world."),
    opt("Good wishes only", 8, support(-2), after="The Soviet ambassador takes notes."),
], chain=True, when=[war("SOV", "DEU"), war("GBR", "DEU")])

ev("jpn_south", "JPN", "South or north", """
The Soviet Union reels under the German attack, and the army could take Vladivostok and Siberia. The navy points at its fuel gauges: without the oil of the Indies the fleet stands still in two years.
Southern Indochina, with the harbour of Saigon, is the way there. Washington has said clearly what it thinks of that.""", [
    opt("Occupy southern Indochina", 95, fx("cede", regions=["hue_and_da_nang", "savannakhet", "vientiane", "kontum", "nha_trang", "saigon", "phnom_penh", "siem_reap", "mekong_delta"], frm=["VIC", "FRA"], to="JPN"),
        flag("saigon"), then("usa_embargo"), after="The convoys enter Saigon without a shot."),
    opt("Break the pact and attack Siberia", 3, fx("wars", a="JPN", b="SOV"), fx("armies", n=3, kind="inf", regions=["mutankiang", "heiho", "hailar"]), support(5), after="The Kwantung Army crosses the Amur."),
    opt("Stop here", 2, stability(-6), after="The generals talk of treason, and the government sleeps badly."),
], frm=week(1941, 7, 3), to=week(1942, 3, 1), when=[peace("JPN", "USA"), alive("JPN"), either(holds("saigon", "VIC"), holds("saigon", "FRA"))])

ev("usa_embargo", "USA", "The oil", """
Japan has taken southern Indochina. Four fifths of its oil comes from the United States. If we freeze Japan's money and stop the tankers, Tokyo can give up its war in China or
take the oil of the Dutch by force before its tanks run dry.""", [
    opt("Freeze their money and stop the oil", 96, fx("industry", of="JPN", add=-0.08), support(6), flag("embargo"), after="In Tokyo the clock is ticking. The navy burns four hundred tons of oil an hour."),
    opt("Protest and keep selling", 4, support(-4), after="The tankers keep leaving San Pedro."),
], chain=True, when=[peace("USA", "JPN")])

ev("gbr_iran", "GBR", "The Persian corridor", """
The railway from the Gulf to the Caspian is the only road to Russia without ice and submarines. The Shah has hundreds of Germans in his country and will not send them away.
Moscow is ready to march in from the north if we come from the south.""", [
    opt("March in together with the Soviets", 93, fx("enter", of="IRN", to="ALLIES", words="British and Soviet troops occupy Iran; the Shah abdicates and his son joins the Allies"), stability(-10, "IRN"), {"do": "aid", "to": "SOV", "supply": 420, "manpower": 0},
        after="It takes four days. Soon trucks and aircraft roll north day and night."),
    opt("Respect Iran's neutrality", 7, stability(1), after="The supplies go by way of Murmansk, and many of them to the bottom of the sea."),
], frm=week(1941, 8, 4), to=week(1942, 6, 1), when=[has("grand_alliance"), alive("IRN"), bloc("IRN", ""), war("SOV", "DEU"), war("GBR", "DEU")])

ev("jpn_tojo", "JPN", "A general becomes prime minister", """
Prince Konoe has resigned. He could not get a meeting with Roosevelt, and he could not get the army to leave China. The Emperor's advisers propose General Hideki Tojo, because only he could keep the army in order,
whatever is decided.""", [
    opt("Appoint General Tojo", 95, fx("head", name="Hideki Tojo", title="Prime Minister"), support(6), after="The new cabinet sets a date: if diplomacy brings nothing by the end of November, there will be war."),
    opt("Ask Prince Higashikuni", 5, fx("head", name="Prince Naruhiko Higashikuni", title="Prime Minister"), stability(4), after="A member of the imperial family takes over the government."),
], frm=week(1941, 10, 3), to=week(1942, 3, 1), when=[peace("JPN", "USA")])

ev("sov_moscow_reserve", "SOV", "The Siberian divisions", """
German officers report that they can see the towers of Moscow through their binoculars. It is minus thirty degrees and their engines do not start. Our man in Tokyo, Richard Sorge, reported before his arrest that Japan will go south.
The divisions of the Far East, trained and dressed for this winter, are already on the trains.""", [
    opt("Counterattack in front of Moscow", 92, fx("armies", n=6, kind="big", regions=["moscow", "kalinin", "tula", "ryazan"]), fx("shock", of="DEU", add=-0.35, in_=["SOV"]), support(12),
        fx("edge", of="DEU", mult=0.78, turns=10, in_=["SOV"], why="Minus thirty degrees in summer uniforms"), fx("edge", of="ROU", mult=0.7, turns=13, in_=["SOV"], why="Winter"), fx("edge", of="HUN", mult=0.7, turns=13, in_=["SOV"], why="Winter"), fx("edge", mult=1.15, turns=9, why="The divisions from Siberia"), after="On 5 December the snow in front of the capital begins to move."),
    opt("Send them to Leningrad", 8, fx("armies", n=5, kind="big", regions=["volkhov", "novgorod", "leningrad"]), support(8), fx("edge", of="DEU", mult=0.75, turns=13, in_=["SOV"], why="Minus thirty degrees in summer uniforms"), after="The ring around the city gets thinner."),
], frm=week(1941, 12, 1), to=week(1942, 2, 1), when=[war("SOV", "DEU"), peace("SOV", "JPN"), share("SOV", "<", 0.97)])

ev("jpn_pearl_harbor", "JPN", "Climb Mount Niitaka", """
The oil will last for a year and a half. Six carriers under Admiral Nagumo are north of Hawaii, and the American battleships lie side by side in Pearl Harbor. Admiral Yamamoto has said that he can run wild for six months,
and that he has no confidence in what comes after. At the same hour the army would land in Malaya and in the Philippines.""", [
    opt("Attack Pearl Harbor", 93, fx("fleet", of="USA", add=-14), fx("wars", a="JPN", b="USA"), fx("wars", a="JPN", b="GBR"), flag("pearl_harbor"), support(8), support(45, "USA"), supply(1500), fx("fleet", of="GBR", add=-3),
        fx("ashore", of="JPN", regions=["kota_bharu", "lingayen", "davao", "guam", "wake_island", "hong_kong", "tarawa"], kind="inf"), fx("shock", of="GBR", add=-0.3, in_=["MYS", "MMR", "HKG", "BOR"]), fx("shock", of="USA", add=-0.3, in_=["PHL"]),
        fx("tide", water="PAC", mult=4.0, turns=24, why="The American battle line lies on the bottom of Pearl Harbor"), fx("edge", mult=1.3, turns=26, why="Six months to run wild"), fx("edge", of="GBR", mult=0.6, turns=26, in_=["MYS", "MMR", "HKG", "BOR"], why="Nobody expected them through the jungle"), fx("edge", of="USA", mult=0.6, turns=26, in_=["PHL"], why="Cut off from home"),
        fx("edge", of="NLD", mult=0.6, turns=26, in_=["IDN"], why="Cut off from home"),
        then("usa_infamy"), then("chi_allies"), then("tha_choice"),
        after="Four battleships are sunk and 2,403 Americans die. The three aircraft carriers were at sea. Two days later the Prince of Wales and the Repulse go down off Malaya."),
    opt("Only the British and the Dutch", 4, fx("wars", a="JPN", b="GBR"), supply(1200), fx("ashore", of="JPN", regions=["kota_bharu", "hong_kong", "miri"], kind="inf"), fx("shock", of="GBR", add=-0.3, in_=["MYS", "MMR", "HKG", "BOR"]),
        then("chi_allies"), then("tha_choice"), after="The Philippines are passed by, and Washington has to make up its mind."),
    opt("Give in and leave Indochina", 3, stability(-20), support(-15), fx("industry", add=0.08), fx("cede", core="IDC", frm=["JPN"], to="VIC"), after="The oil comes back. Officers of the army try to seize the palace, and fail by an hour."),
], frm=week(1941, 12, 1), to=week(1942, 9, 1), when=[peace("JPN", "USA"), has("embargo"), alive("JPN")])

ev("usa_infamy", "USA", "A date which will live in infamy", """
Japan has attacked Pearl Harbor without a declaration of war. The recruiting offices have queues around the block and the isolationists are silent.
Germany and Italy will stand by Japan. Congress votes, and there is one voice against.""", [
    opt("Declare war", 99, fx("enter", to="ALLIES", words="The United States is at war and joins the Allies"), {"do": "posture", "to": "war"}, support(20), men(1200), fx("yard", add=0.35), flag("usa_in"), then("usa_production", 6), then("americas_join", 2),
        after="Churchill writes later that he slept that night the sleep of the saved and thankful."),
    opt("War against Japan alone", 1, support(5), men(600), fx("yard", add=0.3), after="Hitler decides to spare us for now."),
], chain=True, when=[war("USA", "JPN")])

ev("usa_at_last", "USA", "The Atlantic burns", """
German submarines sink ships within sight of the coast, and most Americans now believe that Hitler must be beaten. The President has gone as far as he can without a war.
Britain cannot win this alone, and everyone in the War Department knows it.""", [
    opt("Enter the war", 85, fx("enter", to="ALLIES", words="The United States joins the Allies"), {"do": "posture", "to": "war"}, support(35), men(1000), fx("yard", add=0.35), flag("usa_in"), then("usa_production", 6), after="Convoys of soldiers leave New York."),
    opt("Not yet", 15, support(6), after="The debate goes on."),
], frm=week(1942, 6, 1), when=[bloc("USA", "AMERICA"), peace("USA", "DEU"), alive("DEU"), war("DEU", "GBR"), hasnt("pearl_harbor")], chance=0.2)

ev("usa_production", "USA", "A ship every day", """
The last private car has left the line at Ford, and now the factories build tanks. Henry Kaiser, who had never built a ship before the war, promises to weld one together in weeks instead of months.
The President wants 60,000 aircraft this year. His own experts think that he has lost his mind.""", [
    opt("Ships first", 45, fx("yard", add=0.75), fx("industry", add=0.10), after="Liberty ships slide into the water faster than the submarines can sink them."),
    opt("Tanks, aircraft and trucks first", 45, fx("yard", add=0.5), fx("industry", add=0.18), after="Willow Run builds a bomber every hour."),
    opt("Help the Allies first", 10, fx("yard", add=0.45), fx("industry", add=0.10), {"do": "aid", "to": "GBR", "supply": 900, "manpower": 0}, {"do": "aid", "to": "SOV", "supply": 700, "manpower": 0}, after="Studebaker trucks appear in front of Moscow."),
], chain=True, when=[has("usa_in")])

ev("usa_aid_russia", "USA", "Boots, trucks and Spam", """
General Zhukov's armies walk, and the German armies do too, but we can build enough trucks for one of them. The Soviet purchasing commission in Washington has a very long list.""", [
    opt("Extend Lend-Lease to the Soviet Union", 95, {"do": "aid", "to": "SOV", "supply": 700, "manpower": 0}, fx("industry", add=0.04), after="Trucks, boots, radios, rails and canned meat go to Persia, Murmansk and Vladivostok."),
    opt("Our own army first", 5, supply(800), after="Moscow says thank you for the good wishes."),
], frm=week(1941, 11, 1), to=week(1943, 6, 1), when=[has("lend_lease"), war("SOV", "DEU"), alive("SOV")])

ev("chi_allies", "CHI", "No longer alone", """
Japan has attacked the Western powers. China has fought alone for four and a half years, and now there are allies with fleets and factories.
Chiang Kai-shek declares war on Japan formally, which nobody had done until now, and on Germany and Italy as well.""", [
    opt("Join the Allies", 98, fx("enter", to="ALLIES"), fx("enter", of="CCP", to="ALLIES"), support(12), supply(600), after="American volunteers with shark teeth on their aircraft arrive in Kunming."),
    opt("Keep a separate war", 2, support(4), after="Chungking keeps its distance."),
], chain=True, when=[bloc("CHI", "CHINA"), war("CHI", "JPN")])

ev("tha_choice", "THA", "Troops on the beach", """
Japanese troops have landed along our southern coast and stand at the border of Indochina. They want to march through to Malaya and Burma.
Prime Minister Phibun has a few hours. Our army has fought since the morning, and the British are far away.""", [
    opt("Join Japan", 90, fx("enter", to="SPHERE"), stability(-3), supply(500), after="The ambassador in Washington refuses to hand over the declaration of war and founds the Free Thai Movement."),
    opt("Resist", 10, fx("wars", a="JPN", b="THA"), support(20), after="Thailand fights."),
], chain=True, when=[bloc("THA", ""), peace("THA", "JPN")])

ev("americas_join", "BRA", "The Americas at war", """
The United States is at war and asks its neighbours to stand with it. German submarines have started to sink ships off our own coast.
President Vargas has kept friends on both sides so far, and he wants a steel mill for giving that up.""", [
    opt("Break with the Axis and take the steel mill", 92, fx("enter", to="ALLIES"), fx("industry", add=0.12), fx("fleet", of="USA", add=1), after="American aircraft fly from Natal to Africa. Brazil will send 25,000 men to Italy."),
    opt("Stay neutral", 8, stability(2), after="Brazil sells rubber and waits."),
], chain=True, when=[bloc("BRA", ""), has("usa_in")])

ev("mex_joins", "MEX", "The tankers", """
German submarines have sunk the tankers Potrero del Llano and Faja de Oro. The country has not forgotten its quarrels with Washington, but this time it was somebody else.""", [
    opt("Declare war", 90, fx("enter", to="ALLIES"), support(8), after="Fighter pilots of the Aztec Eagles start their training in Texas."),
    opt("Send a protest", 10, stability(2), after="Berlin does not answer."),
], frm=week(1942, 5, 4), to=week(1943, 6, 1), when=[bloc("MEX", ""), has("usa_in"), alive("DEU")])

ev("usa_doolittle", "USA", "Thirty seconds over Tokyo", """
Since December there has been nothing but bad news from the Pacific. Colonel Doolittle wants to fly sixteen army bombers from the deck of a carrier, drop a few bombs on Tokyo and land in China.
The damage will be small. It is meant for the people at home, and for the ones over there.""", [
    opt("Launch", 92, support(8), stability(-4, "JPN"), then("jpn_midway", 5), after="The President says that the aircraft came from Shangri-La."),
    opt("Too risky for the carriers", 8, fx("fleet", add=1), then("jpn_midway", 6), after="The Hornet stays with the fleet."),
], frm=week(1942, 4, 2), to=week(1942, 10, 1), when=[war("USA", "JPN")])

ev("jpn_midway", "JPN", "Operation MI", """
American bombers over the capital are a disgrace. Admiral Yamamoto wants to take the atoll of Midway, because the American carriers will have to come and defend it.
Then the fleet could destroy the last ships that stand between us and Hawaii. The code has not been changed for months.""", [
    opt("Attack Midway", 86, odds=[
        (0.72, "The Americans have read our messages. In five minutes three carriers are on fire, and the fourth follows in the evening.", fx("fleet", add=-15), fx("fleet", of="USA", add=-4), support(8, "USA"), support(-5), flag("midway")),
        (0.28, "The American carriers are found first. The Yorktown, the Enterprise and the Hornet go down, and the flag of the Rising Sun flies over the atoll.", fx("fleet", of="USA", add=-16), fx("fleet", add=-3), fx("cede", regions=["midway"], to="JPN"), support(6))]),
    opt("Hold what we have", 14, stability(2), fx("fleet", add=1), after="The fleet goes into the harbour of Truk and waits."),
], chain=True, when=[war("JPN", "USA"), holds("midway", "USA")])

ev("sov_227", "SOV", "Not one step back", """
The Germans have crossed the Don and are on their way to the Volga and the oil of the Caucasus. Whole units have left their positions. Order No. 227 says that there is no more land to give:
whoever retreats without an order will be shot or sent to a penal battalion.""", [
    opt("Read the order to every unit", 80, support(12), stability(-5), fx("shock", of="SOV", add=0.2, in_=["SOV"]), fx("armies", n=5, kind="big", regions=["stalingrad", "uryupinsk", "saratov", "astrakhan", "grozny"]), then("sov_uranus", 16), after="The line at the Volga gets harder every day."),
    opt("Trade land for time", 20, men(1200), fx("armies", n=6, kind="big", regions=["saratov", "tambov", "kuibyshev", "moscow"]), then("sov_uranus", 16), after="The armies withdraw in order and the reserves gather behind the Volga."),
], frm=week(1942, 7, 4), to=week(1943, 3, 1), when=[war("SOV", "DEU"), share("SOV", "<", 0.9)])

ev("ind_quit", "IND", "Quit India", """
Gandhi calls on the British to leave India now, with three words for every Indian: do or die. More than a million Indian volunteers are under arms, from Libya to Bengal, and the Japanese stand at the border of Assam.""", [
    opt("Arrest the leaders of Congress", 75, stability(-12), support(-5), after="Gandhi, Nehru and a hundred thousand others go to prison. Railways and telegraph lines are cut all over the Ganges plain."),
    opt("Promise independence after the war", 25, stability(5), support(6), after="The movement waits, and holds London to its word."),
], frm=week(1942, 8, 2), to=week(1943, 3, 1), when=[bloc("IND", "ALLIES"), war("IND", "JPN")])

ev("gbr_bombers", "GBR", "A thousand bombers", """
Air Marshal Harris wants to send everything that can fly over one German city in one night. He is convinced that bombers can win the war without a landing.
Others would rather see those aircraft hunt submarines over the Atlantic.""", [
    opt("Bomb Germany by night", 65, supply(-900), fx("industry", of="DEU", add=-0.09), stability(-4, "DEU"), after="1,047 aircraft fly to Cologne. The cathedral stands, and thousands of houses around it do not."),
    opt("Give the long-range bombers to the Navy", 35, fx("fleet", add=6), fx("fleet", of="DEU", add=-3), after="The gap in the middle of the Atlantic, where no aircraft could reach the submarines, closes."),
], frm=week(1942, 5, 4), to=week(1943, 6, 1), when=[war("GBR", "DEU")])

ev("deu_submarines", "DEU", "The grey wolves", """
Admiral Doenitz has never had more than a few dozen boats at sea. He asks for three hundred. With them he could cut Britain off from America, he says, and everything else would settle itself.
The steel would have to come from the tank factories.""", [
    opt("Build submarines", 60, supply(-1200), fx("yard", add=0.3), fx("fleet", add=6), after="The wolf packs grow. The crews call it the happy time."),
    opt("The army needs the steel", 40, supply(600), after="Doenitz has to make do with what he has."),
], frm=week(1940, 10, 1), to=week(1941, 5, 1), when=[war("DEU", "GBR")])

ev("gbr_enigma", "GBR", "Hut 6 and Hut 8", """
Mathematicians, chess players and people who are good at crossword puzzles work in the huts of Bletchley Park. With what the Polish cipher bureau gave us before the war, and with books taken from a sinking submarine,
they can now read the orders of the German submarines. They write to the Prime Minister that they do not have enough typists.""", [
    opt("Give them everything they want, today", 95, fx("fleet", add=5), fx("fleet", of="DEU", add=-2), {"do": "politics", "key": "intel", "add": 0.15, "turns": 60}, after="Convoys take detours around wolf packs, and nobody outside a small circle knows why."),
    opt("Through the usual channels", 5, fx("fleet", add=2), after="The typists arrive after a few months."),
], frm=week(1941, 10, 4), to=week(1942, 6, 1), when=[war("GBR", "DEU")])

ev("deu_black_may", "DEU", "Black May", """
Forty-one submarines did not come back this month. Allied aircraft find them at night and in fog with a radar that our receivers do not hear. Doenitz's own son was on one of the boats.""", [
    opt("Pull the boats out of the North Atlantic", 85, fx("fleet", add=-5), fx("yard", add=-0.1), support(-3), after="The Admiral will write in his memoirs that this was when the Battle of the Atlantic was lost."),
    opt("Fight on", 15, fx("fleet", add=-8), fx("fleet", of="GBR", add=-2), after="The boats keep leaving Brest and Lorient. Fewer and fewer return."),
], frm=week(1943, 5, 3), to=week(1944, 1, 1), when=[war("DEU", "USA"), war("DEU", "GBR")])

ev("usa_torch", "USA", "Operation Torch", """
Stalin wants a second front, and the army is not ready for France. French Africa is held by Vichy troops who might not shoot at Americans.
An army that lands in Morocco and Algeria would stand behind Rommel's back.""", [
    opt("Land in Morocco and Algeria", 95, fx("torch"), fx("armies", n=4, kind="arm", regions=["algiers", "oran", "constantine", "casablanca"]), fx("armies", of="GBR", n=1, kind="inf", regions=["algiers", "constantine"]),
        fx("armies", of="DEU", n=2, kind="mot", regions=["tunis", "sfax"]), support(5), then("fra_africa", 2),
        after="After three days Admiral Darlan orders a ceasefire. German troops land in Tunis and march into the south of France, and the French fleet scuttles itself at Toulon."),
    opt("Prepare for France instead", 5, men(600), after="The divisions stay in training camps in England."),
], frm=week(1942, 11, 2), to=week(1943, 12, 1), when=[has("usa_in"), alive("VIC"), war("USA", "DEU"), holds("algiers", "VIC")])

ev("fra_africa", "FRA", "France at war again", """
Algiers is free. General Giraud commands the old army of Africa, and General de Gaulle in London speaks for everyone who never gave up. They cannot stand each other.
250,000 men want to go home, by way of Italy and Provence, with weapons in their hands.""", [
    opt("De Gaulle", 88, fx("head", name="Charles de Gaulle", title="Head of Free France"), support(25), fx("armies", n=3, kind="inf", regions=["algiers", "constantine", "oran"]), men(800), after="He shakes Giraud's hand in front of the cameras, once."),
    opt("Giraud", 12, fx("head", name="Henri Giraud", title="High Commissioner"), support(10), fx("armies", n=4, kind="inf", regions=["algiers", "constantine", "oran"]), men(600), after="The Americans are pleased. The Resistance is not."),
], chain=True, when=[war("FRA", "DEU")])

ev("deu_total_war", "DEU", "Do you want total war?", """
The Sixth Army is lost. In the Berlin Sportpalast Goebbels asks a chosen audience ten questions, and it roars yes to every one of them. Albert Speer has a more sober plan:
fewer types, longer shifts, and women in the factories.""", [
    opt("Speer's plan", 85, {"do": "posture", "to": "war"}, fx("industry", add=0.18), stability(-4), men(900), after="Production rises while the bombs fall, and millions of forced labourers from all over Europe pay for it."),
    opt("Spare the people", 15, stability(3), after="The shops stay open, and the fronts wait for guns."),
], frm=week(1943, 2, 3), to=week(1944, 6, 1), when=[war("DEU", "SOV")])

ev("sov_summer", "SOV", "The Red Army of 1943", """
The factories behind the Urals now build twice as many tanks as the Germans. The officers have learned their trade in the hardest school there is.
The high command can choose: wait for the German summer attack in deep trenches, or strike first.""", [
    opt("Dig in and wait for them", 60, fx("industry", add=0.10), fx("edge", mult=1.05, turns=400, why="Two years of war have taught them"), men(1500), fx("armies", n=8, kind="big", regions=["voronezh", "lipetsk", "orel", "kursk", "tula", "tambov", "stalingrad"]), {"do": "fort", "region": "kursk", "add": 1}, after="A million mines go into the ground."),
    opt("Strike first", 40, fx("industry", add=0.10), fx("edge", mult=1.05, turns=400, why="Two years of war have taught them"), men(1200), fx("armies", n=8, kind="arm", regions=["voronezh", "lipetsk", "orel", "tula", "stalingrad", "moscow"]), after="The armoured armies roll west."),
], frm=week(1943, 4, 1), to=week(1944, 1, 1), when=[war("SOV", "DEU"), alive("SOV")])

ev("sov_1944", "SOV", "Ten blows", """
The Red Army has more men, more guns and more tanks than ever before, and 200,000 American trucks to move them. Stalin wants one great offensive after the other, from the Arctic to the Black Sea,
so that the Germans never have time to move their reserves.""", [
    opt("Prepare Operation Bagration", 100, men(1800), fx("industry", add=0.08), fx("armies", n=8, kind="arm", regions=["smolensk", "gomel", "vitebsk", "velikiye_luki", "kiev", "bryansk", "kaluga", "moscow"]), fx("shock", of="DEU", add=-0.2, in_=["SOV", "POL"]), fx("edge", mult=1.1, turns=400, why="More of everything"), fx("edge", of="DEU", mult=0.88, turns=400, in_=["SOV", "POL", "ROU", "HUN", "EST", "LVA", "LTU"], why="The reserves are gone"), after="The trains run only at night, and all the radios are silent."),
], frm=week(1944, 1, 1), to=week(1945, 1, 1), when=[war("SOV", "DEU"), alive("SOV")])

ev("ita_grand_council", "ITA", "The Grand Council", """
Africa is lost and the Allies are on Italian soil. In the night the Grand Council of Fascism voted against its own leader, and the King has asked Mussolini to come to the Villa Savoia.
An ambulance with carabinieri is waiting behind the house. Marshal Badoglio could form a new government and ask the Allies for an armistice. The Germans would call it treason.""", [
    opt("Arrest Mussolini and sign an armistice", 90, fx("head", name="Pietro Badoglio", title="Prime Minister"), fx("switch", by="GBR"), after="People dance in the streets because they think that the war is over. The Germans march in from the north the next morning."),
    opt("Fight on at Germany's side", 10, stability(-15), support(-10), fx("armies", of="DEU", n=3, kind="inf", regions=["rome", "naples", "bologna"]), after="More German divisions cross the Brenner."),
], frm=week(1943, 3, 1), when=[bloc("ITA", "AXIS"), war("ITA", "GBR"), dead("VIC"), share("ITA", "<", 0.98), either(holds("tripoli", "GBR"), holds("tripoli", "USA"), holds("tripoli", "FRA"))])

ev("second_front", "USA", "The second front", """
At Tehran the President and the Prime Minister gave Stalin their word: in the spring of 1944 the Allies will land in France. General Eisenhower takes command in London.
Three quarters of a million Americans already live in Britain, and people joke that only the barrage balloons keep the island from sinking.""", [
    opt("France in 1944", 96, flag("second_front"), fx("fleet", add=4), fx("armies", n=6, kind="inf", regions=["southampton", "plymouth", "bristol", "kent"]), fx("armies", of="GBR", n=3, kind="inf", regions=["southampton", "london", "kent"]),
        then("overlord", 25), after="Two artificial harbours are being built, and nobody is allowed to say what they are for."),
    opt("Through Italy and the Balkans", 4, flag("second_front"), fx("armies", n=5, kind="inf", regions=["naples", "palermo", "tunis", "algiers"]), after="Churchill is satisfied and Stalin is not."),
], frm=week(1943, 12, 1), to=week(1944, 12, 1), when=[has("usa_in"), war("USA", "DEU"), alive("GBR"), either(holds("paris", "DEU"), dead("FRA"), holds("lille", "DEU"))])

ev("overlord", "USA", "Tomorrow, or in two weeks", """
The meteorologist promises a gap of thirty-six hours in the storm. 156,000 men wait on the ships and the airfields, and many have been seasick for a day. If they do not go tonight, the tide will not be right again for two weeks.
The Germans believe that an army under General Patton will land at Calais. General Eisenhower has a note in his pocket that takes all the blame, in case it fails.""", [
    opt("Normandy, tomorrow", 82, fx("ashore", of="USA", regions=["cherbourg", "normandy"], kind="inf"), fx("ashore", of="GBR", regions=["normandy"], kind="arm"), fx("ashore", of="CAN", regions=["normandy"], kind="inf"),
        fx("shock", of="DEU", add=-0.35, in_=["FRA", "BEL"]), fx("edge", of="DEU", mult=0.75, turns=14, in_=["FRA", "BEL", "NLD", "LUX"], why="No aircraft, no fuel, and orders not to retreat"), fx("armies", of="USA", n=5, kind="arm", regions=["normandy", "cherbourg", "southampton"]), fx("armies", of="GBR", n=2, kind="arm", regions=["normandy", "southampton"]), support(8), flag("overlord"), then("dragoon", 10),
        after="Five beaches, seven thousand ships, and a first day that costs more than four thousand Allied dead. In the evening they are ashore."),
    opt("The shortest way: Calais", 10, fx("ashore", of="USA", regions=["lille"], kind="inf"), fx("ashore", of="GBR", regions=["lille"], kind="arm"), fx("shock", of="DEU", add=-0.15, in_=["FRA", "BEL"]),
        fx("armies", of="USA", n=5, kind="arm", regions=["lille", "kent"]), fx("armies", of="GBR", n=2, kind="arm", regions=["lille", "kent"]), flag("overlord"), after="The strongest part of the Atlantic Wall opens fire."),
    opt("Wait two weeks", 8, then("overlord_2", 2), after="In two weeks the worst storm in forty years will come over the Channel."),
], chain=True, when=[war("USA", "DEU"), alive("GBR")])

ev("overlord_2", "USA", "The second chance", """
The storm has wrecked eight hundred small craft along the coast. The men have been in their closed camps for a month and the secret will not keep for ever.""", [
    opt("Go now", 100, fx("ashore", of="USA", regions=["cherbourg", "normandy"], kind="inf"), fx("ashore", of="GBR", regions=["normandy"], kind="arm"), fx("shock", of="DEU", add=-0.2, in_=["FRA", "BEL"]), fx("edge", of="DEU", mult=0.8, turns=14, in_=["FRA", "BEL", "NLD", "LUX"], why="No aircraft, no fuel, and orders not to retreat"),
        fx("armies", of="USA", n=4, kind="arm", regions=["normandy", "cherbourg", "southampton"]), fx("armies", of="GBR", n=2, kind="arm", regions=["normandy", "southampton"]), flag("overlord"), then("dragoon", 9), after="The sea is still rough when the ramps go down."),
], chain=True, when=[war("USA", "DEU"), alive("GBR")])

ev("dragoon", "USA", "The south of France", """
The front in Normandy has been broken open and the Germans are pulling troops out of the south. A landing in Provence would give us Marseille, the biggest harbour of France, and the French army from Africa would come home.""", [
    opt("Land in Provence", 90, fx("ashore", of="USA", regions=["marseille", "nice"], kind="inf"), fx("armies", of="FRA", n=4, kind="inf", regions=["marseille", "nice", "algiers"]), fx("shock", of="DEU", add=-0.15, in_=["FRA"]), after="Within four weeks the two armies meet north of Dijon."),
    opt("Keep the ships for the Channel", 10, supply(800), after="The supplies go over the beaches of Normandy."),
], chain=True, when=[war("USA", "DEU"), either(holds("marseille", "DEU"), holds("marseille", "VIC"))])

ev("jpn_ichigo", "JPN", "Operation Ichi-Go", """
American bombers fly from airfields in southern China and sink our ships off the coast. The army wants to roll up the whole front from the Yellow River to the border of Indochina,
with half a million men, the greatest offensive in its history.""", [
    opt("Open the road to the south", 85, *[fx("wake", a="JPN", b=x) for x in ("CHI", "CCP")], supply(1500), fx("armies", n=5, kind="inf", regions=["wuhan", "nanchang", "kaifeng", "canton"]), fx("shock", of="CHI", add=-0.25), fx("edge", mult=1.25, turns=30, in_=["CHI"], why="The last great offensive"), fx("edge", of="CHI", mult=0.75, turns=24, why="Seven years of war"),
        after="The Chinese armies in Honan collapse in three weeks. The Americans lose their airfields, and the front in the Pacific gets no help."),
    opt("The islands need the troops more", 15, *[fx("quiet", a="JPN", b=x, turns=60) for x in ("CHI", "CCP")], fx("armies", n=4, kind="inf", regions=["saipan", "manila", "okinawa", "takao"]), after="Whole divisions board ships in Shanghai. Not all of them arrive."),
], frm=week(1944, 4, 3), to=week(1945, 2, 1), when=[war("JPN", "CHI"), alive("CHI")])

ev("deu_july_plot", "DEU", "A briefcase under the table", """
Colonel Stauffenberg has carried a bomb into the headquarters in East Prussia and left the room for a telephone call. In Berlin officers with sealed orders are waiting for one word.
They want to end the war in the west and arrest the SS before Germany is a field of ruins.""", [
    opt("The heavy table saves Hitler", 88, stability(-10), support(-4), fx("shock", of="DEU", add=-0.08), after="Stauffenberg is shot that night in the yard of the Bendlerblock. Thousands are arrested, and almost two hundred are executed."),
    opt("The bomb does its work", 12, stability(-18), fx("head", name="Ludwig Beck", title="Regent"), flag("valkyrie"), then("deu_terms", 2), after="The guard battalion occupies the ministries. A new government speaks on the radio in the night."),
], frm=week(1944, 7, 3), to=week(1945, 2, 1), when=[war("DEU", "SOV"), war("DEU", "GBR"), either(share("DEU", "<", 1.0), has("overlord"))])

ev("deu_terms", "DEU", "Unconditional", """
The new government has asked London and Washington for terms. The answer is the same that Roosevelt gave at Casablanca: unconditional surrender, to all the Allies, the Soviet Union included.
General Beck looks at the maps, and at the reports about what was done in the camps in the east.""", [
    opt("Surrender", 90, fx("fall", by="GBR"), after="The war in Europe is over, nine months and millions of lives earlier."),
    opt("Hold the line and wait for a better answer", 10, stability(-10), support(-10), after="Nobody offers anything better."),
], chain=True, when=[war("DEU", "GBR")])

ev("deu_v_weapons", "DEU", "The V-1", """
Pilotless aircraft with a ton of explosives stand ready on ramps along the French coast. A rocket that flies faster than sound will follow in the autumn. Tens of thousands of prisoners work underground on both of them, and many do not survive it.""", [
    opt("Fire at London", 80, supply(-500), stability(-5, "GBR"), support(3, "GBR"), after="Londoners learn to listen: as long as the engine drones, it is not for you."),
    opt("Fire at the invasion harbours", 20, supply(-500), supply(-900, "GBR"), after="Antwerp and Portsmouth are hit day after day."),
], frm=week(1944, 6, 2), to=week(1945, 2, 1), when=[war("DEU", "GBR"), either(holds("lille"), holds("brabant"), holds("amsterdam"))])

ev("rou_michael", "ROU", "The King's coup", """
The Red Army has broken through and the Germans fight for our oil fields, not for us. The King is twenty-two years old. He has invited Marshal Antonescu to the palace and will ask him to sign an armistice today.
If the Marshal refuses, a safe behind the study door is big enough for two people. Until now it has held the stamp collection of King Carol, his father.""", [
    opt("Arrest Antonescu and change sides", 90, fx("switch", by="SOV"), support(10), after="The Romanian army turns its guns around. Germany loses its oil and an entire army."),
    opt("Stay with Germany", 10, stability(-15), after="The King says nothing more, and the Marshal goes back to the front."),
], frm=week(1943, 6, 1), when=[bloc("ROU", "AXIS"), war("ROU", "SOV"), either(share("ROU", "<", 0.98), holds("chisinau", "SOV"), holds("iasi", "SOV")), either(holds("odessa", "SOV"), holds("iasi", "SOV"))], chance=0.4)

ev("bgr_switch", "BGR", "One day at war with everyone", """
The Red Army stands on the Danube. We never declared war on the Soviet Union, but that will not stop it. Partisans of the Fatherland Front are ready to take over in Sofia.""", [
    opt("Change sides", 93, fx("switch", by="SOV"), after="For a few hours Bulgaria is at war with Germany, Britain, the United States and the Soviet Union at the same time."),
    opt("Hold the mountains", 7, stability(-12), after="The army goes into its positions."),
], frm=week(1944, 3, 1), when=[bloc("BGR", "AXIS"), alive("DEU"), either(bloc("ROU", "COMINTERN"), dead("ROU"), holds("bucharest", "SOV"))], chance=0.5)

ev("fin_armistice", "FIN", "Mannerheim's last task", """
The great Soviet offensive has been stopped, for the moment, and everyone knows that Germany has lost. Parliament has made the old Marshal President, because only he can end this war.
Moscow wants the border of 1940, Petsamo, and the German troops out of Lapland.""", [
    opt("Sign the armistice", 94, fx("return", of="FIN", frm=["SOV"]), fx("cede", regions=["viipuri", "sortavala", "petsamo"], to="SOV", for_good=True), fx("return", of="SOV", frm=["FIN"]), fx("leave"), fx("truce", a="FIN", b="SOV", turns=400), stability(5),
        after="The third war begins, against the Germans in the north, and they burn Rovaniemi behind them. Finland has lost a tenth of its land and kept its freedom."),
    opt("Fight on", 6, support(-10), after="The guns along the Vuoksi do not fall silent."),
], frm=week(1944, 2, 1), when=[war("FIN", "SOV"), bloc("FIN", "AXIS"), either(holds("viipuri", "SOV"), holds("petrozavodsk", "SOV"), week(1944, 9, 1) and {"turn": week(1944, 9, 1)}), either(share("SOV", ">=", 0.93), has("overlord"))], chance=0.5)

ev("hun_szalasi", "HUN", "Budapest", """
Regent Horthy has announced on the radio that he asked Moscow for an armistice. A German commando has kidnapped his son, and the Arrow Cross is ready to take over.
The Red Army is on the Hungarian plain.""", [
    opt("Horthy gives in, the Arrow Cross rules", 80, stability(-15), fx("head", name="Ferenc Szalasi", title="Leader of the Nation"), men(300), after="Budapest becomes a fortress. The Arrow Cross shoots thousands of Jews on the bank of the Danube and drives tens of thousands on foot towards Austria. Swedish and Swiss diplomats hand out as many passports as they can print."),
    opt("The army follows the Regent", 20, fx("switch", by="SOV"), after="Hungarian regiments open their lines to the Russians."),
], frm=week(1944, 6, 1), when=[bloc("HUN", "AXIS"), war("HUN", "SOV"), alive("DEU"), either(share("HUN", "<", 0.99), dead("ROU"), bloc("ROU", "COMINTERN"))], chance=0.4)

ev("deu_volkssturm", "DEU", "The last levy", """
Every man between sixteen and sixty is to defend the Reich with an armband and an anti-tank rocket. The front has reached German soil.
Speer writes a memorandum that says the war is lost. Hitler does not read it.""", [
    opt("Call up the Volkssturm", 88, fx("armies", n=6, kind="mil", regions=["konigsberg", "allenstein", "posen_march", "brandenburg", "breslau", "ruhr", "rhineland", "frankfurt"]), stability(-10), support(-6), after="Boys and grandfathers dig anti-tank ditches in the rain."),
    opt("Send the boys home", 12, stability(4), after="Some of them will live to be ninety."),
], frm=week(1944, 9, 4), when=[war("DEU", "SOV"), share("DEU", "<", 0.97)])

ev("usa_leyte", "USA", "I shall return", """
Admiral King wants to go straight to Formosa. General MacArthur promised the Filipinos in 1942 that he would come back, and he does not intend to be a man who breaks his word.
The Japanese fleet will throw everything it has left at the landing, whichever it is.""", [
    opt("The Philippines", 85, fx("fleet", of="JPN", add=-14), fx("fleet", add=-3), fx("ashore", of="USA", regions=["leyte"], kind="inf"), fx("armies", n=3, kind="inf", regions=["leyte"]), after="In the Gulf of Leyte the greatest naval battle in history ends the Imperial Navy as a fighting force. The first kamikaze pilots hit American carriers."),
    opt("Formosa", 15, fx("fleet", of="JPN", add=-10), fx("fleet", add=-3), fx("ashore", of="USA", regions=["takao"], kind="inf"), fx("armies", n=3, kind="inf", regions=["takao"]), after="The road from the Indies to Japan is cut."),
], frm=week(1944, 10, 3), to=week(1945, 8, 1), when=[war("USA", "JPN"), holds("leyte", "JPN"), alive("JPN")])

ev("usa_iwo_jima", "USA", "Eight square miles of ash", """
The bombers that fly from the Marianas to Japan need a place to land halfway. 21,000 Japanese sit in caves and tunnels all over the island, and each has orders to kill ten Americans before he dies.""", [
    opt("Take Iwo Jima and Okinawa", 85, men(-300), fx("ashore", of="USA", regions=["iwo_jima", "okinawa"], kind="inf"), fx("armies", n=2, kind="inf", regions=["okinawa", "iwo_jima"]), fx("fleet", add=-4), fx("industry", of="JPN", add=-0.2), after="Six marines raise a flag on Mount Suribachi. The battle goes on for another month."),
    opt("Starve them out", 15, fx("industry", of="JPN", add=-0.12), after="Submarines and mines close the last harbours of Japan."),
], frm=week(1945, 2, 3), to=week(1945, 8, 1), when=[war("USA", "JPN"), holds("iwo_jima", "JPN"), either(holds("saipan", "USA"), holds("leyte", "USA"), holds("manila", "USA"))])

ev("usa_truman", "USA", "Vice President for eighty-two days", """
Franklin Roosevelt has died in Warm Springs. Harry Truman asks the widow whether there is anything he can do for her. She answers: "Is there anything we can do for you? You are the one in trouble now."
Only after his oath is he told about the work in New Mexico.""", [
    opt("Carry on", 100, fx("head", name="Harry S. Truman", title="President"), support(4), after="In Berlin a few people believe for a day that a miracle has happened."),
], frm=week(1945, 4, 2), to=week(1945, 12, 1), when=[bloc("USA", "ALLIES")])

ev("gbr_camps", "GBR", "The gates of Bergen-Belsen", """
British soldiers have opened a camp on the heath north of Hanover. There are 60,000 people behind the wire, starving and sick with typhus, and thousands of dead lie unburied between the huts.
The Red Army found Auschwitz in January. Six million Jews have been murdered, and millions of others with them: Soviet prisoners of war, Poles, Sinti and Roma, disabled people and opponents of the regime.""", [
    opt("Send doctors, food and cameras", 100, supply(-150), support(5), after="Richard Dimbleby's report is so terrible that the BBC does not want to believe it at first. The world must know, and remember."),
], frm=week(1945, 4, 3), to=week(1946, 12, 1), when=[either(holds("hanover", "GBR"), holds("hanover", "USA"), dead("DEU"))])

ev("sov_manchuria", "SOV", "Three months after Berlin", """
Stalin promised it at Yalta: three months after Germany's defeat the Red Army will attack Japan. A million and a half men stand ready, about half of them brought across Siberia by train.
In Manchuria stands what is left of the Kwantung Army, most of it on paper.""", [
    opt("March into Manchuria", 95, fx("wars", a="SOV", b="JPN"), fx("wars", a="SOV", b="MAN"), fx("armies", n=6, kind="arm", regions=["vladivostok", "khabarovsk", "chita", "blagoveshchensk"]), fx("shock", of="JPN", add=-0.3, in_=["MAN", "KOR", "CHI"]), fx("shock", of="MAN", add=-0.4), after="The tanks come over the mountains of the Greater Khingan, where nobody expected them."),
    opt("Let the Americans finish it", 5, stability(3), after="The trains bring the soldiers home."),
], frm=week(1945, 8, 2), when=[dead("DEU"), peace("SOV", "JPN"), war("JPN", "USA"), alive("JPN")])

ev("usa_atomic_bomb", "USA", "The work in New Mexico", """
The test in the desert turned the sand to glass. There are two more bombs. The army fears hundreds of thousands of dead and wounded if it has to land in Japan, and the Japanese government does not answer the call for surrender.
Some of the scientists who built the bomb have signed a petition to the President: Japan should first hear the terms and have the chance to surrender.""", [
    opt("Use it", 72, fx("fall", of="JPN", by="USA"), then("vj_day"), after="Hiroshima on 6 August, Nagasaki on 9 August. More than a hundred thousand people die, almost all of them civilians, and many more in the years after. On 15 August the Japanese hear the voice of their Emperor for the first time."),
    opt("Show it to them over the open sea", 14, odds=[
        (0.5, "Observers from five countries see the flash on the horizon. A week later the Emperor decides against his generals.", fx("fall", of="JPN", by="USA"), then("vj_day")),
        (0.5, "The generals in Tokyo call it a trick.", stability(-15, "JPN"), support(-15, "JPN"))]),
    opt("Blockade and bombers will do it", 14, fx("industry", of="JPN", add=-0.2), stability(-15, "JPN"), after="The war goes on through the autumn."),
], frm=week(1945, 8, 1), when=[war("USA", "JPN"), alive("JPN"), bloc("USA", "ALLIES")])

ev("vj_day", "USA", "The guns fall silent", """
On the deck of the Missouri in Tokyo Bay the Japanese delegation signs the surrender. It takes twenty-three minutes. More than sixty million people have died since September 1939.
In San Francisco fifty nations have signed the charter of the United Nations.""", [
    opt("Bring the boys home", 100, stability(10), {"do": "posture", "to": "peace"}, after="The troopships cross the Pacific in the other direction."),
], chain=True)

ev("gbr_attlee", "GBR", "The soldiers' vote", """
Germany is beaten and Britain has voted for the first time in ten years. The man who won the war stands before the results: a landslide for Labour.
The soldiers who voted in Italy, Germany and Burma want houses, work and doctors.""", [
    opt("Clement Attlee", 90, fx("head", name="Clement Attlee", title="Prime Minister"), stability(8), after="Churchill's wife says that it may be a blessing in disguise. He answers that it is very well disguised."),
    opt("A second term for Churchill", 10, stability(-3), support(4), after="The Conservatives keep a thin majority."),
], frm=week(1945, 7, 4), to=week(1946, 12, 1), when=[dead("DEU")])

ev("tur_joins", "TUR", "A seat in San Francisco", """
Turkey has kept out of the war for five and a half years, sold chromium to Germany and accepted weapons from Britain. Only countries that are at war with Germany will be invited to found the United Nations.""", [
    opt("Declare war at the last minute", 90, fx("enter", to="ALLIES"), stability(3), after="Not a single Turkish soldier has to fight."),
    opt("Stay neutral to the end", 10, stability(4), after="Ankara stays on good terms with everybody who is left."),
], frm=week(1945, 2, 4), to=week(1945, 8, 1), when=[bloc("TUR", ""), alive("DEU"), share("DEU", "<", 0.9)])

ev("deu_blue", "DEU", "Case Blue", """
The army in the east has survived the winter, but it has lost a million men and there are only reserves for one offensive on one half of the front. Without the oil of the Caucasus, Hitler says, he must end the war.
Two goals are on the table, Stalingrad and the oil fields, and the plan was to take one after the other. Now he wants both at once.""", [
    opt("To the Volga and to the Caucasus", 82, fx("edge", mult=1.25, turns=16, in_=["SOV"], why="Case Blue"), fx("edge", of="SOV", mult=0.8, turns=14, why="The reserves stand in front of Moscow"), fx("shock", of="SOV", add=-0.25, in_=["SOV"]), supply(2200),
        after="The steppe is empty to the horizon, and the columns drive east through clouds of dust. The distance between the two army groups grows every day."),
    opt("Moscow, once more", 12, fx("edge", mult=1.15, turns=12, in_=["SOV"], why="The second march on Moscow"), supply(2200), after="Exactly where Stalin expects it."),
    opt("Hold and build tanks", 6, fx("industry", add=0.05), men(500), after="The generals build a line from Leningrad to the Black Sea, and behind it a second one."),
], frm=week(1942, 6, 4), to=week(1942, 9, 1), when=[war("DEU", "SOV"), alive("SOV")])

ev("sov_uranus", "SOV", "Operation Uranus", """
The Germans are fighting for single staircases in Stalingrad. Their long flanks on the Don are held by Romanians, Italians and Hungarians with horses and old guns.
Zhukov and Vasilevsky have gathered a million men behind the river without the Germans noticing. It must happen before the city falls, and as soon as the ground is frozen hard.""", [
    opt("Attack the flanks", 94, fx("edge", mult=1.15, turns=14, why="Operation Uranus"), fx("edge", of="DEU", mult=0.75, turns=14, in_=["SOV"], why="An army encircled"), fx("edge", of="ROU", mult=0.5, turns=40, in_=["SOV"], why="Overrun on the Don"),
        fx("edge", of="ITA", mult=0.5, turns=40, in_=["SOV"], why="Overrun on the Don"), fx("edge", of="HUN", mult=0.5, turns=40, in_=["SOV"], why="Overrun on the Don"), fx("shock", of="DEU", add=-0.3, in_=["SOV"]), fx("armies", n=4, kind="arm", regions=["saratov", "uryupinsk", "tambov", "voronezh"]), support(12),
        after="After four days the spearheads meet at Kalach. Of the 91,000 men who surrender there in the end, about 6,000 will see their homes again."),
    opt("Relieve the city from the front", 6, fx("edge", mult=1.1, turns=10, why="Everything for Stalingrad"), fx("armies", n=4, kind="big", regions=["stalingrad", "saratov"]), support(6), after="It becomes a battle of attrition over every factory hall."),
], chain=True, when=[war("SOV", "DEU"), alive("SOV")])

ev("usa_watchtower", "USA", "Operation Shoestring", """
The Japanese are building an airfield on an island that nobody has heard of. From Guadalcanal their bombers could cut the way to Australia. The marines could land in five weeks,
with half of their ammunition and hardly any maps. They already call the plan Operation Shoestring.""", [
    opt("Land on Guadalcanal", 92, fx("ashore", of="USA", regions=["guadalcanal"], kind="inf"), fx("fleet", add=-5), fx("fleet", of="JPN", add=-6), fx("edge", of="JPN", mult=0.85, turns=400, why="Too many islands, too few ships"),
        after="The marines finish the airfield with Japanese road rollers. Six months later the last Japanese leave the island at night. They call it the island of death."),
    opt("Hold Australia first", 8, fx("armies", n=2, kind="inf", regions=["brisbane", "townsville"]), after="The airfield is finished, and the first bombers land on it."),
], frm=week(1942, 8, 2), to=week(1943, 6, 1), when=[war("USA", "JPN"), alive("JPN")])

ev("usa_pointblank", "USA", "The factories and the oil", """
The new long-range fighters can go with the bombers all the way to Berlin and back. General Spaatz wants to destroy the German aircraft factories and then the plants that make petrol out of coal.
Air Chief Marshal Harris would rather go on with the cities.""", [
    opt("Aircraft factories, then the oil", 82, supply(-800), fx("industry", of="DEU", add=-0.12), fx("edge", of="DEU", mult=0.88, turns=400, why="No petrol and no trained pilots"), after="In the last winter German tanks are pulled to the front by oxen, and pilots go into battle after forty hours in the air."),
    opt("Railways and bridges in France", 18, supply(-600), fx("edge", of="DEU", mult=0.75, turns=60, in_=["FRA", "BEL", "NLD"], why="Every bridge over the Seine is down"), after="Not one bridge over the Seine below Paris is left."),
], frm=week(1944, 2, 3), to=week(1944, 12, 1), when=[war("USA", "DEU"), alive("DEU")])

ev("gbr_husky", "GBR", "The man who never was", """
Off the coast of Spain fishermen found a dead British officer with a briefcase chained to his belt. The letters in it speak of landings in Greece and Sardinia, and they have already been read in Berlin.
There never was a Major Martin. The real target is Sicily, with 160,000 men, and the Germans have just moved a tank division to Greece.""", [
    opt("Land in Sicily", 94, fx("ashore", of="GBR", regions=["messina"], kind="inf"), fx("ashore", of="USA", regions=["palermo"], kind="inf"), fx("armies", of="GBR", n=2, kind="inf", regions=["messina", "malta", "tunis"]), fx("armies", of="USA", n=2, kind="arm", regions=["palermo", "tunis", "algiers"]),
        fx("edge", of="ITA", mult=0.45, turns=80, why="Nobody wants to die for the Duce any more"), after="Italian soldiers help to unload the landing craft. The Germans hold the slopes of Mount Etna for five weeks."),
    opt("Land in Sardinia", 6, fx("ashore", of="GBR", regions=["sardinia"], kind="inf"), fx("armies", of="USA", n=2, kind="inf", regions=["sardinia", "tunis", "algiers"]), fx("edge", of="ITA", mult=0.5, turns=80, why="Nobody wants to die for the Duce any more"), after="Rome is only one night away by ship."),
], frm=week(1943, 7, 1), to=week(1944, 6, 1), when=[has("usa_in"), war("GBR", "ITA"), alive("ITA"), either(holds("palermo", "ITA"), holds("messina", "ITA")), either(holds("tunis", "GBR"), holds("tunis", "USA"), holds("tunis", "FRA"), holds("tripoli", "GBR"), holds("tripoli", "FRA"), holds("tripoli", "USA"), holds("malta", "GBR"))])

ev("usa_marianas", "USA", "The Great Marianas Turkey Shoot", """
From Saipan the new Superfortresses could reach Tokyo. Every Japanese officer knows it, and nine carriers are on their way to stop the landing. Their pilots have had three months of training.
Ours have had two years, and a new fighter that was built to beat theirs.""", [
    opt("Land on Saipan and Guam", 94, fx("fleet", of="JPN", add=-12), fx("fleet", add=-1), fx("ashore", of="USA", regions=["saipan", "guam"], kind="inf"), fx("armies", n=2, kind="inf", regions=["saipan", "guam"]), fx("industry", of="JPN", add=-0.10),
        fx("edge", of="JPN", mult=0.85, turns=400, why="No pilots, no fuel, no food"), after="About three hundred and fifty Japanese aircraft fall into the sea on a single day. On Saipan hundreds of civilians jump from the cliffs, because they were told that the Americans would kill them. General Tojo resigns."),
    opt("Go round by New Guinea", 6, fx("fleet", of="JPN", add=-4), fx("armies", n=2, kind="inf", regions=["port_moresby", "milne_bay"]), after="General MacArthur is pleased."),
], frm=week(1944, 6, 3), to=week(1945, 6, 1), when=[war("USA", "JPN"), holds("saipan", "JPN")])

ev("deu_bulge", "DEU", "Watch on the Rhine", """
Hitler has collected a quarter of a million men and the last thousand tanks, not against the Russians, but for the Ardennes once more. The goal is Antwerp. The petrol lasts for half of the way, and the rest is to be captured.
Field Marshal Rundstedt says that he would go down on his knees and thank God if they got as far as the Meuse.""", [
    opt("Attack in the fog", 78, fx("edge", mult=1.3, turns=5, in_=["BEL", "LUX", "FRA", "NLD", "DEU"], why="Fog over the Ardennes"), fx("shock", of="USA", add=-0.25, in_=["BEL", "LUX", "FRA", "DEU"]), fx("armies", n=3, kind="pz", regions=["rhineland", "saar", "ruhr"]), men(-600),
        after="At Bastogne the American commander answers the demand for surrender with one word: Nuts! Two days before Christmas the sky clears and the fighter-bombers come."),
    opt("Send the tanks to the Vistula", 22, fx("armies", n=4, kind="pz", regions=["posen_march", "breslau", "warsaw", "upper_silesia"]), after="General Guderian gets his reserves for the first time in a year."),
], frm=week(1944, 12, 3), to=week(1945, 3, 1), when=[war("DEU", "USA"), has("overlord"), alive("DEU")])

ev("sov_arming", "SOV", "Three years, or two", """
The army has grown from two million men to more than four since 1939, and most of the officers have been in their posts for less than a year. Marshal Timoshenko has read the reports from Finland and from Poland
and wants new uniforms, new tanks and an end to the political commissars' orders.""", [
    opt("Rebuild the army", 95, flag("arming_SOV"), fx("industry", add=0.06), stability(-2), after="The first T-34 leaves the works in Kharkov. There are still far too few of them."),
    opt("Butter as well as guns", 5, stability(5), after="The people get a little more to eat, for one year."),
], frm=week(1940, 4, 3), to=week(1941, 4, 1), when=[peace("SOV", "DEU")])

ev("usa_two_ocean", "USA", "A navy for two oceans", """
France has fallen and Congress votes 316 to nothing for a navy that can fight in both oceans at once: eight carriers, seven battleships, a hundred and fifteen destroyers. In September the first peacetime draft in our history follows.""", [
    opt("Sign both", 95, fx("yard", add=0.22), flag("arming_USA"), men(400), fx("industry", add=0.04), after="The ships will be ready in 1943. The recruits drill with broomsticks until the rifles come."),
    opt("The ships, but no draft", 5, fx("yard", add=0.22), stability(3), after="Mothers send thankful letters to the White House."),
], frm=week(1940, 7, 3), to=week(1941, 6, 1), when=[peace("USA", "DEU"), peace("USA", "JPN")])
