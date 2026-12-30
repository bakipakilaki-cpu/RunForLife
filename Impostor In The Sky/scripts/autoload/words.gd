class_name Words
## The languages of the game. The scripts are written in English; tr() looks the sentences up here.
## Names of players must fit in any sentence, so no sentence bends them. tools/check_texts.py finds missing sentences.

const SR := {
	# first screen, settings and keys
	"Make a room": "Napravi sobu", "Join a room": "Uđi u sobu", "Practise": "Vežbaj", "Settings": "Podešavanja", "Quit": "Izađi",
	"Early version %s": "Rana verzija %s", "Connections on this computer: %d worked, %d did not.": "Povezivanja na ovom računaru: %d uspelo, %d nije.",
	"%s invites you to play.": "%s te zove da igrate.", "Join": "Uđi", "No": "Ne", "OK": "U redu", "Back": "Nazad", "Close": "Zatvori", "Cancel": "Otkaži", "Save": "Sačuvaj",
	"Language": "Jezik", "Picture": "Slika", "Low": "Nisko", "Normal": "Normalno", "High": "Visoko", "Full screen": "Ceo ekran", "On": "Da", "Off": "Ne",
	"Low is for weak laptops: a softer picture that moves fast.": "Nisko je za slabe laptopove: mekša slika koja ide brzo.", "Normal is good for most computers.": "Normalno je dobro za većinu računara.",
	"High is for a strong graphics card.": "Visoko je za jaku grafičku karticu.", "Text during a round": "Tekst tokom runde", "Big": "Veliki", "Sounds": "Zvuci", "Silent": "Bez zvuka", "Music": "Muzika",
	"Mouse speed": "Brzina miša", "Choose your keys": "Izaberi svoje tastere", "Keys": "Tasteri", "Keyboard and mouse": "Tastatura i miš", "Controller": "Kontroler", "Left stick": "Leva palica",
	"The usual keys": "Uobičajeni tasteri", "Press a key...": "Pritisni taster...", "Press a button...": "Pritisni dugme...", "Esc: leave it as it is.": "Esc: neka ostane kako jeste.",
	"Choose one and press the new key. The arrow keys always walk too.": "Izaberi red i pritisni novi taster. Strelicama uvek možeš da hodaš.",
	"This one does not work here. Try another one.": "Ovo ovde ne može. Probaj nešto drugo.",
	"Walk forward": "Hodaj napred", "Walk back": "Hodaj nazad", "Walk left": "Hodaj levo", "Walk right": "Hodaj desno", "Do a job, ring the bell, ride": "Radi posao, zvoni, vozi se",
	"Catch (Impostor), push a box (ghost)": "Uhvati (uljez), gurni kutiju (duh)", "Tell everybody about a scarf": "Javi svima za šal", "Break something (Impostor)": "Pokvari nešto (uljez)",
	"Left mouse button": "Levi klik", "Right mouse button": "Desni klik", "Middle mouse button": "Srednji klik", "Mouse button 4": "Dugme miša 4", "Mouse button 5": "Dugme miša 5",
	"Space": "Razmak", "Up": "Strelica gore", "Down": "Strelica dole", "Left": "Strelica levo", "Right": "Strelica desno",
	"D-pad up": "Strelica gore", "D-pad down": "Strelica dole", "D-pad left": "Strelica levo", "D-pad right": "Strelica desno",
	# how to play and practice
	"How to play": "Kako se igra",
	"The Crew does small jobs to lift the town. High enough: the Crew wins. The Impostor breaks things and catches players who are alone. Talk, vote and find out who it is.": "Posada radi male poslove i podiže grad. Dovoljno visoko: posada pobeđuje. Uljez kvari stvari i hvata igrače koji su sami. Pričajte, glasajte i otkrijte ko je uljez.",
	"You and computer players. No internet needed.": "Ti i kompjuterski igrači. Bez interneta.", "You are": "Ti si", "Players": "Igrači", "The Impostor": "Uljez", "The round in short": "Runda ukratko",
	"Crew: do your jobs, they lift the town above the storm. The Impostor breaks things and catches lonely players. Found a scarf? Tell everybody, then talk and vote.": "Posada: radi svoje poslove, oni podižu grad iznad oluje. Uljez kvari stvari i hvata usamljene igrače. Vidiš šal na zemlji? Javi svima, pa pričajte i glasajte.",
	"Play with friends": "Igraj sa prijateljima", "1. Open the PB Studios app and sign in. It is free.": "1. Otvori aplikaciju PB Studios i prijavi se. Besplatno je.", "2. Start this game there with Play.": "2. Tamo pokreni ovu igru na dugme Igraj.",
	"3. One of you presses Make a room and gives the 6-digit number to the others.": "3. Jedan od vas pritisne Napravi sobu i da ostalima broj od 6 cifara.",
	"4. The others press Join a room and type the number.": "4. Ostali pritisnu Uđi u sobu i ukucaju broj.", "Up to 8 friends. Computer players fill the empty places.": "Do 8 prijatelja. Kompjuterski igrači popunjavaju prazna mesta.",
	"Start": "Kreni", "A surprise": "Iznenađenje", "Crew": "Posada", "Impostor": "Uljez", "Calm": "Miran", "Quick": "Brz",
	# making and joining a room
	"Room settings": "Podešavanja sobe", "Set up room": "Nova soba", "Easy": "Lako", "Wild": "Divlje", "More time, no storms": "Duže, bez oluja", "The usual round": "Obična runda", "Fast, with storms": "Brzo, sa olujama",
	"Reset to normal": "Vrati na normalno", "You and your friends": "Ti i tvoji prijatelji", "Impostors": "Uljezi", "2 only with 7 or 8 players": "2 samo sa 7 ili 8 igrača", "Computer players": "Kompjuterski igrači",
	"They fill the empty places": "Popunjavaju prazna mesta", "Storms": "Oluje", "Clouds cover the islands": "Oblaci prekriju ostrva", "Meeting time": "Vreme za sastanak", "To talk before the vote": "Za priču pre glasanja",
	"Voting time": "Vreme za glasanje", "To choose a player": "Za izbor igrača", "Walking speed": "Brzina hodanja", "For everyone": "Za sve", "Impostor can catch": "Uljez može da hvata", "Longer with few players": "Duže kad vas je malo",
	"Number of jobs": "Broj poslova", "For each Crew player": "Za svakog iz posade", "A round needs at least 4. Computer players have a robot sign by their name.": "Za rundu treba najmanje 4. Kompjuterski igrači imaju znak robota pored imena.",
	"Create room": "Napravi sobu", "Slow": "Sporo", "Fast": "Brzo", "One moment...": "Samo trenutak...",
	"Join room": "Uđi u sobu", "Type the 6-digit number from your friend.": "Ukucaj broj od 6 cifara koji ti je dao prijatelj.", "Controller: up and down change the number.": "Kontroler: gore i dole menjaju cifru.",
	"Connecting...": "Povezivanje...", "Some internet connections cannot reach each other. Try again.": "Neke internet veze ne mogu da se povežu. Probaj ponovo.",
	"Before you play online": "Pre igranja online", "I understand": "Razumem", "Your computer connects directly to your friends. Players in a room could find out each other's internet address (IP).": "Tvoj računar se povezuje direktno sa prijateljima. Igrači u sobi bi mogli da saznaju internet adresu (IP) jedni drugih.",
	"To play online, start the game from the PB Studios app and sign in there.": "Za igru online pokreni igru iz aplikacije PB Studios i tamo se prijavi.", "Sign in to the PB Studios app first. Then start the game again.": "Prvo se prijavi u aplikaciji PB Studios. Onda ponovo pokreni igru.",
	"Update the PB Studios app to play online.": "Ažuriraj aplikaciju PB Studios da igraš online.", "No connection. Check your internet and try again.": "Nema veze. Proveri internet i probaj ponovo.", "Wrong number": "Pogrešan broj",
	"Too many wrong numbers. Wait %d seconds.": "Previše pogrešnih brojeva. Čekaj još %d s.", "Room is full": "Soba je puna", "Round already started": "Runda je već počela", "The host removed you from this room.": "Domaćin te je izbacio iz ove sobe.",
	"Your friend has another version of the game. Update it in the PB Studios app.": "Tvoj prijatelj ima drugu verziju igre. Ažurirajte je u aplikaciji PB Studios.", "This is your own room.": "Ovo je tvoja soba.", "Could not connect": "Povezivanje nije uspelo",
	"That did not work. Try again.": "Nije uspelo. Probaj ponovo.", "The host left. The room is closed for everyone.": "Domaćin više nije tu. Soba je zatvorena za sve.", "The host removed you from the room.": "Domaćin te je izbacio iz sobe.",
	# the lobby
	"Room number": "Broj sobe", "Give this number to your friends.": "Daj ovaj broj prijateljima.", "Copy": "Kopiraj", "Hide": "Sakrij", "Show": "Pokaži", "Change settings": "Promeni podešavanja", "Color": "Boja", "Symbol": "Znak", "Scarf": "Šal",
	"Leave": "Izađi", "Invite a friend": "Pozovi prijatelja", "Impostor catches": "Uljez hvata", "about %d s": "oko %d s", "Ready": "Spremno", "Not ready": "Nije spremno", "You cannot start yet:": "Još ne može da počne:",
	"Everyone is ready.": "Svi su spremni.", "Waiting for the host to start.": "Čekamo da domaćin počne.", "Computer": "Kompjuter", "Waiting...": "Čekamo...", "Host": "Domaćin", "Remove %s": "Izbaci: %s", "Remove %s?": "Izbaci: %s?", "Remove": "Izbaci", "Block": "Blokiraj",
	"%s cannot come back to this room. If you block them, they cannot join any of your rooms.": "%s neće moći da se vrati u ovu sobu. Ako blokiraš, neće moći ni u jednu tvoju sobu.",
	"You have no friends in the PB Studios app yet. Give them the room number instead.": "Još nemaš prijatelje u aplikaciji PB Studios. Daj im broj sobe.", "online": "na mreži", "offline": "nije tu", "Could not invite": "Poziv nije uspeo", "Invited: %s": "Poziv poslat: %s",
	"You are the host. If you leave, the room closes for everyone.": "Ti si domaćin. Ako izađeš, soba se zatvara za sve.", "You can come back with the room number.": "Možeš da se vratiš sa brojem sobe.", "Stay": "Ostani", "Close room": "Zatvori sobu", "Leave room": "Izađi iz sobe",
	"Close the room?": "Zatvoriti sobu?", "Leave the room?": "Izaći iz sobe?", "At least %d players are needed. Or turn on computer players.": "Treba najmanje %d igrača. Ili uključi kompjuterske igrače.", "%s is not ready.": "Još nije spremno: %s", "You": "Ti",
	"Red": "Crvena", "Blue": "Plava", "Yellow": "Žuta", "Green": "Zelena", "Purple": "Ljubičasta", "White": "Bela", "Black": "Crna", "Pink": "Roze",
	# the round
	"Town Square": "Gradski trg", "Lighthouse": "Svetionik", "Engine House": "Mašinska kuća", "Market": "Pijaca", "Workshop": "Radionica", "Bridge": "Most", "Cable car": "Žičara", "Wind lift": "Lift na vetar",
	"Too far away.": "Predaleko je.", "Not yet.": "Još ne može.", "You can do this once.": "To možeš samo jednom.", "Ghosts cannot do this.": "Duhovi to ne mogu.",
	"You are a ghost. Your jobs still help.": "Ti si duh. Tvoji poslovi i dalje pomažu.", "You are a ghost.": "Ti si duh.", "You are the Impostor": "Ti si uljez", "You are an Impostor, with %s": "Ti si uljez. Sa tobom je i %s", "You are Crew": "Ti si u posadi",
	"Pretend to do these jobs:": "Pretvaraj se da radiš:", "Your jobs:": "Tvoji poslovi:", "Bring the town down into the storm, or catch the Crew one by one. Nobody may see it.": "Obori grad u oluju, ili hvataj posadu jednog po jednog. Niko ne sme da vidi.",
	"Do your jobs to lift the town above the storm. Find out who the Impostor is.": "Radi svoje poslove da podigneš grad iznad oluje. Otkrij ko je uljez.", "An engine stopped! Start it at the Engine House.": "Motor je stao! Pokreni ga u Mašinskoj kući.",
	"The bridge to the %s is closed: %d s": "Zatvoren je most (%s): %d s", "Storm! %d s": "Oluja! %d s", "Break something": "Pokvari nešto", "Break something (%d s)": "Pokvari nešto (%d s)", "You look like %s: %d s": "Sada izgledaš kao %s: %d s",
	"Stop an engine": "Zaustavi motor", "Call the storm": "Pozovi oluju", "Close the bridge: %s": "Zatvori most: %s", "Look like %s for 20 s": "Budi kao %s 20 s",
	"Tell everybody about the scarf of %s": "Javi svima za šal. Vlasnik: %s", "Next catch in %d s": "Sledeće hvatanje za %d s", "Catch %s": "Uhvati: %s", "Push the box with the wind (once)": "Gurni kutiju vetrom (jednom)", "Ride: %s": "Vozi se: %s",
	"Ring the bell (once)": "Zvoni na zvono (jednom)", "The bell is ready in %d s": "Zvono je spremno za %d s",
	# small jobs
	"Turn the valves in order": "Okreni ventile po redu", "Catch the flying sail": "Uhvati leteće jedro", "Fix the cable": "Popravi kabl", "Feed the engine": "Naloži motor", "Steer the wind lift": "Upravljaj liftom na vetar", "Clean the lighthouse lamp": "Očisti lampu svetionika",
	"Tie down the boxes": "Veži kutije", "Tune the radio": "Podesi radio", "Start the engine again": "Ponovo pokreni motor", "Open the bridge": "Otvori most", "{stop}: stop": "{stop}: prekini",
	"Choose with left and right. Turn 1, 2, 3, 4 with {use} or a click.": "Biraj levo i desno. Okreni 1, 2, 3, 4 sa {use} ili klikom.", "Press {use} or click when the sail is over the mast. Three times.": "Pritisni {use} ili klikni kad je jedro iznad jarbola. Tri puta.",
	"Choose the same sign with up and down, then press {use} or click.": "Gore i dole nađi isti znak, pa pritisni {use} ili klikni.", "Hold {use} or the mouse button. Let go in the green part. Three times.": "Drži {use} ili dugme miša. Pusti u zelenom delu. Tri puta.",
	"Keep the lift in the middle with left and right, or with the mouse.": "Drži lift na sredini: levo i desno, ili mišem.", "Move over the dirt and press {use} or click.": "Pređi preko prljavštine i pritisni {use} ili klikni.",
	"Pull left, right, left, right. With the mouse, click the two sides.": "Vuci levo, desno, levo, desno. Mišem klikći na dve strane.", "Move left and right until the sound is strong, then wait.": "Idi levo i desno dok zvuk ne bude jak, pa sačekaj.", "Hold {use} or the mouse button.": "Drži {use} ili dugme miša.",
	# the pause menu
	"Menu": "Meni", "Practice: the round waits for you.": "Vežba: runda te čeka.", "The round does not stop.": "Runda ne staje.", "Your friends are still playing.": "Tvoji prijatelji i dalje igraju.", "Continue": "Nastavi", "End practice": "Završi vežbu",
	"This menu never shows your role.": "Ovaj meni nikad ne pokazuje tvoju ulogu.", "Room %s": "Soba %s", "You are the host. If you leave, the round ends and the room closes for everyone.": "Ti si domaćin. Ako izađeš, runda se završava i soba se zatvara za sve.",
	"Your friends keep playing without you.": "Tvoji prijatelji nastavljaju bez tebe.",
	# the meeting
	"I was with %s.": "%s i ja smo bili zajedno.", "I saw %s there.": "Tamo je bio igrač %s.", "I think it is %s.": "Mislim da je to %s.", "I trust %s.": "Verujem da %s nije uljez.", "Where were you, %s?": "%s, gde si do sada?", "%s did a job. I saw it.": "%s radi posao, vidim.",
	"I was at the Town Square.": "Dolazim sa trga.", "I was at the Lighthouse.": "Dolazim sa svetionika.", "I was at the Engine House.": "Dolazim iz Mašinske kuće.", "I was at the Market.": "Dolazim sa pijace.", "I was at the Workshop.": "Dolazim iz radionice.",
	"I was doing a job.": "Radim svoj posao.", "I do not know.": "Ne znam.", "Let's skip the vote.": "Hajde da preskočimo glasanje.", "Yes.": "Da.", "No.": "Ne.",
	"%s found the scarf of %s: %s": "%s javlja: nađen je šal! Vlasnik: %s. Mesto: %s", "%s rang the bell.": "%s zvoni na zvono.", "you": "ti", "Skip the vote": "Preskoči", "left the room": "nije više tu", "%d votes": "glasova: %d", "is out": "ne igra više",
	"voted": "glas je dat", "Vote for %s": "Glasaj: %s", "Choose a player": "Izaberi igrača", "Nobody leaves: the votes are even.": "Niko ne odlazi: glasovi su izjednačeni.", "Nobody leaves the town.": "Niko ne odlazi iz grada.",
	"%s leaves in a small balloon.": "%s odlazi malim balonom.", "It was an Impostor!": "To je bio uljez!", "It was not an Impostor.": "To nije bio uljez.", "ghost": "duh",
	"Say something with the buttons below. Choose a player first to talk about them.": "Reci nešto dugmićima ispod. Prvo izaberi igrača o kome pričaš.", "Talk: %d s": "Priča: %d s", "Vote: %d s": "Glasanje: %d s",
	# the end
	"The Crew wins!": "Posada pobeđuje!", "The Impostor wins!": "Uljez pobeđuje!", "The town is above the storm.": "Grad je iznad oluje.", "Every Impostor left in a balloon.": "Svi uljezi su otišli balonom.", "Too many players left the room.": "Previše igrača je izašlo iz sobe.",
	"The town fell into the storm.": "Grad je pao u oluju.", "There is not enough Crew left.": "Nema više dovoljno posade.", "Crew, %d jobs": "Posada, poslova: %d", "Practise again": "Vežbaj ponovo", "Back to the lobby": "Nazad u sobu", "Waiting for the host...": "Čekamo domaćina...",
}

static func setup() -> void:
	var t := Translation.new()
	t.locale = "sr"
	for k: String in SR:
		t.add_message(k, SR[k])
	TranslationServer.add_translation(t)
	TranslationServer.set_locale(language())

## The first time the game speaks the language of the computer.
static func language() -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):       # tests
			return Prefs.read("text", "language", a.trim_prefix("--lang="))
	var l: String = Prefs.read("text", "language", "sr" if OS.get_locale_language() == "sr" and not Prefs.testing() else "en")
	return l if l in ["en", "sr"] else "en"

static func choose(l: String) -> void:
	Prefs.write("text", "language", l)
	TranslationServer.set_locale(l)
