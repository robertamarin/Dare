"""Writes the content for Doodle Chain, Vibe Check, Buzz In and Spot the Fib.

Run from the repo folder: python store/make_more_party_content.py
Each trivia question lists the right answer first; the game shuffles the order on screen.
"""
import json

OUT = "Dare/Content/en/party/"


def check_text(text):
    assert text == text.strip() and text, repr(text)
    for bad in ("—", "–", " - ", "--"):
        assert bad not in text, text


def save(name, data):
    with open(OUT + name + ".json", "w", encoding="utf-8", newline="\n") as out:
        json.dump(data, out, ensure_ascii=False, indent=1)
        out.write("\n")


# Buzz In: question | right answer | three wrong answers | category
TRIVIA = """
What is the hardest natural substance?|Diamond|Quartz|Granite|A day-old bagel|Science
Which blood type is known as the universal donor?|O negative|AB positive|A positive|B negative|Human body
Sound travels fastest through which of these?|Steel|Air|Water|A vacuum|Science
Which vitamin does your skin make from sunlight?|Vitamin D|Vitamin C|Vitamin A|Vitamin B12|Human body
What is the capital of Australia?|Canberra|Sydney|Melbourne|Perth|Places
What is the capital of Canada?|Ottawa|Toronto|Vancouver|Montreal|Places
Whose nearly untouched tomb was found in Egypt in 1922?|Tutankhamun|Ramses II|Cleopatra|Khufu|History
What is the largest animal known to have ever lived?|The blue whale|The megalodon|Brachiosaurus|The African elephant|Animals
What is the fastest land animal?|The cheetah|The pronghorn|The greyhound|A house cat at 3am|Animals
How many hearts does an octopus have?|3|1|2|8|Animals
Which mammal can truly fly?|The bat|The flying squirrel|The sugar glider|The colugo|Animals
What is the largest species of shark alive today?|The whale shark|The great white|The hammerhead|The tiger shark|Animals
Which spice gives curry its yellow color?|Turmeric|Saffron|Paprika|Cumin|Food
What is the hottest planet in our solar system?|Venus|Mercury|Mars|Jupiter|Space
In which sport do you whack a shuttlecock?|Badminton|Squash|Table tennis|Pickleball|Sports
How many keys are on a standard piano?|88|76|92|64|Pop culture
Which composer kept writing music after losing his hearing?|Beethoven|Mozart|Bach|Chopin|Pop culture
What is a word that reads the same backwards, like racecar?|A palindrome|An anagram|A homophone|An acronym|Words
Which metal is liquid at room temperature?|Mercury|Lead|Tin|Aluminum|Science
What is the longest bone in the human body?|The femur|The spine|The humerus|The tibia|Human body
What mostly causes the ocean tides?|The Moon's gravity|The wind|Earthquakes|Very big whales|Science
Which language has the most native speakers?|Mandarin Chinese|English|Spanish|Hindi|Words
In what year did people first land on the Moon?|1969|1959|1975|1965|History
Who was the first person in space?|Yuri Gagarin|Neil Armstrong|Alan Shepard|Laika the dog|History
What is the main gas in the air we breathe?|Nitrogen|Oxygen|Carbon dioxide|Argon|Science
How many points is a touchdown worth in American football?|6|7|3|5|Sports
Which civilization built Machu Picchu?|The Inca|The Aztec|The Maya|The Romans|History
What is the closest star to Earth?|The Sun|Proxima Centauri|Sirius|Polaris|Space
A marathon is about how long?|42 km|26 km|10 km|50 km|Sports
Which animal poops little cubes?|The wombat|The koala|The sloth|The box turtle|Animals behaving badly
What is a group of flamingos called?|A flamboyance|A gossip|A strut|A tutu|Weird but true
What is a group of ferrets called?|A business|A scandal|A heist|A committee|Weird but true
What is a group of rhinos called?|A crash|A stampede|A fender bender|A thud|Weird but true
In seahorses, who gets pregnant?|The dad|The mom|Both, in shifts|Whoever loses the bet|Animals behaving badly
Which animal, not an ape or monkey, has fingerprints a lot like ours?|The koala|The raccoon|The otter|The sloth|Weird but true
Which bird can remember your face and hold a grudge for years?|The crow|The flamingo|The ostrich|The peacock|Animals behaving badly
Hippos ooze a reddish goo from their skin. What does it do?|Works as sunscreen|Attracts a date|Scares off lions|Tastes like ketchup|Animals behaving badly
Why do sea otters hold hands while they sleep?|So they don't drift apart|To stay warm|They're dating|To scare off sharks|Animals behaving badly
A giant panda spends how many hours a day eating?|10 to 16|1 to 2|4 to 6|20 to 24|Animals
Which taste can a house cat not detect?|Sweet|Salty|Sour|Bitter|Weird but true
What shape are a goat's pupils?|Rectangles|Stars|Circles|Triangles|Weird but true
Why are flamingos pink?|Their food|Sunburn|They're embarrassed|They're born pink|Animals
Butterflies taste their food with their what?|Feet|Wings|Eyes|Bellies|Weird but true
Sloths move so slowly that what grows in their fur?|Algae|Flowers|Grass|Ivy|Animals behaving badly
Most of a cow's methane comes out of which end?|The front, as burps|The back, as farts|Both, evenly|Neither, it's absorbed|Animals behaving badly
Which tiny animal has survived being exposed to outer space?|The tardigrade|The cockroach|The ant|The housefly|Weird but true
When a vampire bat misses dinner, how do its friends feed it?|They throw up blood for it|They share fruit|They catch it a bug|They don't, it starves|Animals behaving badly
How does a turkey vulture fend off a predator?|Throws up on it|Sprays ink|Rolls into a ball|Squirts blood|Animals behaving badly
When threatened, some sea cucumbers do what?|Shoot out their guts|Explode|Play dead|Scream|Animals behaving badly
Some of the white sand on Hawaii's beaches is the poop of which fish?|The parrotfish|The clownfish|The pufferfish|The goldfish|Animals behaving badly
Dung beetles use what to roll their balls in a straight line?|The Milky Way|The smell of the ball|Earth's magnetic field|Wind direction|Weird but true
Which animal giggles at a pitch too high for us to hear when tickled?|The rat|The goldfish|The tortoise|The iguana|Weird but true
Which of these is T. rex more closely related to?|A chicken|A crocodile|A Komodo dragon|A rhino|Weird but true
Which of these has no brain at all?|A jellyfish|An earthworm|A housefly|A snail|Weird but true
Which animal kills the most humans every year?|The mosquito|The shark|The hippo|The snake|Animals
Which existed on Earth first?|Sharks|Trees|Dinosaurs|Flowers|Weird but true
How long does a goldfish's memory really last?|Months|3 seconds|3 minutes|About an hour|Myth busting
What actually makes a bull charge at a matador's cape?|The movement|The red color|The smell|The flapping sound|Myth busting
Do ostriches bury their heads in the sand?|No, it's a myth|Yes, when scared|Yes, to sleep|Only when embarrassed|Myth busting
Which bird's tongue was a fancy dish in ancient Rome?|The flamingo|The penguin|The puffin|The toucan|Food crimes
About how many dead skin cells do you shed every minute?|Tens of thousands|About 10|About 100|None, I'm flawless|The human body is gross
Doctors say farting up to how many times a day is normal?|About 20|About 2|About 100|Zero, ever|The human body is gross
About how long is an adult's small intestine?|About 20 feet|About 2 feet|About 200 feet|About 2 miles|The human body is gross
Babies are born with roughly how many bones?|About 300|About 206|About 150|About 1,000|The human body is gross
Pinch your nose shut. Which of these can't you do for long?|Hum|Blink|Wink|Whistle|Weird but true
What's the medical word for your stomach growling?|Borborygmi|Gurglitis|Peristalsis|Rumblosis|The human body is gross
A man named Charles Osborne had the hiccups for how long?|68 years|68 hours|6 weeks|6 months|The human body is gross
Whether your earwax is wet or dry is mostly decided by what?|Your genes|Your diet|Your shampoo|Your star sign|The human body is gross
Why can't you tickle yourself?|Your brain sees it coming|Your skin ignores you|Your hands are too cold|You're not that funny|The human body is gross
When you hit your funny bone, what are you actually hitting?|A nerve|A tendon|A tiny bone|Your dignity|The human body is gross
How much of your brain do you actually use?|All of it|10%|25%|Depends on the day|Myth busting
About how many spiders does a person swallow in their sleep each year?|Basically none|About 8|About 50|One really big one|Myth busting
Your mouth makes about how much spit a day?|Around a liter|A teaspoon|A shot glass|A bucket|The human body is gross
What body part do humans have that no other animal does?|A chin|An appendix|A belly button|A tailbone|The human body is gross
In the 1830s, ketchup was sold in America as what?|Medicine|Hair gel|Bug spray|A love potion|Food crimes
Botanically, which of these is a berry?|A banana|A strawberry|A raspberry|A blackberry|Food crimes
Which food can stay edible for thousands of years if sealed?|Honey|Bread|Milk|Gas station sushi|Food crimes
The word avocado comes from an Aztec word that also meant what?|Testicle|Green butter|Little heart|Lazy fruit|Food crimes
Honey is nectar that bees have done what to?|Swallowed and spat up|Stomped on|Sat on|Sneezed on|Food crimes
Which animal's butt glands have been used for vanilla flavoring?|The beaver|The skunk|The otter|The raccoon|Food crimes
The red dye carmine, found in some candy and yogurt, comes from what?|Crushed bugs|Beets|Cherry pits|Tomato skins|Food crimes
The wasabi served outside Japan is usually what?|Dyed horseradish|Mashed peas|Spicy guacamole|Seaweed paste|Food crimes
Fanta was invented in 1940 in which country, when Coke syrup couldn't get in?|Germany|Italy|Brazil|Japan|Food crimes
Coca-Cola's original recipe contained a bit of what?|Cocaine|Absinthe|Coffee|Glitter|Food crimes
Until about 1950, 7 Up contained which mood drug?|Lithium|Caffeine|Melatonin|Nicotine|Food crimes
Graham crackers are named after a preacher who said bland food would curb what?|Lust|Laziness|Gambling|Snoring|Food crimes
In 1700s Britain, pineapples were such a status symbol that people did what?|Rented them for parties|Wore them as hats|Paid rent with them|Buried them with the dead|Food crimes
Caesar salad was invented in which country?|Mexico|Italy|Greece|Spain|Food crimes
Where was Hawaiian pizza invented?|Canada|Hawaii|Naples|Australia|Food crimes
German chocolate cake is named after what?|A guy named German|Germany|A German baker|A German king|Food crimes
Pringles' maker once argued in a UK court that Pringles are not what?|Potato crisps|Food|Snacks|Round|Laws that exist
A UK tax tribunal ruled that Jaffa Cakes are legally what?|Cakes|Biscuits|Sweets|Sandwiches|Laws that exist
In 2020, Ireland's top court ruled Subway's bread had too much of what to count as bread?|Sugar|Salt|Air|Cheese|Laws that exist
Napoleon was about 5 foot 7. For a Frenchman of his time, that was what?|About average|Tiny|Very tall|Illegal|History was strange
Cleopatra lived closer in time to which of these?|The Moon landing|Building the Great Pyramid|The last Ice Age|The first dinosaurs|History was strange
Which of these came first?|Oxford University|The Aztec Empire|The Inca Empire|The printing press|History was strange
Woolly mammoths were still alive when which of these was built?|The Great Pyramid|The Colosseum|The Leaning Tower|The first McDonald's|History was strange
Nintendo was founded in 1889 to make what?|Playing cards|Bicycles|Umbrellas|Fireworks|History was strange
Roman emperor Vespasian put a tax on what?|Pee|Beards|Sandals|Sneezing|Money
Which ruler put a tax on beards?|Peter the Great|Julius Caesar|Queen Victoria|Napoleon|Money
In 1932, Australia's army fought a 'war' against which bird, and lost?|The emu|The kookaburra|The cockatoo|The seagull|History was strange
The shortest war in history lasted about how long?|Under an hour|A long weekend|A full day|A week|History was strange
In 897, a pope put which defendant on trial?|A dead pope|A comet|A loaf of bread|A statue|History was strange
Which US president is in the National Wrestling Hall of Fame?|Abraham Lincoln|Jimmy Carter|Herbert Hoover|Grover Cleveland|History was strange
In WWII, Britain said carrots help you see in the dark to hide what?|Radar|Spy pigeons|Night vision goggles|Glow in the dark paint|History was strange
Did Vikings wear horned helmets into battle?|No, that's from an opera|Yes, always|Only the chiefs|Only at weddings|Myth busting
In 1952, Albert Einstein was offered what job?|President of Israel|Head of NASA|Swiss ambassador|Pope|History was strange
Athletes in the ancient Olympics usually competed wearing what?|Nothing|Togas|Just sandals|Matching tunics|History was strange
Mummy brown, a paint color used into the 1900s, was made from what?|Ground up mummies|Coffee grounds|Chocolate|River mud|History was strange
France last executed someone by guillotine in which year?|1977|1789|1848|1905|History was strange
Which was invented first?|The fax machine|The telephone|The light bulb|The radio|History was strange
In summer heat, the Eiffel Tower does what?|Grows about 15 cm taller|Shrinks a little|Sinks into the ground|Changes color|Weird but true
In his first video game, Mario's job was what?|Carpenter|Plumber|Chef|Mailman|Pop culture
In 1518, a crowd in Strasbourg couldn't stop doing what for weeks?|Dancing|Laughing|Sneezing|Singing|History was strange
In 1962, an epidemic of what shut schools in what's now Tanzania?|Laughing|Dancing|Hiccups|Sneezing|History was strange
The inventor of the Pringles can had some of his ashes buried in what?|A Pringles can|A cereal box|A soda can|A lava lamp|Weird but true
In 1859, the US and Britain nearly went to war over the death of what?|A pig|A horse|A cow|A goose|History was strange
A 1739 war between Britain and Spain is named after a captain's what?|Ear|Nose|Wig|Parrot|History was strange
Which country bans selling most chewing gum?|Singapore|Japan|Switzerland|Canada|Laws that exist
In Switzerland, it's illegal to own just one of which pet?|A guinea pig|A hamster|A tortoise|A snake|Laws that exist
In England, unmarked mute swans on open water belong to whom?|The Crown|Whoever feeds them|The nearest pub|Nobody|Laws that exist
A real UK law bans handling which fish in suspicious circumstances?|Salmon|Cod|Goldfish|Tuna|Laws that exist
Under an 1872 UK law, it's an offense to be drunk where?|In a pub|In your own bath|In your own bed|On your own sofa|Laws that exist
Canadian radio stations must play a minimum share of what?|Canadian music|Weather reports|Hockey scores|Apologies|Laws that exist
In Iceland, a new baby's name may need approval from what?|A naming committee|The president|The grandmother|A coin toss|Laws that exist
Since 2019, what can get you fined on Rome's Spanish Steps?|Sitting on them|Singing|Taking selfies|Wearing socks with sandals|Laws that exist
In Singapore, you can be fined for forgetting to do what in a public toilet?|Flush|Wash your hands|Lock the door|Say thank you|Laws that exist
By law, what is Canada's official national summer sport?|Lacrosse|Hockey|Curling|Canoeing|Laws that exist
Which cartoon animal's image is protected by a US federal law?|Smokey Bear|Mickey Mouse|Bugs Bunny|Snoopy|Laws that exist
What was the biggest banknote Zimbabwe ever printed?|100 trillion dollars|1 million dollars|1 billion dollars|1 quadrillion dollars|Money
In 2024, making a single US penny cost about how much?|Nearly 4 cents|Half a cent|Exactly 1 cent|A dollar|Money
US paper money is mostly made of what?|Cotton|Tree paper|Plastic|Recycled receipts|Money
In 2010, someone paid 10,000 bitcoin for what?|Two pizzas|A used car|A gaming laptop|A pet goat|Money
A man famously traded one red paperclip, step by step, up to what?|A house|A car|A boat|A farm|Money
Monopoly grew out of a 1904 game made to show the evils of what?|Landlords|Gambling|Banks|Board games|Money
What does the Monopoly man famously NOT have?|A monocle|A top hat|A mustache|A cane|Myth busting
On the island of Yap, people have long used what as money?|Giant stone discs|Shark teeth|Feathers|Tiny seashells|Money
What is the first video ever posted on YouTube about?|Elephants at a zoo|A cat on a piano|A skateboard fail|A guy eating a burrito|Internet life
What did the very first tweet say?|just setting up my twttr|hello world|is this thing on|first|Internet life
Why is junk email called spam?|A Monty Python sketch|It's an acronym|A hacker's cat's name|A typo of the word scam|Internet life
What was Google's original name?|BackRub|Googolplex|SearchMe|Lookit|Internet life
Amazon was nearly named Cadabra, but it sounded too much like what?|Cadaver|Candelabra|Cucaracha|A cough|Internet life
Bluetooth is named after what?|A Viking king|A dentist|A shark|A blueberry farm|Internet life
What's another official name for the # symbol?|Octothorpe|Pound cake|Hash brown|Waffle mark|Words
What's the name for symbols like #@$% that stand in for a swear word?|A grawlix|A cursicon|A swearoglyph|A blurt|Words
The first webcam was set up to watch what?|A coffee pot|A cat|A fish tank|A parking spot|Internet life
Facebook's Like button was almost called the what button?|Awesome|Cool|Yes|Thumb|Internet life
What did the first text message ever sent say?|Merry Christmas|Hello world|Can you hear me|Happy New Year|Internet life
The save icon in many apps is a picture of what?|A floppy disk|A tiny safe|An old TV|A toaster|Internet life
Which is the best-selling video game of all time?|Minecraft|GTA V|Wii Sports|Mario Kart 8|Internet life
Can you see the Great Wall of China from the Moon with your own eyes?|No|Yes, easily|Only at night|Only on clear days|Myth busting
Did Albert Einstein fail math in school?|No, he was great at it|Yes, twice|Only algebra|Only on purpose|Myth busting
Can lightning strike the same place twice?|Yes, often|Never|Only once a century|Only during a full moon|Myth busting
In The Empire Strikes Back, what does Darth Vader actually say?|No, I am your father|Luke, I am your father|Luke, I'm your dad|I am your father, Luke|Pop culture
What color is the black box on a plane?|Bright orange|Black|Silver|Camouflage green|Weird but true
What is the dot over a lowercase i called?|A tittle|A jot|A speck|A freckle|Words
What's the plastic tip on a shoelace called?|An aglet|A tiplet|A nib|A shoestopper|Words
What's the word for the smell of rain on dry ground?|Petrichor|Mudlark|Humidor|Rainmusk|Words
What is the official word for throwing someone out of a window?|Defenestration|Fenestricide|Glazectomy|Sillfall|Words
What is hippopotomonstrosesquippedaliophobia the fear of?|Long words|Hippos|Large monsters|Paperwork|Words
Which is the only US state with a one syllable name?|Maine|Utah|Ohio|Iowa|Words
Which is the only letter not in any US state's name?|Q|Z|X|J|Weird but true
The word muscle comes from a Latin word meaning what?|Little mouse|Strong arm|Tiny engine|Meat rope|Words
What's it called when a word stops sounding real after you repeat it?|Semantic satiation|Word fatigue|Lexical burnout|Echo blindness|Words
On Venus, which is longer?|A day|A year|They're the same|A Monday|Space
Astronauts say the smell of space on their suits is like what?|Seared steak|Fresh laundry|Vanilla|Wet dog|Space
Which planet could float in a big enough bathtub?|Saturn|Jupiter|Neptune|Mars|Space
Each year the Moon drifts away from Earth by about how much?|About 4 cm|About 4 m|About 4 km|Not at all|Space
Scientists think the clouds of Uranus would smell like what?|Rotten eggs|Fresh mint|Burnt toast|Nothing at all|Space
What color are sunsets on Mars?|Blue|Red|Green|Purple|Space
Apollo astronauts left 96 bags of what on the Moon?|Poop|Moon rocks|Snacks|Fan mail|Space
Which sport has been played on the Moon?|Golf|Tennis|Frisbee|Bowling|Sports
Which is wider, Australia or the Moon?|Australia|The Moon|Exactly the same|Depends on the tide|Places
The Canary Islands were named after which animal?|Dogs|Canaries|Seals|Cats|Places
Which country has the most time zones?|France|Russia|The United States|China|Places
Which country has the most pyramids?|Sudan|Egypt|Mexico|Peru|Places
Which US state is the farthest north, west AND east?|Alaska|Maine|Hawaii|Washington|Places
Which mountain's peak is farthest from the center of the Earth?|Chimborazo|Everest|K2|Kilimanjaro|Places
What is Scotland's official national animal?|The unicorn|The Loch Ness monster|The haggis|The red deer|Weird but true
On election day, Australians grab what snack at the polling place?|A democracy sausage|A ballot bun|A voter roll|A poll dog|Weird but true
Which of these used to be an Olympic event?|Tug of war|Pillow fighting|Hide and seek|Arm wrestling|Sports
Which of these once earned real Olympic medals?|Painting|Chess|Karaoke|Poker|Sports
The longest pro tennis match ever lasted how long?|Over 11 hours|About 3 hours|About 5 hours|About 7 hours|Sports
The first basketball hoops were what?|Peach baskets|Laundry bins|Metal buckets|Fishing nets|Sports
In bowling, what are three strikes in a row called?|A turkey|A hat trick|A hamburger|A triple dip|Sports
In golf, what is three under par on one hole called?|An albatross|An eagle|A birdie|A pterodactyl|Sports
The famous stock scream reused in hundreds of movies is called what?|The Wilhelm scream|The Hollywood yelp|The Boris shriek|The Gary gasp|Pop culture
In the original Wizard of Oz book, Dorothy's shoes were what color?|Silver|Ruby red|Gold|Green|Pop culture
Walt Disney almost named Mickey Mouse what?|Mortimer|Marvin|Milton|Maurice|Pop culture
How many fingers does Homer Simpson have on each hand?|4|5|3|6|Pop culture
Barbie's full name is Barbara Millicent what?|Roberts|Johnson|Barbiere|Mattel|Pop culture
Play-Doh was first sold as what?|Wallpaper cleaner|Toothpaste|Dental putty|Bread dough|Weird but true
Viagra was first tested as a treatment for what?|Chest pain|Hair loss|Hiccups|Jet lag|Weird but true
Velcro was inspired by what?|Burrs stuck to a dog|A cat's tongue|Gecko feet|Tangled hair|Weird but true
The microwave oven was invented after radar melted what?|A candy bar|A popsicle|A grilled cheese|A guy's eyebrows|Weird but true
What does the Q in Q-tips stand for?|Quality|Quick|Quiet|Quilted|Weird but true
Bananas are slightly what?|Radioactive|Magnetic|Carnivorous|Bioluminescent|Weird but true
"""

VIBE = """
How long could you survive a party without your phone?|Four minutes|All night, no problem
How likely are you to read the terms and conditions?|Never in my life|Every word, twice
How real is your 'on my way'?|Haven't showered yet|Already parked
How hard would your screen time report make your mom cry?|She'd be proud|Full intervention
How much of the group chat drama do you start?|Innocent bystander|I am the drama
How fast do you fold in an argument with a waiter?|Instantly, it's fine|Get me the manager
How cooked are you if the Wi-Fi goes down?|I'll read a book|Crying on hold with support
Your texting speed|Carrier pigeon|Typing before you hit send
How many tabs are open on your phone right now?|Two, like a monster|It just says infinity
How fake is your laugh at your boss's jokes?|Totally genuine|Oscar nominated
How likely are you to fake being asleep to dodge a chore?|Never, I'm a saint|Snoring on cue
How long do you stand staring into the open fridge?|In and out|Long enough to grow mold
How petty are you about who owes who $8?|Keep it, friend|Request sent with a note
How many unread emails are you sitting on?|Inbox zero|Five digits and climbing
How likely are you to say 'you too' when a waiter says enjoy?|Never once|Daily, and I die inside
How fast do you leave a party without saying bye?|Hug everyone twice|Gone, no trace
How likely are you to rehearse a phone call before making it?|Just dial|Wrote a full script
How much do you pretend to know about wine?|I drink the cheap one|I swirl and say oaky
How long could you last with no delivery apps?|Starving by Tuesday|I own a stove, relax
How many screenshots are in your camera roll?|A tasteful few|Thousands, zero context
How committed are you to a bit?|Drop it in seconds|Still doing one from 2019
How likely are you to steal a fry off someone's plate?|Never without asking|Already took three
How long can you keep a houseplant alive?|One weekend|It's older than me
How dramatic are you when you have a cold?|Quiet soldier|Writing my will
How likely are you to wave back at someone waving at someone else?|Never happened|Twice this week
How much of a backseat driver are you?|Silent passenger|Grabbing the wheel
How real is your gym membership?|I go daily|I pay to feel guilty
How likely are you to argue with a self checkout machine?|We're cool|Daily screaming match
How fast would you spoil a show you've seen?|Take it to the grave|Ending in one minute
How hard are you praying the plans get canceled?|My word is law|Already lit a candle
How long does your 'five more minutes' last?|Five minutes|Two business days
How organized is your Notes app?|Folders with labels|A grocery list from 2021
How likely are you to cry at a commercial?|Heart of stone|Sobbing at a car ad
How much do you talk to your pet like a person?|It's an animal|We have inside jokes
How likely are you to fake a phone call to avoid someone?|Never|Fake call on standby
How deep do you go when you check someone's profile?|Last three posts|Their cousin's wedding, 2014
How long do you leave a text on read?|Reply instantly|Read receipts on, no mercy
How likely are you to blame the dog?|I own my mistakes|I don't even have a dog
How long would you last on a dating reality show?|Gone the first night|Winning the finale
How much do you narrate your life in your head?|Silent mind|Full documentary voice
How likely are you to spoil a surprise party?|Locked vault|Told them by accident
How much do you fake knowing about cars?|I just nod|I say 'nice rims'
How likely are you to sing the wrong lyrics, loudly?|I know every word|Confident and wrong
How competitive do you get at board games?|Here for the snacks|Banned from one
How many times do you hit snooze?|Zero, I rise|Snooze is my alarm
How long would you last in a horror movie?|Dead in the first scene|Final survivor
How likely are you to reply-all by accident?|Never|It's kind of my brand
How likely are you to lose your car in a parking garage?|Know my spot|Reported it stolen
How fast would you get voted off a deserted island?|Island leader|Gone before lunch
How likely are you to say the food is great when it isn't?|Brutally honest|Best meal of my life
How likely are you to buy something from a 2am ad?|Never|I own the blender
How messy is your car right now?|Showroom floor|Archaeology dig
How many hobbies have you bought gear for, then quit?|Zero|A garage full
How long does it take you to pick a movie?|Thirty seconds|Movie's over, still picking
How much do you carry a group project?|Haven't opened the doc|Doing everyone's part
How likely are you to lose a fight with a seagull?|Never been tested|Lost twice already
How chatty are you with a rideshare driver?|Headphones in|Know his kids' names
How likely are you to lie about watching a show?|Always honest|Seen zero episodes
How likely are you to leave a one star review?|Never|Already drafting one
How much do you overpack?|One backpack|Three bags for a weekend
How early do you get to the airport?|Boarding as doors close|Four hours early
How likely are you to fake knowing the words at a concert?|I just sway|Mouthing pure gibberish
How fast do you answer 'where do you want to eat'?|Instant answer|Anywhere (I will veto)
How long would you survive alone in the woods?|Dead by sunset|Befriended a bear
How bad is your sense of direction?|Human compass|Lost in my own hallway
How much do you trust gas station sushi?|Wouldn't touch it|Lunch twice a week
How likely are you to drop everything to pet a dog?|I keep walking|Already on the floor
How long do you hold a grudge over a board game?|Forgot already|Still mad about 2017
How quickly do you get hangry?|Never hangry|Dangerous by noon
How good are you at talking your way out of trouble?|I just confess|Lawyers call me for tips
How likely are you to start a dance circle?|Watching from the wall|I am the circle
How many alarms do you set in the morning?|Just one|A full orchestra
How long are your voice memos?|I only type|It's a podcast now
How much of your personality is your coffee order?|Any coffee works|Seven modifications
How badly do you need the last word in a fight?|Let it go|Texting rebuttals at 3am
How brave are you in a haunted house?|Waiting in the car|Scaring the actors
How likely are you to get removed from a group chat?|Model member|Removed twice
How long before you open a 'we need to talk' text?|Open it immediately|Phone in the freezer
How likely are you to call when a text would do?|Texting only|I call, like a villain
How likely are you to fake an emergency to leave a party?|Never|My 'boss' calls on cue
How much spice can you actually handle?|Black pepper is a lot|I drink hot sauce
How good are you at keeping secrets?|Leaky faucet|Locked vault
How likely are you to survive a zombie outbreak?|Bitten in the parking lot|Running the compound
How loud do you sing in the car?|Silent drive|Full concert, windows down
How many times do you check that the door is locked?|Never, live free|Drove back home twice
How much do you overthink a text before sending it?|Just send it|Three drafts and a poll
How likely are you to rewatch a show instead of starting a new one?|Always something new|Tenth time, same show
"""

DOODLE = """
A raccoon filing its taxes
A vampire at the dentist
Grandma winning a rap battle
A pigeon stealing a whole sandwich
Your Wi-Fi router having a breakdown
A frog's first day at the office
An astronaut eating spaghetti
A cow on a trampoline
A ghost doing laundry
A giraffe in an elevator
A wizard stuck in traffic
A volcano making popcorn
A cactus giving a hug
A monkey at a job interview
A pirate on a jet ski
A spider knitting a sweater
An octopus playing drums
A unicorn at the car wash
A hamster in a space suit
A cowboy riding a duck
A dinosaur ice skating
A sloth winning a race
An alien ordering coffee
A bee with a briefcase
A whale in a swimming pool
A sunburned snowman
A ninja grocery shopping
A koala DJ
A turtle with a jetpack
A hippo doing ballet
A crab at a disco
A knight fighting a vacuum cleaner
A lion getting a haircut
A rocket made of cheese
A camel at the North Pole
A zombie at the office
A mummy at the spa
A worm in a top hat
A sheep counting people
A tornado of cats
A squirrel robbing a bank
A crocodile brushing its teeth
A haunted vending machine
A sunflower taking a selfie
A yeti on a surfboard
A goat on a roof
A toaster launching toast into space
A flamingo ice fishing
A dragon roasting marshmallows
A spaceship getting a parking ticket
A walrus taking a bubble bath
A family photo of potatoes
A parrot ordering pizza
A mouse lifting weights
A beard full of birds
A raccoon king on a trash can throne
A cloud raining spaghetti
A cyclops at the eye doctor
A snowman melting at a barbecue
A hot air balloon made of donuts
A soccer ball with a black eye
A wedding cake falling over
A penguin in a sauna
A snail with a racing stripe
An elephant scared of a mouse
A chef chasing a chicken
A pig in a tuxedo
A shoe with teeth
A pumpkin at a wedding
A bored superhero
A dog stuck in a sweater
A sad hot dog
A bear stuck in a revolving door
A shark trying on shoes
A cat knocking a cake off the table
A horse at a drive-thru
A skeleton trying to drink milk
A dog presenting at a board meeting
A ghost scared of a ghost
A burrito on a first date
A goldfish holding a garage sale
A knight losing a fight to a goose
An alien being abducted by a cow
A mosquito at a blood bank
A banana slipping on a person
A lobster running a marathon
A wizard whose wand is a breadstick
The tooth fairy getting robbed
A sandwich hiding from a dog
Santa on a treadmill
A duck in a courtroom
A pizza delivered by a dragon
A moose in a phone booth
A dog on trial for eating homework
A potato running for president
A grumpy cloud raining on one guy
A snowman buying a fan
A crab walking a tightrope
A robot vacuum chasing a cat
A lonely fridge at 3am
A phone at 1% battery panicking
A worm on a date with a noodle
An owl working the night shift
A bee stuck in a car
A chicken in a crosswalk pushing a stroller
A ghost trying to use a touchscreen
A T. rex trying to make the bed
A cactus at a balloon party
A pirate whose parrot won't shut up
Two hamsters in a sword fight
A seagull running off with a phone
A dad grilling in the rain
A snake trying on a belt
Your phone running away from you
A tiny dog bossing around a huge dog
A cat lawyer in court
A vampire sunbathing in a giant hat
A cow running a milkshake stand
A houseplant watering its owner
A goose chasing a businessman
A spider scared of a person
A bat napping on a ceiling fan
A turtle late for a meeting
A fish holding a fishing rod
Aliens confused by a traffic cone
A lonely sock in the dryer
A banana in a fake mustache
A hamster running a power plant
A penguin waiting for the bus
A giraffe in a turtleneck
A cat interrupting a video call
A sheep at the barber shop
A dragon afraid of a birthday candle
A pumpkin running away from Halloween
A slice of pizza on a waterslide
A blender with stage fright
A tornado at a garage sale
A sloth working a fast food counter
Two pigeons getting married
A mime stuck in a real box
A fly doing laps in a bowl of soup
Grandpa on a skateboard
A baby running a business meeting
A kangaroo with too much in its pouch
A bird building a nest out of fries
A robot crying at a wedding
An octopus doing eight chores at once
A shark in a kiddie pool
A cat terrified of a cucumber
The moon eating a slice of cheese
A worm doing the limbo
A giant dog sitting on a tiny lap
A hot dog in a sleeping bag
A cow failing to jump over the moon
A squirrel with a stash of stolen phones
A cheese running away from a mouse
A wizard waiting in line at the DMV
A volcano with the hiccups
A frog with a tiny umbrella
A pigeon wearing a hard hat
An ant carrying a whole pizza
A llama spitting on a photographer
Bigfoot taking a blurry photo of a person
A mermaid at the laundromat
A gingerbread man escaping a bakery
A unicorn stuck in a fence
"""

FIB = """
The strangest thing you've kept alive
A celebrity you've been mistaken for
The worst thing you've said to a waiter
A time you got kicked out of somewhere
Something you've done at 3am
The most money you've lost on something dumb
An injury with a stupid backstory
A job you lasted one day at
A time you had to explain yourself to a cop
The weirdest thing you've found in your food
A time you got stuck somewhere overnight
Something you won that you didn't deserve
A lie you told that got way out of hand
The weirdest place you've fallen asleep
Something you ate on a dare
A text you sent to the wrong person
A time an animal attacked you
A time you went viral (a little)
Something you broke and never confessed to
The worst gift you've ever given
A school rule that exists because of you
A time you got locked out in your pajamas
A contest you entered for no reason
Something you believed way too long as a kid
The weirdest thing you've ever googled
An event you crashed without an invite
A skill you learned from a video and actually used
A fake name you've given someone
A time you got lost in another country
The most expensive thing you've broken
A time you were on TV or the radio
A wedding where something went wrong
Something you got banned from
A family vacation disaster
A time you cried somewhere very public
A hobby you were obsessed with for one month
The weirdest role you've played in a school play
The longest you've gone without sleep, and why
An animal that has stolen from you
A wrong order you got and kept anyway
A bet you lost and had to pay up on
Something you've had to be rescued from
The strangest person you've sat next to on a plane
A refund you got that you didn't deserve
A record you hold (official or not)
A party that got shut down
Someone you ghosted by accident
A time you pretended to be someone else
A time you embarrassed yourself in front of a boss
A weird chore your parents made you do
Something you did to get out of a test
A time you got stuck in an elevator, ride or tree
Something you bought from a late night ad
A prank that went way too far
The worst date you've been on
A time you were confidently wrong in public
Something you did just for a free T-shirt
A celebrity who has replied to you
A dream you had that came true
A nickname with a terrible origin story
A sport you were weirdly good at for one season
A time you hid from someone you knew
Something in your car that has no reason to be there
A time you got scammed
The worst way you've found out big news
An accent you faked for way too long
A time a teacher called home about you
Something you lost and found years later
The weirdest thing you've seen at an airport
A time you set off an alarm
A food you've eaten that you still can't explain
The worst thing you've done to a rental
"""


def lines(block):
    return [line.strip() for line in block.strip().splitlines() if line.strip()]


questions = []
for line in lines(TRIVIA):
    parts = line.split("|")
    assert len(parts) == 6, line
    for part in parts:
        check_text(part)
    assert len(set(parts[1:5])) == 4, line
    questions.append({"q": parts[0], "a": parts[1:5], "c": 0, "cat": parts[5]})
assert len({q["q"] for q in questions}) == len(questions)

scales = []
for line in lines(VIBE):
    parts = line.split("|")
    assert len(parts) == 3, line
    for part in parts:
        check_text(part)
    scales.append({"q": parts[0], "low": parts[1], "high": parts[2]})
assert len({s["q"] for s in scales}) == len(scales)

doodles = lines(DOODLE)
ideas = lines(FIB)
for item in doodles + ideas:
    check_text(item)
    assert len(item) <= 60, item
assert len(set(doodles)) == len(doodles), [d for d in doodles if doodles.count(d) > 1]
assert len(set(ideas)) == len(ideas)

save("buzz", {"questions": questions})
save("vibe", {"scales": scales})
save("doodle", {"prompts": doodles})
save("fib", {"prompts": ideas})
print(len(questions), "questions,", len(scales), "scales,", len(doodles), "doodles,", len(ideas), "fib ideas")
