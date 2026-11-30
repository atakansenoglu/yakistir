import Foundation

/// Tag values match the backend (backend/lib/wardrobe.ts); these enums give Turkish labels.

enum Zone: String, CaseIterable, Identifiable {
    case outer, top, bottom, onepiece
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .outer: "Dış giyim"
        case .top: "Üst"
        case .bottom: "Alt"
        case .onepiece: "Elbise/tulum"
        }
    }
}

enum ItemType: String, CaseIterable, Identifiable {
    case coat, jacket, blazer, cardigan, sweater, sweatshirt, shirt, blouse, tshirt, top, trousers, jeans, skirt, shorts, dress, jumpsuit
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .coat: "Kaban"
        case .jacket: "Ceket"
        case .blazer: "Blazer"
        case .cardigan: "Hırka"
        case .sweater: "Kazak"
        case .sweatshirt: "Sweatshirt"
        case .shirt: "Gömlek"
        case .blouse: "Bluz"
        case .tshirt: "Tişört"
        case .top: "Üst"
        case .trousers: "Pantolon"
        case .jeans: "Kot pantolon"
        case .skirt: "Etek"
        case .shorts: "Şort"
        case .dress: "Elbise"
        case .jumpsuit: "Tulum"
        }
    }

    var zone: Zone {
        switch self {
        case .coat, .jacket, .blazer, .cardigan: .outer
        case .sweater, .sweatshirt, .shirt, .blouse, .tshirt, .top: .top
        case .trousers, .jeans, .skirt, .shorts: .bottom
        case .dress, .jumpsuit: .onepiece
        }
    }
}

enum Fabric: String, CaseIterable, Identifiable {
    case cotton, wool, knit, denim, leather, satin, linen, suede, synthetic, other
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .cotton: "Pamuk"
        case .wool: "Yün"
        case .knit: "Örgü"
        case .denim: "Denim"
        case .leather: "Deri"
        case .satin: "Saten"
        case .linen: "Keten"
        case .suede: "Süet"
        case .synthetic: "Sentetik"
        case .other: "Diğer"
        }
    }
    var adjective: String {
        switch self {
        case .cotton: "pamuklu"
        case .wool: "yün"
        case .knit: "örgü"
        case .denim: "denim"
        case .leather: "deri"
        case .satin: "saten"
        case .linen: "keten"
        case .suede: "süet"
        case .synthetic: "sentetik"
        case .other: ""
        }
    }
}

enum ItemPattern: String, CaseIterable, Identifiable {
    case solid, striped, checked, floral, dotted, animal, graphic, other
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .solid: "Düz"
        case .striped: "Çizgili"
        case .checked: "Kareli"
        case .floral: "Çiçekli"
        case .dotted: "Puantiyeli"
        case .animal: "Hayvan deseni"
        case .graphic: "Baskılı"
        case .other: "Diğer"
        }
    }
}

enum Fit: String, CaseIterable, Identifiable {
    case slim, regular, oversize
    var id: String { rawValue }
    var displayName: String { self == .slim ? "Dar" : self == .regular ? "Normal" : "Oversize" }
}

enum ItemLength: String, CaseIterable, Identifiable {
    case cropped, regular, long, mini, midi, maxi
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .cropped: "Crop"
        case .regular: "Normal"
        case .long: "Uzun"
        case .mini: "Mini"
        case .midi: "Midi"
        case .maxi: "Maksi"
        }
    }
}

enum StyleTag: String, CaseIterable, Identifiable {
    case casual, office, evening, sporty, boho, minimal, classic
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .casual: "Günlük"
        case .office: "Ofis"
        case .evening: "Akşam"
        case .sporty: "Spor"
        case .boho: "Bohem"
        case .minimal: "Minimal"
        case .classic: "Klasik"
        }
    }
}

enum Undertone: String, CaseIterable, Identifiable {
    case warm, cool, neutral
    var id: String { rawValue }
    var displayName: String { self == .warm ? "Sıcak" : self == .cool ? "Soğuk" : "Nötr" }
}

enum Occasion: String, CaseIterable, Identifiable {
    case office, casual, dinner, special
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .office: "Ofis"
        case .casual: "Günlük"
        case .dinner: "Akşam yemeği"
        case .special: "Özel gün"
        }
    }
}

enum Mood: String, CaseIterable, Identifiable {
    case relaxed, chic, bold
    var id: String { rawValue }
    var displayName: String { self == .relaxed ? "Rahat" : self == .chic ? "Şık" : "Cesur" }
}

/// Colour names the tagger uses (plain English) with Turkish labels and a swatch.
enum ColorName {
    static let palette: [(key: String, tr: String, hex: UInt32)] = [
        ("black", "siyah", 0x1C1C1C), ("white", "beyaz", 0xFAFAFA), ("cream", "krem", 0xF3EAD8),
        ("beige", "bej", 0xD9C7A7), ("camel", "deve tüyü", 0xC19A6B), ("brown", "kahverengi", 0x6B4A2B),
        ("grey", "gri", 0x8E8E8E), ("charcoal", "antrasit", 0x3D3D3D), ("navy", "lacivert", 0x1F2A44),
        ("blue", "mavi", 0x2F5FB3), ("light blue", "açık mavi", 0xA9C6E8), ("denim", "denim", 0x4A6A92),
        ("green", "yeşil", 0x2E7D4F), ("olive", "haki", 0x6B6B3A), ("sage", "adaçayı", 0xA3B18A),
        ("red", "kırmızı", 0xB3262E), ("burgundy", "bordo", 0x6D1F2C), ("pink", "pembe", 0xE6A3B5),
        ("dusty pink", "gül kurusu", 0xC9959B), ("purple", "mor", 0x6B4A8F), ("lilac", "lila", 0xC3A9D9),
        ("yellow", "sarı", 0xE8C547), ("mustard", "hardal", 0xC99A2E), ("orange", "turuncu", 0xE07A2E),
        ("rust", "kiremit", 0xA54D2A), ("gold", "altın", 0xC8A24A), ("silver", "gümüş", 0xC0C0C0),
    ]

    private static let aliases = ["gray": "grey", "ivory": "cream", "khaki": "olive", "terracotta": "rust", "chocolate": "brown"]

    static func key(_ name: String) -> String {
        let k = name.lowercased().trimmingCharacters(in: .whitespaces)
        return aliases[k] ?? k
    }

    static func turkish(_ name: String) -> String {
        palette.first { $0.key == key(name) }?.tr ?? name
    }

    static func hex(_ name: String) -> UInt32 {
        palette.first { $0.key == key(name) }?.hex ?? 0xBBBBBB
    }
}
