"""Things that happen in any country at war: one picks its place by itself."""
from common import *

WARRING = [{"stat": "war_support", "op": ">=", "value": 0}]
for id, title, text, options, k in [
    ("any_bonds", "War bonds", """The treasury needs money and does not want to raise taxes again. Film stars and singers would tour the country and sell war bonds. People who lend the state their savings also want it to win.""", [
        opt("Send the stars on tour", 60, supply(450), stat("debt", 2), support(2), after="The halls are full, and there are queues at the bank counters too."),
        opt("Raise the taxes", 40, supply(650), stability(-4), after="The money comes in, together with a lot of letters.")], {}),
    ("any_scrap", "Pots and pans", """Schoolchildren are collecting scrap metal: pots, garden fences, the bell of the old school. The engineers say that most of it cannot be used. The teachers say that this is not the point.""", [
        opt("Praise the children", 70, support(4), stability(1), after="The mayor hands out badges."),
        opt("Take the church bells as well", 30, supply(400), stability(-3), after="It is quiet on Sundays now.")], {}),
    ("any_ration", "The ration card", """The bread ration has to go down, or the reserves will not last until the harvest. The black market already sells everything for five times the price.""", [
        opt("Cut the ration", 45, supply(500), stability(-5), after="The queues start at four in the morning."),
        opt("Go after the black market", 35, supply(150), stability(2), after="A few big dealers go to prison, and the small ones become more careful."),
        opt("Turn parks into vegetable gardens", 20, stability(3), after="Cabbages grow in front of the parliament.")], {}),
    ("any_sabotage", "An explosion at the marshalling yard", """Somebody has blown up two locomotives and a train with shells. The police have a list of names, and it is long.""", [
        opt("Guard the railways with soldiers", 60, supply(-250), stability(2), after="Old reservists stand at every bridge."),
        opt("Arrest everyone on the list", 40, stability(-5), support(2), after="The explosions stop for a while.")], {"region": "RANDOM"}),
    ("any_women", "Women in the factories", """The men are at the front and the lathes stand still. The trade unions are against women at the machines, the generals are for it, and nobody has asked the women yet.""", [
        opt("Open the factories to women", 75, fx("industry", add=0.03), stability(-1), after="After three months they beat the old production figures."),
        opt("Bring skilled workers back from the front", 25, men(-200), supply(700), after="The army grumbles, and the machines run.")], {"repeat": 90}),
    ("any_strike", "A strike in the coal mines", """The miners work twelve hours and earn less than before the war. Now 40,000 of them have stopped working. The factories have coal for nine days.""", [
        opt("Raise their wages", 60, supply(-400), stability(4), after="The cages go down again the next morning."),
        opt("Send in the army", 40, stability(-7), supply(100), after="The mines work, under guard.")], {"when": [{"stat": "stability", "op": "<", "value": 65}]}),
    ("any_volunteers", "The recruiting office", """A photograph from the front has moved the whole country. In front of the recruiting offices there are boys who are clearly not eighteen.""", [
        opt("Take everyone who can hold a rifle", 40, men(350), stability(-3), after="The birth certificates are not looked at closely."),
        opt("Send the boys home", 60, men(150), stability(3), after="Some of them try again at the next office.")], {"when": [{"stat": "war_support", "op": ">", "value": 55}]}),
    ("any_letter", "The letters from the front", """The censors have read the soldiers' mail and are worried. The food is bad, the boots leak, and there has been no leave for a year.""", [
        opt("New boots and two weeks of leave", 60, supply(-450), fx("shock", add=0.08), support(3), after="The trains home are full of singing men."),
        opt("Cut the letters", 40, support(-4), after="The families notice the black bars.")], {}),
    ("any_general", "The general and the newspapers", """One of the generals has told a reporter that he could have won the war already if the government had let him. The newspapers love him. The War Ministry does not.""", [
        opt("Laugh about it", 55, stability(-2), support(2), after="The general gets his own column."),
        opt("Send him to inspect depots", 45, stability(2), support(-1), after="The depots have never been so well inspected.")], {}),
    ("any_spy", "A chatty lieutenant", """A lieutenant has told his fiancee when his division is leaving. The fiancee does not exist, and the lady with that name takes the train to a neutral capital every month.""", [
        opt("Feed her false plans", 60, {"do": "politics", "key": "secrecy", "add": 0.15, "turns": 12}, after="She reports a landing that will never take place."),
        opt("Arrest her", 40, stability(1), after="The newspapers print her photograph for a week.")], {}),
]:
    ev(id, "ANY", title, text, options, when=[{"at_war": True}] + k.get("when", []), chance=0.025, region=k.get("region"), repeat=k.get("repeat", 48))
