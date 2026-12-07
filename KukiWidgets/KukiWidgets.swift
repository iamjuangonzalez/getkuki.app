import WidgetKit
import SwiftUI
import AppIntents
import ActivityKit

@main
struct KukiWidgetBundle: WidgetBundle {
    var body: some Widget {
        KukiWidget()
        SavingLiveActivity()
        if #available(iOS 18.0, *) { AddExpenseControl() } // botón de Acción y Centro de Control
    }
}

// MARK: - Datos

struct KukiEntry: TimelineEntry {
    let date: Date
    let left: Int
    let streak: Int
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> KukiEntry { KukiEntry(date: .now, left: 842_000, streak: 3) }

    func getSnapshot(in context: Context, completion: @escaping (KukiEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<KukiEntry>) -> Void) {
        // Se recarga al guardar algo; si no, a medianoche (cambian los días restantes y la racha).
        let midnight = Calendar.current.startOfDay(for: .now.addingTimeInterval(86_400))
        completion(Timeline(entries: [entry()], policy: .after(midnight)))
    }

    private func entry() -> KukiEntry {
        let s = Store.summary()
        return KukiEntry(date: .now, left: s.left, streak: s.streak)
    }
}

// MARK: - Widget

struct KukiWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KukiWidget", provider: Provider()) { entry in
            KukiWidgetView(entry: entry)
        }
        .configurationDisplayName("Kuki")
        .description("Cuánto te queda y gastos rápidos con un toque.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct KukiWidgetView: View {
    let entry: KukiEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryInline:
            Text("🐷 \(entry.left.money) disponibles")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("🐷 Te quedan").font(.kuki(13, .semibold))
                Text(entry.left.money).font(.kuki(20, .black)).minimumScaleFactor(0.6)
                Text("🔥 \(entry.streak) días").font(.kuki(12, .semibold))
            }
            .containerBackground(.clear, for: .widget)
        case .systemMedium:
            HStack(spacing: 12) {
                balance
                VStack(spacing: 8) {
                    ForEach(QuickAdd.items, id: \.name) { item in
                        Button(intent: QuickAddIntent(amount: item.amount, category: item.category, name: item.name)) {
                            HStack {
                                Text("\(item.emoji) \(item.name)").font(.kuki(13)).lineLimit(1).minimumScaleFactor(0.75)
                                Spacer(minLength: 4)
                                Text(item.amount.money).font(.kuki(12, .heavy)).lineLimit(1).fixedSize()
                            }
                            .foregroundStyle(K.ink)
                            .padding(.horizontal, 10)
                            .frame(maxHeight: .infinity)
                            .background(K.card, in: .capsule)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .containerBackground(K.mint, for: .widget)
        default:
            VStack(alignment: .leading) {
                balance
                Spacer(minLength: 6)
                Button(intent: OpenAddExpenseIntent()) {
                    Label("Agregar", systemImage: "plus")
                        .font(.kuki(14))
                        .foregroundStyle(K.onButton)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(K.button, in: .capsule)
                }
                .buttonStyle(.plain)
            }
            .containerBackground(K.mint, for: .widget)
        }
    }

    private var balance: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.left >= 0 ? "Te quedan" : "Te pasaste por").font(.kuki(13, .heavy))
            Highlight(text: abs(entry.left).money, color: entry.left >= 0 ? K.yellow : K.coral)
                .font(.kuki(20, .black))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text("🔥 \(entry.streak) \(entry.streak == 1 ? "día" : "días")").font(.kuki(12, .bold))
        }
        .foregroundStyle(K.inkDeep)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Centro de Control y botón de Acción

@available(iOS 18.0, *)
struct AddExpenseControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "co.kuki.app.add") {
            ControlWidgetButton(action: OpenAddExpenseIntent()) {
                Label("Agregar gasto", systemImage: "plus.circle.fill")
            }
        }
        .displayName("Agregar gasto")
        .description("Abre Kuki listo para anotar.")
    }
}

// MARK: - "Registrando…" (Live Activity al anotar desde Atajos, Siri o Apple Pay)

struct SavingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SavingAttributes.self) { ctx in
            SavingBanner(a: ctx.attributes, s: ctx.state)
                .padding(18)
                .activityBackgroundTint(K.inkDeep)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    SavingBanner(a: ctx.attributes, s: ctx.state).padding(.horizontal, 6)
                }
            } compactLeading: {
                Image(systemName: ctx.attributes.icon).foregroundStyle(K.mint)
            } compactTrailing: {
                Text(ctx.attributes.amount.money).font(.kuki(13, .black)).foregroundStyle(ctx.attributes.amount > 0 ? K.mint : .white)
            } minimal: {
                Image(systemName: ctx.state.done ? "checkmark" : ctx.attributes.icon).foregroundStyle(K.mint)
            }
        }
    }
}

struct SavingBanner: View {
    let a: SavingAttributes
    let s: SavingAttributes.ContentState

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(a.amount > 0 ? "+" + a.amount.money : abs(a.amount).money)
                    .font(.kuki(28, .black)).foregroundStyle(K.mint)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Label(a.method.isEmpty ? a.category : "\(a.category) · \(a.method)", systemImage: a.icon)
                    .font(.kuki(15, .bold)).foregroundStyle(.white).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Image(systemName: s.done ? "checkmark.circle.fill" : "circle.dotted")
                    .font(.system(size: 26, weight: .bold)).foregroundStyle(K.mint)
                Text(!s.done ? "Registrando…" : s.duplicate ? "Ya estaba" : "Anotado")
                    .font(.kuki(13, .bold)).foregroundStyle(.white.opacity(0.7))
                if s.done, !s.duplicate, let left = s.left {
                    Text(left >= 0 ? "Te quedan \(left.money)" : "Te pasaste \(abs(left).money)")
                        .font(.kuki(12, .semibold)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }
            }
        }
    }
}
