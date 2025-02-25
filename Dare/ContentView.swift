import SwiftUI

// Data structure for a Dare card
struct DareCard: Identifiable {
    let id = UUID()
    let challenge: String
    let points: Int
    let category: String
}

// Add this struct at the top with the other structs
struct Player: Identifiable {
    let id = UUID()
    let name: String
    var points: Int = 0 // Points accumulate if challenges are declined
}

// Main View
struct ContentView: View {
    @State private var currentCardIndex = 0
    @State private var deck: [DareCard] = []
    @State private var usedCards: Set<UUID> = []
    @State private var showHowToPlay = true
    
    // New states for player management
    @State private var players: [Player] = []
    @State private var currentPlayerIndex = 0
    @State private var showPlayerSetup = true
    @State private var numberOfPlayers = 2
    @State private var tempPlayerName = ""
    @State private var currentPlayerSetupIndex = 0
    
    // New states for challenge completion
    @State private var showingScoreboard = false
    
    // New states for game over
    @State private var showGameOver = false
    @State private var losingPlayer: Player?
    @State private var showRestartOptions = false
    
    // Sample deck of dares (your prompts)
    let allDares: [DareCard] = [
        // First Base (1 point) - Original
        DareCard(challenge: "Sing a song in a funny voice.", points: 1, category: "First Base"),
        DareCard(challenge: "Do 10 push-ups.", points: 1, category: "First Base"),
        DareCard(challenge: "Tell a joke.", points: 1, category: "First Base"),
        DareCard(challenge: "Share an embarrassing story.", points: 1, category: "First Base"),
        DareCard(challenge: "Dance for 30 seconds.", points: 1, category: "First Base"),
        DareCard(challenge: "Impersonate a celebrity.", points: 1, category: "First Base"),
        DareCard(challenge: "Wear socks on your hands for the next round.", points: 1, category: "First Base"),
        DareCard(challenge: "Speak in an accent for the next 3 turns.", points: 1, category: "First Base"),
        DareCard(challenge: "Balance a book on your head for a minute.", points: 1, category: "First Base"),
        DareCard(challenge: "Draw a picture with your non-dominant hand.", points: 1, category: "First Base"),
        DareCard(challenge: "Do a cartwheel.", points: 1, category: "First Base"),
        DareCard(challenge: "Recite a tongue twister.", points: 1, category: "First Base"),
        DareCard(challenge: "Wear a blindfold and identify an object by touch.", points: 1, category: "First Base"),
        DareCard(challenge: "Do 20 jumping jacks.", points: 1, category: "First Base"),
        DareCard(challenge: "Tell a story using only gestures.", points: 1, category: "First Base"),
        DareCard(challenge: "Wear a funny hat for the next round.", points: 1, category: "First Base"),
        DareCard(challenge: "Do a magic trick.", points: 1, category: "First Base"),
        DareCard(challenge: "Sing a song backwards.", points: 1, category: "First Base"),
        DareCard(challenge: "Do a handstand against the wall.", points: 1, category: "First Base"),
        DareCard(challenge: "Tell a riddle.", points: 1, category: "First Base"),
        DareCard(challenge: "Wear a pair of gloves for the next round.", points: 1, category: "First Base"),
        DareCard(challenge: "Do 10 squats.", points: 1, category: "First Base"),
        DareCard(challenge: "Recite a poem.", points: 1, category: "First Base"),
        DareCard(challenge: "Wear a scarf as a belt for the next round.", points: 1, category: "First Base"),
        DareCard(challenge: "Do a yoga pose.", points: 1, category: "First Base"),
        DareCard(challenge: "Tell a joke in a foreign language.", points: 1, category: "First Base"),
        DareCard(challenge: "Wear a pair of sunglasses for the next round.", points: 1, category: "First Base"),
        DareCard(challenge: "Do a dance move.", points: 1, category: "First Base"),
        DareCard(challenge: "Recite a famous quote.", points: 1, category: "First Base"),
        DareCard(challenge: "Wear a pair of earmuffs for the next round.", points: 1, category: "First Base"),
        
        // First Base (1 point) - New
        DareCard(challenge: "Hop on one foot for 30 seconds.", points: 1, category: "First Base"),
        DareCard(challenge: "Make up a short rap about the room you're in.", points: 1, category: "First Base"),
        DareCard(challenge: "Spin around 10 times and try to walk in a straight line.", points: 1, category: "First Base"),
        DareCard(challenge: "Pretend to be a robot for one minute.", points: 1, category: "First Base"),
        DareCard(challenge: "Whistle a tune for 20 seconds.", points: 1, category: "First Base"),
        DareCard(challenge: "Hold an ice cube until it melts.", points: 1, category: "First Base"),
        DareCard(challenge: "Name 10 animals in 10 seconds.", points: 1, category: "First Base"),
        DareCard(challenge: "Pretend to host a cooking show for 30 seconds.", points: 1, category: "First Base"),
        DareCard(challenge: "Stack five random objects as high as you can.", points: 1, category: "First Base"),
        DareCard(challenge: "Speak in slow motion for the next two turns.", points: 1, category: "First Base"),
        DareCard(challenge: "Pretend to be a news anchor reporting silly news.", points: 1, category: "First Base"),
        DareCard(challenge: "Hold your breath for 20 seconds.", points: 1, category: "First Base"),
        DareCard(challenge: "Create a handshake and teach it to the group.", points: 1, category: "First Base"),
        DareCard(challenge: "Walk like a crab for 15 seconds.", points: 1, category: "First Base"),
        DareCard(challenge: "Say the alphabet backward as fast as you can.", points: 1, category: "First Base"),
        DareCard(challenge: "Pretend to be a superhero and strike a pose.", points: 1, category: "First Base"),
        DareCard(challenge: "Count to 50 while clapping between each number.", points: 1, category: "First Base"),
        DareCard(challenge: "Make animal noises for 20 seconds.", points: 1, category: "First Base"),
        DareCard(challenge: "Pretend to sell an imaginary product to the group.", points: 1, category: "First Base"),
        DareCard(challenge: "Stand on one leg and recite your favorite movie line.", points: 1, category: "First Base"),
        DareCard(challenge: "Hum a song until someone guesses it.", points: 1, category: "First Base"),
        DareCard(challenge: "Pretend to be a mime for 30 seconds.", points: 1, category: "First Base"),
        DareCard(challenge: "Do a dramatic reading of a random object's label.", points: 1, category: "First Base"),
        DareCard(challenge: "Pretend to be a pirate for one minute.", points: 1, category: "First Base"),
        DareCard(challenge: "Name five things you'd bring to a deserted island.", points: 1, category: "First Base"),
        DareCard(challenge: "Do a slow-motion run across the room.", points: 1, category: "First Base"),
        DareCard(challenge: "Pretend to cast a magic spell with sound effects.", points: 1, category: "First Base"),
        DareCard(challenge: "Make up a cheer and perform it.", points: 1, category: "First Base"),
        DareCard(challenge: "Pretend to be a detective solving a silly crime.", points: 1, category: "First Base"),
        DareCard(challenge: "Sing the chorus of a song in a whisper.", points: 1, category: "First Base"),
        
        // Second Base (2 points) - Original
        DareCard(challenge: "Call a friend and sing 'Happy Birthday.'", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your left draw on your face with a marker.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a blindfold for the next 3 turns.", points: 2, category: "Second Base"),
        DareCard(challenge: "Eat a spoonful of hot sauce.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a handstand against the wall.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your left style your hair.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a funny hat for the rest of the game.", points: 2, category: "Second Base"),
        DareCard(challenge: "Share your most recent text message.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do 20 squats.", points: 2, category: "Second Base"),
        DareCard(challenge: "Tell a secret about yourself.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your left give you a makeover.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a pair of socks on your hands for the rest of the game.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a dance with the player to your left.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your left choose your outfit for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Share your most embarrassing moment.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a blindfold and guess who is speaking.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a trust fall with the player to your left.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your left draw on your arm with a marker.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a funny costume for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a karaoke performance.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your left choose your drink for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a pair of gloves for the rest of the game.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a limbo dance.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your left style your hair with a crazy hairstyle.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a funny mask for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a handstand push-up.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your left choose your makeup for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a pair of earmuffs for the rest of the game.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a cartwheel.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your left choose your hairstyle for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a funny hat for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a handstand against the wall for 30 seconds.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your left draw on your leg with a marker.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a pair of sunglasses for the rest of the game.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a dance move with the player to your left.", points: 2, category: "Second Base"),
        
        // Second Base (2 points) - New
        DareCard(challenge: "Eat a slice of lemon without making a face.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your right tickle you for 15 seconds.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear your shirt backward for the next three rounds.", points: 2, category: "Second Base"),
        DareCard(challenge: "Hold a plank for 30 seconds.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your right blindfold you and feed you a mystery snack.", points: 2, category: "Second Base"),
        DareCard(challenge: "Swap shoes with the player to your right for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Reveal the last photo you took on your phone.", points: 2, category: "Second Base"),
        DareCard(challenge: "Perform a dramatic death scene from a movie.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your right write a silly word on your forehead.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a staring contest with the player to your right.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a towel as a cape for the rest of the game.", points: 2, category: "Second Base"),
        DareCard(challenge: "Share the weirdest thing you've ever eaten.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your right tie your shoelaces together for one round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a freestyle dance while holding a cup of water.", points: 2, category: "Second Base"),
        DareCard(challenge: "Pretend to be the player to your right's pet for one minute.", points: 2, category: "Second Base"),
        DareCard(challenge: "Reveal the last thing you searched online.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your right put an ice cube down your back.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a pillowcase as a shirt for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a silent disco dance for 30 seconds.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your right wrap you in toilet paper.", points: 2, category: "Second Base"),
        DareCard(challenge: "Share the most ridiculous lie you've told.", points: 2, category: "Second Base"),
        DareCard(challenge: "Hold a spoon on your nose for one minute.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your right draw a mustache on you with a washable marker.", points: 2, category: "Second Base"),
        DareCard(challenge: "Sing a duet with the player to your right using made-up lyrics.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a blanket as a dress for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your right feed you a spoonful of peanut butter.", points: 2, category: "Second Base"),
        DareCard(challenge: "Pretend to be a waiter and take the group's imaginary orders.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do 15 burpees.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your right put a silly sticker on your face.", points: 2, category: "Second Base"),
        DareCard(challenge: "Share the strangest dream you've ever had.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a pair of socks as mittens for the next three turns.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your right spin you around five times.", points: 2, category: "Second Base"),
        DareCard(challenge: "Perform a puppet show with your hands for 30 seconds.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let the player to your right pour a cup of cold water on your head.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a paper bag as a hat for the next round.", points: 2, category: "Second Base"),
        
        // Third Base (3 points) - Original
        DareCard(challenge: "Give a lap dance to the player to your left.", points: 3, category: "Third Base"),
        DareCard(challenge: "Kiss the player to your left.", points: 3, category: "Third Base"),
        DareCard(challenge: "Remove an article of clothing.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share your most risqué fantasy.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your left post a message on your social media.", points: 3, category: "Third Base"),
        DareCard(challenge: "Do a sexy dance.", points: 3, category: "Third Base"),
        DareCard(challenge: "Whisper something seductive in the player to your left's ear.", points: 3, category: "Third Base"),
        DareCard(challenge: "Play the rest of the game in your underwear.", points: 3, category: "Third Base"),
        DareCard(challenge: "Give a back massage to the player to your left.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share a risqué photo from your phone.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your left give you a hickey.", points: 3, category: "Third Base"),
        DareCard(challenge: "Do a striptease.", points: 3, category: "Third Base"),
        DareCard(challenge: "Kiss the player to your left on the lips.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your left spank you.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share your most intimate secret.", points: 3, category: "Third Base"),
        DareCard(challenge: "Do a body shot off the player to your left.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your left lick your neck.", points: 3, category: "Third Base"),
        DareCard(challenge: "Play the rest of the game without a shirt.", points: 3, category: "Third Base"),
        DareCard(challenge: "Give the player to your left a foot massage.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share your most risqué dream.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your left draw on your chest with a marker.", points: 3, category: "Third Base"),
        DareCard(challenge: "Do a sexy dance with the player to your left.", points: 3, category: "Third Base"),
        DareCard(challenge: "Kiss the player to your left's neck.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your left give you a lap dance.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share your most risqué experience.", points: 3, category: "Third Base"),
        DareCard(challenge: "Do a body shot off the player to your left's stomach.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your left lick your ear.", points: 3, category: "Third Base"),
        DareCard(challenge: "Play the rest of the game without pants.", points: 3, category: "Third Base"),
        DareCard(challenge: "Give the player to your left a sensual massage.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share your most risqué desire.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your left draw on your back with a marker.", points: 3, category: "Third Base"),
        DareCard(challenge: "Do a sexy dance on a table.", points: 3, category: "Third Base"),
        DareCard(challenge: "Kiss the player to your left's chest.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your left give you a sensual massage.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share your most risqué fantasy with the group.", points: 3, category: "Third Base"),
        
        // Third Base (3 points) - New
        DareCard(challenge: "Let the player to your right pour a handful of whipped cream on your face.", points: 3, category: "Third Base"),
        DareCard(challenge: "Give the player to your right a piggyback ride across the room.", points: 3, category: "Third Base"),
        DareCard(challenge: "Wear only a towel for the next two rounds.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your right blindfold you and guide you around the room.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share the wildest thing you've done on a dare.", points: 3, category: "Third Base"),
        DareCard(challenge: "Slow dance with the player to your right for 30 seconds.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your right put lipstick on you blindfolded.", points: 3, category: "Third Base"),
        DareCard(challenge: "Reveal your celebrity crush and why.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your right spray you with perfume or cologne.", points: 3, category: "Third Base"),
        DareCard(challenge: "Perform a dramatic love confession to the player to your right.", points: 3, category: "Third Base"),
        DareCard(challenge: "Wear the player to your right's jacket for the rest of the game.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share the most scandalous rumor you've heard.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your right drizzle honey on your hand and lick it off.", points: 3, category: "Third Base"),
        DareCard(challenge: "Do a dramatic runway walk in your underwear.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your right tie your hands together for one round.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share the naughtiest thought you've had today.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your right smear chocolate on your cheek.", points: 3, category: "Third Base"),
        DareCard(challenge: "Blindfold yourself and let the player to your right whisper a secret in your ear.", points: 3, category: "Third Base"),
        DareCard(challenge: "Wear a bedsheet as a toga for the next three rounds.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your right feed you a piece of fruit seductively.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share the most adventurous place you've wanted to get intimate.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your right paint your nails.", points: 3, category: "Third Base"),
        DareCard(challenge: "Do a dramatic tango dip with the player to your right.", points: 3, category: "Third Base"),
        DareCard(challenge: "Reveal the last spicy message you sent someone.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your right put a temporary tattoo on your arm.", points: 3, category: "Third Base"),
        DareCard(challenge: "Wear a scarf blindfolded for the next two rounds.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your right trace a word on your back for you to guess.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share the wildest thing you've done in public.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your right wrap you in a blanket and carry you five steps.", points: 3, category: "Third Base"),
        DareCard(challenge: "Perform a flirty wink and hair flip at the player to your right.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your right pour a small cup of water down your shirt.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share the most daring outfit you've worn.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let the player to your right give you a temporary marker tattoo on your leg.", points: 3, category: "Third Base"),
        DareCard(challenge: "Blindfold yourself and guess the scent the player to your right holds up.", points: 3, category: "Third Base"),
        DareCard(challenge: "Wear socks over your shoes for the rest of the game.", points: 3, category: "Third Base"),
    ]
    
    init() {
        _deck = State(initialValue: allDares.shuffled())
        _usedCards = State(initialValue: [])
    }
    
    var body: some View {
        ZStack {
            Color.black.edgesIgnoringSafeArea(.all)
            
            if showPlayerSetup {
                playerSetupView
            } else if showHowToPlay {
                howToPlayView
            } else if showGameOver {
                gameOverView
            } else if !deck.isEmpty {
                VStack {
                    // Score display
                    HStack {
                        Text("\(players[currentPlayerIndex].name)'s Turn")
                            .font(.title2)
                            .foregroundColor(.white)
                        
                        Spacer()
                        
                        Button("Scores") {
                            showingScoreboard = true
                        }
                        .foregroundColor(.white)
                    }
                    .padding(.horizontal, 30)
                    .padding(.top, 20)
                    
                    Spacer()
                    
                    cardView(for: deck[currentCardIndex])
                    
                    Spacer()
                }
                .sheet(isPresented: $showingScoreboard) {
                    scoreboardView
                }
            } else {
                Text("Deck Empty! Restart?")
                    .font(.title)
                    .foregroundColor(.white)
            }
        }
    }
    
    // Player setup view
    var playerSetupView: some View {
        VStack(spacing: 20) {
            Text("Player Setup")
                .font(.largeTitle)
                .fontWeight(.bold)
                .foregroundColor(.white)
            
            if currentPlayerSetupIndex == 0 {
                // Number of players selection
                Stepper("Number of Players: \(numberOfPlayers)", value: $numberOfPlayers, in: 2...10)
                    .foregroundColor(.white)
                    .padding()
                
                Button("Next") {
                    currentPlayerSetupIndex += 1
                }
                .font(.headline)
                .foregroundColor(.black)
                .padding()
                .frame(maxWidth: .infinity)
                .background(Color.white)
                .cornerRadius(10)
                .padding(.horizontal, 40)
            } else {
                // Player name input
                Text("Enter Player \(currentPlayerSetupIndex)'s Name")
                    .foregroundColor(.white)
                
                TextField("Player Name", text: $tempPlayerName)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .padding(.horizontal, 40)
                
                Button(currentPlayerSetupIndex == numberOfPlayers ? "Start Game" : "Next Player") {
                    players.append(Player(name: tempPlayerName))
                    tempPlayerName = ""
                    
                    if currentPlayerSetupIndex == numberOfPlayers {
                        showPlayerSetup = false
                    } else {
                        currentPlayerSetupIndex += 1
                    }
                }
                .font(.headline)
                .foregroundColor(.black)
                .padding()
                .frame(maxWidth: .infinity)
                .background(Color.white)
                .cornerRadius(10)
                .padding(.horizontal, 40)
                .disabled(tempPlayerName.isEmpty)
            }
        }
    }
    
    // Extracted card view to keep card and content moving together
    private func cardView(for card: DareCard) -> some View {
        VStack(spacing: 20) {
            // Card
            RoundedRectangle(cornerRadius: 15)
                .fill(Color(red: 0.15, green: 0.15, blue: 0.15))
                .overlay(
                    VStack(spacing: 10) {
                        // Challenge text
                        Text(card.challenge)
                            .font(.system(size: 32, weight: .bold))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.leading)
                            .lineLimit(nil)
                            .minimumScaleFactor(0.5)
                            .padding(.horizontal, 30)
                            .padding(.top, 40)
                            .frame(maxWidth: 280, alignment: .leading)
                        
                        Spacer()
                        
                        HStack {
                            // Do You Dare text
                            Text("Do You Dare?")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(.white)
                            
                            Spacer()
                            
                            // Points number
                            Text("\(card.points)")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 30)
                        .padding(.bottom, 40)
                    }
                )
                .frame(width: 300, height: 450)
                .shadow(color: .white.opacity(0.1), radius: 10)
            
            // Choice buttons - now permanently visible
            HStack(spacing: 30) {
                Button(action: { challengeCompleted(true) }) {
                    Text("Completed")
                        .font(.headline)
                        .foregroundColor(.black)
                        .padding()
                        .frame(width: 130)
                        .background(Color.green)
                        .cornerRadius(10)
                }
                
                Button(action: { challengeCompleted(false) }) {
                    Text("Skip (+\(card.points))")
                        .font(.headline)
                        .foregroundColor(.black)
                        .padding()
                        .frame(width: 130)
                        .background(Color.red)
                        .cornerRadius(10)
                }
            }
        }
    }
    
    // Update nextCard function to handle player turns
    func nextCard() {
        usedCards.insert(deck[currentCardIndex].id)
        
        if usedCards.count >= deck.count {
            usedCards.removeAll()
            deck.shuffle()
            currentCardIndex = 0
        } else {
            var nextIndex = (currentCardIndex + 1) % deck.count
            while usedCards.contains(deck[nextIndex].id) {
                nextIndex = (nextIndex + 1) % deck.count
            }
            currentCardIndex = nextIndex
        }
        
        // Move to next player
        currentPlayerIndex = (currentPlayerIndex + 1) % players.count
    }
    
    // How to Play Screen
    var howToPlayView: some View {
        VStack(spacing: 20) {
            Text("How to Play Dare")
                .font(.largeTitle)
                .fontWeight(.bold)
                .foregroundColor(.white)
            
            Text("There are three levels of cards: Easy (1 point), Medium (2 points), and Hard (3 points). Each card has a challenge. You can either complete the challenge or take the points. The first player to reach 30 points loses!")
                .font(.body)
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            
            Button(action: {
                withAnimation {
                    showHowToPlay = false
                }
            }) {
                Text("Start Game")
                    .font(.headline)
                    .foregroundColor(.black)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.white)
                    .cornerRadius(10)
                    .padding(.horizontal, 40)
            }
        }
        .transition(.opacity)
    }
    
    // Add scoreboard view
    var scoreboardView: some View {
        NavigationView {
            List {
                ForEach(players.sorted { $0.points < $1.points }) { player in
                    HStack {
                        Text(player.name)
                        Spacer()
                        Text("\(player.points) points")
                    }
                }
            }
            .navigationTitle("Scoreboard")
        }
    }
    
    // Add game over view
    var gameOverView: some View {
        VStack(spacing: 30) {
            Text("Game Over!")
                .font(.largeTitle)
                .fontWeight(.bold)
                .foregroundColor(.white)
            
            if let loser = losingPlayer {
                Text("\(loser.name)")
                    .font(.title)
                    .foregroundColor(.white)
                
                Text("LOSER!")
                    .font(.system(size: 48, weight: .black))
                    .foregroundColor(.red)
            }
            
            VStack(spacing: 20) {
                Button(action: {
                    restartGameWithSamePlayers()
                }) {
                    Text("Play Again (Same Players)")
                        .font(.headline)
                        .foregroundColor(.black)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color.white)
                        .cornerRadius(10)
                }
                
                Button(action: {
                    restartGameWithNewPlayers()
                }) {
                    Text("New Game (New Players)")
                        .font(.headline)
                        .foregroundColor(.black)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color.white)
                        .cornerRadius(10)
                }
            }
            .padding(.horizontal, 40)
        }
    }
    
    // Add restart functions
    func restartGameWithSamePlayers() {
        // Reset game state but keep players
        for i in 0..<players.count {
            players[i].points = 0
        }
        currentPlayerIndex = 0
        deck = allDares.shuffled()
        usedCards.removeAll()
        showGameOver = false
        showHowToPlay = true
        losingPlayer = nil
    }
    
    func restartGameWithNewPlayers() {
        // Reset everything
        players = []
        currentPlayerIndex = 0
        deck = allDares.shuffled()
        usedCards.removeAll()
        showGameOver = false
        showPlayerSetup = true
        showHowToPlay = false
        numberOfPlayers = 2
        currentPlayerSetupIndex = 0
        tempPlayerName = ""
        losingPlayer = nil
    }
    
    // Update challengeCompleted function to check for game over
    func challengeCompleted(_ completed: Bool) {
        if !completed {
            // Add points if challenge was skipped
            players[currentPlayerIndex].points += deck[currentCardIndex].points
            
            // Check if current player has lost
            if players[currentPlayerIndex].points >= 30 {
                losingPlayer = players[currentPlayerIndex]
                showGameOver = true
                return
            }
        }
        
        // Move to next player and card
        nextCard()
    }
}
