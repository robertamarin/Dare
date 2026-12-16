"""Writes the word decks for No Peeking (the forehead guessing game).

Usage: python store/make_word_decks.py <path to Dare/Content/en/decks>

Each deck is a title, a tagline that says how clues are given, and a list of
words, one per line. The files come out in the same one-card-per-line layout
as the dare decks. Edit the lists here and run it again; ids follow the order,
so add new words at the end of a list to keep the old ids stable.
"""
import json
import os
import sys

DECKS = [
    ("peek-mix", "Anything Goes", "Everyday stuff. Describe it any way you like, just never say it.", """
Toothbrush
Umbrella
Traffic jam
Alarm clock
Selfie
Hiccups
Sunburn
Elevator
Parking ticket
Bubble wrap
Shopping cart
Remote control
Password
Pillow fight
Vending machine
Escalator
Wi-Fi
Group chat
Voicemail
Flip-flops
Backpack
Lawn mower
Doorbell
Trampoline
Fire drill
Road trip
Karaoke
Sleepover
Surprise party
Piggy bank
Treadmill
Hammock
Fireworks
Snowman
Sandcastle
Roller coaster
Haunted house
Bunk bed
Yard sale
Bubble bath
Paper airplane
Rubber duck
Hula hoop
Skateboard
Candle
Ladder
Mirror
Wallet
Sunglasses
Headphones
Screenshot
Autocorrect
Low battery
Spam email
Jet lag
Brain freeze
Goosebumps
Daydream
Nightmare
Yawn
Wink
High five
Thumb war
Staring contest
Pinky promise
Inside joke
Dad joke
Tongue twister
Magic trick
Scavenger hunt
Treasure map
Time machine
Quicksand
Tornado
Rainbow
Avalanche
Black hole
Full moon
Shooting star
Campfire
Tent
Fishing rod
Hot air balloon
Parachute
Submarine
Tow truck
Ice cream truck
School bus
Speed bump
Car wash
Drive-through
Laundry day
Dust bunny
Junk drawer
Leftovers
Lost and found
Waiting room
Monday
Tooth fairy
Fortune cookie
"""),
    ("peek-act", "No Talking", "Act it out. Not one word, not one sound.", """
Brushing your teeth
Walking a dog
Changing a diaper
Taking a selfie
Riding a horse
Flipping a pancake
Surfing
Fishing
Bowling
Juggling
Jumping rope
Lifting weights
Doing yoga
Skydiving
Swimming
Ice skating
Skiing
Climbing a ladder
Painting a wall
Mowing the lawn
Washing a car
Folding laundry
Ironing a shirt
Vacuuming
Making a bed
Chopping onions
Eating spaghetti
Eating a lemon
Opening a present
Blowing out candles
Blowing up a balloon
Putting on makeup
Shaving
Tying a tie
Tying shoelaces
Zipping up tight jeans
Walking on ice
Walking on hot sand
Walking a tightrope
Stuck in an elevator
Riding a roller coaster
Driving a bus
Parallel parking
Hitchhiking
Directing traffic
Going through airport security
Getting a shot
Getting a haircut
Trying to stay awake
Sleepwalking
Sneezing
Stubbing your toe
Stepping on gum
Slipping on a banana peel
Running from a bee
Swatting a fly
Catching a fish
Feeding ducks
Milking a cow
Riding a bull
Throwing a lasso
Sword fighting
Boxing
Karate
Arm wrestling
Tug of war
Playing the drums
Playing the violin
Air guitar
Conducting an orchestra
Ballet
Breakdancing
Doing the robot
Doing the limbo
Proposing
Rocking a baby
Building a snowman
Snowball fight
Flying a kite
Blowing bubbles
Playing fetch
Carrying something heavy
Pushing a broken-down car
Trapped in a glass box
Zombie
Ninja
Superhero landing
Astronaut on the moon
Runway model
Bodybuilder
Baby learning to walk
Penguin
Umbrella in a storm
Losing your phone
Watching a scary movie
Winning the lottery
Walking into a spiderweb
Shoes two sizes too small
Assembling furniture
Waiting for a text back
"""),
    ("peek-zoo", "Zoo Break", "Animals. Describe them, act them, make the noise.", """
Elephant
Giraffe
Penguin
Kangaroo
Flamingo
Octopus
Sloth
Hedgehog
Peacock
Chameleon
Platypus
Koala
Panda
Gorilla
Hippo
Rhino
Zebra
Cheetah
Lion
Tiger
Polar bear
Grizzly bear
Wolf
Fox
Raccoon
Skunk
Squirrel
Beaver
Otter
Seal
Walrus
Dolphin
Whale
Shark
Jellyfish
Seahorse
Starfish
Crab
Lobster
Shrimp
Squid
Stingray
Swordfish
Goldfish
Piranha
Crocodile
Turtle
Frog
Snake
Lizard
Iguana
Eagle
Owl
Parrot
Pigeon
Seagull
Woodpecker
Hummingbird
Ostrich
Swan
Duck
Goose
Rooster
Turkey
Chicken
Cow
Pig
Sheep
Goat
Horse
Donkey
Llama
Camel
Moose
Deer
Bat
Mouse
Hamster
Rabbit
Guinea pig
Porcupine
Armadillo
Anteater
Meerkat
Hyena
Baboon
Orangutan
Lemur
Bee
Butterfly
Ladybug
Mosquito
Spider
Scorpion
Snail
Ant
Firefly
Grasshopper
Caterpillar
Unicorn
Dragon
T. rex
"""),
    ("peek-food", "Snack Attack", "Food and drinks. Make them hungry.", """
Pizza
Sushi
Taco
Burrito
Hamburger
Hot dog
French fries
Nachos
Popcorn
Pretzel
Donut
Bagel
Croissant
Pancakes
Waffles
French toast
Omelet
Bacon
Cereal
Oatmeal
Spaghetti
Lasagna
Mac and cheese
Ramen
Dumplings
Fried rice
Curry
Kebab
Falafel
Hummus
Guacamole
Salsa
Quesadilla
Chicken wings
Chicken nuggets
Fish and chips
Steak
Meatballs
Ribs
Corn dog
Grilled cheese
Peanut butter and jelly
Club sandwich
Caesar salad
Coleslaw
Mashed potatoes
Baked potato
Onion rings
Garlic bread
Tomato soup
Chili
Corn on the cob
Pickle
Olive
Avocado
Pineapple
Watermelon
Coconut
Mango
Banana
Strawberry
Blueberry
Lemon
Cherry
Grapes
Broccoli
Mushroom
Jalapeño
Garlic
Ice cream
Milkshake
Brownie
Cupcake
Cheesecake
Apple pie
Cookie dough
Chocolate chip cookie
Cotton candy
Marshmallow
Gummy bears
Lollipop
Bubble gum
Candy cane
Gingerbread
Birthday cake
Whipped cream
Maple syrup
Ketchup
Mustard
Hot sauce
Soy sauce
Honey
Coffee
Iced tea
Lemonade
Smoothie
Hot chocolate
Orange juice
Sparkling water
Energy drink
"""),
    ("peek-movies", "Movie Night", "Movies. Tell the plot without a single word of the title.", """
Titanic
Jaws
Star Wars
Jurassic Park
The Lion King
Toy Story
Finding Nemo
Shrek
Frozen
Home Alone
The Matrix
Forrest Gump
The Godfather
Rocky
Top Gun
Back to the Future
Ghostbusters
E.T.
Indiana Jones
Avatar
Inception
Gladiator
The Wizard of Oz
King Kong
Godzilla
Spider-Man
Batman
Superman
The Avengers
Black Panther
Iron Man
Wonder Woman
Harry Potter
The Lord of the Rings
Pirates of the Caribbean
Mission: Impossible
James Bond
Fast and Furious
Transformers
The Hunger Games
Twilight
Mean Girls
Legally Blonde
Clueless
Grease
Dirty Dancing
Pretty Woman
The Notebook
La La Land
Mamma Mia
The Greatest Showman
Barbie
Oppenheimer
Joker
Psycho
The Shining
Scream
Halloween
A Quiet Place
Get Out
The Exorcist
Beetlejuice
The Hangover
Bridesmaids
Superbad
Step Brothers
Anchorman
Elf
The Grinch
Die Hard
The Terminator
Alien
Men in Black
Independence Day
Cast Away
Groundhog Day
Mrs. Doubtfire
Jumanji
The Karate Kid
Ratatouille
Up
WALL-E
Cars
Monsters, Inc.
The Incredibles
Coco
Moana
Aladdin
Beauty and the Beast
Cinderella
The Little Mermaid
Mulan
Kung Fu Panda
Madagascar
Despicable Me
Ice Age
Happy Feet
Paddington
Mary Poppins
Free Willy
"""),
    ("peek-jobs", "Day Jobs", "Jobs. Describe a day at work, or just clock in and act it.", """
Firefighter
Dentist
Plumber
Electrician
Lifeguard
Pilot
Flight attendant
Chef
Waiter
Bartender
Barista
Baker
Butcher
Farmer
Fisherman
Lumberjack
Gardener
Florist
Vet
Zookeeper
Dog walker
Nurse
Surgeon
Paramedic
Pharmacist
Therapist
Chiropractor
Eye doctor
Teacher
Principal
Librarian
Janitor
Bus driver
Taxi driver
Truck driver
Train conductor
Ship captain
Astronaut
Scientist
Archaeologist
Detective
Police officer
Security guard
Judge
Lawyer
Bodyguard
Spy
Soldier
Mail carrier
Delivery driver
Cashier
Hairdresser
Barber
Makeup artist
Tattoo artist
Personal trainer
Yoga instructor
Referee
Coach
Cheerleader
Sports commentator
Weather forecaster
News anchor
Journalist
Photographer
Film director
Actor
Stunt double
Magician
Clown
Mime
Comedian
DJ
Rock star
Opera singer
Ballerina
Painter
Sculptor
Architect
Carpenter
Construction worker
Mechanic
Locksmith
Exterminator
Window washer
Chimney sweep
Real estate agent
Accountant
Banker
Software engineer
IT support
Influencer
Streamer
Fashion model
Wedding planner
Babysitter
Tour guide
Mall Santa
Game show host
Auctioneer
"""),
    ("peek-world", "Around the World", "Places and landmarks. Give them the tour.", """
Paris
London
New York
Tokyo
Rome
Las Vegas
Hollywood
Sydney
Dubai
Venice
Amsterdam
Rio de Janeiro
Cairo
Hawaii
Alaska
Texas
Florida
California
Mexico
Canada
Brazil
Egypt
India
China
Japan
Australia
Italy
France
Spain
Greece
Germany
Ireland
Iceland
Switzerland
Antarctica
North Pole
Sahara Desert
Amazon rainforest
Mount Everest
Grand Canyon
Niagara Falls
Great Wall of China
Eiffel Tower
Statue of Liberty
Big Ben
Leaning Tower of Pisa
Colosseum
The Pyramids
Taj Mahal
Stonehenge
Golden Gate Bridge
Times Square
Empire State Building
White House
Mount Rushmore
Area 51
Bermuda Triangle
Atlantis
The Moon
Mars
Airport
Train station
Gas station
Subway
Hospital
Library
Museum
Aquarium
Zoo
Circus
Casino
Movie theater
Bowling alley
Arcade
Water park
Theme park
Ski resort
Beach
Desert island
Jungle
Swamp
Cave
Volcano
Farm
Castle
Haunted mansion
Lighthouse
Treehouse
Igloo
Skyscraper
Shopping mall
Supermarket
Laundromat
Gym
Nightclub
Wedding chapel
Courtroom
Prison
Space station
Car dealership
"""),
    ("peek-hum", "Hum It", "Songs. Hum the tune. No words, no lyrics.", """
Happy Birthday
Twinkle Twinkle Little Star
Jingle Bells
Baby Shark
Old MacDonald Had a Farm
Row, Row, Row Your Boat
The Wheels on the Bus
We Wish You a Merry Christmas
Silent Night
Bohemian Rhapsody
We Will Rock You
We Are the Champions
Don't Stop Believin'
Sweet Caroline
Livin' on a Prayer
Eye of the Tiger
Y.M.C.A.
Dancing Queen
Stayin' Alive
I Will Survive
Billie Jean
Thriller
Beat It
Girls Just Want to Have Fun
I Wanna Dance with Somebody
Sweet Child o' Mine
Smells Like Teen Spirit
Wonderwall
Hey Jude
Let It Be
Yellow Submarine
Imagine
Hotel California
Stairway to Heaven
Another One Bites the Dust
Macarena
Wannabe
Toxic
I Want It That Way
Bye Bye Bye
Hey Ya!
Crazy in Love
Single Ladies
Umbrella
Poker Face
Bad Romance
Rolling in the Deep
Someone Like You
Call Me Maybe
Shake It Off
Uptown Funk
Shape of You
Despacito
Old Town Road
Bad Guy
Let It Go
Under the Sea
Hakuna Matata
A Whole New World
Circle of Life
My Heart Will Go On
I Will Always Love You
Total Eclipse of the Heart
Take On Me
Never Gonna Give You Up
Africa
Sweet Home Alabama
Take Me Home, Country Roads
Ring of Fire
Jolene
9 to 5
All I Want for Christmas Is You
Last Christmas
The Star Wars theme
The Jaws theme
The Mission: Impossible theme
The James Bond theme
The Pink Panther theme
The Super Mario theme
The Tetris theme
The Wedding March
Chopsticks
"""),
    ("peek-adult", "Bad Decisions", "Grown-up life. Describe it without confessing to it.", """
Hangover
Walk of shame
Drunk text
Your ex
Situationship
Ghosting
Blind date
Speed dating
Dating app
Catfish
Friends with benefits
One-night stand
Booty call
Third wheel
Wingman
Bachelor party
Bachelorette party
Vegas wedding
Prenup
Divorce party
Honeymoon
Hickey
Skinny dipping
Strip poker
Happy hour
Last call
Bar tab
Bottomless brunch
Karaoke at 2 a.m.
Lap dance
Pole dancing
Twerking
Regrettable tattoo
Wardrobe malfunction
Sexting
Nudes
Dirty talk
Safe word
Handcuffs
Lingerie
Thong
Speedo
Nude beach
Hot tub
Mile high club
Quickie
Morning breath
Midlife crisis
Sugar daddy
Gold digger
Cougar
Rebound
Love triangle
Office romance
Secret crush
Stalking your ex online
Accidental like
Reply all
Calling in sick
Credit card debt
Impulse buy
Unused gym membership
Speeding ticket
All-nighter
Beer goggles
Drunk dial
Late-night pizza
Bouncer
Fake ID
VIP section
Dance floor make-out
Photo booth
Wedding crasher
Open bar
Toast gone wrong
Mother-in-law
Meeting the parents
Moving in together
Couples therapy
Snoring
Cold feet
Commitment issues
Red flag
The ick
Thirst trap
Sliding into DMs
Left on read
Soft launch
Love bombing
Zombie text from an ex
Screenshot sent to the wrong person
Camera roll
Search history
Group chat about you
Liking a photo from 2016
Text you regret
Unpaid parking tickets
Uber rating
Screen time report
Your blocked list
"""),
]


def main():
    out = sys.argv[1]
    total = 0
    for deck_id, title, tagline, words in DECKS:
        items = [w.strip() for w in words.strip().splitlines() if w.strip()]
        lowered = [w.lower() for w in items]
        assert len(set(lowered)) == len(lowered), f"duplicate word in {deck_id}"
        assert all(len(w) <= 36 for w in items), f"word too long in {deck_id}"
        lines = [
            "{",
            f'  "id": {json.dumps(deck_id)},',
            f'  "title": {json.dumps(title, ensure_ascii=False)},',
            f'  "tagline": {json.dumps(tagline, ensure_ascii=False)},',
            '  "cards": [',
        ]
        cards = []
        for index, word in enumerate(items, start=1):
            card = {"id": f"{deck_id}-{index:03d}", "text": word, "kind": "word"}
            cards.append("    " + json.dumps(card, ensure_ascii=False))
        lines.append(",\n".join(cards))
        lines.append("  ]")
        lines.append("}")
        with open(os.path.join(out, deck_id + ".json"), "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lines) + "\n")
        total += len(items)
        print(f"{deck_id}: {len(items)} words")
    print(f"{total} words in {len(DECKS)} decks")


if __name__ == "__main__":
    main()
