import SwiftUI
import ProfileKit

struct CreateProfileView: View {
    let mgr: ProfileManager
    let onCreated: () -> Void
    let onCancel: () -> Void

    @State private var name: String = ""
    @State private var color: String = "#3B82F6"
    @State private var errorMessage: String?

    private var parsedColor: Color? {
        guard let ns = try? NSColor(hexString: color) else { return nil }
        return Color(nsColor: ns)
    }

    private var nameInvalid: Bool {
        !name.isEmpty && Profile.slugify(name).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Profile").font(.headline)

            HStack {
                TextField("Name", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 160)
            }

            if nameInvalid {
                Text("Name must contain at least one letter or number")
                    .foregroundColor(.red)
                    .font(.caption)
            }

            HStack {
                TextField("#3B82F6", text: $color)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 100)
                if let c = parsedColor {
                    Circle()
                        .fill(c)
                        .frame(width: 20, height: 20)
                } else {
                    Circle()
                        .stroke(Color.red, lineWidth: 1)
                        .frame(width: 20, height: 20)
                }
            }

            if let error = errorMessage {
                Text(error)
                    .foregroundColor(.red)
                    .font(.caption)
            }

            HStack {
                Button("Cancel") { onCancel() }
                Button("Create") { create() }
                    .disabled(name.isEmpty || nameInvalid || parsedColor == nil)
                    .keyboardShortcut(.return)
            }
        }
        .padding()
        .frame(width: 250)
    }

    private func create() {
        do {
            _ = try mgr.create(name: name, color: color)
            onCreated()
        } catch ProfileManagerError.invalidName {
            errorMessage = "Name must contain at least one letter or number."
        } catch ProfileManagerError.duplicateName {
            errorMessage = "A profile with this name already exists."
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
