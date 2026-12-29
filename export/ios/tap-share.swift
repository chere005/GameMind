// Tap to share: two iPhones held together pass the seed on (AirDrop, iOS 17 and later).
//
// tools/ios.sh puts this file in place of the empty dummy.swift of Godot's Xcode project. It touches nothing in the
// engine and talks to core/tap_share.gd through two small files in user:// (the app's Documents folder):
//   tap-offer.txt  the seed on screen; the app keeps it only while the picker or the Seed screen is open
//   tap-seed.txt   a seed that arrived; the app takes it and asks the player before using it
// The seed travels as a link, <scheme>://seed/123456, with the URL scheme tools/ios.sh writes into Info.plist.
import UIKit

private let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

private let scheme: String? = {
    let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]]
    return (types?.first?["CFBundleURLSchemes"] as? [String])?.first
}()

/// `text` if it is exactly six ASCII digits.
private func seed(_ text: String) -> String? {
    text.utf8.count == 6 && text.utf8.allSatisfy { (48...57).contains($0) } ? text : nil
}

/// What the system may send when another iPhone comes close: the seed on screen, else nothing.
private func offered() -> UIActivityItemsConfiguration? {
    guard let text = try? String(contentsOf: folder.appendingPathComponent("tap-offer.txt"), encoding: .utf8),
          let code = seed(text), let scheme, let url = NSURL(string: "\(scheme)://seed/\(code)") else { return nil }
    let items = UIActivityItemsConfiguration(objects: [url])
    let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? ""
    items.metadataProvider = { key in
        key == .title ? "\(name) seed \(code.prefix(3)) \(code.suffix(3))" : nil
    }
    return items
}

/// Godot's app delegate hands scene events to its services; this one takes the seed links.
private final class TapShareService: NSObject, UIWindowSceneDelegate, UIApplicationDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        receive(options.urlContexts)
    }

    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
        receive(contexts)
    }

    private func receive(_ contexts: Set<UIOpenURLContext>) {
        for url in contexts.map(\.url) where url.scheme?.lowercased() == scheme && url.host == "seed" {
            guard let code = seed(String(url.path.dropFirst())) else { continue }
            try? Data(code.utf8).write(to: folder.appendingPathComponent("tap-seed.txt"), options: .atomic)
        }
    }
}

/// Runs as the app loads (tools/ios.sh adds the call to dummy.cpp), before the first scene connects.
@_cdecl("tap_share_start")
public func tapShareStart() {
    let add = NSSelectorFromString("addService:")
    guard let delegate = NSClassFromString("GDTAppDelegate") as? NSObject.Type, delegate.responds(to: add),
          let controller = NSClassFromString("GDTViewController") else {
        NSLog("tap share: this Godot has no GDTAppDelegate services or GDTViewController")
        return
    }
    _ = delegate.perform(add, with: TapShareService())
    // The system asks the responder chain for activityItemsConfiguration. Godot's view controller sits inside a SwiftUI
    // one, so a search that starts at the root misses it: the window, which every chain passes, answers too.
    let answer: @convention(block) (AnyObject) -> UIActivityItemsConfigurationReading? = { _ in offered() }
    for responder: AnyClass in [controller, UIWindow.self]
    where !class_addMethod(responder, NSSelectorFromString("activityItemsConfiguration"), imp_implementationWithBlock(answer), "@@:") {
        NSLog("tap share: \(responder) already has an activityItemsConfiguration")
    }
}
