import SwiftUI

struct SettingsView: View {
    @ObservedObject private var live = LiveLink.shared
    @ObservedObject private var host = WebHost.shared
    var body: some View {
        Form {
            Section {
                NavigationLink { ClaudeView() } label: { LabeledContent { Text(live.connected ? "On" : "Off") } label: { Label("Claude live link", systemImage: "bolt.horizontal.circle.fill") } }
            } footer: { Text("Lets Claude read your training as soon as it changes.") }
            Section {
                Button("Check now", systemImage: "arrow.clockwise") { host.lookNow() }
            } header: { Text("Apple Health") } footer: { Text(host.healthStatus.isEmpty ? "New workouts come in by themselves." : host.healthStatus) }
            Section {
                NavigationLink { WebPage(hash: "set", title: "Settings") } label: { Label("Goals, units, zones and backup", systemImage: "target") }
            }
        }
        .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
    }
}

struct ClaudeView: View {
    @ObservedObject private var live = LiveLink.shared
    @State private var address = ""
    @State private var problem = ""
    @State private var copied = false
    @State private var asking = false
    @State private var replacing = false
    private let make = URL(string: "https://deploy.workers.cloudflare.com/?url=https://github.com/notdale613/contour-ios/tree/main/server")!

    var body: some View {
        Form {
            if live.connected { on } else { off }
            if !problem.isEmpty { Section { Text(problem).foregroundStyle(.red) } }
        }
        .navigationTitle("Claude live link").navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var off: some View {
        Section {
            Link(destination: make) { Label("Make my private mailbox", systemImage: "arrow.up.forward.app.fill") }
        } header: { Text("Step 1") } footer: { Text("Opens Cloudflare, which is free. Sign in and tap Deploy. When it is done, copy the address that ends in workers.dev.") }
        Section {
            TextField("Address ending in workers.dev", text: $address).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
            Button { act { try await live.connect(address) } } label: { HStack { Text("Connect"); if live.busy { Spacer(); ProgressView() } } }.disabled(address.isEmpty || live.busy)
        } header: { Text("Step 2") } footer: { Text("This sends a copy of your activities, routes, heart rate, sleep and plan to your own mailbox at Cloudflare, and keeps it up to date. Photos stay on this iPhone.") }
    }

    @ViewBuilder private var on: some View {
        Section {
            LabeledContent("Status", value: live.waiting == 0 ? "Up to date" : "\(live.waiting) still to send")
            if let d = live.lastSent { LabeledContent("Last sent") { Text(d, style: .relative) } }
            if let p = live.problem { Text(p).foregroundStyle(.orange) }
        }
        Section {
            Button(copied ? "Copied" : "Copy my Claude link", systemImage: copied ? "checkmark" : "doc.on.doc.fill") {
                if let l = live.claudeLink { UIPasteboard.general.setItems([["public.utf8-plain-text": l]], options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(600)]); copied = true }
            }
        } header: { Text("Step 3") } footer: { Text("In Claude, add a custom connector and paste this link. Keep it private: anyone who has it can read your training.") }
        Section {
            Button("Replace the Claude link") { replacing = true }
                .confirmationDialog("The old link stops working at once.", isPresented: $replacing, titleVisibility: .visible) { Button("Replace it") { act { try await live.newClaudeLink(); copied = false } } }
            Button("Turn off and erase the online copy", role: .destructive) { asking = true }
                .confirmationDialog("Claude can no longer read your training. Everything on this iPhone stays.", isPresented: $asking, titleVisibility: .visible) { Button("Turn off and erase", role: .destructive) { act { try await live.disconnect() } } }
        }
    }

    private func act(_ f: @escaping @MainActor () async throws -> Void) {
        problem = ""
        Task { do { try await f() } catch { problem = error.localizedDescription } }
    }
}
