import Foundation

enum GarmentType: String, Codable, CaseIterable, Identifiable {
    case outerwear, shirt, tshirt, sweater, trousers, skirt, shorts, dress
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .outerwear: "Dış giyim"
        case .shirt: "Gömlek"
        case .tshirt: "Tişört"
        case .sweater: "Kazak"
        case .trousers: "Pantolon"
        case .skirt: "Etek"
        case .shorts: "Şort"
        case .dress: "Elbise"
        }
    }
}

enum BodyType: String, Codable, CaseIterable, Identifiable {
    case hourglass, pear, apple, rectangle, invertedTriangle
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .hourglass: "Kum saati"
        case .pear: "Armut"
        case .apple: "Elma"
        case .rectangle: "Dikdörtgen"
        case .invertedTriangle: "Ters üçgen"
        }
    }
}

enum SkinTone: String, Codable, CaseIterable, Identifiable {
    case veryLight, light, medium, olive, tan, dark, veryDark
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .veryLight: "Çok açık"
        case .light: "Açık"
        case .medium: "Orta"
        case .olive: "Buğday"
        case .tan: "Esmer"
        case .dark: "Koyu"
        case .veryDark: "Çok koyu"
        }
    }
}

enum ThinkingLevel: String, Codable, CaseIterable, Identifiable {
    case minimal, low, medium, high
    var id: String { rawValue }
}
