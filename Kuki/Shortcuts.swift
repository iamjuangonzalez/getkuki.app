import AppIntents

/// Frases de Siri y acciones que aparecen solas en la app Atajos.
struct KukiShortcuts: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .lime

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddExpenseIntent(),
            phrases: [
                "Anota un gasto en \(.applicationName)",
                "Agrega un gasto en \(.applicationName)",
            ],
            shortTitle: "Registrar gasto",
            systemImageName: "minus.circle.fill"
        )
        AppShortcut(
            intent: AddIncomeIntent(),
            phrases: ["Anota un ingreso en \(.applicationName)", "Registra un ingreso en \(.applicationName)"],
            shortTitle: "Registrar ingreso",
            systemImageName: "plus.circle.fill"
        )
        AppShortcut(
            intent: OpenAddExpenseIntent(),
            phrases: ["Abre \(.applicationName) para anotar"],
            shortTitle: "Abrir Agregar gasto",
            systemImageName: "square.and.pencil"
        )
    }
}
