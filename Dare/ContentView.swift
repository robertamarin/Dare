import SwiftUI

// Data structure for a Dare card
struct DareCard: Identifiable {
    let id = UUID()
    let challenge: String
    let points: Int
    let category: String
}

// Main View
struct ContentView: View {
    @State private var currentCardIndex = 0
    @State private var deck: [DareCard] = []
    @State private var isAnimating = false
    @State private var showHowToPlay = true // Show How to Play on start
    
    // Sample deck of dares (your prompts)
    let allDares: [DareCard] = [
        // First Base (1 point)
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
        
        // Second Base (2 points)
        DareCard(challenge: "Call a friend and sing 'Happy Birthday.'", points: 2, category: "Second Base"),
        DareCard(challenge: "Let someone draw on your face with a marker.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a blindfold for the next 3 turns.", points: 2, category: "Second Base"),
        DareCard(challenge: "Eat a spoonful of hot sauce.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a handstand against the wall.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let someone style your hair.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a funny hat for the rest of the game.", points: 2, category: "Second Base"),
        DareCard(challenge: "Share your most recent text message.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do 20 squats.", points: 2, category: "Second Base"),
        DareCard(challenge: "Tell a secret about yourself.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let another player give you a makeover.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a pair of socks on your hands for the rest of the game.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a dance with another player.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let another player choose your outfit for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Share your most embarrassing moment.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a blindfold and guess who is speaking.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a trust fall with another player.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let another player draw on your arm with a marker.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a funny costume for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a karaoke performance.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let another player choose your drink for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a pair of gloves for the rest of the game.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a limbo dance.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let another player style your hair with a crazy hairstyle.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a funny mask for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a handstand push-up.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let another player choose your makeup for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a pair of earmuffs for the rest of the game.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a cartwheel.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let another player choose your hairstyle for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a funny hat for the next round.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a handstand against the wall for 30 seconds.", points: 2, category: "Second Base"),
        DareCard(challenge: "Let another player draw on your leg with a marker.", points: 2, category: "Second Base"),
        DareCard(challenge: "Wear a pair of sunglasses for the rest of the game.", points: 2, category: "Second Base"),
        DareCard(challenge: "Do a dance move with another player.", points: 2, category: "Second Base"),
        
        // Third Base (3 points)
        DareCard(challenge: "Give a lap dance to another player.", points: 3, category: "Third Base"),
        DareCard(challenge: "Kiss the player to your left.", points: 3, category: "Third Base"),
        DareCard(challenge: "Remove an article of clothing.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share your most risqué fantasy.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let another player post a message on your social media.", points: 3, category: "Third Base"),
        DareCard(challenge: "Do a sexy dance.", points: 3, category: "Third Base"),
        DareCard(challenge: "Whisper something seductive in another player's ear.", points: 3, category: "Third Base"),
        DareCard(challenge: "Play the rest of the game in your underwear.", points: 3, category: "Third Base"),
        DareCard(challenge: "Give a back massage to another player.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share a risqué photo from your phone.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let another player give you a hickey.", points: 3, category: "Third Base"),
        DareCard(challenge: "Do a striptease.", points: 3, category: "Third Base"),
        DareCard(challenge: "Kiss another player on the lips.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let another player spank you.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share your most intimate secret.", points: 3, category: "Third Base"),
        DareCard(challenge: "Do a body shot off another player.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let another player lick your neck.", points: 3, category: "Third Base"),
        DareCard(challenge: "Play the rest of the game without a shirt.", points: 3, category: "Third Base"),
        DareCard(challenge: "Give another player a foot massage.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share your most risqué dream.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let another player draw on your chest with a marker.", points: 3, category: "Third Base"),
        DareCard(challenge: "Do a sexy dance with another player.", points: 3, category: "Third Base"),
        DareCard(challenge: "Kiss another player's neck.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let another player give you a lap dance.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share your most risqué experience.", points: 3, category: "Third Base"),
        DareCard(challenge: "Do a body shot off another player's stomach.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let another player lick your ear.", points: 3, category: "Third Base"),
        DareCard(challenge: "Play the rest of the game without pants.", points: 3, category: "Third Base"),
        DareCard(challenge: "Give another player a sensual massage.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share your most risqué desire.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let another player draw on your back with a marker.", points: 3, category: "Third Base"),
        DareCard(challenge: "Do a sexy dance on a table.", points: 3, category: "Third Base"),
        DareCard(challenge: "Kiss another player's chest.", points: 3, category: "Third Base"),
        DareCard(challenge: "Let another player give you a sensual massage.", points: 3, category: "Third Base"),
        DareCard(challenge: "Share your most risqué fantasy with the group.", points: 3, category: "Third Base")
    ]
    
    init() {
        _deck = State(initialValue: allDares.shuffled()) // Shuffle deck initially
    }
    
    var body: some View {
        ZStack {
            Color.black.edgesIgnoringSafeArea(.all) // Background
            
            if showHowToPlay {
                // How to Play Screen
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
            } else if !deck.isEmpty {
                // Card Display with Flip Animation
                ZStack {
                    // Card background mimicking a playing card
                    RoundedRectangle(cornerRadius: 15)
                        .fill(Color.white)
                        .frame(width: 300, height: 450)
                        .overlay(
                            RoundedRectangle(cornerRadius: 15)
                                .stroke(Color.red, lineWidth: 3) // Playing card border
                        )
                        .shadow(radius: 5)
                    
                    VStack(spacing: 10) {
                        // Top corner (category and points)
                        HStack {
                            Text(deck[currentCardIndex].category)
                                .font(.headline)
                                .foregroundColor(.black)
                            Spacer()
                            Text("\(deck[currentCardIndex].points)♠")
                                .font(.headline)
                                .foregroundColor(.red)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                        
                        Spacer()
                        
                        // Challenge text, constrained to card width
                        Text(deck[currentCardIndex].challenge)
                            .font(.title3)
                            .fontWeight(.semibold)
                            .foregroundColor(.black)
                            .multilineTextAlignment(.center)
                            .lineLimit(nil) // Allow multiple lines
                            .minimumScaleFactor(0.5) // Scale down if needed
                            .padding(.horizontal, 20)
                            .frame(maxWidth: 260) // Keep text within card bounds
                        
                        Spacer()
                        
                        // Bottom corner (mirrored points)
                        HStack {
                            Text("\(deck[currentCardIndex].points)♠")
                                .font(.headline)
                                .foregroundColor(.red)
                            Spacer()
                            Text(deck[currentCardIndex].category)
                                .font(.headline)
                                .foregroundColor(.black)
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                    }
                }
                .rotation3DEffect(
                    .degrees(isAnimating ? 90 : 0),
                    axis: (x: 0, y: 1, z: 0)
                )
                .animation(.easeInOut(duration: 0.5), value: isAnimating)
                .onTapGesture {
                    nextCard()
                }
            } else {
                Text("Deck Empty! Restart?")
                    .font(.title)
                    .foregroundColor(.white)
            }
        }
    }
    
    // Move to the next card with flip animation
    func nextCard() {
        withAnimation {
            isAnimating = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { // Halfway through flip
            if currentCardIndex < deck.count - 1 {
                currentCardIndex += 1
            } else {
                currentCardIndex = 0 // Loop back to start
                deck.shuffle() // Reshuffle for variety
            }
            withAnimation {
                isAnimating = false
            }
        }
    }
}
