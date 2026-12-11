import Foundation

/// Ajustes que deben seguir al usuario a otro iPhone, por iCloud (llave-valor).
/// Lo demás (recordatorios, apariencia, permisos) es de cada teléfono.
enum CloudPrefs {
    static let keys = ["paymentMethodsV2", Store.noSpendKey, "customCategories", "hiddenCategories", CategoryLimit.key, "currency", "pet", "startBalance", "startBalanceAt", PaymentMethod.mainKey]
    private static let cloud = NSUbiquitousKeyValueStore.default
    private static var d: UserDefaults { Store.defaults }

    /// Al abrir: lo de iCloud gana (puede venir de otro iPhone); lo que solo está aquí se sube.
    static func start() {
        cloud.synchronize()
        for k in keys {
            if let v = cloud.object(forKey: k) { d.set(v, forKey: k) } else if let v = d.object(forKey: k) { cloud.set(v, forKey: k) }
        }
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main) { n in
            let changed = n.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? keys
            // Si iCloud no trae nada (otra cuenta, recién borrado) no se pisa lo local con vacío
            for k in changed where keys.contains(k) { if let v = cloud.object(forKey: k) { d.set(v, forKey: k) } }
        }
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: d, queue: .main) { _ in push() }
    }

    /// Sube lo que cambió en este iPhone.
    static func push() {
        for k in keys {
            let v = d.object(forKey: k)
            guard (v as? NSObject) != (cloud.object(forKey: k) as? NSObject) else { continue }
            if let v { cloud.set(v, forKey: k) } else { cloud.removeObject(forKey: k) }
        }
    }
}
