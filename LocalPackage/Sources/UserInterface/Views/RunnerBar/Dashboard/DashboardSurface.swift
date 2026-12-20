/*
 DashboardSurface.swift
 UserInterface

 Created by Codex on 2026/10/12.
 Copyright 2026 Kyome22 (Takuto Nakamura)

 Licensed under the Apache License, Version 2.0 (the "License");
 you may not use this file except in compliance with the License.
 You may obtain a copy of the License at

 http://www.apache.org/licenses/LICENSE-2.0
 */

import SwiftUI

private struct DashboardCardSurface: ViewModifier {
    @Environment(\.dashboardTheme) private var theme
    var cornerRadius: CGFloat = 18

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(shape.fill(theme.card))
            .overlay {
                shape.stroke(theme.border, lineWidth: 0.8)
            }
            .shadow(color: theme.ink.opacity(0.06), radius: 7, y: 3)
    }
}

private struct DashboardPopoverSurface: ViewModifier {
    @Environment(\.dashboardTheme) private var theme
    func body(content: Content) -> some View {
        content
            .foregroundStyle(theme.ink)
            .containerBackground(theme.canvas, for: .window)
    }
}

extension View {
    func dashboardCardSurface(cornerRadius: CGFloat = 18) -> some View {
        modifier(DashboardCardSurface(cornerRadius: cornerRadius))
    }

    func dashboardPopoverSurface() -> some View {
        modifier(DashboardPopoverSurface())
    }
}
