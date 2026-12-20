/*
 ProcessSampleThrottle.swift
 Model

 Created by Index-Librorum-Prohibitorum on 2026/10/14.
 Copyright 2026 Kyome22 (Takuto Nakamura)

 Licensed under the Apache License, Version 2.0 (the "License");
 you may not use this file except in compliance with the License.
 You may obtain a copy of the License at

 http://www.apache.org/licenses/LICENSE-2.0

 Unless required by applicable law or agreed to in writing, software
 distributed under the License is distributed on an "AS IS" BASIS,
 WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 See the License for the specific language governing permissions and
 limitations under the License.
 */

import Darwin
import Foundation

// Walking the whole process table costs one syscall per process, which is far more expensive
// than reading the system counters. The dashboard never needs finer granularity than a couple of
// seconds, so the walk runs on its own slower cadence instead of on every system-info tick.
struct ProcessSampleThrottle {
    private let minimumInterval: TimeInterval
    private let ticksPerSecond: Double
    private var lastAcceptedSampleTime: UInt64?

    init(minimumInterval: TimeInterval = 2, ticksPerSecond: Double) {
        self.minimumInterval = minimumInterval
        self.ticksPerSecond = ticksPerSecond
    }

    init(minimumInterval: TimeInterval = 2) {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let ticksPerSecond = timebase.numer > 0
            ? Double(timebase.denom) / Double(timebase.numer) * 1_000_000_000
            : 1_000_000_000
        self.init(minimumInterval: minimumInterval, ticksPerSecond: ticksPerSecond)
    }

    mutating func shouldSample(at machTime: UInt64) -> Bool {
        guard let lastAcceptedSampleTime, machTime >= lastAcceptedSampleTime else {
            self.lastAcceptedSampleTime = machTime
            return true
        }
        let elapsedSeconds = Double(machTime - lastAcceptedSampleTime) / ticksPerSecond
        guard elapsedSeconds >= minimumInterval else { return false }
        self.lastAcceptedSampleTime = machTime
        return true
    }
}
