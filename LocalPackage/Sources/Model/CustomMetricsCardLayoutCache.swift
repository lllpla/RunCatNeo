/*
 CustomMetricsCardLayoutCache.swift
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

import CoreGraphics
import Foundation

public final class CustomMetricsCardLayoutCache: @unchecked Sendable {
    private let lock = NSLock()
    private var sizes = [UUID: CGSize]()

    public init() {}

    public func recordSize(_ size: CGSize, for id: UUID) {
        lock.lock()
        defer { lock.unlock() }
        sizes[id] = size
    }

    public func size(for id: UUID) -> CGSize? {
        lock.lock()
        defer { lock.unlock() }
        return sizes[id]
    }

    // Cards keep the tallest height they have ever rendered so that a refresh which briefly
    // reports fewer metrics cannot make the grid reflow under the pointer.
    public func resolvedHeight(minimum: CGFloat, for id: UUID) -> CGFloat {
        max(minimum, size(for: id)?.height ?? 0)
    }
}
