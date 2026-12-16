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
What gas do plants take in from the air to make food?|Carbon dioxide|Oxygen|Nitrogen|Helium|Science
What is the chemical symbol for gold?|Au|Ag|Gd|Go|Science
How many bones are in the adult human body?|206|186|226|306|Human body
Which planet is known as the Red Planet?|Mars|Venus|Jupiter|Mercury|Space
What is the hardest natural substance?|Diamond|Quartz|Granite|Iron|Science
At sea level, water boils at how many degrees Celsius?|100|90|120|80|Science
Which part of a cell holds most of its DNA?|The nucleus|The membrane|The ribosome|The cytoplasm|Science
What is the largest organ of the human body?|The skin|The liver|The brain|The lungs|Human body
Which blood type is known as the universal donor?|O negative|AB positive|A positive|B negative|Human body
What force keeps us on the ground?|Gravity|Magnetism|Friction|Inertia|Science
H2O is better known as what?|Water|Salt|Hydrogen peroxide|Oxygen|Science
Which planet has the most famous rings?|Saturn|Neptune|Mars|Venus|Space
What is the closest star to Earth?|The Sun|Sirius|Polaris|Proxima Centauri|Space
How many legs does a spider have?|8|6|10|12|Animals
Water freezes at how many degrees Fahrenheit?|32|0|12|40|Science
Which organ pumps blood around the body?|The heart|The lungs|The kidneys|The liver|Human body
What is the largest planet in our solar system?|Jupiter|Saturn|Neptune|Earth|Space
What do bees make?|Honey|Maple syrup|Milk|Silk|Animals
What is the main gas in the air we breathe?|Nitrogen|Oxygen|Carbon dioxide|Argon|Science
Sound travels fastest through which of these?|Steel|Air|Water|A vacuum|Science
Which vitamin does your skin make from sunlight?|Vitamin D|Vitamin C|Vitamin A|Vitamin B12|Human body
How many planets are in our solar system?|8|9|7|10|Space
Which planet is closest to the Sun?|Mercury|Venus|Mars|Earth|Space
What is the capital of Japan?|Tokyo|Osaka|Kyoto|Seoul|Places
What is the largest ocean on Earth?|The Pacific|The Atlantic|The Indian|The Arctic|Places
Which country is shaped like a boot?|Italy|Spain|Greece|Portugal|Places
What is the capital of Australia?|Canberra|Sydney|Melbourne|Perth|Places
What is the longest river in South America?|The Amazon|The Parana|The Orinoco|The Magdalena|Places
Mount Everest sits on the border of Nepal and which country?|China|India|Bhutan|Pakistan|Places
What is the capital of Canada?|Ottawa|Toronto|Vancouver|Montreal|Places
The Sahara Desert is on which continent?|Africa|Asia|Australia|South America|Places
What is the smallest country in the world?|Vatican City|Monaco|San Marino|Malta|Places
Which US state is made up of islands in the Pacific?|Hawaii|Alaska|Florida|California|Places
What is the capital of France?|Paris|Lyon|Marseille|Nice|Places
In which country are the pyramids of Giza?|Egypt|Mexico|Peru|Sudan|Places
What is the capital of Italy?|Rome|Milan|Venice|Florence|Places
Which is the largest US state by area?|Alaska|Texas|California|Montana|Places
The Great Barrier Reef is off the coast of which country?|Australia|Indonesia|Brazil|Mexico|Places
What is the capital of Spain?|Madrid|Barcelona|Seville|Lisbon|Places
Which ocean lies between Africa and Australia?|The Indian Ocean|The Atlantic Ocean|The Pacific Ocean|The Southern Ocean|Places
What is the capital of Germany?|Berlin|Munich|Frankfurt|Vienna|Places
Rio de Janeiro is in which country?|Brazil|Argentina|Portugal|Mexico|Places
Which US city is nicknamed the Big Apple?|New York City|Chicago|Boston|Los Angeles|Places
What is the capital of Egypt?|Cairo|Alexandria|Giza|Luxor|Places
Which country has a maple leaf on its flag?|Canada|Sweden|Norway|Japan|Places
Which mountain range runs down the west side of South America?|The Andes|The Alps|The Rockies|The Himalayas|Places
What is the capital of the United Kingdom?|London|Edinburgh|Manchester|Dublin|Places
Who was the first president of the United States?|George Washington|Abraham Lincoln|Thomas Jefferson|John Adams|History
In what year did people first land on the Moon?|1969|1959|1975|1965|History
Which ship sank on its first voyage in 1912?|The Titanic|The Lusitania|The Britannic|The Mayflower|History
Who painted the Mona Lisa?|Leonardo da Vinci|Michelangelo|Raphael|Vincent van Gogh|History
Which civilization built Machu Picchu?|The Inca|The Aztec|The Maya|The Romans|History
In which city is the Colosseum?|Rome|Athens|Naples|Istanbul|History
Who wrote Romeo and Juliet?|William Shakespeare|Charles Dickens|Jane Austen|Mark Twain|History
Which wall came down in 1989?|The Berlin Wall|Hadrian's Wall|The Great Wall|The Western Wall|History
Who was the first person to walk on the Moon?|Neil Armstrong|Buzz Aldrin|Yuri Gagarin|John Glenn|History
Who was the first person in space?|Yuri Gagarin|Neil Armstrong|Alan Shepard|John Glenn|History
Which country gave the Statue of Liberty to the United States?|France|England|Spain|Italy|History
In which year did World War II end?|1945|1918|1939|1950|History
What were Viking ships called?|Longships|Galleons|Junks|Clippers|History
Who is credited with patenting the telephone in 1876?|Alexander Graham Bell|Thomas Edison|Nikola Tesla|Samuel Morse|History
Whose nearly untouched tomb was found in Egypt in 1922?|Tutankhamun|Ramses II|Cleopatra|Khufu|History
The Renaissance began in which country?|Italy|France|England|Greece|History
Who came up with the theory of relativity?|Albert Einstein|Isaac Newton|Galileo Galilei|Nikola Tesla|History
What is the largest animal known to have ever lived?|The blue whale|The African elephant|The megalodon|Brachiosaurus|Animals
What is the fastest land animal?|The cheetah|The lion|The pronghorn|The greyhound|Animals
How many hearts does an octopus have?|3|1|2|8|Animals
What is a baby kangaroo called?|A joey|A kit|A cub|A calf|Animals
Which bird is famous for copying human speech?|The parrot|The pigeon|The owl|The penguin|Animals
What do giant pandas mostly eat?|Bamboo|Fish|Berries|Grass|Animals
Which mammal can truly fly?|The bat|The flying squirrel|The sugar glider|The colugo|Animals
What is a group of lions called?|A pride|A pack|A herd|A school|Animals
How many legs does an insect have?|6|8|4|10|Animals
Which animal is called the ship of the desert?|The camel|The horse|The elephant|The donkey|Animals
What is the tallest animal on Earth?|The giraffe|The elephant|The ostrich|The moose|Animals
What does a caterpillar turn into?|A butterfly or moth|A beetle|A dragonfly|A bee|Animals
What is the largest species of shark?|The whale shark|The great white|The hammerhead|The tiger shark|Animals
A tadpole grows up to be what?|A frog|A fish|A turtle|A snake|Animals
Which striped black and white animal lives wild in Africa?|The zebra|The panda|The skunk|The tapir|Animals
What is a female deer called?|A doe|A mare|A sow|A ewe|Animals
What is the tallest kind of penguin?|The emperor penguin|The king penguin|The Adelie penguin|The rockhopper penguin|Animals
Which country is the home of pizza?|Italy|Greece|France|The United States|Food
What is sushi often wrapped in?|Seaweed|Rice paper|Lettuce|Banana leaf|Food
Guacamole is mostly made from which fruit?|Avocado|Lime|Tomato|Pea|Food
What is the main ingredient in hummus?|Chickpeas|Lentils|Peanuts|Black beans|Food
Which nut is used to make marzipan?|Almond|Walnut|Cashew|Hazelnut|Food
Which spice gives curry its yellow color?|Turmeric|Saffron|Paprika|Cumin|Food
Which fruit wears its seeds on the outside?|Strawberry|Raspberry|Kiwi|Blueberry|Food
What is the main ingredient in an omelette?|Eggs|Milk|Flour|Cheese|Food
Feta cheese comes from which country?|Greece|Italy|France|Spain|Food
Which pasta is shaped like little bow ties?|Farfalle|Penne|Fusilli|Rigatoni|Food
What is tofu made from?|Soybeans|Rice|Chickpeas|Wheat|Food
Which vegetable makes people cry when they cut it?|Onion|Garlic|Carrot|Celery|Food
Kimchi is a famous dish from which country?|Korea|Japan|China|Thailand|Food
Which drink is made from fermented grapes?|Wine|Beer|Cider|Sake|Food
Most bread flour is made from which grain?|Wheat|Rice|Corn|Oats|Food
What is the name of our galaxy?|The Milky Way|Andromeda|Orion|The Whirlpool|Space
Which planet spins on its side?|Uranus|Neptune|Saturn|Venus|Space
About how long does Earth take to go around the Sun?|365 days|30 days|24 hours|100 days|Space
What is the hottest planet in our solar system?|Venus|Mercury|Mars|Jupiter|Space
What was the first artificial satellite called?|Sputnik 1|Apollo 11|Explorer 1|Vostok 1|Space
What mostly causes the ocean tides?|The Moon's gravity|The wind|Earthquakes|The Sun's heat|Space
Which dwarf planet used to be called the ninth planet?|Pluto|Ceres|Eris|Makemake|Space
How many players does a soccer team have on the field?|11|9|10|12|Sports
In which sport do you hit a shuttlecock?|Badminton|Tennis|Squash|Table tennis|Sports
How many rings are on the Olympic flag?|5|4|6|7|Sports
In bowling, what is knocking down every pin with your first ball called?|A strike|A spare|A split|A turkey|Sports
Which sport is played at Wimbledon?|Tennis|Golf|Cricket|Polo|Sports
How many points is a touchdown worth in American football?|6|7|3|5|Sports
In golf, what is one under par on a hole called?|A birdie|An eagle|A bogey|An albatross|Sports
How many minutes long is a regular NBA game?|48|40|60|36|Sports
How many holes are in a standard round of golf?|18|9|12|21|Sports
Judo was created in which country?|Japan|China|Korea|Brazil|Sports
In which sport would you do a slam dunk?|Basketball|Volleyball|Tennis|Rugby|Sports
A marathon is about how long?|42 km|26 km|10 km|50 km|Sports
How many strings does a standard guitar have?|6|4|5|8|Music and movies
How many keys are on a standard piano?|88|76|92|64|Music and movies
What is a group of four musicians called?|A quartet|A trio|A quintet|A duet|Music and movies
Which composer kept writing music after losing his hearing?|Ludwig van Beethoven|Wolfgang Amadeus Mozart|Johann Sebastian Bach|Frederic Chopin|Music and movies
What did Cinderella leave behind at the ball?|A glass slipper|A crown|A necklace|A glove|Music and movies
What is the toy cowboy in Toy Story called?|Woody|Buzz|Jessie|Andy|Music and movies
What color is Pac-Man?|Yellow|Red|Blue|Green|Music and movies
How many colors are in a rainbow?|7|5|6|8|Science
What is the wizard school in Harry Potter called?|Hogwarts|Durmstrang|Beauxbatons|Ilvermorny|Music and movies
Whose nose grew every time he told a lie?|Pinocchio|Peter Pan|Aladdin|Hansel|Music and movies
How many sides does a hexagon have?|6|5|7|8|Numbers
What is 12 times 12?|144|124|132|154|Numbers
How many days are in a leap year?|366|365|364|367|Numbers
How many minutes are in a day?|1,440|1,200|2,400|1,000|Numbers
Which month has the fewest days?|February|April|June|November|Numbers
What is the square root of 81?|9|8|7|11|Numbers
How many continents are there?|7|5|6|8|Places
Which language has the most native speakers?|Mandarin Chinese|English|Spanish|Hindi|Words
How many cards are in a deck without the jokers?|52|50|54|48|Numbers
What is a word that reads the same backwards, like racecar?|A palindrome|An anagram|A homophone|An acronym|Words
How many zeros are in one million?|6|5|7|9|Numbers
The Roman numeral X stands for what number?|10|5|50|100|Numbers
What is the main language of Brazil?|Portuguese|Spanish|English|French|Words
How many hours are in a week?|168|148|144|172|Numbers
What color do you get by mixing blue and yellow?|Green|Purple|Orange|Brown|Science
Which planet has the Great Red Spot?|Jupiter|Mars|Saturn|Neptune|Space
How many teeth does an adult usually have?|32|28|30|36|Human body
The cornea and the retina are parts of what?|The eye|The ear|The heart|The skin|Human body
What is the longest bone in the human body?|The femur|The spine|The humerus|The tibia|Human body
What do red blood cells carry around the body?|Oxygen|Sugar|Water|Hormones|Human body
Which is the largest desert in Asia?|The Gobi|The Sahara|The Kalahari|The Mojave|Places
What is the capital of Mexico?|Mexico City|Cancun|Guadalajara|Monterrey|Places
Which country is home to the kangaroo?|Australia|New Zealand|South Africa|Argentina|Animals
What is the largest continent?|Asia|Africa|North America|Europe|Places
Which metal is liquid at room temperature?|Mercury|Lead|Tin|Aluminum|Science
How many sides does a triangle have?|3|4|5|6|Numbers
What is the capital of Greece?|Athens|Sparta|Thessaloniki|Corinth|Places
Which planet do we live on?|Earth|Mars|Venus|Mercury|Space
"""

VIBE = """
How much of a morning person are you?|Night owl forever|Up with the sun
How spicy do you like your food?|Ketchup is spicy|Bring the ghost peppers
How messy is your room right now?|Spotless|Disaster zone
How good are you at keeping secrets?|Leaky faucet|Locked vault
How likely are you to cry at a movie?|Stone cold|Tissues ready
How competitive are you at board games?|Just here for fun|Flipping the table
How much do you love camping?|Never again|Born for it
How fast do you reply to texts?|Days later|Instantly
How brave are you with scary movies?|Hide under a blanket|Watch alone at midnight
How good is your sense of direction?|Lost in my own house|Human compass
How much do you sing in the shower?|Never|Full concert
How adventurous are you with food?|Plain pasta please|I'll try anything
How organized is your phone's home screen?|Chaos|Color coded
How likely are you to talk to strangers?|Never|Best friends by the end
How much do you plan a trip ahead?|Wing it|Every minute planned
How good are you at dancing?|Two left feet|Main character
How much of a gamer are you?|What's a controller|Pro player
How loud is your laugh?|Silent giggle|Heard next door
How much do you love the cold?|Hate it|Winter forever
How likely are you to survive a zombie outbreak?|First to go|Last one standing
How patient are you in traffic?|Furious|Calm as a monk
How often do you lose your keys?|Never|Every single day
How good are you at cooking?|Burnt toast|Chef's kiss
How much do you love dogs?|Not a dog person|Would adopt them all
How much do you love cats?|Allergic to the idea|Cat person to the core
How likely are you to go skydiving?|Never ever|Already booked
How dramatic are you?|Calm and steady|Award winning
How good is your memory?|Goldfish|Elephant
How much do you care about fashion?|Whatever is clean|Always dressed up
How early do you show up to things?|Fashionably late|An hour early
How much social battery do you have tonight?|Running on empty|Fully charged
How good are you at lying?|Terrible|Unbeatable poker face
How much do you love surprises?|Hate them|Surprise me always
How tidy is your car?|Rolling trash can|Showroom clean
How much do you trust online reviews?|Not at all|Totally
How often do you snack at night?|Never|Every night
How much do you love roller coasters?|Never again|Front row every time
How handy are you with tools?|Call someone|Built my own shed
How likely are you to win a reality show?|Out in episode one|Crowned the winner
How good are you at saving money?|Already spent it|Retiring early
How much do you love the beach?|Sand everywhere, no thanks|Beach every weekend
How competitive are you at sports?|Just vibing|Win at all costs
How likely are you to sing karaoke?|Never|Already holding the mic
How good are you at remembering birthdays?|Forget my own|Never miss one
How much would you enjoy living in space?|Get me home|Pack my bags
How afraid are you of spiders?|I'd pet one|Moving out forever
How much do you love horror movies?|Can't watch them|Horror every night
How chatty are you first thing in the morning?|Do not speak to me|Chatting before coffee
How likely are you to fall asleep during a movie?|Wide awake|Asleep in ten minutes
How good are you at giving gifts?|Gift cards forever|Perfect every time
How much do you love working out?|Couch forever|Gym every day
How likely are you to go viral?|Never online|Already famous
How picky are you about pizza toppings?|Anything goes|Very specific order
How much do you overthink a text before sending it?|Just send it|Three drafts minimum
How likely are you to own a weird pet?|Goldfish at most|Already have a snake
How much do you love musicals?|Please stop singing|Know every word
How likely are you to eat food that fell on the floor?|Never|Five second rule
How much do you love long road trips?|Are we there yet|Drive all day
How likely are you to argue with a referee?|Never|Every game
How good are you at keeping plants alive?|Plant killer|Jungle at home
How much do you love being the center of attention?|Hide me|Spotlight please
How often do you check your phone?|Barely|Every minute
How likely are you to read the instructions first?|Never|Cover to cover
How much do you like trying new hobbies?|Same old me|New hobby every month
"""

DOODLE = """
A cat in a bathtub
A dog driving a car
A pizza wearing sunglasses
A shark at the dentist
A snowman in the desert
An astronaut eating spaghetti
A cow on a trampoline
A ghost doing laundry
A robot walking a dog
A penguin on vacation
A dragon at a birthday party
A giraffe in an elevator
A wizard stuck in traffic
A tiny horse
A giant sandwich
A volcano making popcorn
A bear at the gym
A fish riding a bicycle
A cactus giving a hug
A monkey at a job interview
A pirate on a jet ski
A cupcake with a mustache
A frog wearing a crown
A spider knitting a sweater
A chicken crossing the road
An octopus playing drums
A snail in a race
A unicorn at the car wash
A mermaid at the mall
A superhero doing taxes
A taco with legs
A vampire at the beach
A burger on a skateboard
A sleeping dragon
A hamster in a space suit
Grandma on a motorcycle
A cowboy riding a duck
A rainy day picnic
A dinosaur ice skating
A broken umbrella
A pig in a tuxedo
A sloth winning a race
A tea party with bees
An alien ordering coffee
A bee with a briefcase
A whale in a swimming pool
The moon wearing pajamas
A tree house castle
A sneezing elephant
A clown in a tiny car
A lighthouse in a storm
A sunburned snowman
A detective cat
A birthday cake on fire
A ninja grocery shopping
A baby dinosaur hatching
A koala DJ
An owl reading a book
A turtle with a jetpack
A tower of pancakes
A sad hot dog
A bird stealing fries
A hippo doing ballet
A crab at a disco
A knight fighting a vacuum cleaner
A flying carpet in traffic
A melting ice cream truck
A lion getting a haircut
A rocket made of cheese
A kangaroo boxing
A camel at the North Pole
A zombie at the office
A rainbow sneezing
A balloon animal zoo
A mummy at the spa
A worm in a top hat
A sheep counting people
A goldfish escaping its bowl
A party on the moon
A tornado of cats
A bicycle built for ten
A queen eating cereal
A tiny door in a tree
A pumpkin at a wedding
A squirrel robbing a bank
A crocodile brushing its teeth
A pineapple wearing headphones
A haunted vending machine
An angry cloud
A sunflower taking a selfie
A snake in a sweater
A bunny doing magic tricks
A snowball fight in summer
A yeti on a surfboard
A dog doing yoga
A broomstick race
A sandcastle city
A giant meatball rolling downhill
A goat on a roof
A train made of candy
An elephant scared of a mouse
A toaster launching toast into space
A sleepy volcano
A haunted bicycle
A flamingo ice fishing
A chef chasing a chicken
A dragon roasting marshmallows
A spaceship getting a parking ticket
A walrus taking a bubble bath
A knight on a scooter
A hedgehog hugging a balloon
A monster under the bed
A family photo of potatoes
A stack of sleeping cats
A parrot ordering pizza
A mouse lifting weights
A beard full of birds
A raccoon king on a trash can throne
A cloud raining spaghetti
A shoe with teeth
A cyclops at the eye doctor
A tiger in pajamas
A dog stuck in a sweater
A fish out of water
A cat stuck in a tree
A man running from a bee
A robot in love
A snowman melting at a barbecue
A bat hanging from a lamp
A hot air balloon made of donuts
A pirate ship in a bathtub
A soccer ball with a black eye
A bored superhero
A kid with a giant ice cream
A cat ruling the world
A banana phone call
A dog delivering mail
A wedding cake falling over
A penguin in a sauna
A snail with a racing stripe
"""

FIB = """
A place you've traveled
A weird food you've eaten
A famous person you've met
A talent you have
Your first job
An injury you've had
Something you're scared of
A pet you've owned
A strange habit
Something you won
A time you got in trouble
A sport you played
A concert you went to
Something you collect
A hidden skill
Your childhood dream job
Something you broke
Your worst haircut
A movie you've seen too many times
A song you know every word to
An embarrassing moment
A place you got lost
A food you can't stand
Something you're allergic to
A rule you broke
Your first car
A record you hold
A language you speak
A hobby you quit
A dare you did
Something you built
An award you won
Something you can't do
A family tradition
A nickname you had
A weird dream
A wild animal you've seen
A time you were on stage
A prank you pulled
Your strangest job
Something in your bag right now
A food you could eat every day
A fear you got over
The longest you've stayed awake
Something you're weirdly good at
A celebrity you look like
A bone you've broken
A place you've slept
A class you loved
A thing you did as a kid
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
