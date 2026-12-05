//
//  Logger.swift
//  money
//

import Foundation
import os.log

enum Logger {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.money.app"
    private static let logger = OSLog(subsystem: subsystem, category: "API")
    
    static func info(_ message: String) {
        os_log("[INFO] %{public}@", log: logger, type: .info, message)
        #if DEBUG
        print("ℹ️ [INFO] \(message)")
        #endif
    }
    
    static func debug(_ message: String) {
        os_log("[DEBUG] %{public}@", log: logger, type: .debug, message)
        #if DEBUG
        print("🔍 [DEBUG] \(message)")
        #endif
    }
    
    static func warning(_ message: String) {
        os_log("[WARNING] %{public}@", log: logger, type: .default, message)
        #if DEBUG
        print("⚠️ [WARNING] \(message)")
        #endif
    }
    
    static func error(_ message: String) {
        os_log("[ERROR] %{public}@", log: logger, type: .error, message)
        #if DEBUG
        print("❌ [ERROR] \(message)")
        #endif
    }
    
    static func success(_ message: String) {
        os_log("[SUCCESS] %{public}@", log: logger, type: .info, message)
        #if DEBUG
        print("✅ [SUCCESS] \(message)")
        #endif
    }
    
    // MARK: - API-specific logging
    
    static func apiCall(_ provider: String, endpoint: String, base: String? = nil) {
        var message = "Calling \(provider) - \(endpoint)"
        if let base = base {
            message += " (base: \(base))"
        }
        info(message)
    }
    
    static func apiResponse(_ provider: String, status: String, duration: TimeInterval) {
        info("\(provider) response: \(status) (\(String(format: "%.3f", duration))s)")
    }
    
    static func apiError(_ provider: String, error err: Error) {
        // URL errors can contain API credentials in a query or path.
        Logger.error("\(provider) request failed")
    }
    
    static func fallback(from: String, to: String) {
        warning("Falling back from '\(from)' to '\(to)'")
    }
}
