import Foundation

// Real building names in a preliminary directory; cafes, places and service are demo fixtures.
struct Office: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let cafe: String
    let address: String
    static let samples = [Office(id: "moscow-wtc", name: "Центр международной торговли", cafe: "Тихий угол · демо-кофейня", address: "Москва, Краснопресненская набережная, 12"), Office(id: "moscow-white-square", name: "Белая Площадь", cafe: "На этаже · демо-кофейня", address: "Москва, Лесная, 5")]
}
struct Drink: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let base: Int
    let coffee: Bool
    let available: Bool
    static let menu = [Drink(id: "cappuccino", name: "Капучино", base: 220, coffee: true, available: true), Drink(id: "latte", name: "Латте", base: 240, coffee: true, available: true), Drink(id: "filter", name: "Фильтр", base: 180, coffee: true, available: true), Drink(id: "cocoa", name: "Какао", base: 230, coffee: false, available: true), Drink(id: "matcha", name: "Матча", base: 290, coffee: false, available: false)]
}
struct Options: Codable, Hashable {
    var size = 250
    var milk = "Обычное"
    var syrup = "Без сиропа"
    var temperature = "Горячий"
    var topping = "Без посыпки"
    var sugar = 0
    var shot = false
    var description: String { "\(size) мл · \(milk) · \(syrup) · \(temperature) · \(topping) · сахар: \(sugar)" + (shot ? " · +1 шот" : "") }
    func price(for drink: Drink) throws -> Int {
        guard [250, 350].contains(size), ["Обычное", "Овсяное", "Без молока"].contains(milk), ["Без сиропа", "Ваниль", "Карамель"].contains(syrup), ["Горячий", "Тёплый", "Со льдом"].contains(temperature), ["Без посыпки", "Корица", "Шоколад"].contains(topping), (0...2).contains(sugar), (!shot || drink.coffee), (drink.id != "filter" || milk == "Без молока"), drink.available else { throw DemoError.message("Выбранные настройки недоступны.") }
        return drink.base + (size == 350 ? 50 : 0) + (milk == "Овсяное" ? 50 : 0) + (syrup == "Без сиропа" ? 0 : 30) + (topping == "Корица" ? 20 : topping == "Шоколад" ? 30 : 0) + (shot ? 60 : 0)
    }
}
struct CartItem: Identifiable, Codable, Hashable {
    var id = UUID()
    var drinkID: String
    var options: Options
    var quantity: Int
    var drink: Drink? { Drink.menu.first { $0.id == drinkID } }
    func unitPrice() throws -> Int {
        guard let drink, (1...20).contains(quantity) else { throw DemoError.message("Проверьте напиток и количество.") }
        return try options.price(for: drink)
    }
}
struct Place: Identifiable, Codable, Hashable {
    var id = UUID()
    var officeID: String
    var label = ""
    var room = false
    var floor = ""
    var row = ""
    var seat = ""
    var roomName = ""
    var valid: Bool { guard let number = Int(floor), (1...99).contains(number) else { return false }; return room ? !roomName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty : !row.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !seat.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var description: String { "Этаж \(floor) · " + (room ? "переговорная \(roomName)" : "ряд \(row), место \(seat)") }
}
struct DeliverySlot: Identifiable, Codable, Hashable {
    var id: String
    var start: Date?
    var end: Date?
    var unavailable = false
    func valid(now: Date, noSlots: Bool) -> Bool { !noSlots && !unavailable && (id == "asap" || (start != nil && end != nil && start! > now && end! > start!)) }
    var label: String { guard let start, let end else { return "Как можно скорее · 20–35 минут" }; return "\(start.officeTime()) – \(end.officeTime(includeDate: false))" }
    static func samples(now: Date = Date()) -> [DeliverySlot] {
        let boundary = ceil(now.timeIntervalSince1970 / 900) * 900
        return [DeliverySlot(id: "asap")] + (-1...4).map { offset in
            let start = Date(timeIntervalSince1970: boundary + Double(offset) * 900)
            return DeliverySlot(id: "slot-\(Int(start.timeIntervalSince1970))", start: start, end: start.addingTimeInterval(900), unavailable: offset == 1)
        }
    }
}
enum OrderStatus: String, Codable { case placed, preparing, transit, delivered, blocked, refused
    var title: String { switch self { case .placed: return "Оформлен"; case .preparing: return "Готовится"; case .transit: return "В пути"; case .delivered: return "Доставлен"; case .blocked: return "Место недоступно"; case .refused: return "Сервис отказал" } }
}
struct OrderedItem: Identifiable, Codable, Hashable {
    let id: UUID
    let drinkID: String
    let name: String
    let options: Options
    let quantity: Int
    let unitPrice: Int
}
enum PaymentMethod: String, Codable { case cashOnDelivery }

struct Order: Identifiable, Codable {
    let id: UUID
    let attemptID: UUID
    let created: Date
    let office: Office
    let name: String
    let items: [OrderedItem]
    let place: Place
    let slot: DeliverySlot
    let courierComment: String
    let subtotal: Int
    let delivery: Int
    var expected: Date
    var status = OrderStatus.placed
    var delayed = false
    var refund = ""
    // Optional for orders created with the earlier simulated prepayment.
    var paymentMethod: PaymentMethod? = nil
    var total: Int { subtotal + delivery }
    var isArchived: Bool { status == .delivered || (status == .refused && refund != "Ожидается") }
    var shortID: String { "DEMO-" + id.uuidString.prefix(8) }
}
struct Message: Identifiable, Codable {
    var id = UUID()
    let orderID: UUID?
    let text: String
    let reply: String
}
struct DemoState: Codable {
    var version = 1
    var officeID: String?
    var demoName = ""
    var places: [Place] = []
    var cart: [CartItem] = []
    var placeID: UUID?
    var slot: DeliverySlot?
    var comment = ""
    var attemptID = UUID()
    var orders: [Order] = []
    // Minimal tombstones prevent old checkout attempts from recreating deleted orders.
    var deletedAttempts: [UUID]? = nil
    var messages: [Message] = []
    var noSlots = false
}
enum DemoError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case let .message(text) = self { return text }; return nil }
}


extension Date {
    func officeTime(includeDate: Bool = true) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.timeZone = TimeZone(identifier: "Europe/Moscow")
        formatter.dateStyle = includeDate ? .medium : .none
        formatter.timeStyle = .short
        return formatter.string(from: self)
    }
}
