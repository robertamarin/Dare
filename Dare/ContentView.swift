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
    static let background = Color(red: 0.06, green: 0.06, blue: 0.08) // Softer black
    static let cardBackground = Color(red: 0.12, green: 0.12, blue: 0.15).opacity(0.95) // Slightly transparent
    static let accent = Color(red: 0.45, green: 0.45, blue: 0.95) // Soft purple-blue
    static let success = Color(red: 0.3, green: 0.7, blue: 0.4).opacity(0.9) // Muted green
    static let warning = Color(red: 0.95, green: 0.4, blue: 0.4).opacity(0.9) // Muted red
    static let textPrimary = Color.white.opacity(0.95)
    static let textSecondary = Color.white.opacity(0.7)
    static let familyDeckColor = Color(red: 0.3, green: 0.7, blue: 0.4)
    static let nsfwDeckColor = Color(red: 0.9, green: 0.3, blue: 0.3)
    static let firstBase = Color(red: 0.3, green: 0.7, blue: 0.4).opacity(0.8) // Green
    static let secondBase = Color(red: 0.9, green: 0.6, blue: 0.2).opacity(0.8) // Orange
    static let thirdBase = Color(red: 0.9, green: 0.3, blue: 0.3).opacity(0.8) // Red
    static let shadowColor = Color(.systemGray4)
    static let overlayColor = Color(.systemGray6)
    static let groupedBackground = Color(.systemGroupedBackground)
    static let elevatedBackground = Color(.secondarySystemGroupedBackground)
    static let extraSpicyColor = Color(red: 0.9, green: 0.3, blue: 0.3).opacity(0.8) // Red
    static let truthColor = Color(.systemOrange) // Or any color you prefer for truths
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
                            TextField("Player \(index + 1)", text: Binding(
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
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .font(.system(size: 18))
                            .padding(.horizontal, 40)
                        }
                    }
                    .padding(.vertical, 20)
                }
                
                Button(action: {
                    // Filter out any empty names
                    players = playerNames
                        .filter { !$0.isEmpty }
                        .map { Player(name: $0) }
                    
                    showPlayerSetup = false
                    showHowToPlay = true
                }) {
                    Text("Start Game")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(playerNames.filter { !$0.isEmpty }.count >= 2 ? DareColors.accent : DareColors.accent.opacity(0.5))
                        .cornerRadius(25)
                }
                .disabled(playerNames.filter { !$0.isEmpty }.count < 2)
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
                        showingPlayerPicker = false
                    }
                    .font(.headline)
                    .foregroundColor(DareColors.accent)
                }
                
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        showingPlayerPicker = false
                    }
                    .font(.headline)
                    .foregroundColor(DareColors.textSecondary)
                }
            }
        }
        .presentationDetents([.height(350)])
        .onAppear {
            // Set initial value to 6 when picker opens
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
            // Modern card design
            ZStack {
                // Card background with subtle gradient
                RoundedRectangle(cornerRadius: 25)
                    .fill(DareColors.cardBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 25)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        DareColors.cardBackground,
                                        DareColors.cardBackground.opacity(0.95)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                    .shadow(color: DareColors.shadowColor.opacity(0.1), radius: 15, x: 0, y: 5)
                
                // Card content
                VStack(spacing: 20) {
                    // Category indicator
                    HStack {
                        Text(card.category)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(getColorForPoints(card.points))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(getColorForPoints(card.points).opacity(0.15))
                            )
                        
                        Spacer()
                        
                        // Points
                        Text("\(card.points) pt")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(getColorForPoints(card.points))
                    }
                    .padding(.horizontal, 25)
                    .padding(.top, 25)
                    
                    // Challenge text
                    Text(card.challenge)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(DareColors.textPrimary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 25)
                        .padding(.vertical, 30)
                    
                    Spacer()
                    
                    // Action buttons
                    VStack(spacing: 12) {
                        Button(action: { challengeCompleted(true) }) {
                            Text("Complete")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(DareColors.background) // Contrast with button color
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(DareColors.success)
                                .cornerRadius(15)
                        }
                        
                        Button(action: { challengeCompleted(false) }) {
                            HStack {
                                Text("Skip")
                                    .font(.system(size: 18, weight: .medium))
                                Text("(+\(card.points) points)")
                                    .font(.system(size: 16, weight: .medium))
                            }
                            .foregroundColor(DareColors.warning)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(DareColors.cardBackground)
                            .cornerRadius(15)
                            .overlay(
                                RoundedRectangle(cornerRadius: 15)
                                    .stroke(DareColors.warning.opacity(0.5), lineWidth: 1.5)
                            )
                        }
                    }
                    .padding(.horizontal, 25)
                    .padding(.bottom, 25)
                }
            }
            .frame(width: 340, height: 500)
        }
        .padding(.horizontal, 20)
    }
    
    // Helper function for card point colors
    private func getColorForPoints(_ points: Int) -> Color {
        switch points {
        case 1: return DareColors.firstBase
        case 2: return DareColors.secondBase
        case 3: return DareColors.thirdBase
        default: return DareColors.accent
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
        VStack(spacing: 30) {
            Text("How to Play")
                .font(.system(size: 40, weight: .bold))
                .foregroundColor(.white)
            
            VStack(alignment: .leading, spacing: 20) {
                Text("Game Rules:")
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(DareColors.accent)
                
                VStack(alignment: .leading, spacing: 15) {
                    Group {
                        BulletPoint("Each player takes turns attempting dares")
                        BulletPoint("When it's your turn, you can either complete the dare or skip it")
                        BulletPoint("If you skip a dare, you get penalty points based on the dare's difficulty")
                        BulletPoint("Easy dares: 1 point")
                        BulletPoint("Medium dares: 2 points")
                        BulletPoint("Hard dares: 3 points")
                        BulletPoint("First player to reach 30 points LOSES!")
                    }
                }
            }
            .padding(.horizontal, 40)
            
            Spacer()
            
            Button(action: {
                withAnimation {
                    showHowToPlay = false
                }
            }) {
                Text("Let's Play!")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.black)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(DareColors.accent)
                    .cornerRadius(15)
                    .padding(.horizontal, 40)
            }
        }
        .padding(.top, 50)
        .frame(maxWidth: .infinity, maxHeight: .infinity)  // Ensure full size
        .background(DareColors.background)  // Add background
    }
    
    // Helper view for bullet points
    private struct BulletPoint: View {
        let text: String
        
        init(_ text: String) {
            self.text = text
        }
        
        var body: some View {
            HStack(alignment: .top) {
                Text("•")
                    .foregroundColor(DareColors.accent)
                Text(text)
            }
            .font(.system(size: 18))
            .foregroundColor(.white)
        }
    }
    
    // Update the player turn display
    var playerTurnView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(players[currentPlayerIndex].name)'s Turn")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(DareColors.textPrimary)
                
                Text("\(players[currentPlayerIndex].points) points")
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
                                Text("\(player.points) points")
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
        
        // Keep same deck type but reshuffle
        if selectedDeck == .familyFriendly {
            deck = FamilyFriendlyChallenges.dares.shuffled()
        } else if selectedDeck == .nsfw {
            deck = NSFWChallenges.dares.shuffled()
        } else if selectedDeck == .evenAdultier {
            deck = EvenAdultierChallenges.dares.shuffled()
        } else {
            deck = TruthChallenges.dares.shuffled()
        }
        
        usedCards.removeAll()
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
            if players[currentPlayerIndex].points >= 30 {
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
        numberOfPlayers = count
        playerNames = Array(repeating: "", count: count)  // Initialize array with empty strings
        currentPlayerSetupIndex += 1
    }
    
    // Add deck selection view
    var deckSelectionView: some View {
        ZStack {
            DareColors.background
                .ignoresSafeArea()
            
            VStack(spacing: 32) {
                // Player Count Selection
                VStack(spacing: 16) {
                    Text("Select Number of Players")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(DareColors.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24)
                    
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 16) {
                            ForEach(2...5, id: \.self) { number in
                                Button(action: {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                        numberOfPlayers = number
                                        playerNames = []
                                        currentPlayerSetupIndex = 0
                                    }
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
                        .padding(.vertical, 8) // Add padding to prevent bottom cutoff
                    }
                    .padding(.bottom, 8) // Extra padding to ensure no cutoff
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
                
                // Game Selection
                VStack(spacing: 16) {
                    Text("Select Challenge Deck")  // Updated to match style
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(DareColors.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24)
                    
                    LazyVGrid(columns: [
                        GridItem(.flexible()),
                        GridItem(.flexible())
                    ], spacing: 16) {
                        // Family Friendly Deck
                        DeckCard(
                            title: "Family Friendly",
                            subtitle: "All Ages",
                            image: "person.3.fill",
                            color: DareColors.familyDeckColor
                        ) {
                            selectedDeck = .familyFriendly
                            deck = FamilyFriendlyChallenges.dares.shuffled()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                showDeckSelection = false
                                showPlayerSetup = true
                            }
                        }
                        
                        // NSFW Deck
                        DeckCard(
                            title: "Adults Only",
                            subtitle: "NSFW 18+",
                            image: "flame.fill",
                            color: DareColors.nsfwDeckColor
                        ) {
                            selectedDeck = .nsfw
                            deck = NSFWChallenges.dares.shuffled()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                showDeckSelection = false
                                showPlayerSetup = true
                            }
                        }
                        
                        // Even Adultier Deck
                        DeckCard(
                            title: "Even Adultier",
                            subtitle: "Extra Spicy 18+",
                            image: "flame.circle.fill",
                            color: DareColors.extraSpicyColor
                        ) {
                            selectedDeck = .evenAdultier
                            deck = EvenAdultierChallenges.dares.shuffled()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                showDeckSelection = false
                                showPlayerSetup = true
                            }
                        }
                        
                        // Truths Only Deck
                        DeckCard(
                            title: "Truths Only",
                            subtitle: "No Dares",
                            image: "questionmark.circle.fill",
                            color: DareColors.truthColor
                        ) {
                            selectedDeck = .truthsOnly
                            deck = TruthChallenges.dares.shuffled()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                showDeckSelection = false
                                showPlayerSetup = true
                            }
                        }
                    }
                    .disabled(numberOfPlayers < 2)
                    .opacity(numberOfPlayers < 2 ? 0.5 : 1)
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: numberOfPlayers)
                }
                .padding(.horizontal, 20)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                
                Spacer()
            }
            .padding(.top, 20)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: showDeckSelection)
        }
        
        // Player Count Picker Sheet
        .sheet(isPresented: $showPlayerPicker) {
            VStack {
                Text("Select Players")
                    .font(.system(size: 20, weight: .bold))
                    .padding()
                
                Picker("Number of Players", selection: $numberOfPlayers) {
                    ForEach(6...20, id: \.self) { number in
                        Text("\(number) Players")
                            .tag(number)
                    }
                }
                .pickerStyle(.wheel)
                
                Button(action: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        playerNames = []
                        currentPlayerSetupIndex = 0
                        showPlayerPicker = false
                    }
                }) {
                    Text("Confirm")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 200, height: 50)
                        .background(DareColors.accent)
                        .cornerRadius(25)
                }
                .padding(.bottom, 30)
            }
            .presentationDetents([.height(300)])
        }
    }
}

struct DeckCard: View {
    let title: String
    let subtitle: String
    let image: String
    let color: Color
    let action: () -> Void
    
    @State private var isPressed = false
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 12) {
                // Image area
                RoundedRectangle(cornerRadius: 18)
                    .fill(color.opacity(0.15))
                    .frame(height: 160)
                    .overlay(
                        Image(systemName: image)
                            .font(.system(size: 40))
                            .foregroundColor(color)
                    )
                
                // Text area
                VStack(spacing: 4) {
                    Text(title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(DareColors.textPrimary)
                        .lineLimit(1)
                    
                    Text(subtitle)
                        .font(.system(size: 14))
                        .foregroundColor(color) // Use deck color for better visibility
                        .lineLimit(1)
                }
                .padding(.bottom, 8)
            }
            .background(DareColors.cardBackground)
            .cornerRadius(18)
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(color.opacity(0.3), lineWidth: 1)
            )
            .shadow(color: color.opacity(0.1), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(PlainButtonStyle())
        .scaleEffect(isPressed ? 0.95 : 1.0)
        .animation(.spring(response: 0.3), value: isPressed)
        .pressEvents(onPress: { isPressed = true },
                    onRelease: { isPressed = false })
    }
}
