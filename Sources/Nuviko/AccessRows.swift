import SwiftUI

/// Who may use Developer Mode: asking, unlocking, and for the maker, giving access.
struct AccessRows: View {
    @ObservedObject var access: DevAccess
    @Local private var code = ""
    @Local private var refused = false
    @Local private var request = ""
    @Local private var granted: String?
    @Local private var badRequest = false

    var body: some View {
        if DevAccess.publicKey == nil {
            Row(L("Access")) { Text(L("No developer key in this build")).foregroundColor(.secondary) }
            Note(L("Run Scripts/dev-key.swift once on your own Mac, then build again with Scripts/build-app.sh."))
        } else if access.isOwner {
            Row(L("Access")) { Text(L("Unlocked: this Mac has the developer key")).foregroundColor(.secondary) }
            Row(L("Give access")) {
                HStack(spacing: 8) {
                    TextField("NVK-…", text: $request).frame(width: 210).font(.system(size: 12, design: .monospaced))
                    Button(L("Make code")) {
                        granted = access.grant(request)
                        badRequest = granted == nil
                    }.disabled(request.isEmpty).fixedSize()
                }
            }
            if badRequest { Note(L("That is not a request code. It starts with NVK-.")) }
            if let granted {
                Row(L("Unlock code")) {
                    HStack(spacing: 8) {
                        Text(granted).font(.system(size: 11, design: .monospaced)).lineLimit(1).truncationMode(.middle).textSelection(.enabled).frame(maxWidth: 230)
                        Button(L("Copy")) { Diagnostics.copy(granted) }
                    }
                }
            }
            Note(L("Someone you choose sends you the request code from their Nuviko. The unlock code you make only works on their Mac."))
        } else if access.isUnlocked {
            Row(L("Access")) {
                HStack(spacing: 8) {
                    Text(L("Unlocked for this Mac")).foregroundColor(.secondary)
                    Button(L("Lock")) { access.lock() }
                }
            }
        } else {
            Row(L("Request code")) {
                HStack(spacing: 8) {
                    Text(access.requestCode).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                    Button(L("Copy")) { Diagnostics.copy(access.requestCode) }
                }
            }
            .onAppear { access.keepRequest() }
            Row(L("Unlock code")) {
                HStack(spacing: 8) {
                    TextField(L("Paste the code"), text: $code).frame(width: 190).font(.system(size: 12, design: .monospaced))
                    Button(L("Unlock")) {
                        refused = !access.unlock(code)
                        if !refused { code = "" }
                    }.disabled(code.isEmpty).fixedSize()
                }
            }
            if refused { Note(L("This code does not fit this Mac. Ask for a new one with the request code above.")) }
            Note(L("Developer Mode is only for the makers and the people they choose. Send the request code to the maker; the unlock code you get back only works on this Mac."))
        }
    }
}

/// Making and restoring a recovery file.
struct RecoveryRows: View {
    @ObservedObject var access: DevAccess
    @Local private var asks: Ask?
    @Local private var password = ""
    @Local private var again = ""
    @Local private var problem: String?
    @Local private var picked: Data?

    private enum Ask: Identifiable { case make, restore; var id: Self { self } }

    var body: some View {
        Row(L("Recovery file")) {
            HStack(spacing: 8) {
                if access.isUnlocked { Button(L("Make…")) { open(.make) } }
                Button(L("Restore…")) {
                    guard let data = Recovery.pick() else { return }
                    picked = data
                    open(.restore)
                }
            }
        }
        .sheet(item: $asks) { ask in sheet(ask) }
        Note(access.isUnlocked
             ? L("Everything you need to go on with Nuviko on another Mac: settings, history, counted downloads and visitors, connected apps, your developer key and your GitHub token. Locked with a password of your own.")
             : L("Have a recovery file of Nuviko? Restore it to go on where you were."))
    }

    private func open(_ ask: Ask) {
        (password, again, problem) = ("", "", nil)
        asks = ask
    }

    private func sheet(_ ask: Ask) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ask == .make ? L("Make a recovery file") : L("Restore a recovery file")).font(.headline)
            Text(ask == .make
                 ? L("Choose a password. Without it nobody can open the file, you neither: write it down somewhere safe.")
                 : L("This replaces the settings, the history and the counted downloads and visitors of Nuviko on this Mac. Then Nuviko starts again."))
                .font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            SecureField(L("Password"), text: $password)
            if ask == .make { SecureField(L("Password again"), text: $again) }
            if let problem { Text(problem).font(.system(size: 12)).foregroundColor(.red) }
            HStack {
                Spacer()
                Button(L("Cancel")) { asks = nil }.keyboardShortcut(.cancelAction)
                Button(ask == .make ? L("Make…") : L("Restore")) { ask == .make ? make() : restore() }
                    .keyboardShortcut(.defaultAction).disabled(password.isEmpty)
            }
        }
        .padding(20).frame(width: 420)
    }

    private func make() {
        guard password.count >= 8 else { problem = L("Use at least 8 characters."); return }
        guard password == again else { problem = L("The two passwords are not the same."); return }
        let chosen = password
        asks = nil
        password = ""
        again = ""
        DispatchQueue.main.async { Recovery.export(password: chosen) }
    }

    private func restore() {
        guard let picked else { asks = nil; return }
        do {
            try Recovery.restore(Recovery.open(picked, password: password))
            asks = nil
            self.picked = nil
            Log.shared.saveNow()
            if !AppInfo.isTest { Updater.reopenAfterQuit(withWindow: true) }
            NSApp.terminate(nil)
        } catch Recovery.Problem.wrongPassword {
            problem = L("The password is not right.")
        } catch Recovery.Problem.newerVersion {
            problem = L("This file comes from a newer Nuviko. Update first.")
        } catch Recovery.Problem.notARecoveryFile {
            problem = L("This is not a recovery file of Nuviko.")
        } catch {
            problem = L("The recovery file could not be restored.")
            Log.error(.app, "Could not restore the recovery file", error: error)
        }
    }
}
