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
    # Player on the hook ({name} becomes a random player)
    "{name}'s search history, in one entry: ____",
    "The real reason {name} is always late: ____",
    "{name}'s villain origin story begins with: ____",
    "What {name} would bring to a desert island instead of food: ____",
    "{name}'s 9 minute voice memo, summarized in one sentence: ____",
    "The most unhinged note in {name}'s Notes app is titled: ____",
    "{name}'s phone just sent a screen time alert that says: ____",
    "The museum plaque under {name}'s portrait reads: ____",
    "{name}'s horoscope for this week: ____",
    "The line in {name}'s dating profile that's doing way too much: ____",
    "{name}'s one star review of this party: ____",
    "The warning label that comes with {name}: ____",
    "The HR email about {name} has the subject line: ____",
    "A nature documentary narrator watches {name} at a buffet and whispers: ____",
    "{name}'s secret talent, revealed at the worst possible moment: ____",
    "What {name}'s houseplants say behind their back: ____",
    "{name}'s Roomba has finally had enough. Its last message: ____",
    "The first thing {name} grabs when the fire alarm goes off: ____",
    "{name}'s last words, probably: ____",
    "The family group chat went silent after {name} sent: ____",
    "Five minutes into {name}'s wedding toast, someone yells: ____",
    "The cult {name} would accidentally start worships: ____",
    "{name}'s autocorrect now changes every word to: ____",
    "What {name} is actually doing when they text 'on my way': ____",
    "{name}'s rideshare rating is 3.2 stars because: ____",
    "The sticky note {name}'s roommate left on the fridge says: ____",
    "If {name} ran a restaurant, the daily special would be: ____",
    "The reason {name} got a lifetime ban from the gym: ____",
    "{name}'s camera roll is 4,000 photos of: ____",
    "{name} gets their own reality show. It's called: ____",
    "Airport security pulls {name} aside for packing: ____",
    "{name}'s catchphrase, now sold as gift shop merch: ____",
    "{name}'s five year plan, step one: ____",
    "{name}'s superpower only works when: ____",
    "{name}'s strongly worded letter to the city council is about: ____",
    "The question that would make {name} fail a lie detector: ____",
    "{name}'s secret second job: ____",
    "{name}'s delivery driver has started leaving notes that say: ____",
    "In the horror movie, {name} goes first because they: ____",
    "{name} has had one browser tab open since March. It's: ____",
    "The award {name} wins at the office holiday party: ____",
    "{name}'s fortune cookie today just says: ____",
    # Formal voices
    "The warning label that was clearly added because of one guy: ____",
    "The legal disclaimer at the bottom of a birthday card: ____",
    "The museum plaque under a half eaten sandwich: ____",
    "An HR email with the subject line 'Regarding the microwave': ____",
    "Today's horoscope for people who reply all: ____",
    "The fine print at the bottom of a gym membership: ____",
    "The new rule posted in the office kitchen after Tuesday: ____",
    "The terms and conditions you didn't read say you agreed to: ____",
    "The gate agent's announcement that makes everyone groan: ____",
    "A neighborhood app post titled 'Who is doing this': ____",
    "Earth's one star review, written by a visiting alien: ____",
    "A slogan that is getting this dentist sued: ____",
    "A fortune cookie message that's a little too specific: ____",
    "A real estate listing calls it 'cozy'. It means: ____",
    "The worst way to start a eulogy: ____",
    "A terrible topic for a 45 minute keynote speech: ____",
    "A cooking show judge's most brutal feedback: ____",
    "The furniture assembly instructions, final step: ____",
    "Gas station wine, described by a snob: notes of ____",
    "A sign at the zoo that's a little too honest: ____",
    "An infomercial product that solves a problem nobody has: ____",
    "The secret clause hidden in your apartment lease: ____",
    "A brutally honest slogan for a gym: ____",
    "A job title that means you're basically unemployed: ____",
    "The yearbook quote that aged the worst: ____",
    # Rejected things
    "A rejected ice cream flavor: ____",
    "A rejected crayon color: ____",
    "A rejected scented candle: ____",
    "A rejected self help book title: ____",
    "A greeting card for the day your ex gets engaged: ____",
    # Modern life
    "Left on read for three days, the reply finally arrives: ____",
    "Autocorrect changed 'see you soon' to: ____",
    "Your screen time report, but it's disappointed in you: ____",
    "The voice memo you accidentally sent your mom: ____",
    "Delivery update: your package was left ____",
    "You thought you were on mute. You were not. You said: ____",
    "A dating profile red flag hiding in plain sight: ____",
    "The opening message on a dating app that somehow worked: ____",
    "The group chat's new name after the trip got cancelled: ____",
    "Grandma just discovered voice to text. Her first message: ____",
    "The Notes app entry you find at 9am with no memory of writing: ____",
    "Your roommate's 'quick question' text is actually about: ____",
    "The loudest grunter at the gym is actually lifting: ____",
    "What the self checkout machine says when it's had enough: ____",
    "The actual unexpected item in the bagging area: ____",
    "Your smart speaker misheard you and ordered: ____",
    "A text from an unknown number at 3am that just says: ____",
    "Something that's fine at 2pm but alarming at 2am: ____",
    "The worst time to find out your phone was on speaker: ____",
    "An email that starts 'Per my last email' ends with: ____",
    "The Wi-Fi password at the sketchiest rental you've ever stayed in: ____",
    "A text from your boss at 11pm that just says: ____",
    "Tab 47 of 112 in your browser right now: ____",
    "Your GPS, after the fourth wrong turn: ____",
    "Your phone dies at 1%. Its final notification: ____",
    "The auto reply from someone who is definitely not on vacation: ____",
    "The reply all that got the whole department a meeting: ____",
    "Your smart fridge has started leaving notes. Today's says: ____",
    "Your mom's text that just says 'Call me' is actually about: ____",
    "Your password, if it had to describe you: ____",
    # The worst thing to hear
    "The worst thing to hear from your pilot right after takeoff: ____",
    "What you don't want to hear as the anesthesia kicks in: ____",
    "The question your dentist asks only when your mouth is full of tools: ____",
    "The worst thing to hear from the tattoo artist halfway through: ____",
    "What your hairstylist says right before 'trust me': ____",
    "The worst thing to hear your mechanic mutter under the car: ____",
    "The worst thing to hear through a hotel room wall: ____",
    "The worst thing your waiter can say after you order: ____",
    "The worst thing to hear from the next stall: ____",
    "A sound you never want to hear from your car on the highway: ____",
    "The worst thing to shout during the quiet part of yoga: ____",
    "A bad thing to say when the doctor asks 'Any questions?': ____",
    # Absurd premises
    "The Roomba has been plotting for months. Phase one: ____",
    "What your dog is actually thinking when it stares at you: ____",
    "What the cat knocked off the counter this time, while making eye contact: ____",
    "The cat's list of demands, item one: ____",
    "What the fridge light does when the door is closed: ____",
    "What the pigeons are planning: ____",
    "The ghost haunting your apartment has one complaint: ____",
    "The note a raccoon leaves after going through your trash: ____",
    "Your car's check engine light finally explains itself: ____",
    "The toaster has unionized. Their first demand: ____",
    "What the fish in the dentist's waiting room think of the patients: ____",
    "What the mall Santa writes in his journal after a long shift: ____",
    "The smoke detector beeping at 3am is trying to tell you: ____",
    "What the printer is waiting for before it finally works: ____",
    "What the barista writes on your cup when you're not looking: ____",
    "Future archaeologists dig up your trash and conclude: ____",
    "A superpower that only works when nobody is watching: ____",
    "A bedtime story that guarantees the kid never sleeps again: ____",
    # Family, home and everything else
    "Grandma finally reveals her secret ingredient. It's: ____",
    "The one rule at Grandma's house you must never break: ____",
    "The family recipe passed down for generations is just: ____",
    "The one thing every uncle says at a barbecue: ____",
    "The thing Dad bought at the hardware store 'just in case': ____",
    "The thing Mom was saving 'for a special occasion': ____",
    "Your dad's garage band is called: ____",
    "A baby's first word, and the parents are concerned: ____",
    "The lunchbox item that got the parents a call from school: ____",
    "The substitute teacher's first and last lesson: ____",
    "The potluck dish that made everyone leave early: ____",
    "The houseguest habit that gets you uninvited forever: ____",
    "The moment everyone realized the party was over: ____",
    "The reason the neighbors called the HOA: ____",
    "A crime so petty only your neighbor would report it: ____",
    "The note the last tenant left in the kitchen drawer: ____",
    "Under the hotel bed, you find: ____",
    "Something you'd only find at a gas station at 3am: ____",
    "The office fire alarm went off. The cause: ____",
    "Nobody at book club read the book. Instead they: ____",
    "Why the karaoke bar banned your friend group: ____",
    "The most passive aggressive thing to write on a birthday cake: ____",
    "The most dramatic way to quit a job at a frozen yogurt shop: ____",
    "A wedding gift that quietly says 'good luck with that': ____",
    "A boat name that tells you exactly how the divorce went: ____",
    "A pickup line that only works on librarians: ____",
    "The magician reaches into the hat and pulls out: ____",
    "You open the survival kit. Inside, there's only: ____",
    "The worst thing to fill a piñata with: ____",
    "The souvenir your friend brought back that you have to keep forever: ____",
    "The item airport security took that you still think about: ____",
    "A fact you learned at 2am that changed nothing: ____",
    "A tattoo you'd regret by Tuesday: ____",
]

WHOSAID = [
    "What's the most unhinged thing in your Notes app right now?",
    "What's a lie you tell at least once a week?",
    "What would your screen time report be embarrassed to show?",
    "What's a fight you'd lose to a child?",
    "What's the pettiest reason you've stopped following someone?",
    "What's your most irrational ick?",
    "What do you do on a Tuesday night that nobody knows about?",
    "What's a recent search you'd want deleted if you died tomorrow?",
    "What's a song you know every word to and would never admit?",
    "What have you eaten standing over the sink at 1am?",
    "What's the longest you've left someone on read, and why?",
    "What's something you still can't do as an adult?",
    "What's the dumbest thing you've ever cried at?",
    "What word did you mispronounce for years with full confidence?",
    "What's the worst gift you've ever smiled through?",
    "What's the strangest thing you've searched at 3am?",
    "What's your go-to fake excuse for leaving a party early?",
    "What's a hill you'll die on that nobody else cares about?",
    "What's the most you've spent on something you used exactly once?",
    "What's a hobby you were obsessed with for exactly two weeks?",
    "What do you pretend to like for someone else's sake?",
    "What's the worst thing you've said on a first date?",
    "What's the most embarrassing name saved in your contacts?",
    "What celebrity are you weirdly mad at for no reason?",
    "What's your most used excuse for running late?",
    "What did you do for an ex that you'd never do again?",
    "What's the worst text you've sent to the wrong person?",
    "What store can you never walk out of empty handed?",
    "What would your mom be shocked to learn you do?",
    "What chore have you been avoiding for over a month?",
    "What argument have you rehearsed in the shower and never had?",
    "What's the most dramatic you've been about a tiny injury?",
    "What's the weirdest thing you've been genuinely proud of?",
    "What childhood rule do you still follow for no reason?",
    "What's something you've stretched the truth about on a resume?",
    "What compliment from years ago do you still think about?",
    "What's your most embarrassing autocorrect fail?",
    "What's the pettiest thing you've done to a roommate or sibling?",
    "What movie does everyone love that you've secretly never seen?",
    "What game show are you convinced you'd win?",
    "What app would you delete first if your boss saw your phone?",
    "What's the most chaotic thing you've done to impress a crush?",
    "What conspiracy theory do you half believe?",
    "What's the last thing you bought after midnight?",
    "What's the worst thing you've cooked for another person?",
    "What's your comfort meal that's basically a crime?",
    "What's the most childish thing you still do?",
    "What's a fact you bring up way too often?",
    "What are you scared of that a five year old isn't?",
    "What's the weirdest place you've ever fallen asleep?",
    "What's a lie you told as a kid that you never corrected?",
    "What have you done to avoid talking to a neighbor?",
    "How long have you worn the same hoodie without washing it?",
    "What's the most passive aggressive thing you've sent in a group chat?",
    "Which group chat have you muted, and why?",
    "What's the dumbest way you've ever hurt yourself?",
    "What's the most you've spent on a delivery order for one person?",
    "What have you pretended to understand in a meeting?",
    "What's your toxic trait, in five words or fewer?",
    "What's the dumbest argument you've ever lost?",
    "Who was your last voice memo for, and what was it about?",
    "What's the worst thing you've done on no sleep?",
    "What do you own way too many of?",
    "What's an online purchase you hid from someone?",
    "What do you do at work that would get you a meeting with HR?",
    "What's your most unhinged sleep habit?",
    "What's the weirdest dream you've had about someone in this room?",
    "Who's the first person you'd call if you got arrested for something dumb?",
    "What's a red flag you'd have to list on your own dating profile?",
    "What's the worst pickup line you've actually used?",
    "What's your worst date, in one sentence?",
    "What habit did you pick up from an ex and never drop?",
    "Who's a crush you had that you'd never admit to now?",
    "What's the most embarrassing thing you've done in front of a crush?",
    "What do you still have that belonged to an ex?",
    "What have you taken home from a hotel?",
    "What have you returned to a store after clearly using it?",
    "What's a smell you secretly love?",
    "What fact about you would surprise everyone here?",
    "What useless thing are you weirdly good at?",
    "What's the worst nickname you've ever had?",
    "What did you get in trouble for at school that you'd do again?",
    "What's the strangest thing in your car right now?",
    "What do you only do when you're home alone?",
    "What would you rather eat a bug than do?",
    "If forced into a talent show, what's your act?",
    "What's the most out of character thing you've ever done?",
    "What show have you rewatched more than five times?",
    "What trend did you fully commit to that you now regret?",
    "What's a bad purchase you've defended to someone's face?",
    "What's the oldest thing in your fridge right now?",
    "What word or phrase do you overuse?",
    "What food opinion of yours has started an actual fight?",
    "What petty grudge have you held for over five years?",
    "What are you still mad about from childhood?",
    "What's the worst advice you actually followed?",
    "What's the most dramatic exit you've made from somewhere?",
    "What do you say to your pet that you'd never say to a person?",
    "Which fictional character did you have a crush on?",
    "What irrational fear of yours would make a great horror movie?",
    "What text did you draft and never send?",
    "What's the worst job you've had, in three words?",
    "What did your teachers think you'd grow up to be?",
    "What's the most embarrassing thing your parents caught you doing (keep it PG-13)?",
    "What skill do you lie about having?",
    "What does your family call you that nobody here knows?",
    "What have you done that you'd blame on a twin if you had one?",
    "What do you do that you think is normal but might not be?",
    "What did you say out loud that was supposed to stay a thought?",
    "What moment still makes you cringe at 2am?",
    "What's the most expensive thing you've broken?",
    "What argument did you win by secretly looking it up under the table?",
    "What's the weirdest thing you've done to get out of a phone call?",
    "What's the most suspicious photo in your camera roll right now?",
    "What song do you pick at karaoke that clears the room?",
    "What household item do you use completely wrong on purpose?",
    "What have you been banned from (a place, a game, a group chat)?",
    "What's a bet you lost, and what did it cost you?",
    "What's the biggest thing you've ever gotten away with?",
    "What do you order that makes waiters judge you?",
    "What's the worst gift you've ever given?",
    "What's your longest streak at something completely pointless?",
    "What do you do alone in the car that you'd never do with passengers?",
    "What lie have you told a doctor or dentist?",
    "What have you done purely so you could tell people you did it?",
    "What's the worst thing you've said to a customer service bot?",
    "What's the longest you've pretended to be asleep to avoid something?",
    "What's the longest you've hidden in a bathroom at a party?",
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
