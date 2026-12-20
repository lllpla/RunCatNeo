/*
 ProcessUsage.swift
 DataSource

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

import Foundation

public struct ProcessUsage: Equatable, Identifiable, Sendable {
    public var pid: Int32
    public var name: String
    public var cpuPercentage: Double
    public var memoryBytes: UInt64

    public var id: Int32 { pid }

    public init(pid: Int32, name: String, cpuPercentage: Double, memoryBytes: UInt64) {
        self.pid = pid
        self.name = name
        self.cpuPercentage = cpuPercentage
        self.memoryBytes = memoryBytes
    }
}
