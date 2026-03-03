//
//  NeoBrutalismColorPicker.swift
//  LocalVoice
//
//  Created by Leo on 12/22/25.
//

import SwiftUI
import NeoBrutalism


struct NeoBrutalismColorPicker: View {
    @EnvironmentObject var styleManager: StyleManager

    let columns = [
        GridItem(.adaptive(minimum: 40))
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Theme Color")
                .font(.caption)
                .foregroundColor(.secondary)
                .textCase(.uppercase)

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(NeoBrutalismColor.allCases) { colorOption in
                    ColorCircle(
                        color: colorOption.theme.main,
                        isSelected: styleManager.currentNeoColor == colorOption
                    )
                    .onTapGesture {
                        styleManager.currentNeoColor = colorOption
                    }
                }
            }
            .padding(.vertical, 8)
        }
    }
}
