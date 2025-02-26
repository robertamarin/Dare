// Modern, adaptive color scheme
struct DareColors {
    // Dynamic colors that adapt to light/dark mode
    static let background = Color(.systemBackground)
    static let cardBackground = Color(.tertiarySystemBackground)
    
    // Brand colors
    static let primary = Color(.systemIndigo)
    static let secondary = Color(.systemPink)
    
    // Semantic colors
    static let success = Color(.systemGreen)
    static let warning = Color(.systemRed)
    static let accent = Color(.systemBlue)
    
    // Text colors
    static let textPrimary = Color(.label)
    static let textSecondary = Color(.secondaryLabel)
    
    // Category colors
    static let firstBase = Color(.systemGreen).opacity(0.9)
    static let secondBase = Color(.systemOrange).opacity(0.9)
    static let thirdBase = Color(.systemRed).opacity(0.9)
    
    // Deck colors
    static let familyDeckColor = Color(.systemTeal)
    static let nsfwDeckColor = Color(.systemPink)
    
    // Card effects
    static let shadowColor = Color(.systemGray4)
    static let overlayColor = Color(.systemGray6)
    
    // Backgrounds
    static let groupedBackground = Color(.systemGroupedBackground)
    static let elevatedBackground = Color(.secondarySystemGroupedBackground)
    
    // New color for the extra spicy deck
    static let extraSpicyColor = Color(.systemPurple)
} 