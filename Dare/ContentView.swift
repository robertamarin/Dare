import SwiftUI
import AVFoundation
import UIKit

// Data structure for a Dare card
struct DareCard: Identifiable {
    let id = UUID()
    let challenge: String
    let points: Int
    let category: String
}

struct Player: Identifiable {
    let id = UUID()
    let name: String
    var points: Int = 0
}

struct DareColors {
    static let background = Color(red: 0.06, green: 0.06, blue: 0.08)
    static let cardBackground = Color(red: 0.12, green: 0.12, blue: 0.14)
    static let accent = Color(red: 0.35, green: 0.76, blue: 0.88)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.7)
    static let familyDeckColor = Color(red: 0.25, green: 0.25, blue: 0.3).opacity(0.9)
    static let nsfwDeckColor = Color(red: 0.25, green: 0.25, blue: 0.3).opacity(0.9)
    static let extraSpicyColor = Color(red: 0.25, green: 0.25, blue: 0.3).opacity(0.9)
    static let truthColor = Color(red: 0.25, green: 0.25, blue: 0.3).opacity(0.9)
    static let success = Color(red: 0.3, green: 0.85, blue: 0.5).opacity(0.9)
    static let warning = Color(red: 0.85, green: 0.2, blue: 0.2).opacity(0.9)
    static let shadowColor = Color.black.opacity(0.2)
    static let overlayBackground = Color.black.opacity(0.7)
    static let challengeCardBackground = Color.white
    static let challengeTextPrimary = Color(red: 0.2, green: 0.2, blue: 0.25)
    static let challengeTextSecondary = Color(red: 0.4, green: 0.4, blue: 0.45)
}

extension Text {
    func buttonStyle() -> some View {
        self
            .font(.system(size: 18, weight: .bold))
            .foregroundColor(DareColors.textPrimary)
            .padding()
            .frame(maxWidth: .infinity)
            .background(DareColors.accent)
            .cornerRadius(15)
            .shadow(color: DareColors.shadowColor, radius: 10, x: 0, y: 5)
    }
}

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

enum DeckType {
    case familyFriendly
    case nsfw
    case evenAdultier
    case questions21
    case taskMaster
    case truthsOnly
    case neverHaveIEver
    case girlsNight
    case guysNight
    
    var title: String {
        switch self {
        case .familyFriendly: return "Family Friendly"
        case .nsfw: return "Adults Only"
        case .evenAdultier: return "Even Adultier"
        case .questions21: return "21 Questions"
        case .taskMaster: return "Task Master"
        case .truthsOnly: return "Truths Only"
        case .neverHaveIEver: return "Never Have I Ever"
        case .girlsNight: return "Girls Night"
        case .guysNight: return "Guys Night"
        }
    }
    
    var description: String {
        switch self {
        case .familyFriendly: return "Fun challenges suitable for all ages"
        case .nsfw: return "Adult content"
        case .evenAdultier: return "Extra spicy challenges"
        case .questions21: return "Get to know each other with questions"
        case .taskMaster: return "Challenges involving strangers"
        case .truthsOnly: return "No dares, just revealing questions"
        case .neverHaveIEver: return "Reveal secrets about yourself"
        case .girlsNight: return "Fun challenges for a girls' night out"
        case .guysNight: return "Exciting dares for a guys' night"
        }
    }
    
    var isChallengeDeck: Bool {
        switch self {
        case .familyFriendly, .nsfw, .evenAdultier, .taskMaster, .truthsOnly: return true
        case .questions21: return false
        case .neverHaveIEver: return false
        case .girlsNight, .guysNight: return false
        }
    }
}

extension View {
    func pressEvents(onPress: @escaping () -> Void, onRelease: @escaping () -> Void) -> some View {
        self.simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in onPress() }
                .onEnded { _ in onRelease() }
        )
    }
}

struct ContentView: View {
    @State private var currentCardIndex = 0
    @State private var deck: [DareCard] = []
    @State private var usedCards: Set<UUID> = []
    @State private var offset = CGSize.zero
    @State private var showHowToPlay = true
    @State private var players: [Player] = []
    @State private var currentPlayerIndex = 0
    @State private var showPlayerSetup = true
    @State private var numberOfPlayers = 2
    @State private var tempPlayerName = ""
    @State private var currentPlayerSetupIndex = 0
    @State private var showingScoreboard = false
    @State private var showGameOver = false
    @State private var losingPlayer: Player?
    @State private var showRestartOptions = false
    @State private var showingPlayerPicker = false
    @State private var playerNames: [String] = []
    @State private var showDeckSelection = true
    @State private var selectedDeck: DeckType?
    @State private var cardRotation: Double = 0
    @State private var showPointAnimation = false
    @State private var animatedPoints = 0
    @State private var showPlayerPicker = false
    @State private var audioPlayer: AVAudioPlayer?
    
    init() {
        _deck = State(initialValue: [])
        _usedCards = State(initialValue: [])
        _playerNames = State(initialValue: [])
    }
    
    var body: some View {
        ZStack {
            DareColors.background
                .edgesIgnoringSafeArea(.all)
            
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
    
    var deckSelectionView: some View {
        ZStack {
            DareColors.background
                .ignoresSafeArea()
            
            ScrollView {
                VStack(spacing: 32) {
                    Image("DareDaddy")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 360, height: 90)
                        .clipped()
                        .padding(.top, 20)
                    
                    VStack(spacing: 16) {
                        Text("Select Number of Players")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(DareColors.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 24)
                        
                        HStack(spacing: 16) {
                            ForEach(2...5, id: \.self) { number in
                                Button(action: {
                                    triggerHapticFeedback()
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
                                            .foregroundColor(numberOfPlayers == number ? DareColors.textPrimary : DareColors.textSecondary)
                                    }
                                }
                                .shadow(color: DareColors.shadowColor, radius: 8)
                            }
                            
                            Button(action: {
                                triggerHapticFeedback()
                                showPlayerPicker = true
                            }) {
                                ZStack {
                                    Circle()
                                        .fill(DareColors.accent)
                                        .frame(width: 60, height: 60)
                                    
                                    Image(systemName: "plus")
                                        .font(.system(size: 24, weight: .bold))
                                        .foregroundColor(DareColors.textPrimary)
                                }
                            }
                            .shadow(color: DareColors.shadowColor, radius: 8)
                        }
                        .padding(.horizontal, 24)
                    }
                    
                    VStack(spacing: 16) {
                        Text("Select Challenge Deck")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(DareColors.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 24)
                        
                        LazyVGrid(columns: [
                            GridItem(.flexible(), spacing: 20),
                            GridItem(.flexible(), spacing: 20)
                        ], spacing: 20) {
                            Group {
                                DeckCard(
                                    title: "Family Friendly",
                                    subtitle: "All Ages",
                                    image: "Family",
                                    color: DareColors.familyDeckColor,
                                    isCustomImage: true
                                ) {
                                    triggerHapticFeedback()
                                    selectedDeck = .familyFriendly
                                    usedCards.removeAll()
                                    currentCardIndex = 0
                                    deck = FamilyFriendlyChallenges.dares.shuffled()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                        showDeckSelection = false
                                        showPlayerSetup = true
                                    }
                                }
                                DeckCard(
                                    title: "Truths Only",
                                    subtitle: "No Dares",
                                    image: "Truthsonly",
                                    color: DareColors.truthColor,
                                    isCustomImage: true
                                ) {
                                    triggerHapticFeedback()
                                    selectedDeck = .truthsOnly
                                    usedCards.removeAll()
                                    currentCardIndex = 0
                                    deck = TruthChallenges.dares.shuffled()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                        showDeckSelection = false
                                        showPlayerSetup = true
                                    }
                                }
                                DeckCard(
                                    title: "Adults Only",
                                    subtitle: "NSFW",
                                    image: "AdultDeck",
                                    color: DareColors.nsfwDeckColor,
                                    isCustomImage: true
                                ) {
                                    triggerHapticFeedback()
                                    selectedDeck = .nsfw
                                    usedCards.removeAll()
                                    currentCardIndex = 0
                                    deck = NSFWChallenges.dares.shuffled()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                        showDeckSelection = false
                                        showPlayerSetup = true
                                    }
                                }
                                
                                DeckCard(
                                    title: "Even Adultier",
                                    subtitle: "Extra Spicy",
                                    image: "Spicy",
                                    color: DareColors.extraSpicyColor,
                                    isCustomImage: true
                                ) {
                                    triggerHapticFeedback()
                                    selectedDeck = .evenAdultier
                                    usedCards.removeAll()
                                    currentCardIndex = 0
                                    deck = EvenAdultierChallenges.dares.shuffled()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                        showDeckSelection = false
                                        showPlayerSetup = true
                                    }
                                }
                                DeckCard(
                                    title: "Girls Night",
                                    subtitle: "Fun Times",
                                    image: "Girls",
                                    color: DareColors.familyDeckColor,
                                    isCustomImage: true
                                ) {
                                    triggerHapticFeedback()
                                    selectedDeck = .girlsNight
                                    usedCards.removeAll()
                                    currentCardIndex = 0
                                    deck = ScandalousGirlsNightChallenges.dares.shuffled()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                        showDeckSelection = false
                                        showPlayerSetup = true
                                    }
                                }
                                DeckCard(
                                    title: "Guys Night",
                                    subtitle: "Exciting Dares",
                                    image: "Guys",
                                    color: DareColors.familyDeckColor,
                                    isCustomImage: true
                                ) {
                                    triggerHapticFeedback()
                                    selectedDeck = .guysNight
                                    usedCards.removeAll()
                                    currentCardIndex = 0
                                    deck = RecklessGuysNightChallenges.dares.shuffled()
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
                        .padding(.vertical, 10)
                    }
                    
                    VStack(spacing: 16) {
                        Text("Select Other Games")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(DareColors.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 24)
                        
                        LazyVGrid(columns: [
                            GridItem(.flexible(), spacing: 20),
                            GridItem(.flexible(), spacing: 20)
                        ], spacing: 20) {
                            DeckCard(
                                title: "Curious Questions",
                                subtitle: "Questions Only",
                                image: "Questions",
                                color: DareColors.familyDeckColor,
                                isCustomImage: true
                            ) {
                                triggerHapticFeedback()
                                selectedDeck = .questions21
                                usedCards.removeAll()
                                currentCardIndex = 0
                                deck = QuestionsChallenges.dares.shuffled()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    showDeckSelection = false
                                    showPlayerSetup = false
                                    showHowToPlay = true
                                }
                            }
                            
                            DeckCard(
                                title: "Task Master",
                                subtitle: "Tasks Only",
                                image: "Task",
                                color: DareColors.familyDeckColor,
                                isCustomImage: true
                            ) {
                                triggerHapticFeedback()
                                selectedDeck = .taskMaster
                                usedCards.removeAll()
                                currentCardIndex = 0
                                deck = TaskMasterChallenges.dares.shuffled()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    showDeckSelection = false
                                    showPlayerSetup = true
                                }
                            }
                            
                            DeckCard(
                                title: "Never Have I Ever",
                                subtitle: "Reveal Secrets",
                                image: "Never",
                                color: DareColors.familyDeckColor,
                                isCustomImage: true
                            ) {
                                triggerHapticFeedback()
                                selectedDeck = .neverHaveIEver
                                usedCards.removeAll()
                                currentCardIndex = 0
                                deck = NeverHaveIEverChallenges.dares.shuffled()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    showDeckSelection = false
                                    showPlayerSetup = false
                                    showHowToPlay = true
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                    }
                    
                    Spacer()
                }
                .padding(.top, 20)
            }
            .sheet(isPresented: $showPlayerPicker) {
                customPlayerPickerView
            }
        }
    }
    
    var playerSetupView: some View {
        ZStack {
            DareColors.background
                .ignoresSafeArea()
            
            VStack(spacing: 24) {
                HStack {
                    Button(action: {
                        triggerHapticFeedback()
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
                                    .foregroundColor(DareColors.textSecondary)
                            }
                            .padding(12)
                            .background(DareColors.cardBackground)
                            .cornerRadius(10)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(DareColors.accent, lineWidth: 2)
                            )
                            .foregroundColor(DareColors.textPrimary)
                            .font(.system(size: 18))
                            .padding(.horizontal, 40)
                        }
                    }
                    .padding(.vertical, 20)
                }
                
                Button(action: {
                    triggerHapticFeedback()
                    players = playerNames
                        .enumerated()
                        .map { index, name in
                            Player(name: name.isEmpty ? "Player \(index + 1)" : name)
                        }
                    
                    if players.count < 2 {
                        players = (0..<2).map { Player(name: "Player \($0 + 1)") }
                    }
                    
                    showPlayerSetup = false
                    showHowToPlay = true
                }) {
                    Text("Start Game")
                        .buttonStyle()
                }
                .padding(.horizontal, 40)
                .padding(.bottom, 30)
            }
        }
    }
    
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
                    .foregroundColor(DareColors.textPrimary)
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
    
    var gameView: some View {
        ZStack {
            DareColors.background
                .edgesIgnoringSafeArea(.all)
            
            VStack {
                HStack {
                    if selectedDeck?.isChallengeDeck ?? true {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(players[currentPlayerIndex].name)'s Turn")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundColor(DareColors.textPrimary)
                            Text("\(players[currentPlayerIndex].points) strikes")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(DareColors.textSecondary)
                        }
                    } else {
                        Spacer()
                    }
                    
                    Spacer()
                    
                    Button(action: {
                        triggerHapticFeedback()
                        showingScoreboard = true
                    }) {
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
                        .foregroundColor(DareColors.textPrimary)
                }
                
                Spacer()
            }
        }
        .sheet(isPresented: $showingScoreboard) {
            if selectedDeck?.isChallengeDeck ?? true {
                scoreboardView
            } else {
                VStack(spacing: 16) {
                    Text("Game Options")
                        .font(.title)
                        .foregroundColor(DareColors.textPrimary)
                    
                    Button(action: {
                        triggerHapticFeedback()
                        restartGameWithSamePlayers()
                        showingScoreboard = false
                    }) {
                        Text("Restart Game")
                            .buttonStyle()
                    }
                    
                    Button(action: {
                        triggerHapticFeedback()
                        restartGameWithNewPlayers()
                        showingScoreboard = false
                    }) {
                        Text("New Game")
                            .buttonStyle()
                    }
                }
                .padding()
            }
        }
    }
    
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
                    .shadow(color: DareColors.shadowColor, radius: 15, x: 0, y: 5)
                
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
                    
                    if selectedDeck == .questions21 || selectedDeck == .neverHaveIEver {
                                      Button(action: {
                                          triggerHapticFeedback() // Add haptic feedback
                                          nextCard()
                                      }) {
                                          Text("Next Question")
                                              .buttonStyle()
                                      }
                                      .padding(.horizontal, 25)
                                      .padding(.bottom, 25)
                    } else {
                        VStack(spacing: 12) {
                            Button(action: {
                                triggerHapticFeedback()
                                challengeCompleted(true)
                            }) {
                                Text("Complete")
                                    .buttonStyle()
                            }
                            Button(action: {
                                triggerHapticFeedback()
                                challengeCompleted(false)
                            }) {
                                HStack {
                                    Text("Skip")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(DareColors.textPrimary)
                                    Text("(+\(card.points) strikes)")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(DareColors.textPrimary)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(DareColors.warning)
                                .cornerRadius(15)
                                .shadow(color: DareColors.shadowColor, radius: 10, x: 0, y: 5)
                            }
                        }
                        .padding(.horizontal, 25)
                        .padding(.bottom, 25)
                    }
                }
            }
            .frame(width: 360, height: 580)
        }
        .padding(.horizontal, 20)
    }
    
    var howToPlayView: some View {
        ZStack {
            DareColors.background
                .edgesIgnoringSafeArea(.all)
            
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
                        .shadow(color: DareColors.shadowColor, radius: 15, x: 0, y: 5)
                    
                    VStack(spacing: 0) {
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
                            Spacer()
                        }
                        .padding(.horizontal, 25)
                        .padding(.top, 25)
                        
                        VStack(alignment: .center, spacing: 14) {
                            switch selectedDeck {
                            case .familyFriendly:
                                // Family Friendly
                                VStack(alignment: .center, spacing: 14) {
                                    Text("Family Friendly")
                                        .font(.system(size: 30, weight: .bold))
                                        .foregroundColor(DareColors.challengeTextPrimary)
                                        .padding(.top, 25)
                                    
                                    Text("Fun for all ages, no regrets!")
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary)
                                        .multilineTextAlignment(.center)
                                    
                                    VStack(alignment: .center, spacing: 10) {
                                        Text("Take turns picking a challenge.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("Complete it or skip for strikes:")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        VStack(alignment: .center, spacing: 4) {
                                            Text("Easy = 3")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                            Text("Medium = 2")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                            Text("Hard = 1")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                        }
                                        Text("Press 'Complete' or 'Skip' to move on.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                    }
                                    
                                    VStack(spacing: 6) {
                                        Text("First to 10 Strikes")
                                            .font(.system(size: 24, weight: .bold))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("LOSES!")
                                            .font(.system(size: 40, weight: .black))
                                            .foregroundColor(DareColors.warning)
                                    }
                                    .padding(.top, 12)
                                    
                                    Text("Keep it silly, not spicy!")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary.opacity(0.8))
                                        .italic()
                                }
                                .padding(.horizontal, 25)
                                
                            case .nsfw:
                                // Adults Only (NSFW)
                                VStack(alignment: .center, spacing: 14) {
                                    Text("Adults Only")
                                        .font(.system(size: 30, weight: .bold))
                                        .foregroundColor(DareColors.challengeTextPrimary)
                                        .padding(.top, 25)
                                    
                                    Text("Naughty fun for grown-ups!")
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary)
                                        .multilineTextAlignment(.center)
                                    
                                    VStack(alignment: .center, spacing: 10) {
                                        Text("Take turns picking a challenge.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("Complete it or skip for strikes:")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        VStack(alignment: .center, spacing: 4) {
                                            Text("Easy = 3")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                            Text("Medium = 2")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                            Text("Hard = 1")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                        }
                                        Text("Press 'Complete' or 'Skip' to move on.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                    }
                                    
                                    VStack(spacing: 6) {
                                        Text("First to 10 Strikes")
                                            .font(.system(size: 24, weight: .bold))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("LOSES!")
                                            .font(.system(size: 40, weight: .black))
                                            .foregroundColor(DareColors.warning)
                                    }
                                    .padding(.top, 12)
                                    
                                    Text("18+ only—things get wild!")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary.opacity(0.8))
                                        .italic()
                                }
                                .padding(.horizontal, 25)
                            
                            case .evenAdultier:
                                // Even Adultier
                                VStack(alignment: .center, spacing: 14) {
                                    Text("Even Adultier")
                                        .font(.system(size: 30, weight: .bold))
                                        .foregroundColor(DareColors.challengeTextPrimary)
                                        .padding(.top, 25)
                                    
                                    Text("Extra spicy dares for the bold!")
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary)
                                        .multilineTextAlignment(.center)
                                    
                                    VStack(alignment: .center, spacing: 10) {
                                        Text("Take turns picking a challenge.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("Complete it or skip for strikes:")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        VStack(alignment: .center, spacing: 4) {
                                            Text("Easy = 3")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                            Text("Medium = 2")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                            Text("Hard = 1")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                        }
                                        Text("Press 'Complete' or 'Skip' to move on.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                    }
                                    
                                    VStack(spacing: 6) {
                                        Text("First to 10 Strikes")
                                            .font(.system(size: 24, weight: .bold))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("LOSES!")
                                            .font(.system(size: 40, weight: .black))
                                            .foregroundColor(DareColors.warning)
                                    }
                                    .padding(.top, 12)
                                    
                                    Text("Brace for blushing!")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary.opacity(0.8))
                                        .italic()
                                }
                                .padding(.horizontal, 25)
                            
                            case .questions21:
                                // Curious Questions (21 Questions)
                                VStack(alignment: .center, spacing: 14) {
                                    Text("Curious Questions")
                                        .font(.system(size: 30, weight: .bold))
                                        .foregroundColor(DareColors.challengeTextPrimary)
                                        .padding(.top, 25)
                                    
                                    Text("Dig into each other's secrets!")
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary)
                                        .multilineTextAlignment(.center)
                                    
                                    VStack(alignment: .center, spacing: 10) {
                                        Text("Take turns reading a question.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("Everyone answers honestly.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("Press 'Next Question' to continue.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                    }
                                    
                                    VStack(spacing: 6) {
                                        Text("No Winners, Just Truths!")
                                            .font(.system(size: 24, weight: .bold))
                                            .foregroundColor(DareColors.accent)
                                    }
                                    .padding(.top, 12)
                                    
                                    Text("Perfect for spilling tea!")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary.opacity(0.8))
                                        .italic()
                                }
                                .padding(.horizontal, 25)
                            
                            case .taskMaster:
                                // Task Master
                                VStack(alignment: .center, spacing: 14) {
                                    Text("Task Master")
                                        .font(.system(size: 30, weight: .bold))
                                        .foregroundColor(DareColors.challengeTextPrimary)
                                        .padding(.top, 25)
                                    
                                    Text("Tackle wild stranger challenges!")
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary)
                                        .multilineTextAlignment(.center)
                                    
                                    VStack(alignment: .center, spacing: 10) {
                                        Text("Take turns picking a task.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("Complete it or skip for strikes:")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        VStack(alignment: .center, spacing: 4) {
                                            Text("Easy = 3")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                            Text("Medium = 2")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                            Text("Hard = 1")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                        }
                                        Text("Press 'Complete' or 'Skip' to move on.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                    }
                                    
                                    VStack(spacing: 6) {
                                        Text("First to 10 Strikes")
                                            .font(.system(size: 24, weight: .bold))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("LOSES!")
                                            .font(.system(size: 40, weight: .black))
                                            .foregroundColor(DareColors.warning)
                                    }
                                    .padding(.top, 12)
                                    
                                    Text("Don't spill it's a game!")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary.opacity(0.8))
                                        .italic()
                                }
                                .padding(.horizontal, 25)
                            
                            case .truthsOnly:
                                // Truths Only
                                VStack(alignment: .center, spacing: 14) {
                                    Text("Truths Only")
                                        .font(.system(size: 30, weight: .bold))
                                        .foregroundColor(DareColors.challengeTextPrimary)
                                        .padding(.top, 25)
                                    
                                    Text("No dares, just raw honesty!")
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary)
                                        .multilineTextAlignment(.center)
                                    
                                    VStack(alignment: .center, spacing: 10) {
                                        Text("Take turns picking a truth.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("Answer or skip for strikes:")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        VStack(alignment: .center, spacing: 4) {
                                            Text("Easy = 3")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                            Text("Medium = 2")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                            Text("Hard = 1")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                        }
                                        Text("Press 'Complete' or 'Skip' to move on.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                    }
                                    
                                    VStack(spacing: 6) {
                                        Text("First to 10 Strikes")
                                            .font(.system(size: 24, weight: .bold))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("LOSES!")
                                            .font(.system(size: 40, weight: .black))
                                            .foregroundColor(DareColors.warning)
                                    }
                                    .padding(.top, 12)
                                    
                                    Text("Truth hurts—bring it!")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary.opacity(0.8))
                                        .italic()
                                }
                                .padding(.horizontal, 25)
                            
                            case .neverHaveIEver:
                                // Never Have I Ever
                                VStack(alignment: .center, spacing: 14) {
                                    Text("Never Have I Ever")
                                        .font(.system(size: 30, weight: .bold))
                                        .foregroundColor(DareColors.challengeTextPrimary)
                                        .padding(.top, 25)
                                    
                                    Text("Expose your past, one finger at a time!")
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary)
                                        .multilineTextAlignment(.center)
                                    
                                    VStack(alignment: .center, spacing: 10) {
                                        Text("Start with 5 fingers up.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("Take turns reading a card.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("Done it? Finger down!")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("Press 'Next Question' to go on.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                    }
                                    
                                    VStack(spacing: 6) {
                                        Text("First to 0 Fingers")
                                            .font(.system(size: 24, weight: .bold))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("LOSES!")
                                            .font(.system(size: 40, weight: .black))
                                            .foregroundColor(DareColors.warning)
                                    }
                                    .padding(.top, 12)
                                    
                                    Text("Who's the wildest?")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary.opacity(0.8))
                                        .italic()
                                }
                                .padding(.horizontal, 25)
                            
                            case .girlsNight:
                                // Girls Night
                                VStack(alignment: .center, spacing: 14) {
                                    Text("Girls Night")
                                        .font(.system(size: 30, weight: .bold))
                                        .foregroundColor(DareColors.challengeTextPrimary)
                                        .padding(.top, 25)
                                    
                                    Text("Fun challenges for a girls' night out")
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary)
                                        .multilineTextAlignment(.center)
                                    
                                    VStack(alignment: .center, spacing: 10) {
                                        Text("Take turns picking a challenge.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("Complete it or skip for strikes:")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        VStack(alignment: .center, spacing: 4) {
                                            Text("Easy = 3")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                            Text("Medium = 2")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                            Text("Hard = 1")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                        }
                                        Text("Press 'Complete' or 'Skip' to move on.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                    }
                                    
                                    VStack(spacing: 6) {
                                        Text("First to 10 Strikes")
                                            .font(.system(size: 24, weight: .bold))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("LOSES!")
                                            .font(.system(size: 40, weight: .black))
                                            .foregroundColor(DareColors.warning)
                                    }
                                    .padding(.top, 12)
                                    
                                    Text("Keep it silly, not spicy!")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary.opacity(0.8))
                                        .italic()
                                }
                                .padding(.horizontal, 25)
                            
                            case .guysNight:
                                // Guys Night
                                VStack(alignment: .center, spacing: 14) {
                                    Text("Guys Night")
                                        .font(.system(size: 30, weight: .bold))
                                        .foregroundColor(DareColors.challengeTextPrimary)
                                        .padding(.top, 25)
                                    
                                    Text("Exciting dares for a guys' night")
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary)
                                        .multilineTextAlignment(.center)
                                    
                                    VStack(alignment: .center, spacing: 10) {
                                        Text("Take turns picking a challenge.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("Complete it or skip for strikes:")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        VStack(alignment: .center, spacing: 4) {
                                            Text("Easy = 3")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                            Text("Medium = 2")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                            Text("Hard = 1")
                                                .font(.system(size: 16))
                                                .foregroundColor(DareColors.challengeTextPrimary)
                                        }
                                        Text("Press 'Complete' or 'Skip' to move on.")
                                            .font(.system(size: 18))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                    }
                                    
                                    VStack(spacing: 6) {
                                        Text("First to 10 Strikes")
                                            .font(.system(size: 24, weight: .bold))
                                            .foregroundColor(DareColors.challengeTextPrimary)
                                        Text("LOSES!")
                                            .font(.system(size: 40, weight: .black))
                                            .foregroundColor(DareColors.warning)
                                    }
                                    .padding(.top, 12)
                                    
                                    Text("Keep it silly, not spicy!")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(DareColors.challengeTextSecondary.opacity(0.8))
                                        .italic()
                                }
                                .padding(.horizontal, 25)
                            
                            default:
                                // Fallback (only if selectedDeck is nil or invalid)
                                Text("Select a deck to see how to play!")
                                    .font(.system(size: 24, weight: .medium))
                                    .foregroundColor(DareColors.challengeTextPrimary)
                                    .padding(.top, 30)
                            }
                        }
                        .padding(.horizontal, 25)
                        
                        Spacer()
                        
                        Button(action: {
                            triggerHapticFeedback()
                            playStartSound()
                            withAnimation {
                                showHowToPlay = false
                            }
                        }) {
                            Text("Let's Play!")
                                .buttonStyle()
                        }
                        .padding(.horizontal, 25)
                        .padding(.bottom, 25)
                    }
                }
            }
            .frame(width: 360, height: 580)
        }
    }
    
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
                            .shadow(color: DareColors.shadowColor, radius: 10)
                    }
                }
                
                VStack(spacing: 16) {
                    Button(action: {
                        triggerHapticFeedback()
                        restartGameWithSamePlayers()
                    }) {
                        Text("Play Again (Same Players)")
                            .buttonStyle()
                    }
                    
                    Button(action: {
                        triggerHapticFeedback()
                        restartGameWithNewPlayers()
                    }) {
                        Text("New Game (New Players)")
                            .buttonStyle()
                    }
                }
                .padding(.horizontal, 40)
            }
        }
    }
    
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
                    
                    VStack(spacing: 16) {
                        Button(action: {
                            triggerHapticFeedback()
                            restartGameWithSamePlayers()
                            showingScoreboard = false
                        }) {
                            Text("Restart (Same Players & Deck)")
                                .buttonStyle()
                        }
                        
                        Button(action: {
                            triggerHapticFeedback()
                            restartGameWithNewPlayers()
                            showingScoreboard = false
                        }) {
                            Text("New Game (Choose Deck)")
                                .buttonStyle()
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
                    if isCustomImage {
                        Image(image)
                            .resizable()
                            .scaledToFit()
                            .frame(width: UIScreen.main.bounds.width/2 - 40, height: 140)
                            .padding(.vertical, 10)
                            .allowsHitTesting(false)
                    } else {
                        Image(systemName: image)
                            .font(.system(size: 80))
                            .foregroundColor(color)
                            .frame(height: 120)
                            .padding(.vertical, 20)
                            .allowsHitTesting(false)
                    }
                    
                    VStack(spacing: 4) {
                        Text(title)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.black)
                            .lineLimit(1)
                        
                        Text(subtitle)
                            .font(.system(size: 14))
                            .foregroundColor(.gray)
                            .lineLimit(1)
                    }
                    .padding(.bottom, 8)
                    .allowsHitTesting(false)
                }
                .padding(10)
                .background(isPressed ? Color.gray.opacity(1.0) : Color(red: 0.85, green: 0.85, blue: 0.85))
                .cornerRadius(18)
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(color.opacity(0.5), lineWidth: 1)
                )
                .shadow(color: DareColors.shadowColor, radius: 8, x: 0, y: 4)
                .contentShape(Rectangle())
                .highPriorityGesture(
                    TapGesture()
                        .onEnded { _ in
                            action()
                        }
                )
            }
            .buttonStyle(PlainButtonStyle())
            .scaleEffect(isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3), value: isPressed)
        }
    }
    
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
        
        if selectedDeck?.isChallengeDeck ?? true {
            currentPlayerIndex = (currentPlayerIndex + 1) % players.count
        }
    }
    
    func challengeCompleted(_ completed: Bool) {
        if !completed {
            players[currentPlayerIndex].points += deck[currentCardIndex].points
            
            if players[currentPlayerIndex].points >= 10 {
                losingPlayer = players[currentPlayerIndex]
                showGameOver = true
                playLoserSound()
                return
            }
        }
        
        nextCard()
    }
    
    func restartGameWithSamePlayers() {
        audioPlayer?.stop()
        if selectedDeck?.isChallengeDeck ?? true {
            for i in 0..<players.count {
                players[i].points = 0
            }
        }
        currentPlayerIndex = 0
        usedCards.removeAll()
        currentCardIndex = 0
        
        switch selectedDeck {
        case .familyFriendly:
            deck = FamilyFriendlyChallenges.dares.shuffled()
        case .nsfw:
            deck = NSFWChallenges.dares.shuffled()
        case .evenAdultier:
            deck = EvenAdultierChallenges.dares.shuffled()
        case .questions21:
            deck = QuestionsChallenges.dares.shuffled()
        case .taskMaster:
            deck = TaskMasterChallenges.dares.shuffled()
        case .truthsOnly:
            deck = TruthChallenges.dares.shuffled()
        case .neverHaveIEver:
            deck = NeverHaveIEverChallenges.dares.shuffled()
        case .girlsNight:
            deck = ScandalousGirlsNightChallenges.dares.shuffled()
        case .guysNight:
            deck = RecklessGuysNightChallenges.dares.shuffled()
        default:
            deck = []
        }
        
        showGameOver = false
        showHowToPlay = true
        losingPlayer = nil
    }
    
    func restartGameWithNewPlayers() {
        audioPlayer?.stop()
        players = []
        currentPlayerIndex = 0
        deck = []
        usedCards.removeAll()
        showGameOver = false
        showDeckSelection = true
        showPlayerSetup = false
        showHowToPlay = false
        numberOfPlayers = 2
        currentPlayerSetupIndex = 0
        tempPlayerName = ""
        losingPlayer = nil
        selectedDeck = nil
    }
    
    func selectNumberOfPlayers(_ count: Int) {
        withAnimation {
            numberOfPlayers = count
            playerNames = Array(repeating: "", count: count)
        }
        showPlayerPicker = false
    }
    
    func playLoserSound() {
        guard let url = Bundle.main.url(forResource: "loserSound", withExtension: "wav") else {
            print("Could not find loserSound.wav in bundle")
            return
        }
        
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.prepareToPlay()
            audioPlayer?.play()
        } catch {
            print("Error playing sound: \(error.localizedDescription)")
        }
    }
    
    func playStartSound() {
        guard let url = Bundle.main.url(forResource: "Start", withExtension: "wav") else {
            print("Could not find Start.wav in bundle")
            return
        }
        
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.prepareToPlay()
            audioPlayer?.play()
        } catch {
            print("Error playing start sound: \(error.localizedDescription)")
        }
    }
    
    func triggerHapticFeedback() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
    }
}
