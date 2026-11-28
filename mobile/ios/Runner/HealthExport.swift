import Flutter
import HealthKit
import UIKit

final class HealthExport {
  private let store = HKHealthStore()
  private let metrics: [(key: String, type: HKQuantityTypeIdentifier, unit: HKUnit, factor: Double)] = [
    ("weight_kg", .bodyMass, .gramUnit(with: .kilo), 1),
    ("bmi", .bodyMassIndex, .count(), 1),
    ("body_fat_percent", .bodyFatPercentage, .percent(), 0.01),
    ("fat_free_mass_kg", .leanBodyMass, .gramUnit(with: .kilo), 1)
  ]

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    // URL handoff must be available even without the HealthKit entitlement.
    if call.method == "openShortcut" {
      guard let input = call.arguments as? String else {
        result(FlutterError(code: "invalid", message: nil, details: nil))
        return
      }
      var components = URLComponents()
      components.scheme = "shortcuts"
      components.host = "run-shortcut"
      components.queryItems = [
        URLQueryItem(name: "name", value: "VScale Health"),
        URLQueryItem(name: "input", value: "text"),
        URLQueryItem(name: "text", value: input)
      ]
      guard let url = components.url else {
        result(FlutterError(code: "invalid", message: nil, details: nil))
        return
      }
      DispatchQueue.main.async {
        UIApplication.shared.open(url, options: [:]) { opened in
          if opened {
            result(nil)
          } else {
            result(FlutterError(code: "shortcut", message: nil, details: nil))
          }
        }
      }
      return
    }
    guard HKHealthStore.isHealthDataAvailable() else {
      result(FlutterError(code: "unavailable", message: "Apple Health is unavailable.", details: nil))
      return
    }
    let types = Set(metrics.compactMap { HKObjectType.quantityType(forIdentifier: $0.type) })
    switch call.method {
    case "authorize":
      store.requestAuthorization(toShare: Set<HKSampleType>(types), read: []) { success, error in
        DispatchQueue.main.async {
          if let error = error {
            result(FlutterError(code: "authorization", message: error.localizedDescription, details: nil))
          } else {
            result(success && types.contains { self.store.authorizationStatus(for: $0) == .sharingAuthorized })
          }
        }
      }
    case "save":
      guard let data = call.arguments as? [String: Any],
            let identifier = data["sync_id"] as? String,
            let milliseconds = data["measured_ms"] as? NSNumber else {
        result(FlutterError(code: "invalid", message: "Invalid measurement.", details: nil))
        return
      }
      let date = Date(timeIntervalSince1970: milliseconds.doubleValue / 1000)
      let samples: [HKQuantitySample] = metrics.compactMap { metric in
        guard let type = HKObjectType.quantityType(forIdentifier: metric.type),
              store.authorizationStatus(for: type) == .sharingAuthorized,
              let number = data[metric.key] as? NSNumber, number.doubleValue.isFinite,
              number.doubleValue > 0 else { return nil }
        return HKQuantitySample(type: type,
                                quantity: HKQuantity(unit: metric.unit, doubleValue: number.doubleValue * metric.factor),
                                start: date, end: date,
                                metadata: [HKMetadataKeySyncIdentifier: identifier + "." + metric.key,
                                           HKMetadataKeySyncVersion: 1])
      }
      guard !samples.isEmpty else {
        result(FlutterError(code: "denied", message: "No permitted measurements to save.", details: nil))
        return
      }
      store.save(samples) { success, error in
        DispatchQueue.main.async {
          if success {
            result(nil)
          } else {
            result(FlutterError(code: "save", message: error?.localizedDescription, details: nil))
          }
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
