// AppleScriptExecutor.swift
// DynamicNotch / Utilities
//
// Serializes all NSAppleScript compilations and executions onto a single
// dedicated background queue. Apple's OSA / AppleScript runtime is NOT thread-safe
// across concurrent threads; centralizing execution prevents crashes, deadlocks,
// and main-thread stalls.

import Foundation

enum AppleScriptExecutor {

    private static let queue = DispatchQueue(
        label: "com.nutreon.dynamicnotch.applescript",
        qos: .userInitiated
    )

    static func execute(_ source: String) -> (stringValue: String?, errorMessage: String?) {
        queue.sync {
            runOnQueue(source)
        }
    }

    static func executeData(_ source: String) -> (data: Data?, errorMessage: String?) {
        queue.sync {
            guard let script = NSAppleScript(source: source) else {
                return (nil, "AppleScript derlenemedi.")
            }
            var errorInfo: NSDictionary?
            let descriptor = script.executeAndReturnError(&errorInfo)
            if let errorInfo {
                let message = errorInfo[NSAppleScript.errorMessage] as? String ?? "Bilinmeyen hata"
                return (nil, message)
            }
            return (descriptor.data, nil)
        }
    }

    static func executeAsync(
        _ source: String,
        completion: (@Sendable (String?, String?) -> Void)? = nil
    ) {
        queue.async {
            let result = runOnQueue(source)
            completion?(result.stringValue, result.errorMessage)
        }
    }

    static func execute(_ source: String) async -> (stringValue: String?, errorMessage: String?) {
        await withCheckedContinuation { continuation in
            queue.async {
                let result = runOnQueue(source)
                continuation.resume(returning: result)
            }
        }
    }

    private static func runOnQueue(_ source: String) -> (stringValue: String?, errorMessage: String?) {
        guard let script = NSAppleScript(source: source) else {
            return (nil, "AppleScript derlenemedi.")
        }
        var errorInfo: NSDictionary?
        let descriptor = script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            let message = errorInfo[NSAppleScript.errorMessage] as? String ?? "Bilinmeyen hata"
            return (nil, message)
        }
        return (descriptor.stringValue, nil)
    }
}
