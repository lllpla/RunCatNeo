import Foundation
import IOKit
import IOKit.ps

public struct BatteryUsageSnapshot: Sendable {
    public let watts: Double?
    public let remainingMinutes: Int?
    public let adapterWatts: Int?
    public let isCharging: Bool
    public let isPluggedIn: Bool
}

public enum BatteryUsageReader {
    public static func read() -> BatteryUsageSnapshot? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceNameMatching("AppleSmartBattery"))
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }

        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == kIOReturnSuccess,
              let battery = properties?.takeRetainedValue() as? [String: Any] else { return nil }

        let isCharging = battery["IsCharging"] as? Bool ?? false
        let isPluggedIn = battery["ExternalConnected"] as? Bool ?? false
        let watts: Double?
        if let current = battery["InstantAmperage"] as? NSNumber ?? battery["Amperage"] as? NSNumber,
           let voltage = battery["Voltage"] as? NSNumber, voltage.doubleValue > 0 {
            // IOKit can encode a negative current as an unsigned two's-complement integer.
            let power = Double(current.int64Value) * voltage.doubleValue / 1_000_000
            watts = power.isFinite && abs(power) <= 300 ? power : nil
        } else {
            watts = nil
        }

        let minuteKey = isCharging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey
        let minutes = isCharging || !isPluggedIn ? remainingMinutes(key: minuteKey) : nil
        let adapter = battery["AdapterDetails"] as? [String: Any]
        let ratedWatts = isPluggedIn ? adapter?["Watts"] as? Int : nil
        return BatteryUsageSnapshot(
            watts: watts,
            remainingMinutes: minutes,
            adapterWatts: ratedWatts.flatMap { $0 > 0 ? $0 : nil },
            isCharging: isCharging,
            isPluggedIn: isPluggedIn
        )
    }

    private static func remainingMinutes(key: String) -> Int? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [AnyObject] else { return nil }
        for source in sources {
            guard let values = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  values[kIOPSTransportTypeKey] as? String == kIOPSInternalType,
                  let minutes = values[key] as? Int, minutes > 0, minutes < 65_535 else { continue }
            return minutes
        }
        return nil
    }
}
