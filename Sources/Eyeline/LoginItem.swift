import EyelineCore
import Foundation
import ServiceManagement

enum LoginItem {
    static func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("Eyeline could not update the login item: \(error.localizedDescription)")
        }
    }
}

enum UpdateChecker {
    static func look() async -> String {
        let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2.0"
        guard let url = URL(string: "https://api.github.com/repos/atmexa-hub/eyeline/releases/latest") else {
            return "Couldn’t check for updates."
        }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 12
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return "Couldn’t reach the update server."
            }
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            let tag = json?["tag_name"] as? String ?? ""
            if tag.isEmpty {
                return "You’re on \(current)."
            }
            if VersionCompare.isNewer(tag, than: current) {
                return "\(tag) is available. You’re on \(current)."
            }
            return "You’re on the latest version (\(current))."
        } catch {
            return "Couldn’t check for updates."
        }
    }
}
