import Foundation

enum GarmentType: String, Codable, CaseIterable, Identifiable {
    case outerwear, shirt, tshirt, sweater, trousers, skirt, shorts, dress
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .outerwear: "Ceket/mont"
        case .shirt: "Gömlek/bluz"
        case .tshirt: "Tişört/üst"
        case .sweater: "Kazak/hırka"
        case .trousers: "Pantolon"
        case .skirt: "Etek"
        case .shorts: "Şort"
        case .dress: "Elbise"
        }
    }
}

enum BodyType: String, Codable, CaseIterable, Identifiable {
    case slim, average, athletic, curvy, plus
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .slim: "İnce"
        case .average: "Orta"
        case .athletic: "Atletik"
        case .curvy: "Kıvrımlı"
        case .plus: "Büyük beden"
        }
    }
}

enum SkinTone: String, Codable, CaseIterable, Identifiable {
    case veryLight, light, medium, tan, brown, dark
    var id: String { rawValue }

    /// Value the backend expects.
    var apiValue: String { self == .veryLight ? "very-light" : rawValue }

    var displayName: String {
        switch self {
        case .veryLight: "Çok açık"
        case .light: "Açık"
        case .medium: "Orta"
        case .tan: "Buğday"
        case .brown: "Esmer"
        case .dark: "Koyu"
        }
    }
}

enum ThinkingLevel: String, Codable, CaseIterable, Identifiable {
    case minimal, low, medium, high
    var id: String { rawValue }
}
