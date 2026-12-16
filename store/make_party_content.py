"""Writes the word lists and prompts for the party games.

Usage: python store/make_party_content.py Dare/Content/en/party

Blend In: topics, each with secret words the group knows and the Faker does not.
Link Up: the pool of board words.
Punchline: lines for everyone to finish. "____" marks the blank.
Who Said That: questions people answer about themselves.
"""
import json
import os
import sys

BLEND = {
    "At the beach": ["Sunscreen", "Seagull", "Sandcastle", "Lifeguard", "Flip flops", "Surfboard", "Jellyfish", "Towel", "Sunburn", "Cooler", "Volleyball", "Waves"],
    "In the kitchen": ["Toaster", "Fridge", "Spatula", "Blender", "Oven mitt", "Cutting board", "Microwave", "Whisk", "Kettle", "Dishwasher", "Colander", "Rolling pin"],
    "At a wedding": ["Bouquet", "Cake", "Vows", "Ring", "First dance", "Best man", "Veil", "Toast", "Confetti", "Seating chart", "DJ", "Honeymoon"],
    "Things with wheels": ["Skateboard", "Shopping cart", "Bicycle", "Wheelchair", "Stroller", "Train", "Suitcase", "Office chair", "Tractor", "Roller skates", "Wheelbarrow", "Golf cart"],
    "At the gym": ["Treadmill", "Dumbbell", "Yoga mat", "Protein shake", "Locker room", "Personal trainer", "Squat", "Sweatband", "Rowing machine", "Mirror selfie", "Kettlebell", "Spin class"],
    "Breakfast": ["Pancakes", "Bacon", "Cereal", "Omelette", "Waffles", "Toast", "Smoothie", "Hash browns", "Bagel", "Oatmeal", "French toast", "Yogurt"],
    "At the airport": ["Passport", "Security line", "Boarding pass", "Pilot", "Duty free", "Baggage claim", "Gate", "Neck pillow", "Delay", "Runway", "Carry on", "Jet lag"],
    "Superpowers": ["Flying", "Invisibility", "Time travel", "Mind reading", "Super strength", "Teleporting", "Shape shifting", "X-ray vision", "Healing", "Talking to animals", "Super speed", "Freezing time"],
    "Pets": ["Goldfish", "Hamster", "Parrot", "Puppy", "Kitten", "Turtle", "Rabbit", "Guinea pig", "Snake", "Ferret", "Lizard", "Hedgehog"],
    "School": ["Homework", "Cafeteria", "Principal", "Recess", "Locker", "Report card", "Field trip", "Detention", "Yearbook", "Pop quiz", "School bus", "Graduation"],
    "Camping": ["Tent", "Campfire", "Marshmallow", "Sleeping bag", "Flashlight", "Mosquito", "Canoe", "Hiking boots", "Bear", "Lantern", "Ghost story", "Compass"],
    "Things in a bathroom": ["Toothbrush", "Shower curtain", "Bath bomb", "Plunger", "Mirror", "Toilet paper", "Rubber duck", "Shampoo", "Scale", "Razor", "Hair dryer", "Bathrobe"],
    "Sports": ["Basketball", "Tennis", "Golf", "Soccer", "Hockey", "Boxing", "Baseball", "Swimming", "Skiing", "Surfing", "Bowling", "Wrestling"],
    "Jobs": ["Firefighter", "Dentist", "Chef", "Pilot", "Plumber", "Teacher", "Lawyer", "Astronaut", "Barber", "Farmer", "Nurse", "Magician"],
    "At the movies": ["Popcorn", "Trailer", "Ticket", "Usher", "3D glasses", "Sequel", "Credits", "Front row", "Nachos", "Plot twist", "Villain", "Sold out"],
    "Holidays": ["Halloween", "Thanksgiving", "New Year's Eve", "Valentine's Day", "Easter", "Fourth of July", "Christmas", "Birthday", "Mother's Day", "April Fools", "Hanukkah", "Graduation day"],
    "Music": ["Guitar", "Drums", "Karaoke", "Concert", "Playlist", "Headphones", "Piano", "Choir", "DJ", "Music video", "Encore", "Violin"],
    "Things you find in a purse": ["Lip balm", "Keys", "Gum", "Receipt", "Sunglasses", "Wallet", "Phone charger", "Hand sanitizer", "Tissues", "Hair tie", "Mints", "Pen"],
    "Weather": ["Thunderstorm", "Rainbow", "Snowstorm", "Heat wave", "Fog", "Hail", "Tornado", "Drizzle", "Hurricane", "Sunshine", "Frost", "Breeze"],
    "Fast food": ["Burger", "Fries", "Chicken nuggets", "Milkshake", "Hot dog", "Pizza", "Taco", "Drive thru", "Onion rings", "Kids meal", "Burrito", "Soda refill"],
    "At a party": ["Balloons", "Playlist", "Snacks", "Dance floor", "Party hat", "Ice", "Group photo", "Neighbors", "Uber home", "Birthday cake", "Charades", "Last guest"],
    "Fairy tales": ["Dragon", "Castle", "Glass slipper", "Evil queen", "Magic mirror", "Poison apple", "Giant", "Talking frog", "Fairy godmother", "Tower", "Gingerbread house", "Prince"],
    "On a road trip": ["Gas station", "Snacks", "Map", "Playlist", "Motel", "Flat tire", "Rest stop", "Car sickness", "Toll booth", "Back seat", "Souvenir", "Are we there yet"],
    "Phone apps": ["Maps", "Calculator", "Camera", "Alarm", "Weather", "Calendar", "Flashlight", "Notes", "Group chat", "Dating app", "Food delivery", "Step counter"],
    "In the ocean": ["Shark", "Octopus", "Coral reef", "Submarine", "Whale", "Seaweed", "Shipwreck", "Starfish", "Dolphin", "Treasure chest", "Crab", "Scuba diver"],
    "At the doctor": ["Stethoscope", "Waiting room", "Flu shot", "Thermometer", "X-ray", "Prescription", "Band aid", "Lollipop", "Blood pressure", "Clipboard", "Paper gown", "Cough"],
}

LINKS = """
Anchor Apple Arrow Atlas Badge Balloon Banana Band Bank Bark Bat Battery Beach Bear Bell Belt Berry
Blade Blanket Board Bolt Bomb Book Boot Bottle Bow Box Brain Branch Bread Bridge Brush Bubble Bucket
Bug Button Cabin Cake Camera Camp Candle Candy Cap Captain Card Carpet Castle Cat Cave Chain Chair
Chalk Cheese Chef Cherry Chess Chicken Chip Circle Cliff Clock Cloud Club Coach Coat Coin Comet
Cookie Copper Cord Corn Cotton Crane Crown Crystal Cup Curtain Dance Dart Desert Diamond Dice Disco
Doctor Dog Doll Door Dragon Dream Drill Drum Duck Eagle Earth Egg Engine Eye Fan Feather Fence Field
Fire Fish Flag Flame Flute Fog Fork Fountain Fox Frog Galaxy Garden Ghost Giant Glass Glove Glue
Gold Grape Grass Guitar Hammer Hand Harbor Hat Hawk Heart Helmet Honey Hook Horn Horse Hotel Ice
Island Jacket Jam Jet Jungle Key King Kite Knife Knight Ladder Lake Lamp Laser Leaf Lemon Letter
Light Lion Lock Log Magnet Mail Map Mask Match Medal Milk Mint Mirror Monkey Moon Mouse Mud Nail
Needle Nest Net Night Ninja Note Oak Ocean Oil Olive Orange Organ Owl Paint Palm Pan Paper Park
Party Pass Pearl Pen Pepper Piano Pig Pilot Pin Pipe Pirate Pizza Plane Planet Plant Plate Pocket
Poison Pole Pool Popcorn Post Pot Prince Pump Puzzle Queen Rabbit Radio Rain Ring River Robot Rock
Rocket Roof Root Rope Rose Ruby Ruler Saddle Sail Salt Sand Saw Scale School Screen Seal Shadow
Shark Sheep Shell Ship Shoe Shop Silk Silver Skate Sky Slide Smoke Snake Snow Soap Sock Soup Space
Spider Spike Spoon Spring Spy Square Stamp Star Station Steam Stone Storm Straw Stream String Sugar
Suit Sun Swing Sword Table Tail Tank Tape Tea Teeth Tent Thread Throne Ticket Tiger Tire Toast
Tooth Torch Tower Track Train Trap Tree Triangle Truck Trumpet Tube Turtle Umbrella Unicorn Van
Vault Violin Volcano Wagon Wall Watch Water Wave Web Whale Whip Whistle Wind Window Wing Witch Wolf
Wood Worm Yarn Zebra
""".split()

PUNCH = [
    "The worst thing to hear from your pilot: ____",
    "A terrible name for a boat: ____",
    "The real reason the dinosaurs died out: ____",
    "What your dog is actually thinking when it stares at you: ____",
    "The worst thing to say on a first date: ____",
    "A bad slogan for a dentist: ____",
    "The secret ingredient in Grandma's famous pie: ____",
    "A rejected flavor of ice cream: ____",
    "The worst thing to find in a hotel room: ____",
    "What aliens would put in a review of Earth: ____",
    "A terrible thing to yell at a wedding: ____",
    "The least helpful self help book: ____",
    "A strange thing to keep in your glove box: ____",
    "The worst superpower: ____",
    "A new Olympic sport nobody asked for: ____",
    "What the Mona Lisa is really smiling about: ____",
    "The worst theme for a kid's birthday party: ____",
    "A bad name for a perfume: ____",
    "The text you never want from your boss: ____",
    "Something you should never say to a barber: ____",
    "The worst thing to bring to a potluck: ____",
    "A rejected Disney movie: ____",
    "The real reason I was late: ____",
    "A terrible fortune cookie message: ____",
    "The worst password ever: ____",
    "A weird thing to whisper in a library: ____",
    "The worst job at the North Pole: ____",
    "What you'd hear in a cat's podcast: ____",
    "A bad first line for a wedding speech: ____",
    "The worst thing to say during a job interview: ____",
    "A new law that would make everyone panic: ____",
    "The least scary haunted house: ____",
    "A bad reason to call 911: ____",
    "Something you should never put in a group chat: ____",
    "The worst sound to hear in a quiet elevator: ____",
    "A terrible name for a band: ____",
    "The worst thing a GPS could say: ____",
    "What really happens at a book club: ____",
    "A strange thing to collect: ____",
    "The worst way to start a eulogy: ____",
    "A gym class that should not exist: ____",
    "The worst item to win on a game show: ____",
    "A terrible name for a restaurant: ____",
    "What your plants say about you when you leave: ____",
    "The worst thing to say to a cop: ____",
    "An unpopular cereal mascot: ____",
    "A bad thing to name your Wi-Fi: ____",
    "The worst tattoo to get on a dare: ____",
    "Something you never want to hear at the dentist: ____",
    "The real reason the chicken crossed the road: ____",
    "A strange thing to bring to a job interview: ____",
    "The worst motto for a summer camp: ____",
    "A bad excuse for missing a wedding: ____",
    "What the fridge light does when the door is closed: ____",
    "The worst thing to put on a pizza: ____",
    "A terrible bedtime story: ____",
    "The first thing a robot would buy with a paycheck: ____",
    "A weird thing to say when you pick up the phone: ____",
    "The worst houseguest habit: ____",
    "A bad name for a racehorse: ____",
    "The least relaxing spa treatment: ____",
    "Something that would ruin a magic show: ____",
    "The worst advice from a fortune teller: ____",
    "A bad way to propose: ____",
    "What babies are really crying about: ____",
    "The most useless kitchen gadget: ____",
    "A rejected holiday: ____",
    "The worst thing to hear from the next stall: ____",
    "A terrible theme song for your life: ____",
    "Something you should never do in an escape room: ____",
    "The worst thing to say at a funeral: ____",
    "A bad name for a children's TV show: ____",
    "What pigeons are planning: ____",
    "The worst way to wake someone up: ____",
    "The real reason socks go missing in the dryer: ____",
    "A bad thing to engrave on a trophy: ____",
    "The worst ringtone for a serious meeting: ____",
    "A strange thing to bring to a picnic: ____",
    "The worst animal to have as a roommate: ____",
    "Something that should come with a warning label: ____",
    "A terrible lesson to learn from a cartoon: ____",
    "What the moon thinks about all night: ____",
    "The worst thing to say to your in-laws: ____",
    "The most awkward thing to bring to show and tell: ____",
    "A bad name for a new planet: ____",
    "The worst way to end a phone call: ____",
    "What ghosts do for fun: ____",
    "The worst item in a survival kit: ____",
    "A new dance move nobody should try: ____",
    "The worst thing to say when someone sneezes: ____",
    "A rejected Thanksgiving side dish: ____",
    "The most dramatic way to quit a job: ____",
    "A bad thing to shout during a yoga class: ____",
    "What the squirrels are fighting about: ____",
    "The worst first words for a baby: ____",
    "A terrible way to spend a million dollars: ____",
    "The real reason I have so many tabs open: ____",
    "A strange thing to hear on a cooking show: ____",
    "The worst thing to find in your burrito: ____",
    "What actually happens in the Bermuda Triangle: ____",
    "The worst name for a hurricane: ____",
    "The worst piece of furniture to fall in love with: ____",
    "Something you should never say to a mechanic: ____",
    "The worst reason to start a podcast: ____",
    "A bad slogan for a funeral home: ____",
    "What the Statue of Liberty does on her day off: ____",
    "The worst thing to say in a crowded elevator: ____",
    "A rejected crayon color: ____",
    "The worst thing to forget on a camping trip: ____",
    "The least popular reality show: ____",
    "A bad thing to put in a time capsule: ____",
    "The worst subject to give a TED talk on: ____",
    "Something you'd only find at a gas station at 3 a.m.: ____",
    "The worst wedding gift: ____",
    "A terrible way to break up with someone: ____",
    "The most annoying thing a ghost could do: ____",
    "A bad name for a puppy: ____",
    "What the cat knocked off the counter this time: ____",
    "The worst sentence to hear from a surgeon: ____",
]

WHOSAID = [
    "What is your most useless talent?",
    "What is the strangest thing you believed as a kid?",
    "What would your last meal be?",
    "What is the worst gift you have ever received?",
    "What is a food you secretly hate?",
    "If you were famous, what would you be famous for?",
    "What is the most embarrassing song on your playlist?",
    "What is your biggest pet peeve?",
    "What would you do with a free day and no phone?",
    "What is the worst job you have ever had?",
    "What is a hill you will die on?",
    "What would your wrestling name be?",
    "What is the weirdest thing you have ever eaten?",
    "What is your go-to karaoke song?",
    "What is something you are irrationally afraid of?",
    "What is the best compliment you have ever received?",
    "What fictional character are you most like?",
    "What is your most used emoji?",
    "What would you name your autobiography?",
    "What is a small thing that makes your day?",
    "What is your worst habit?",
    "If you could only eat one food forever, what would it be?",
    "What is the most money you have spent on something silly?",
    "What is your dream vacation?",
    "What is the first thing you would buy if you won the lottery?",
    "What is a skill you wish you had?",
    "What is your guilty pleasure TV show?",
    "What would be your signature cocktail?",
    "What is the most trouble you got into as a kid?",
    "What is your weirdest dream that you remember?",
    "What is a trend you never understood?",
    "What do you do when nobody is watching?",
    "What is your comfort movie?",
    "What would you rename yourself if you had to?",
    "What is the best advice you ever ignored?",
    "What celebrity would play you in a movie?",
    "What is your most controversial food opinion?",
    "What is the longest you have gone without showering?",
    "What would your superpower be, and what would you use it for?",
    "What is your secret life hack?",
    "What is the pettiest thing you have ever done?",
    "What is your biggest regret from high school?",
    "What job would you be terrible at?",
    "What is something you are weirdly good at?",
    "What is the strangest place you have fallen asleep?",
    "What would your dream house have?",
    "What is the most impulsive thing you have done?",
    "What is your favorite word?",
    "If you had a theme song, what would it be?",
    "What is a lie you told that got out of hand?",
    "What animal would you be and why?",
    "What is the most overrated thing in the world?",
    "What is the weirdest compliment you have gotten?",
    "What decade should you have been born in?",
    "What would you do if you were invisible for a day?",
    "What is your morning routine, honestly?",
    "What do you always buy at the grocery store?",
    "What would your last words be?",
    "What is the best thing you have ever found?",
    "What is a rule you always break?",
    "What is your most irrational purchase?",
    "What is your worst cooking disaster?",
    "What is your useless fun fact?",
    "What is the most famous person you have met?",
    "What smell takes you right back to childhood?",
    "What would you do as president for a day?",
    "What is the worst haircut you have had?",
    "What is your biggest turn off?",
    "What is something you have never told your parents?",
    "What is your secret talent at parties?",
    "What app do you spend way too long on?",
    "What would you never do, even for a million dollars?",
    "What would your perfect sandwich be?",
    "What is a word you always spell wrong?",
    "What is your worst travel story?",
    "What would you put in your time capsule?",
    "Who was your first celebrity crush?",
    "What is the nerdiest thing you love?",
    "What would you do if you were a ghost?",
    "What gets you out of bed in the morning?",
    "What is your go-to excuse to leave a party?",
    "What is the strangest thing in your bag right now?",
    "What is a movie that made you cry?",
    "What is your toxic trait?",
    "What is the best meal you have ever had?",
    "What would be the title of your podcast?",
    "What is something you collect?",
    "What is the most you have laughed in public?",
    "What would you do with a pet dragon?",
    "What is your most used phrase?",
    "What would be your entrance song?",
    "What is the worst date you have been on?",
    "What is a strange habit you picked up from your family?",
    "What would you name a boat?",
    "What is your idea of a perfect Sunday?",
    "What would you sell on a late night infomercial?",
    "What did you want to be when you grew up?",
    "What is the most chaotic thing you have done for love?",
    "What is your hidden red flag?",
    "What is something that always makes you laugh?",
]


def check(name, items, limit):
    seen = set()
    for item in items:
        low = item.lower()
        assert low not in seen, f"duplicate in {name}: {item}"
        seen.add(low)
        assert len(item) <= limit, f"too long in {name}: {item}"
        for bad in ("—", "–", "--"):
            assert bad not in item, f"dash in {name}: {item}"


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    topics = []
    for name, words in BLEND.items():
        check("blend " + name, words, 24)
        assert len(words) >= 10, name
        topics.append({"name": name, "words": words})
    check("links", LINKS, 12)
    check("punch", PUNCH, 90)
    check("whosaid", WHOSAID, 90)
    assert all("____" in line for line in PUNCH), "a punchline has no blank"
    files = {
        "blend.json": {"topics": topics},
        "links.json": {"words": LINKS},
        "punch.json": {"prompts": PUNCH},
        "whosaid.json": {"prompts": WHOSAID},
    }
    for file, data in files.items():
        with open(os.path.join(out, file), "w", encoding="utf-8", newline="\n") as f:
            json.dump(data, f, ensure_ascii=False, indent=1)
            f.write("\n")
    print(f"{len(topics)} topics, {len(LINKS)} board words, {len(PUNCH)} punchlines, {len(WHOSAID)} questions")


if __name__ == "__main__":
    main()
