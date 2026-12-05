//
//  MoneyWidget.swift
//  MoneyWidget
//

import WidgetKit
import SwiftUI

struct MoneyWidget: Widget {
    let kind: String = "MoneyWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: CurrencyWidgetConfiguration.self,
            provider: CurrencyWidgetProvider()
        ) { entry in
            MoneyWidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Money Watchlist")
        .description("Saved rates from your Money watchlist, with daily history on the medium widget.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
