/*
 MetricAccent.swift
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

import SwiftUI

// Each metric card is tinted with its own accent so that the rows can be told apart at a glance.
// `color` paints the icon, the progress bar and the trend graph, and `tint` fills the icon badge.
struct MetricAccent {
    var color: Color
    var tint: Color

    static let blue = MetricAccent(color: Color(.accentBlue), tint: Color(.softBlue))
    static let green = MetricAccent(color: Color(.accentGreen), tint: Color(.softGreen))
    static let amber = MetricAccent(color: Color(.accentAmber), tint: Color(.softAmber))
    static let purple = MetricAccent(color: Color(.accentPurple), tint: Color(.softPurple))
    static let rose = MetricAccent(color: Color(.accentRose), tint: Color(.softRose))

    // Custom metrics cards have no type of their own, so they take the palette in order.
    static let palette: [MetricAccent] = [.amber, .blue, .green, .purple, .rose]

    static func of(index: Int) -> MetricAccent {
        palette[index % palette.count]
    }
}
