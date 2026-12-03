import SwiftUI
import OatsCore

extension LibraryType {
    var tint: Color {
        switch color {
        case "blue": .blue
        case "green": .green
        case "orange": .orange
        case "pink": .pink
        default: .purple
        }
    }
}

struct TypeEditor: View {
    @State var types: [LibraryType]
    let save: ([LibraryType]) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading) {
            Text("Meeting types").font(.headline)
            ScrollView {
                ForEach($types) { $type in
                    HStack {
                        Circle().fill(type.tint).frame(width: 8, height: 8)
                        TextField("Type name", text: $type.name)
                        Picker("Color", selection: $type.color) {
                            ForEach(["blue","green","orange","pink","purple"], id: \.self) { Text($0.capitalized).tag($0) }
                        }.labelsHidden().frame(width: 100)
                        Button(role: .destructive) {
                            let id = type.id
                            types.removeAll { $0.id == id }
                        } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                        .help("Delete meeting type")
                        .accessibilityLabel("Delete " + type.name)
                    }
                }
            }
            HStack {
                Button("Add type") { types.append(LibraryType(name: "", color: "blue")) }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") { save(types); dismiss() }.keyboardShortcut(.defaultAction)
                    .disabled(names.contains("") || Set(names).count != names.count)
            }
        }.padding(20).frame(width: 400, height: 280)
    }
    private var names: [String] { types.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() } }
}

extension SettingsStore {
    var libraryTypes: [LibraryType] {
        defaults.data(forKey: "libraryTypes").flatMap { try? JSONDecoder().decode([LibraryType].self, from: $0) } ?? LibraryType.initial
    }
}

extension View {
    @ViewBuilder func libraryGlass() -> some View {
        if #available(macOS 26, *) { self.glassEffect(.regular, in: .capsule) }
        else { self.background(.regularMaterial, in: Capsule()) }
    }
}

extension View {
    @ViewBuilder func calendarGlass(radius: CGFloat) -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular, in: RoundedRectangle(cornerRadius:radius))
        } else {
            background(.regularMaterial,in:RoundedRectangle(cornerRadius:radius))
        }
    }
}
