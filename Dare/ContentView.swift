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
    static let background = Color.black
    static let cardBackground = Color(red: 0.12, green: 0.12, blue: 0.14)
    static let accent = Color(red: 0.0, green: 0.7, blue: 1.0) // Clean blue accent
    static let success = Color(red: 0.2, green: 0.8, blue: 0.4)
    static let warning = Color(red: 0.9, green: 0.3, blue: 0.3)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.7)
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
    
    var title: String {
        switch self {
        case .familyFriendly: return "Family Friendly"
        case .nsfw: return "NSFW 18+"
        }
    }
    
    var description: String {
        switch self {
        case .familyFriendly: return "Fun challenges suitable for all ages"
        case .nsfw: return "Adult content - players must be 18+"
        }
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
    
    init() {
        _deck = State(initialValue: [])
        _usedCards = State(initialValue: [])
        _playerNames = State(initialValue: [])
    }
    
    var body: some View {
        ZStack {
            Color.black.edgesIgnoringSafeArea(.all)
            
            if showDeckSelection {
                deckSelectionView
            } else if showPlayerSetup {
                playerSetupView
            } else if showHowToPlay {
                howToPlayView
            } else if showGameOver {
                gameOverView
            } else if !deck.isEmpty {
                VStack {
                    // Score display
                    playerTurnView
                    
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
        VStack(spacing: 30) {
            HStack {
                if currentPlayerSetupIndex > 0 {
                    Button(action: {
                        currentPlayerSetupIndex -= 1
                        playerNames = []  // Clear names when going back
                    }) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(DareColors.accent)
                    }
                    .padding(.leading, 20)
                }
                
                Spacer()
                
                Text("Player Setup")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundColor(DareColors.textPrimary)
                
                Spacer()
            }
            .padding(.top, 50)
            
            if currentPlayerSetupIndex == 0 {
                VStack(spacing: 30) {
                    Text("How many players?")
                        .font(.title2)
                        .foregroundColor(DareColors.textSecondary)
                    
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 16) {
                            ForEach(2...5, id: \.self) { number in
                                Button(action: {
                                    selectNumberOfPlayers(number)
                                }) {
                                    ZStack {
                                        Circle()
                                            .fill(numberOfPlayers == number ? DareColors.accent : DareColors.cardBackground)
                                            .frame(width: 60, height: 60)
                                            .shadow(color: DareColors.accent.opacity(0.3), radius: 10)
                                        
                                        Text("\(number)")
                                            .font(.system(size: 24, weight: .bold))
                                            .foregroundColor(DareColors.textPrimary)
                                    }
                                }
                            }
                            
                            Button(action: {
                                showingPlayerPicker = true
                            }) {
                                ZStack {
                                    Circle()
                                        .fill(DareColors.accent)
                                        .frame(width: 60, height: 60)
                                        .shadow(color: DareColors.accent.opacity(0.3), radius: 10)
                                    
                                    Image(systemName: "plus")
                                        .font(.system(size: 24, weight: .bold))
                                        .foregroundColor(DareColors.textPrimary)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
                .sheet(isPresented: $showingPlayerPicker) {
                    customPlayerPickerView
                }
            } else {
                // New player names input view
                ScrollView {
                    VStack(spacing: 20) {
                        Text("Enter Player Names")
                            .font(.title2)
                            .foregroundColor(DareColors.textSecondary)
                        
                        ForEach(0..<numberOfPlayers, id: \.self) { index in
                            TextField("Player \(index + 1)", text: binding(for: index))
                                .textFieldStyle(CustomTextFieldStyle())
                                .padding(.horizontal, 40)
                                .foregroundColor(.black)
                                .tint(.blue)
                        }
                        
                        Button(action: startGame) {
                            Text("Start Game")
                                .font(.headline)
                                .foregroundColor(.black)
                                .padding()
                                .frame(maxWidth: .infinity)
                                .background(Color.white)
                                .cornerRadius(10)
                                .padding(.horizontal, 40)
                        }
                        .disabled(playerNames.contains { $0.isEmpty })
                        .padding(.top, 20)
                    }
                    .padding(.vertical, 20)
                }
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
    
    // Extracted card view to keep card and content moving together
    private func cardView(for card: DareCard) -> some View {
        VStack(spacing: 24) {
            // Card
            RoundedRectangle(cornerRadius: 20)
                .fill(DareColors.cardBackground)
                .overlay(
                    VStack(spacing: 10) {
                        // Challenge text
                        Text(card.challenge)
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(DareColors.textPrimary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(nil)
                            .minimumScaleFactor(0.5)
                            .padding(.horizontal, 40)
                            .padding(.top, 50)
                            .frame(maxWidth: 320, alignment: .leading)
                        
                        Spacer()
                        
                        Text("Do You Dare?")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(DareColors.accent)
                            .padding(.horizontal, 40)
                            .padding(.bottom, 50)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                )
                .frame(width: 340, height: 500)
                .shadow(color: DareColors.accent.opacity(0.2), radius: 15, x: 0, y: 5)
            
            // Choice buttons
            HStack(spacing: 20) {
                Button(action: { challengeCompleted(true) }) {
                    Text("Completed")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(DareColors.textPrimary)
                        .padding()
                        .frame(width: 140)
                        .background(DareColors.success)
                        .cornerRadius(15)
                        .shadow(color: DareColors.success.opacity(0.3), radius: 10, x: 0, y: 5)
                }
                
                Button(action: { challengeCompleted(false) }) {
                    Text("Skip (+\(card.points))")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(DareColors.textPrimary)
                        .padding()
                        .frame(width: 140)
                        .background(DareColors.warning)
                        .cornerRadius(15)
                        .shadow(color: DareColors.warning.opacity(0.3), radius: 10, x: 0, y: 5)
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
        } else {
            deck = NSFWChallenges.dares.shuffled()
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
        VStack(spacing: 30) {
            Text("Select Game Mode")
                .font(.system(size: 36, weight: .bold))
                .foregroundColor(DareColors.textPrimary)
                .padding(.top, 50)
            
            Spacer()
            
            VStack(spacing: 20) {
                // Family Friendly Button
                Button(action: {
                    selectedDeck = .familyFriendly
                    deck = FamilyFriendlyChallenges.dares.shuffled()
                    showDeckSelection = false
                    showPlayerSetup = true
                }) {
                    DeckSelectionCard(
                        title: DeckType.familyFriendly.title,
                        description: DeckType.familyFriendly.description,
                        color: Color.green
                    )
                }
                
                // NSFW Button
                Button(action: {
                    selectedDeck = .nsfw
                    deck = NSFWChallenges.dares.shuffled()
                    showDeckSelection = false
                    showPlayerSetup = true
                }) {
                    DeckSelectionCard(
                        title: DeckType.nsfw.title,
                        description: DeckType.nsfw.description,
                        color: Color.red
                    )
                }
            }
            .padding(.horizontal, 30)
            
            Spacer()
        }
    }
}

// Add this struct inside ContentView
struct DeckSelectionCard: View {
    let title: String
    let description: String
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(DareColors.textPrimary)
            
            Text(description)
                .font(.system(size: 16))
                .foregroundColor(DareColors.textPrimary.opacity(0.8))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(color.opacity(0.3))
        .cornerRadius(15)
        .overlay(
            RoundedRectangle(cornerRadius: 15)
                .stroke(color, lineWidth: 2)
        )
    }
}
