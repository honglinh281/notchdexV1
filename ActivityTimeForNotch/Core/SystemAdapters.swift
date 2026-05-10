import AppKit
import Foundation

protocol ForegroundApplicationProviding {
    func frontmostApplication() -> NSRunningApplication?
}

struct SystemForegroundApplicationProvider: ForegroundApplicationProviding {
    func frontmostApplication() -> NSRunningApplication? {
        NSWorkspace.shared.frontmostApplication
    }
}

protocol BrowserActivityResolving {
    func activeDomain(for bundleIdentifier: String) -> String?
}

struct AppleScriptBrowserActivityResolver: BrowserActivityResolving {
    func activeDomain(for bundleIdentifier: String) -> String? {
        guard ActivityTimeConstants.supportedBrowserBundleIdentifiers.contains(bundleIdentifier) else {
            return nil
        }

        let script = activeTabScript(for: bundleIdentifier)
        var error: NSDictionary?
        let result = NSAppleScript(source: script)?.executeAndReturnError(&error).stringValue
        return WebsiteDomainNormalizer.domain(from: result)
    }

    private func activeTabScript(for bundleIdentifier: String) -> String {
        if bundleIdentifier == "com.apple.Safari" {
            return """
            tell application "Safari"
                if not (exists front window) then return ""
                return URL of current tab of front window
            end tell
            """
        }

        return """
        tell application id "\(bundleIdentifier)"
            if not (exists front window) then return ""
            return URL of active tab of front window
        end tell
        """
    }
}

struct NullBrowserActivityResolver: BrowserActivityResolving {
    func activeDomain(for bundleIdentifier: String) -> String? {
        nil
    }
}

struct ActiveApplicationSampler {
    var provider: ForegroundApplicationProviding
    var browserResolver: BrowserActivityResolving
    var selfBundleIdentifier: String

    func sample() -> ActiveApplicationSample? {
        guard let application = provider.frontmostApplication(),
              let bundleIdentifier = application.bundleIdentifier,
              bundleIdentifier != selfBundleIdentifier else {
            return nil
        }

        let displayName = application.localizedName?.isEmpty == false
            ? application.localizedName!
            : bundleIdentifier

        return ActiveApplicationSample(
            bundleIdentifier: bundleIdentifier,
            displayName: displayName,
            applicationURL: application.bundleURL,
            websiteDomain: browserResolver.activeDomain(for: bundleIdentifier)
        )
    }
}

