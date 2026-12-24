import Foundation
import Combine

@MainActor final class DemoStore: ObservableObject {
    @Published private(set) var state: DemoState
    @Published var error: String?
    private let file: URL?
    init(file: URL? = DemoStore.defaultFile) {
        self.file = file
        if let file, FileManager.default.fileExists(atPath: file.path) {
            do {
                let loaded = try JSONDecoder().decode(DemoState.self, from: Data(contentsOf: file))
                guard loaded.version == 1 else { throw DemoError.message("Неподдерживаемая версия демо-данных.") }
                state = loaded
            } catch { state = DemoState(); self.error = "Демо-данные не прочитаны. Исходный файл сохранён до следующего действия. \(error.localizedDescription)" }
        } else { state = DemoState() }
    }
    nonisolated static var defaultFile: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("CoffeeToDesk/demo.json") }
    var office: Office? { Office.samples.first { $0.id == state.officeID } }
    var places: [Place] { state.places.filter { $0.officeID == state.officeID } }
    var selectedPlace: Place? { places.first { $0.id == state.placeID } }
    var total: Int { (try? Self.subtotal(state.cart)).map { $0 + (state.cart.isEmpty ? 0 : 40) } ?? 0 }
    static func subtotal(_ items: [CartItem]) throws -> Int { try items.reduce(0) { try $0 + $1.unitPrice() * $1.quantity } }
    private func persist(_ next: DemoState) throws {
        if let file {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtection])
        }
        state = next
    }
    func update(_ body: (inout DemoState) throws -> Void) {
        do { var next = state; try body(&next); try persist(next); error = nil } catch { self.error = error.localizedDescription }
    }
    func selectOffice(_ office: Office) {
        update { s in
            guard s.officeID != office.id else { return }
            s.officeID = office.id; s.cart = []; s.placeID = nil; s.slot = nil; s.comment = ""; s.attemptID = UUID()
            if !s.places.contains(where: { $0.officeID == office.id }) {
                s.places.append(Place(officeID: office.id, label: "Мой стол", floor: "7", row: "Б", seat: "12"))
                s.places.append(Place(officeID: office.id, label: "Переговорная", room: true, floor: "5", roomName: "Орбита"))
            }
        }
    }
    func add(_ item: CartItem) { update { s in guard s.officeID != nil else { throw DemoError.message("Сначала выберите офис.") }; _ = try item.unitPrice(); s.cart.append(item) } }
    func savePlace(_ place: Place) { update { s in
        guard place.valid, place.officeID == s.officeID else { throw DemoError.message("Заполните место в выбранном офисе.") }
        if let i = s.places.firstIndex(where: { $0.id == place.id }) { s.places[i] = place } else { s.places.append(place) }
        s.placeID = place.id
    } }
    func checkoutError(now: Date = Date()) -> String? {
        if state.cart.isEmpty { return "Добавьте напиток." }
        if state.demoName.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 { return "Укажите имя или продолжите как гость." }
        if office == nil || selectedPlace?.valid != true { return "Выберите и заполните место доставки." }
        if state.slot?.valid(now: now, noSlots: state.noSlots) != true { return "Выберите доступное будущее время доставки." }
        if state.comment.count > 500 { return "Комментарий не должен превышать 500 символов." }
        do { _ = try Self.subtotal(state.cart) } catch { return error.localizedDescription }
        return nil
    }
    // Same attempt returns the existing snapshot, including after app relaunch.
    func createOrder(attempt: UUID, fail: Bool = false, now: Date = Date()) throws -> UUID {
        if let existing = state.orders.first(where: { $0.attemptID == attempt }) { return existing.id }
        guard state.deletedAttempts?.contains(attempt) != true else { throw DemoError.message("Этот заказ уже удалён из истории.") }
        guard attempt == state.attemptID else { throw DemoError.message("Черновик изменился. Проверьте заказ ещё раз.") }
        if let error = checkoutError(now: now) { throw DemoError.message(error) }
        guard !fail else { throw DemoError.message("Не удалось оформить заказ. Корзина сохранена, попробуйте ещё раз.") }
        guard let office, let place = selectedPlace, let slot = state.slot else { throw DemoError.message("Заполните заказ.") }
        let items = try state.cart.map { item -> OrderedItem in
            guard let drink = item.drink else { throw DemoError.message("Напиток недоступен.") }
            return OrderedItem(id: item.id, drinkID: item.drinkID, name: drink.name, options: item.options, quantity: item.quantity, unitPrice: try item.unitPrice())
        }
        // Freeze an absolute delivery window: later delays only change expected, not this snapshot.
        let deliverySlot = slot.id == "asap"
            ? DeliverySlot(id: "asap", start: now.addingTimeInterval(20 * 60), end: now.addingTimeInterval(35 * 60))
            : slot
        let order = Order(id: UUID(), attemptID: attempt, created: now, office: office, name: state.demoName, items: items, place: place, slot: deliverySlot, courierComment: state.comment.trimmingCharacters(in: .whitespacesAndNewlines), subtotal: try Self.subtotal(state.cart), delivery: 40, expected: deliverySlot.end ?? now.addingTimeInterval(35 * 60), paymentMethod: .cashOnDelivery)
        var next = state; next.orders.insert(order, at: 0); next.cart = []; next.comment = ""; next.slot = nil; next.attemptID = UUID()
        try persist(next)
        return order.id
    }
    func advance(_ id: UUID) { update { s in
        guard let i = s.orders.firstIndex(where: { $0.id == id }) else { return }
        switch s.orders[i].status { case .placed: s.orders[i].status = .preparing; case .preparing: s.orders[i].status = .transit; case .transit: s.orders[i].status = .delivered; default: break }
    } }
    func simulate(_ id: UUID, action: String) { update { s in
        guard let i = s.orders.firstIndex(where: { $0.id == id }) else { return }
        if action == "refund", s.orders[i].status == .refused, s.orders[i].paymentMethod == nil { s.orders[i].refund = "Выполнен"; return }
        guard ![OrderStatus.delivered, .refused].contains(s.orders[i].status) else { return }
        switch action {
        case "delay": s.orders[i].expected = s.orders[i].expected.addingTimeInterval(900); s.orders[i].delayed = true
        case "blocked": s.orders[i].status = .blocked
        case "refused": s.orders[i].status = .refused; s.orders[i].refund = s.orders[i].paymentMethod == .cashOnDelivery ? "" : "Ожидается"
        default: break
        }
    } }
    func deleteArchivedOrder(_ id: UUID) { update { s in
        guard let order = s.orders.first(where: { $0.id == id }), order.isArchived else {
            throw DemoError.message("Удалить можно только завершённый заказ.")
        }
        var attempts = s.deletedAttempts ?? []
        if !attempts.contains(order.attemptID) { attempts.append(order.attemptID) }
        s.deletedAttempts = attempts
        s.orders.removeAll { $0.id == id }
        s.messages.removeAll { $0.orderID == id }
    } }
    func repeatOrder(_ order: Order) { update { s in
        guard order.office.id == s.officeID else { throw DemoError.message("Выберите офис исходного заказа, чтобы повторить его.") }
        let cart = try order.items.map { old -> CartItem in
            let item = CartItem(drinkID: old.drinkID, options: old.options, quantity: old.quantity); _ = try item.unitPrice(); return item
        }
        s.cart = cart; s.placeID = nil; s.slot = nil; s.comment = ""; s.attemptID = UUID()
    } }
    func send(_ text: String, orderID: UUID?) { update { s in
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 1000 else { throw DemoError.message("Введите сообщение до 1000 символов.") }
        let context = orderID.flatMap { id in s.orders.first { $0.id == id }?.shortID } ?? "Общий вопрос"
        s.messages.append(Message(orderID: orderID, text: text, reply: "Имитация ответа оператора. \(context): обращение сохранено только на устройстве. После оформления нельзя самостоятельно отменить заказ или изменить место. Этот чат не обходит ограничения. Реальный оператор сообщение не получает."))
    } }
    func reset() { do { try persist(DemoState()) } catch { self.error = error.localizedDescription } }
}
