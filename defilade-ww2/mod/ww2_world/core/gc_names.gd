extends RefCounted
## Names of the soldiers by the country they fight for. Defilade gives every man of the western army a western name (AARON GRAHAM)
## and keeps it in units/service_record.gd "first" and "last"; in the campaign the player's army may be any country's.
## Common first names and family names of men born around 1915, without accents: the field writes them in capitals.
## The generals have lists of their own in the data (world1939.json "names", core/gc_nation.gd).

## people -> [first names, family names]
const NAMES := {
	"deu": ["Karl Hans Heinrich Wilhelm Friedrich Otto Walter Kurt Ernst Paul Werner Helmut Gerhard Josef Franz Georg Rudolf Erich Heinz Guenther Horst Alfred Hermann Martin",
		"Mueller Schmidt Schneider Fischer Weber Meyer Wagner Becker Schulz Hoffmann Koch Richter Klein Wolf Neumann Kraemer Braun Zimmermann Krueger Hartmann Lange Werner Krause Lehmann Huber Mayer Kaiser Fuchs Peters Scholz Moeller Vogel Keller Berger Winkler Lorenz Baumann Schuster Jaeger Brandt"],
	"gbr": ["John William George James Thomas Arthur Frederick Albert Charles Ernest Harold Alfred Robert Edward Joseph Henry Leonard Stanley Walter Reginald Ronald Kenneth Douglas Norman",
		"Smith Jones Taylor Brown Williams Wilson Johnson Davies Robinson Wright Thompson Evans Walker White Roberts Green Hall Wood Jackson Clarke Harris Cooper Turner Ward Morris Bennett Cook Bailey Parker Edwards Collins Shaw Marshall Fraser Campbell Stewart Murray Graham Kerr Reid"],
	"usa": ["Robert John William James Charles George Joseph Edward Frank Thomas Walter Harold Henry Raymond Richard Paul Albert Harry Donald Ralph Louis Clarence Carl Howard",
		"Smith Johnson Williams Brown Jones Miller Davis Wilson Anderson Taylor Moore Thomas Martin Jackson Thompson White Harris Clark Lewis Walker Hall Allen Young King Wright Hill Scott Baker Nelson Carter Mitchell Roberts Phillips Kowalski Russo O'Brien Schultz Olson Murphy Sullivan"],
	"irl": ["Patrick Michael John James Thomas William Daniel Joseph Sean Liam Denis Peter Martin Francis Brendan Kevin",
		"Murphy Kelly O'Sullivan Walsh O'Brien Byrne Ryan O'Connor O'Neill Doyle McCarthy Gallagher Doherty Kennedy Lynch Nolan Dunne Moore Daly Fitzgerald"],
	"fra": ["Jean Pierre Marcel Andre Rene Louis Henri Georges Roger Robert Maurice Raymond Paul Lucien Emile Albert Charles Fernand Gaston Jacques",
		"Martin Bernard Dubois Laurent Michel Lefebvre Leroy Moreau Fournier Girard Mercier Dupont Lambert Fontaine Rousseau Perrin Petit Durand Richard Simon Garnier Faure Roux Blanc Guerin Boyer Chevalier Francois Legrand Gauthier Renaud Colin Vidal Caron"],
	"pol": ["Jan Stanislaw Jozef Franciszek Wladyslaw Antoni Kazimierz Tadeusz Stefan Henryk Piotr Edward Marian Zygmunt Mieczyslaw Waclaw Roman Zbigniew Jerzy Adam",
		"Nowak Kowalski Wisniewski Wojcik Kaminski Lewandowski Zielinski Szymanski Wozniak Dabrowski Kozlowski Mazur Jablonski Krawczyk Wrobel Stepien Kaczmarek Piotrowski Grabowski Pawlowski Michalski Nowicki Adamczyk Dudek Zajac Wieczorek Majewski Olszewski"],
	"ita": ["Giuseppe Giovanni Antonio Mario Luigi Francesco Angelo Vincenzo Pietro Salvatore Carlo Domenico Bruno Paolo Aldo Guido Renato Ettore Umberto Dino",
		"Rossi Ferrari Esposito Bianchi Romano Colombo Ricci Marino Greco Bruno Gallo Conti Mancini Costa Lombardi Moretti Giordano Rizzo Barbieri Fontana Santoro Mariani Rinaldi Caruso Ferrara Galli Martini Leone Longo Gentile"],
	"esp": ["Jose Antonio Manuel Francisco Juan Pedro Luis Miguel Angel Jesus Rafael Ramon Vicente Fernando Enrique Joaquin Andres Tomas Julio Emilio",
		"Garcia Lopez Perez Sanchez Torres Ramos Molina Ortega Navarro Castro Martinez Rodriguez Gonzalez Hernandez Morales Moreno Rubio Vargas Rojas Herrera Mendoza Castillo Flores Rivera Cruz Reyes Gutierrez Aguilar Silva Romero"],
	"prt": ["Jose Joao Antonio Manuel Francisco Luis Joaquim Carlos Fernando Pedro Augusto Armando Alberto Jorge Henrique Sebastiao",
		"Silva Santos Ferreira Pereira Oliveira Costa Rodrigues Martins Sousa Fernandes Goncalves Gomes Lopes Marques Alves Almeida Ribeiro Pinto Carvalho Teixeira Moreira Correia Mendes Nunes"],
	"nld": ["Jan Johannes Cornelis Hendrik Willem Pieter Gerrit Jacob Adrianus Dirk Klaas Maarten Theodorus Frans Anton Simon",
		"de_Jong Jansen de_Vries van_den_Berg Bakker van_Dijk Visser Smit Meijer de_Boer Mulder de_Groot Bos Vos Peters Hendriks Dekker Brouwer Dijkstra Smeets Kuipers Veenstra Kramer Postma"],
	"bel": ["Jozef Jean Frans Albert Louis Pierre Emile Henri Gustaaf Marcel Karel Victor Fernand Leon Alfons Rene",
		"Peeters Janssens Maes Jacobs Mertens Willems Claes Goossens Wouters De_Smet Dubois Lambert Dupont Martin Simon Leclercq Laurent Lejeune Renard Denis"],
	"nor": ["Olav Harald Einar Arne Leif Sverre Rolf Finn Hans Karl Erik Knut Johan Per Trygve Nils Bjorn Kaare Odd Gunnar",
		"Hansen Johansen Olsen Larsen Andersen Nilsen Berg Kristiansen Jensen Karlsen Johnsen Pettersen Eriksen Haugen Hagen Bakken Lund Dahl Moen Solberg Strand Iversen"],
	"dnk": ["Jens Hans Niels Peter Svend Carl Aage Knud Poul Kaj Erik Axel Holger Viggo Christian Henning",
		"Jensen Nielsen Hansen Pedersen Andersen Christensen Larsen Sorensen Rasmussen Jorgensen Petersen Madsen Kristensen Olsen Thomsen Poulsen Johansen Moller Knudsen Mortensen"],
	"swe": ["Erik Karl Nils Sven Gustav Lars Axel Olof Gunnar Bertil Ake Harald Folke Einar Arvid Sixten",
		"Andersson Johansson Karlsson Nilsson Eriksson Larsson Olsson Persson Svensson Gustafsson Pettersson Jonsson Lindberg Lindqvist Berg Nystrom Holm Ekman Sandberg Lundgren"],
	"isl": ["Jon Sigurdur Gudmundur Olafur Magnus Einar Kristjan Bjorn Helgi Gunnar Stefan Arni",
		"Jonsson Sigurdsson Gudmundsson Olafsson Magnusson Einarsson Kristjansson Bjornsson Helgason Gunnarsson Stefansson Arnason"],
	"fin": ["Toivo Vaino Eino Urho Matti Lauri Veikko Onni Arvo Kalle Eero Antti Paavo Reino Tauno Heikki Martti Yrjo",
		"Korhonen Virtanen Makinen Nieminen Heikkinen Koskinen Laine Saarinen Hamalainen Jarvinen Lehtonen Ranta Salonen Heinonen Karjalainen Laitinen Tuominen Rantanen Savolainen Hakkinen"],
	"est": ["Johannes August Karl Eduard Arnold Jaan Rudolf Juhan Aleksander Villem Richard Harald Endel Heino",
		"Tamm Saar Sepp Magi Kask Kukk Rebane Ilves Parn Koppel Luik Oja Kuusk Raudsepp Vaher Lepik Teder Pukk"],
	"bal": ["Janis Karlis Arturs Eduards Peteris Alfreds Jonas Antanas Juozas Kazys Vytautas Stasys Petras Vladas Zigmas Arvids",
		"Kazlauskas Petrauskas Jankauskas Stankevicius Butkus Paulauskas Berzins Kalnins Ozols Jansons Krumins Liepa Zukauskas Balciunas Zarins Balodis Vitols Ozolins"],
	"cze": ["Jan Josef Frantisek Vaclav Karel Jaroslav Antonin Ladislav Bohumil Stefan Jozef Miroslav Oldrich Rudolf Zdenek Vladimir",
		"Novak Svoboda Novotny Dvorak Cerny Prochazka Kucera Vesely Horak Nemec Marek Pospisil Hajek Kral Ruzicka Benes Fiala Sedlacek Kovac Horvath Varga Toth Balaz Molnar"],
	"hun": ["Laszlo Istvan Janos Jozsef Sandor Ferenc Gyula Lajos Karoly Bela Imre Mihaly Pal Geza Andras Zoltan",
		"Nagy Kovacs Toth Szabo Horvath Varga Kiss Molnar Nemeth Farkas Balogh Papp Lakatos Takacs Juhasz Simon Meszaros Olah Racz Fekete"],
	"rou": ["Ion Gheorghe Vasile Constantin Nicolae Dumitru Ioan Stefan Alexandru Mihai Petre Marin Aurel Traian Ilie Grigore",
		"Popescu Ionescu Popa Radu Dinu Stan Stoica Ciobanu Rusu Munteanu Lupu Moraru Matei Lazar Ungureanu Constantinescu Georgescu Dumitrescu Marin Tudor"],
	"yug": ["Milan Nikola Petar Dusan Dragan Ivan Josip Stjepan Franjo Jovan Milos Bogdan Radovan Zivko Ante Marko Janez Mirko",
		"Jovanovic Petrovic Nikolic Markovic Ilic Pavlovic Kovacevic Babic Maric Horvat Novak Savic Popovic Lukic Peric Stankovic Kovacic Djordjevic Milosevic Zupan"],
	"bgr": ["Georgi Dimitar Ivan Petar Nikola Stoyan Hristo Vasil Todor Boris Angel Atanas Kiril Asen Marin Slavcho",
		"Ivanov Georgiev Dimitrov Petrov Nikolov Hristov Stoyanov Todorov Angelov Vasilev Kolev Marinov Atanasov Kostov Velev Yanev Iliev Popov"],
	"alb": ["Hasan Ali Ibrahim Mehmet Ahmet Pal Gjon Ndoc Prek Shefqet Abaz Qemal Myslim Haxhi",
		"Hoxha Shehu Krasniqi Gashi Berisha Dervishi Leka Prifti Gjoka Kola Marku Zeka Toptani Frasheri Dibra Kryeziu"],
	"grc": ["Georgios Ioannis Konstantinos Dimitrios Nikolaos Panagiotis Vasileios Christos Andreas Michail Stavros Spyridon Athanasios Evangelos Theodoros Petros",
		"Papadopoulos Dimitriou Nikolaidis Georgiou Karagiannis Vlachos Ioannou Papadakis Konstantinou Makris Alexiou Pappas Sideris Zervas Mavridis Oikonomou Angelopoulos Katsaros"],
	"tur": ["Mehmet Mustafa Ahmet Ali Hasan Huseyin Ibrahim Ismail Osman Kemal Yusuf Halil Suleyman Omer Ramazan Salih",
		"Yilmaz Kaya Demir Celik Sahin Yildiz Aydin Arslan Dogan Kilic Ozturk Cicek Koc Kurt Ozkan Simsek Polat Aslan"],
	"rus": ["Ivan Aleksandr Nikolai Vasily Pyotr Mikhail Alexei Dmitri Grigori Fyodor Stepan Pavel Sergei Andrei Yakov Semyon Viktor Konstantin Boris Leonid Taras Mykola Akim Timofei",
		"Ivanov Smirnov Kuznetsov Popov Vasilyev Sokolov Mikhailov Novikov Fyodorov Morozov Volkov Lebedev Semyonov Yegorov Kozlov Stepanov Orlov Andreyev Makarov Nikitin Zakharov Zaitsev Borisov Yakovlev Frolov Belov Tarasov Gusev Melnyk Shevchenko Kovalenko Bondarenko Tkachenko Kravchenko Petrenko Savchenko Karimov Akhmetov Petrosyan Beridze"],
	"mng": ["Bat Dorj Gombo Damdin Luvsan Namsrai Tseren Sambuu Bayar Sukh Jamyan Choijil Dash Puntsag",
		"Dorjiin Batyn Gombyn Damdiny Luvsangiin Tserengiin Bayaryn Jamyangiin Dashiin Namsrain Sambuugiin Puntsagiin"],
	"tib": ["Tenzin Dorje Tashi Norbu Sonam Pasang Lobsang Namgyal Wangdu Phuntsok Kelsang Dawa",
		"Tsering Gyatso Wangchuk Dhondup Rabten Namgyal Tsarong Ngodup Topgyal Yeshe Samten Jigme"],
	"jpn": ["Kiyoshi Shigeru Minoru Isamu Hiroshi Masao Saburo Ichiro Jiro Takeshi Kenji Tadashi Noboru Yoshio Hideo Shoichi Goro Toshio Susumu Osamu",
		"Sato Suzuki Takahashi Tanaka Watanabe Ito Yamamoto Nakamura Kobayashi Kato Yoshida Yamada Sasaki Yamaguchi Matsumoto Inoue Kimura Hayashi Saito Shimizu Mori Abe Ikeda Hashimoto Ishikawa Ogawa Goto Okada Hasegawa Fujita"],
	"chn": ["Guoqiang Zhiming Wenbin Jianguo Dehua Shaohua Yongfu Changfa Baoshan Dezhong Jinshan Shuming Tianxiang Guangming Fusheng Zhenhua Haoming Chengwu Yulin Mingde",
		"Wang Li Zhang Liu Chen Yang Zhao Huang Zhou Wu Xu Sun Hu Zhu Gao Lin He Guo Ma Luo Liang Song Zheng Xie Han Tang Feng Dong Xiao Cheng"],
	"kor": ["Yong-su Chang-ho In-ho Pyong-ho Tae-sik Song-min Ki-chol Kwang-su Sang-ho Chol-su Man-sik Hak-kyu",
		"Kim Lee Park Choi Chung Kang Cho Yun Chang Lim Han Shin So Kwon Hwang An"],
	"tha": ["Somchai Prasert Boonmee Sawat Chuan Thongdee Pracha Manit Sombat Wichai Suwan Chalerm",
		"Srisuk Chaiyasit Boonmee Suwannarat Thongchai Kittikhun Saetang Wongsa Phromma Khamwan Rattana Sukjai"],
	"ind": ["Ram Mohan Singh Lal Krishna Gopal Hari Ganga Abdul Mohammed Sher Karam Bhagat Arjun Balbir Nand Prem Umrao",
		"Singh Khan Ram Kumar Sharma Gurung Thapa Rao Das Patel Chauhan Rathore Yadav Naik Pillai Banerjee Rana Pun Shah Jadhav"],
	"arb": ["Ahmed Mohammed Omar Khalid Yusuf Hassan Karim Said Mahmoud Ibrahim Ali Abdullah Mustafa Salim",
		"Haddad Mansour Saleh Nasser Hamdi Rahman Jabbar Farouk Khalil Abbas Zahran Suleiman Khoury Azzam Bakri Sharif"],
	"irn": ["Reza Ali Hossein Mehdi Abbas Hassan Mohammad Akbar Ebrahim Mahmoud Karim Ghasem Yaghoub Habib",
		"Ahmadi Mohammadi Karimi Hosseini Rahimi Mousavi Jafari Sadeghi Rashidi Moradi Zamani Najafi Bahrami Rostami Tehrani Sharifi"],
	"eth": ["Abebe Tesfaye Kebede Haile Mulugeta Tadesse Desta Girma Bekele Alemu Worku Lemma",
		"Bekele Tessema Gebre Wolde Mengesha Asfaw Tefera Demissie Haile Abera Negash Kassa"]}

## Which of these peoples a country's soldiers come from.
const PEOPLE := {"DEU": "deu", "CHE": "deu", "LUX": "bel", "GBR": "gbr", "CAN": "gbr", "AUS": "gbr", "NZL": "gbr", "ZAF": "gbr", "USA": "usa", "LBR": "usa", "IRL": "irl",
	"FRA": "fra", "VIC": "fra", "HTI": "fra", "BEL": "bel", "NLD": "nld", "POL": "pol", "ITA": "ita", "PRT": "prt", "BRA": "prt",
	"ESP": "esp", "MEX": "esp", "GTM": "esp", "HND": "esp", "SLV": "esp", "NIC": "esp", "CRI": "esp", "PAN": "esp", "CUB": "esp", "DOM": "esp", "COL": "esp", "VEN": "esp",
	"ECU": "esp", "PER": "esp", "BOL": "esp", "CHL": "esp", "ARG": "esp", "URY": "esp", "PRY": "esp",
	"NOR": "nor", "DNK": "dnk", "SWE": "swe", "ISL": "isl", "FIN": "fin", "EST": "est", "LVA": "bal", "LTU": "bal", "CZE": "cze", "SVK": "cze", "HUN": "hun", "ROU": "rou",
	"YUG": "yug", "BGR": "bgr", "ALB": "alb", "GRC": "grc", "TUR": "tur", "SOV": "rus", "MNG": "mng", "MEN": "mng", "TIB": "tib", "BTN": "tib",
	"JPN": "jpn", "CHI": "chn", "CCP": "chn", "MAN": "chn", "SIK": "chn", "KOR": "kor", "THA": "tha", "IND": "ind", "NPL": "ind",
	"EGY": "arb", "IRQ": "arb", "SAU": "arb", "YEM": "arb", "IRN": "irn", "AFG": "irn", "ETH": "eth"}

static func home_of(faction: String) -> String:
	## The country a rising comes from: gc_ops calls them "rebels_deu" and "sep_<who arms them>_<whose land>".
	return faction if PEOPLE.has(faction) else faction.get_slice("_", faction.get_slice_count("_") - 1).to_upper()

static func of(faction: String, id: int) -> Array:
	## [first, last] in capitals; the same man always gets the same name.
	var lists: Array = NAMES[PEOPLE.get(home_of(faction), "gbr")]
	var out := []
	var dice := RandomNumberGenerator.new()
	dice.seed = hash("%s|%d" % [faction, id])
	for i in 2:
		var all: PackedStringArray = lists[i].split(" ")
		out.append(all[dice.randi() % all.size()].replace("_", " ").to_upper())
	return out
