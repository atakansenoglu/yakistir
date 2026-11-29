import SwiftUI

/// A form row for an optional number. Accepts both "," and "." as decimal separator.
struct NumberField: View {
    let title: String
    let unit: String
    @Binding var value: Double?
    @State private var text = ""

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField("—", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 90)
            Text(unit).foregroundStyle(.secondary)
        }
        .onAppear { text = value.map(Self.format) ?? "" }
        .onChange(of: text) { _, newText in
            value = Self.parse(newText)
        }
    }

    /// Accepts "70", "70,5" and "70.5"; empty or invalid text gives nil.
    static func parse(_ text: String) -> Double? {
        let cleaned = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? nil : Double(cleaned)
    }

    static func format(_ v: Double) -> String {
        v.rounded() == v ? String(Int(v)) : String(v).replacingOccurrences(of: ".", with: ",")
    }
}
