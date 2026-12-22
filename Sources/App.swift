import SwiftUI
import UIKit

@main
struct DuranFamilyApp: App {
    @StateObject private var store = Store()
    var body: some Scene {
        WindowGroup { HomeView().environmentObject(store) }
    }
}

struct FamilyApp: Identifiable, Codable {
    var id = UUID()
    var name: String
    var link: String
    var icon: String
    var allowed: Bool
}

final class Store: ObservableObject {
    @Published var title: String { didSet { UserDefaults.standard.set(title, forKey: "title") } }
    @Published var apps: [FamilyApp] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(apps), forKey: "apps") }
    }

    init() {
        title = UserDefaults.standard.string(forKey: "title") ?? "Duran Family Management"
        if let data = UserDefaults.standard.data(forKey: "apps"),
           let saved = try? JSONDecoder().decode([FamilyApp].self, from: data) {
            apps = saved
        } else {
            let list: [(String, String, String, Bool)] = [
                ("Calendar", "calshow://", "calendar", true),
                ("Reminders", "x-apple-reminderkit://", "checklist", true),
                ("Notes", "mobilenotes://", "note.text", true),
                ("Home", "com.apple.home://", "house.fill", true),
                ("Maps", "maps://", "map.fill", true),
                ("Messages", "sms:", "message.fill", true),
                ("FaceTime", "facetime:", "video.fill", true),
                ("Photos", "photos-redirect://", "photo.fill", true),
                ("Music", "music://", "music.note", true),
                ("YouTube", "youtube://", "play.rectangle.fill", false),
                ("Spotify", "spotify://", "headphones", false),
                ("Netflix", "nflx://", "tv.fill", false)
            ]
            apps = list.map { FamilyApp(name: $0.0, link: $0.1, icon: $0.2, allowed: $0.3) }
        }
    }
}

struct HomeView: View {
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) private var phase
    @State private var level: Float = -1
    @State private var charging = false
    @State private var showAdmin = false
    @State private var failed: String?

    private var batteryText: String {
        level < 0 ? "Unavailable" : "\(Int((level * 100).rounded()))%" + (charging ? " charging" : "")
    }
    private var batteryIcon: String {
        if charging { return "battery.100.bolt" }
        if level > 0.75 { return "battery.100" }
        if level > 0.4 { return "battery.50" }
        return "battery.25"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        VStack(spacing: 6) {
                            Text(context.date, format: .dateTime.hour().minute())
                                .font(.system(size: 64, weight: .semibold, design: .rounded))
                            Text(context.date, format: .dateTime.weekday(.wide).month(.wide).day().year())
                                .font(.title3)
                            Label(batteryText, systemImage: batteryIcon)
                                .padding(.top, 8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(24)
                        .foregroundStyle(.white)
                        .background(Color(red: 0.11, green: 0.30, blue: 0.36), in: RoundedRectangle(cornerRadius: 24))
                    }

                    let allowed = store.apps.filter { $0.allowed }
                    if allowed.isEmpty {
                        Text("No apps allowed yet. Open Admin to choose some.")
                            .foregroundStyle(.secondary)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 12) {
                        ForEach(allowed) { app in
                            Button { open(app) } label: {
                                VStack(spacing: 10) {
                                    Image(systemName: app.icon).font(.title)
                                    Text(app.name).font(.footnote).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, minHeight: 92)
                                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle(store.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Admin") { showAdmin = true } }
        }
        .sheet(isPresented: $showAdmin) { AdminView().environmentObject(store) }
        .alert("Couldn’t open \(failed ?? "app")", isPresented: Binding(get: { failed != nil }, set: { if !$0 { failed = nil } })) {
            Button("OK") {}
        } message: {
            Text("Check that it is installed and that its link is correct.")
        }
        .onAppear { UIDevice.current.isBatteryMonitoringEnabled = true; readBattery() }
        .onChange(of: phase) { newPhase in
            if newPhase == .active { readBattery() }
            if newPhase == .background { showAdmin = false }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in readBattery() }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification)) { _ in readBattery() }
    }

    private func readBattery() {
        level = UIDevice.current.batteryLevel
        charging = UIDevice.current.batteryState == .charging || UIDevice.current.batteryState == .full
    }

    private func open(_ app: FamilyApp) {
        guard let url = URL(string: app.link) else { failed = app.name; return }
        UIApplication.shared.open(url) { ok in if !ok { failed = app.name } }
    }
}

struct AdminView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var unlocked = false
    @State private var wrong = false
    @State private var newName = ""
    @State private var newLink = ""

    var body: some View {
        NavigationStack {
            Form {
                if unlocked {
                    Section("App name") { TextField("Name", text: $store.title) }
                    Section("Allowed apps") {
                        ForEach($store.apps) { $app in Toggle(app.name, isOn: $app.allowed) }
                            .onDelete { store.apps.remove(atOffsets: $0) }
                    }
                    Section("Add an app") {
                        TextField("App name", text: $newName)
                        TextField("App link, like zoomus://", text: $newLink)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Add app") {
                            store.apps.append(FamilyApp(name: newName, link: newLink, icon: "app.fill", allowed: true))
                            newName = ""; newLink = ""
                        }
                        .disabled(newName.isEmpty || !newLink.contains(":"))
                    }
                } else {
                    Section("Enter passcode") {
                        SecureField("Passcode", text: $code).keyboardType(.numberPad)
                        Button("Unlock") {
                            unlocked = code == "0523"
                            wrong = !unlocked
                            code = ""
                        }
                        if wrong { Text("Wrong passcode. Try again.").foregroundStyle(.red) }
                    }
                }
            }
            .navigationTitle("Admin")
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}
