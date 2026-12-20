/*
 MetricTrend.swift
 UserInterface

 Created by Takuto Nakamura on 2026/10/08.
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

import DataSource
import SystemInfoKit

// The trend graphs of the system metric cards. Percentages share the fixed 0...100 scale, while
// the network traffic is byte-based and is therefore scaled against the busiest sample on screen
// so that a quiet connection still reads as a flat line instead of a wall of spikes.
struct MetricTrend {
    var cpuRingBuffer: RingBuffer
    var memoryRingBuffer: RingBuffer
    var storageRingBuffer: RingBuffer
    var networkRingBuffer: RingBuffer
    var isPreview: Bool

    static let minimumNetworkScale = 1024.0

    func values(for type: SystemInfoType) -> [Double] {
        let buffer = switch type {
        case .cpu: cpuRingBuffer
        case .memory: memoryRingBuffer
        case .storage: storageRingBuffer
        case .network: networkRingBuffer
        case .battery: RingBuffer()
        }
        return (isPreview && type != .network ? RingBuffer.mock : buffer).values
    }

    func scale(for type: SystemInfoType) -> Double {
        guard type == .network else { return 100 }
        let values = values(for: type)
        return max(values.max() ?? .zero, MetricTrend.minimumNetworkScale)
    }
}
