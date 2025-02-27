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

// Add these color constants at the top
struct DareColors {
    // Primary Colors
    static let background = Color(red: 0.06, green: 0.06, blue: 0.08)
    static let cardBackground = Color(red: 0.12, green: 0.12, blue: 0.14) // Revert to dark for deck selection
    static let accent = Color(red: 0.35, green: 0.76, blue: 0.88)
    
    // Text Colors
    static let textPrimary = Color.white // Revert to white for deck selection
    static let textSecondary = Color.white.opacity(0.7) // Revert to white for deck selection
    
    // Deck Colors - Updated to lighter greys
    static let familyDeckColor = Color(red: 0.25, green: 0.25, blue: 0.3).opacity(0.9)  // Light grey
    static let nsfwDeckColor = Color(red: 0.25, green: 0.25, blue: 0.3).opacity(0.9)    // Light grey
    static let extraSpicyColor = Color(red: 0.25, green: 0.25, blue: 0.3).opacity(0.9)  // Light grey
    static let truthColor = Color(red: 0.25, green: 0.25, blue: 0.3).opacity(0.9)       // Light grey
    
    // Status Colors
    static let success = Color(red: 0.3, green: 0.85, blue: 0.5).opacity(0.9)
    static let warning = Color(red: 0.85, green: 0.2, blue: 0.2).opacity(0.9) // Darker red
    
    // Shadow and Overlay Colors
    static let shadowColor = Color.black.opacity(0.2)
    static let overlayBackground = Color.black.opacity(0.7)
    
    // Add new colors for challenge cards
    static let challengeCardBackground = Color.white
    static let challengeTextPrimary = Color(red: 0.2, green: 0.2, blue: 0.25)
    static let challengeTextSecondary = Color(red: 0.4, green: 0.4, blue: 0.45)
}

// Move the extension outside of ContentView
extension Text {
    func buttonStyle() -> some View {
        self
            .font(.system(size: 18, weight: .bold))
            .foregroundColor(DareColors.textPrimary)
            .padding()
            .frame(maxWidth: .infinity)
            .background(DareColors.accent)
            .cornerRadius(15)
            .shadow(color: DareColors.accent.opacity(0.3), radius: 10, x: 0, y: 5)
    }
}

// Add this extension outside of ContentView
extension View {
    func placeholder<Content: View>(
        when shouldShow: Bool,
        alignment: Alignment = .leading,
        @ViewBuilder placeholder: () -> Content) -> some View {

        ZStack(alignment: alignment) {
            placeholder().opacity(shouldShow ? 1 : 0)
            self
        }
    }
}

// Add at the top with other structs
enum DeckType {
    case familyFriendly
    case nsfw
    case evenAdultier
    case truthsOnly
    
    var title: String {
        switch self {
        case .familyFriendly: return "Family Friendly"
        case .nsfw: return "Adults Only"
        case .evenAdultier: return "Even Adultier"
        case .truthsOnly: return "Truths Only"
        }
    }
    
    var description: String {
        switch self {
        case .familyFriendly: return "Fun challenges suitable for all ages"
        case .nsfw: return "Adult content - players must be 18+"
        case .evenAdultier: return "Extra spicy challenges - 18+ only"
        case .truthsOnly: return "No dares, just revealing questions"
        }
    }
}

// Add this extension for press events
extension View {
    func pressEvents(onPress: @escaping () -> Void, onRelease: @escaping () -> Void) -> some View {
        self.simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in onPress() }
                .onEnded { _ in onRelease() }
        )
    }
}

// Main View
struct ContentView: View {
    @State private var currentCardIndex = 0
    @State private var deck: [DareCard] = []
    @State private var usedCards: Set<UUID> = []
    @State private var offset = CGSize.zero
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
    
    // Add new state for custom player count picker
    @State private var showingPlayerPicker = false
    
    // Add this state to track all player names at once
    @State private var playerNames: [String] = []
    
    // Add new state for deck selection
    @State private var showDeckSelection = true
    @State private var selectedDeck: DeckType?
    
    // Add new states for animations
    @State private var cardRotation: Double = 0
    @State private var showPointAnimation = false
    @State private var animatedPoints = 0
    
    // Add this state variable
    @State private var showPlayerPicker = false
    
    init() {
        _deck = State(initialValue: [])
        _usedCards = State(initialValue: [])
        _playerNames = State(initialValue: [])
    }
    
    var body: some View {
        ZStack {
            // Animated background gradient
            LinearGradient(
                gradient: Gradient(colors: [
                    DareColors.background,
                    Color(red: 0.1, green: 0.1, blue: 0.15)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .edgesIgnoringSafeArea(.all)
            .animation(.easeInOut(duration: 2).repeatForever(), value: cardRotation)
            
            if showDeckSelection {
                deckSelectionView
                    .transition(.move(edge: .leading))
            } else if showPlayerSetup {
                playerSetupView
                    .transition(.move(edge: .trailing))
            } else if showHowToPlay {
                howToPlayView
                    .transition(.opacity)
            } else {
                gameView
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut, value: showDeckSelection)
        .animation(.easeInOut, value: showPlayerSetup)
        .animation(.easeInOut, value: showHowToPlay)
    }
    
    // Player setup view
    var playerSetupView: some View {
        ZStack {
            DareColors.background
                .ignoresSafeArea()
            
            VStack(spacing: 24) {
                // Header
                HStack {
                    Button(action: {
                        showPlayerSetup = false
                        showDeckSelection = true
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                            Text("Back")
                        }
                        .foregroundColor(DareColors.accent)
                        .padding()
                    }
                    Spacer()
                }
                
                Text("Enter Player Names")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(DareColors.textPrimary)
                
                ScrollView {
                    VStack(spacing: 16) {
                        ForEach(0..<numberOfPlayers, id: \.self) { index in
                            TextField("", text: Binding(
                                get: {
                                    if index < playerNames.count {
                                        return playerNames[index]
                                    }
                                    return ""
                                },
                                set: { newValue in
                                    while playerNames.count <= index {
                                        playerNames.append("")
                                    }
                                    playerNames[index] = newValue
                                }
                            ))
                            .placeholder(when: playerNames.count <= index || playerNames[index].isEmpty) {
                                Text("Player \(index + 1)")
                                    .foregroundColor(.gray) // Dark gray for placeholder readability
                            }
                            .padding(12)
                            .background(Color.white) // Lighter background
                            .cornerRadius(10)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(DareColors.accent, lineWidth: 2) // Blue ring
                            )
                            .foregroundColor(.black) // Text color
                            .font(.system(size: 18))
                            .padding(.horizontal, 40)
                        }
                    }
                    .padding(.vertical, 20)
                }
                
                Button(action: {
                    // Default to "Player 1", "Player 2" if names are empty
                    players = playerNames
                        .enumerated()
                        .map { index, name in
                            Player(name: name.isEmpty ? "Player \(index + 1)" : name)
                        }
                    
                    // Ensure there are at least two players
                    if players.count < 2 {
                        players = (0..<2).map { Player(name: "Player \($0 + 1)") }
                    }
                    
                    showPlayerSetup = false
                    showHowToPlay = true
                }) {
                    Text("Start Game")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(DareColors.accent)
                        .cornerRadius(25)
                }
                .padding(.horizontal, 40)
                .padding(.bottom, 30)
            }
        }
    }
    
    // Helper function to create bindings for player names
    private func binding(for index: Int) -> Binding<String> {
        if index >= playerNames.count {
            playerNames.append("")
        }
        return Binding(
            get: { self.playerNames[index] },
            set: { self.playerNames[index] = $0 }
        )
    }
    
    // Helper function to convert number to ordinal text
    private func ordinalNumber(_ num: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .spellOut
        return formatter.string(from: NSNumber(value: num))?.capitalized ?? "\(num)"
    }
    
    // Simple CustomTextFieldStyle
    struct CustomTextFieldStyle: TextFieldStyle {
        func _body(configuration: TextField<Self._Label>) -> some View {
            configuration
                .padding()
                .background(Color.white)
                .cornerRadius(10)
                .font(.system(size: 18))
                .foregroundColor(.black)
                .accentColor(.blue)
        }
    }
    
    // Function to start the game with all players
    private func startGame() {
        players = playerNames.map { Player(name: $0) }
        showPlayerSetup = false
    }
    
    // Update custom player picker view
    var customPlayerPickerView: some View {
        NavigationView {
            ZStack {
                DareColors.background.edgesIgnoringSafeArea(.all)
                
                VStack(spacing: 20) {
                    Text("Select Number of Players")
                        .font(.title2)
                        .foregroundColor(DareColors.textPrimary)
                        .padding(.top, 20)
                    
                    Picker("", selection: $numberOfPlayers) {
                        ForEach(6...20, id: \.self) { number in
                            Text("\(number)")
                                .font(.system(size: 24, weight: .medium))
                                .foregroundColor(DareColors.textPrimary)
                                .tag(number)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: 200)
                }
                .padding()
            }
            .preferredColorScheme(.dark)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        selectNumberOfPlayers(numberOfPlayers)
                    }
                    .font(.headline)
                    .foregroundColor(DareColors.accent)
                }
                
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        showPlayerPicker = false
                    }
                    .font(.headline)
                    .foregroundColor(DareColors.textSecondary)
                }
            }
        }
        .presentationDetents([.height(350)])
        .onAppear {
            if numberOfPlayers < 6 {
                numberOfPlayers = 6
            }
        }
    }
    
    // Add the gameView property
    var gameView: some View {
        VStack {
            // Score display
            playerTurnView
            
            Spacer()
            
            if showGameOver {
                gameOverView
            } else if !deck.isEmpty {
                cardView(for: deck[currentCardIndex])
                    .rotation3DEffect(.degrees(cardRotation), axis: (x: 0, y: 1, z: 0))
                    .animation(.spring(), value: cardRotation)
            } else {
                Text("Deck Empty! Restart?")
                    .font(.title)
                    .foregroundColor(.white)
            }
            
            Spacer()
        }
        .sheet(isPresented: $showingScoreboard) {
            scoreboardView
        }
    }
    
    // Update cardView to include animations
    private func cardView(for card: DareCard) -> some View {
        VStack(spacing: 24) {
            ZStack {
                RoundedRectangle(cornerRadius: 25)
                    .fill(DareColors.challengeCardBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 25)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white,
                                        Color(white: 0.98)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                    .shadow(color: Color.black.opacity(0.1), radius: 15, x: 0, y: 5)
                
                VStack(spacing: 20) {
                    HStack {
                        Text(card.category)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(DareColors.challengeTextSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(DareColors.challengeTextSecondary.opacity(0.15))
                            )
                        
                        Spacer()
                    }
                    .padding(.horizontal, 25)
                    .padding(.top, 25)
                    
                    Text(card.challenge)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(DareColors.challengeTextPrimary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 25)
                        .padding(.vertical, 30)
                    
                    Spacer()
                    
                    VStack(spacing: 12) {
                        Button(action: { challengeCompleted(true) }) {
                            Text("Complete")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(DareColors.background)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(DareColors.success)
                                .cornerRadius(15)
                        }
                        
                        Button(action: { challengeCompleted(false) }) {
                            HStack {
                                Text("Skip")
                                    .font(.system(size: 18, weight: .medium))
                                Text("(+\(card.points) strikes)")
                                    .font(.system(size: 16, weight: .medium))
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Color(red: 0.95, green: 0.3, blue: 0.3))
                            .cornerRadius(15)
                        }
                    }
                    .padding(.horizontal, 25)
                    .padding(.bottom, 25)
                }
            }
            .frame(width: 360, height: 580)
        }
        .padding(.horizontal, 20)
    }
    
    // Update nextCard function
    func nextCard() {
        // Add current card to used cards
        usedCards.insert(deck[currentCardIndex].id)
        
        // If we've used all cards, reset and reshuffle
        if usedCards.count >= deck.count {
            usedCards.removeAll()
            deck.shuffle()
            currentCardIndex = 0
        } else {
            // Find next unused card
            var nextIndex = (currentCardIndex + 1) % deck.count
            while usedCards.contains(deck[nextIndex].id) {
                nextIndex = (nextIndex + 1) % deck.count
            }
            currentCardIndex = nextIndex
        }
        
        // Move to next player
        currentPlayerIndex = (currentPlayerIndex + 1) % players.count
    }
    
    var howToPlayView: some View {
        VStack {
            ZStack {
                RoundedRectangle(cornerRadius: 25)
                    .fill(DareColors.challengeCardBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 25)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white,
                                        Color(white: 0.98)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                    .shadow(color: Color.black.opacity(0.1), radius: 15, x: 0, y: 5)
                
                VStack(spacing: 0) {
                    // Header (left-aligned)
                    HStack {
                        Text("HOW TO PLAY")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(DareColors.challengeTextSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(DareColors.challengeTextSecondary.opacity(0.15))
                            )
                        Spacer() // Pushes "HOW TO PLAY" to the left
                    }
                    .padding(.horizontal, 25)
                    .padding(.top, 25)
                    
                    // Rules content, centered
                    VStack(alignment: .center, spacing: 30) {
                        Text("Take turns attempting challenge or skip")
                            .font(.system(size: 24, weight: .medium))
                            .foregroundColor(DareColors.challengeTextPrimary)
                            .frame(maxWidth: .infinity, alignment: .center) // Center the text
                            .padding(.top, 30)
                        
                        VStack(alignment: .center, spacing: 16) {
                            Text("Skipping adds strikes:")
                                .font(.system(size: 24, weight: .medium))
                                .foregroundColor(DareColors.challengeTextPrimary)
                            
                            VStack(alignment: .center, spacing: 12) {
                                ForEach(["Easy: 3 strikes", "Medium: 2 strikes", "Hard: 1 strike"], id: \.self) { text in
                                    HStack(spacing: 12) {
                                        Circle()
                                            .fill(DareColors.accent.opacity(0.2))
                                            .frame(width: 8, height: 8)
                                        Text(text)
                                            .font(.system(size: 20))
                                            .foregroundColor(DareColors.challengeTextSecondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .center) // Center each bullet
                                }
                            }
                        }
                        
                        // Center the losing text, with "LOSES!" bigger
                        VStack(spacing: 4) {
                            Text("First to 10 Strikes")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundColor(DareColors.challengeTextPrimary)
                            Text("LOSES!")
                                .font(.system(size: 48, weight: .black)) // Increased from 38 to 48 for bigger text
                                .foregroundColor(DareColors.warning)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 20)
                    }
                    .padding(.horizontal, 25)
                    
                    Spacer()
                    
                    // Let's Play button (centered)
                    Button(action: {
                        withAnimation {
                            showHowToPlay = false
                        }
                    }) {
                        Text("Let's Play!")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(DareColors.accent)
                            .cornerRadius(15)
                    }
                    .padding(.horizontal, 25)
                    .padding(.bottom, 25)
                }
            }
            .frame(width: 360, height: 580)
        }
        .padding(.horizontal, 20)
    }
    
    // Update the player turn display
    var playerTurnView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(players[currentPlayerIndex].name)'s Turn")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(DareColors.textPrimary)
                
                Text("\(players[currentPlayerIndex].points) strikes")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(DareColors.textSecondary)
            }
            
            Spacer()
            
            Button(action: { showingScoreboard = true }) {
                Image(systemName: "list.bullet")
                    .font(.system(size: 24))
                    .foregroundColor(DareColors.accent)
                    .padding(12)
                    .background(DareColors.cardBackground)
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 30)
        .padding(.top, 20)
    }
    
    // Update the scoreboard view
    var scoreboardView: some View {
        NavigationView {
            ZStack {
                DareColors.background.edgesIgnoringSafeArea(.all)
                
                VStack {
                    List {
                        ForEach(players.sorted { $0.points < $1.points }) { player in
                            HStack {
                                Text(player.name)
                                    .font(.system(size: 18, weight: .medium))
                                Spacer()
                                Text("\(player.points) strikes")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(DareColors.accent)
                            }
                            .listRowBackground(DareColors.cardBackground)
                            .foregroundColor(DareColors.textPrimary)
                        }
                    }
                    .listStyle(PlainListStyle())
                    
                    // Update restart buttons
                    VStack(spacing: 16) {
                        Button(action: {
                            restartGameWithSamePlayers()
                            showingScoreboard = false
                        }) {
                            Text("Restart (Same Players & Deck)")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(DareColors.textPrimary)
                                .padding()
                                .frame(maxWidth: .infinity)
                                .background(DareColors.accent)
                                .cornerRadius(10)
                        }
                        
                        Button(action: {
                            restartGameWithNewPlayers()
                            showingScoreboard = false
                        }) {
                            Text("New Game (Choose Deck)")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(DareColors.textPrimary)
                                .padding()
                                .frame(maxWidth: .infinity)
                                .background(DareColors.cardBackground)
                                .cornerRadius(10)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Scoreboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(DareColors.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
    }
    
    // Update the game over view
    var gameOverView: some View {
        ZStack {
            DareColors.background.edgesIgnoringSafeArea(.all)
            
            VStack(spacing: 40) {
                VStack(spacing: 20) {
                    Text("Game Over!")
                        .font(.system(size: 48, weight: .black))
                        .foregroundColor(DareColors.textPrimary)
                    
                    if let loser = losingPlayer {
                        Text("\(loser.name)")
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(DareColors.textPrimary)
                        
                        Text("LOSER!")
                            .font(.system(size: 64, weight: .black))
                            .foregroundColor(DareColors.warning)
                            .shadow(color: DareColors.warning.opacity(0.5), radius: 10)
                    }
                }
                
                VStack(spacing: 16) {
                    Button(action: { restartGameWithSamePlayers() }) {
                        Text("Play Again (Same Players)")
                            .buttonStyle()
                    }
                    
                    Button(action: { restartGameWithNewPlayers() }) {
                        Text("New Game (New Players)")
                            .buttonStyle()
                    }
                }
                .padding(.horizontal, 40)
            }
        }
    }
    
    // Update restart functions
    func restartGameWithSamePlayers() {
        // Reset game state but keep players
        for i in 0..<players.count {
            players[i].points = 0
        }
        currentPlayerIndex = 0
        
        // Reset and reshuffle deck
        usedCards.removeAll()
        currentCardIndex = 0
        
        // Keep same deck type but completely reshuffle
        switch selectedDeck {
        case .familyFriendly:
            deck = FamilyFriendlyChallenges.dares.shuffled()
        case .nsfw:
            deck = NSFWChallenges.dares.shuffled()
        case .evenAdultier:
            deck = EvenAdultierChallenges.dares.shuffled()
        case .truthsOnly:
            deck = TruthChallenges.dares.shuffled()
        default:
            deck = []
        }
        
        showGameOver = false
        showHowToPlay = true
        losingPlayer = nil
    }
    
    func restartGameWithNewPlayers() {
        // Reset everything
        players = []
        currentPlayerIndex = 0
        deck = []  // Clear deck
        usedCards.removeAll()
        showGameOver = false
        showDeckSelection = true  // Show deck selection first
        showPlayerSetup = false
        showHowToPlay = false
        numberOfPlayers = 2
        currentPlayerSetupIndex = 0
        tempPlayerName = ""
        losingPlayer = nil
        selectedDeck = nil  // Clear selected deck
    }
    
    // Update challengeCompleted function to check for game over
    func challengeCompleted(_ completed: Bool) {
        if !completed {
            // Add points if challenge was skipped
            players[currentPlayerIndex].points += deck[currentCardIndex].points
            
            // Check if current player has lost
            if players[currentPlayerIndex].points >= 10 {
                losingPlayer = players[currentPlayerIndex]
                showGameOver = true
                return
            }
        }
        
        // Move to next player and card
        nextCard()
    }
    
    // Update the function that handles number selection
    private func selectNumberOfPlayers(_ count: Int) {
        withAnimation {  // Add animation for smooth transition
            numberOfPlayers = count
            playerNames = Array(repeating: "", count: count)
        }
        showPlayerPicker = false
    }
    
    // Add deck selection view
    var deckSelectionView: some View {
        ZStack {
            DareColors.background
                .ignoresSafeArea()
            
            VStack(spacing: 32) {
                // Title Image (DareDaddy) centered, 10% smaller within existing 400x100 frame
                Image("DareDaddy")
                    .resizable()
                    .scaledToFit() // Ensures the entire logo fits without cropping
                    .frame(width: 360, height: 90) // 10% smaller (400 * 0.9 = 360, 100 * 0.9 = 90)
                    .clipped()
                    .padding(.top, 20)
         
                
                // Static Player Count Selection
                VStack(spacing: 16) {
                    Text("Select Number of Players")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(DareColors.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24)
                    
                    HStack(spacing: 16) {
                        ForEach(2...5, id: \.self) { number in
                            Button(action: {
                                numberOfPlayers = number
                                playerNames = []
                                currentPlayerSetupIndex = 0
                            }) {
                                ZStack {
                                    Circle()
                                        .fill(numberOfPlayers == number ? DareColors.accent : DareColors.cardBackground)
                                        .frame(width: 60, height: 60)
                                    
                                    Text("\(number)")
                                        .font(.system(size: 24, weight: .bold))
                                        .foregroundColor(numberOfPlayers == number ? .white : DareColors.textPrimary)
                                }
                            }
                            .shadow(color: numberOfPlayers == number ? DareColors.accent.opacity(0.3) : Color.clear, radius: 8)
                        }
                        
                        // Add Player button
                        Button(action: {
                            showPlayerPicker = true
                        }) {
                            ZStack {
                                Circle()
                                    .fill(DareColors.accent)
                                    .frame(width: 60, height: 60)
                                
                                Image(systemName: "plus")
                                    .font(.system(size: 24, weight: .bold))
                                    .foregroundColor(.white)
                            }
                        }
                        .shadow(color: DareColors.accent.opacity(0.3), radius: 8)
                    }
                    .padding(.horizontal, 24)
                }
                
                // Game Selection
                VStack(spacing: 16) {
                    Text("Select Challenge Deck")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(DareColors.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24)
                    
                    LazyVGrid(columns: [
                        GridItem(.flexible()),
                        GridItem(.flexible())
                    ], spacing: 16) {
                        Group {
                            // Family Friendly Deck (Top Left)
                            DeckCard(
                                title: "Family Friendly",
                                subtitle: "All Ages",
                                image: "Family",
                                color: DareColors.familyDeckColor,
                                isCustomImage: true
                            ) {
                                selectedDeck = .familyFriendly
                                usedCards.removeAll()
                                currentCardIndex = 0
                                deck = FamilyFriendlyChallenges.dares.shuffled()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    showDeckSelection = false
                                    showPlayerSetup = true
                                }
                            }
                            
                            // Truths Only Deck (Top Right)
                            DeckCard(
                                title: "Truths Only",
                                subtitle: "No Dares",
                                image: "Truthsonly",
                                color: DareColors.truthColor,
                                isCustomImage: true
                            ) {
                                selectedDeck = .truthsOnly
                                usedCards.removeAll()
                                currentCardIndex = 0
                                deck = TruthChallenges.dares.shuffled()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    showDeckSelection = false
                                    showPlayerSetup = true
                                }
                            }
                            
                            // NSFW Deck (Bottom Left)
                            DeckCard(
                                title: "Adults Only",
                                subtitle: "NSFW 18+",
                                image: "AdultDeck",
                                color: DareColors.nsfwDeckColor,
                                isCustomImage: true
                            ) {
                                selectedDeck = .nsfw
                                usedCards.removeAll()
                                currentCardIndex = 0
                                deck = NSFWChallenges.dares.shuffled()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    showDeckSelection = false
                                    showPlayerSetup = true
                                }
                            }
                            
                            // Even Adultier Deck (Bottom Right)
                            DeckCard(
                                title: "Even Adultier",
                                subtitle: "Extra Spicy 18+",
                                image: "Spicy",
                                color: DareColors.extraSpicyColor,
                                isCustomImage: true
                            ) {
                                selectedDeck = .evenAdultier
                                usedCards.removeAll()
                                currentCardIndex = 0
                                deck = EvenAdultierChallenges.dares.shuffled()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    showDeckSelection = false
                                    showPlayerSetup = true
                                }
                            }
                        }
                        .disabled(numberOfPlayers < 2)
                        .opacity(numberOfPlayers < 2 ? 0.5 : 1)
                    }
                    .padding(.horizontal, 20)
                }
                
                Spacer()
            }
            .padding(.top, 20)
            .sheet(isPresented: $showPlayerPicker) {
                customPlayerPickerView
            }
        }
    }
    
    struct DeckCard: View {
        let title: String
        let subtitle: String
        let image: String
        let color: Color
        let action: () -> Void
        let isCustomImage: Bool
        
        init(title: String, subtitle: String, image: String, color: Color, isCustomImage: Bool = false, action: @escaping () -> Void) {
            self.title = title
            self.subtitle = subtitle
            self.image = image
            self.color = color
            self.isCustomImage = isCustomImage
            self.action = action
        }
        
        @State private var isPressed = false
        
        var body: some View {
            Button(action: action) {
                VStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 18)
                        .fill(Color(red: 0.85, green: 0.85, blue: 0.85)) // Light grey background
                        .frame(height: 160)
                        .overlay(
                            Group {
                                if isCustomImage {
                                    Image(image)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: UIScreen.main.bounds.width/2 - 40)
                                        .frame(height: 140)
                                        .padding(.vertical, 10)
                                } else {
                                    Image(systemName: image)
                                        .font(.system(size: 80))
                                        .foregroundColor(color)
                                        .frame(height: 120)
                                        .padding(.vertical, 20)
                                }
                            }
                        )
                    
                    VStack(spacing: 4) {
                        Text(title)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.black) // Keep black for contrast
                            .lineLimit(1)
                        
                        Text(subtitle)
                            .font(.system(size: 14))
                            .foregroundColor(.gray) // Standard gray for readability
                            .lineLimit(1)
                    }
                    .padding(.bottom, 8)
                }
                .background(Color(red: 0.85, green: 0.85, blue: 0.85)) // Consistent light grey
                .cornerRadius(18)
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(color.opacity(0.5), lineWidth: 1) // Blue border
                )
                .shadow(color: color.opacity(0.2), radius: 8, x: 0, y: 4)
            }
            .buttonStyle(PlainButtonStyle()) // Prevents iOS default button effects
            .scaleEffect(isPressed ? 0.95 : 1.0) // Subtle shrink for press feedback
            .animation(.spring(response: 0.3), value: isPressed)
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        isPressed = true
                    }
                    .onEnded { _ in
                        isPressed = false
                    }
            )
            .contentShape(Rectangle()) // Defines the entire card as tappable
        }
    }
}
