import XCTest
@testable import CoffeeToDesk

@MainActor final class DemoStoreTests: XCTestCase {
    func ready() -> DemoStore {
        let store = DemoStore(file: nil)
        store.selectOffice(Office.samples[0])
        store.update { s in
            s.demoName = "Демо"
            s.cart = [CartItem(drinkID: "cappuccino", options: Options(size: 350, milk: "Овсяное", syrup: "Ваниль", temperature: "Со льдом", topping: "Шоколад", sugar: 2, shot: true), quantity: 2)]
            s.placeID = s.places[0].id
            s.slot = DeliverySlot(id: "asap")
            s.comment = "Не стучите"
        }
        return store
    }
    func testPriceAndSnapshot() throws {
        let store = ready()
        XCTAssertEqual(store.total, 920)
        let id = try store.createOrder(attempt: store.state.attemptID, fail: false)
        let before = try XCTUnwrap(store.state.orders.first)
        XCTAssertEqual(before.total, 920)
        XCTAssertEqual(before.paymentMethod, .cashOnDelivery)
        XCTAssertEqual(before.courierComment, "Не стучите")
        store.update { $0.places[0].seat = "99"; $0.demoName = "Другой"; $0.comment = "Новый" }
        XCTAssertEqual(store.state.orders.first?.id, id)
        XCTAssertEqual(store.state.orders.first?.place.seat, "12")
        XCTAssertEqual(store.state.orders.first?.name, "Демо")
        XCTAssertEqual(store.state.orders.first?.courierComment, "Не стучите")
    }
    func testOrderFailureAndIdempotency() throws {
        let store = ready(), attempt = store.state.attemptID
        XCTAssertThrowsError(try store.createOrder(attempt: attempt, fail: true))
        XCTAssertEqual(store.state.cart.count, 1)
        XCTAssertEqual(store.state.comment, "Не стучите")
        let first = try store.createOrder(attempt: attempt, fail: false)
        XCTAssertEqual(try store.createOrder(attempt: attempt, fail: false), first)
        XCTAssertEqual(store.state.orders.count, 1)
    }
    func testInvalidCheckoutAndNoPhone() throws {
        let store = ready()
        store.update { $0.comment = String(repeating: "я", count: 501) }
        XCTAssertThrowsError(try store.createOrder(attempt: store.state.attemptID, fail: false))
        store.update { $0.comment = ""; $0.noSlots = true }
        XCTAssertThrowsError(try store.createOrder(attempt: store.state.attemptID, fail: false))
        store.update { $0.noSlots = false; $0.placeID = nil }
        XCTAssertThrowsError(try store.createOrder(attempt: store.state.attemptID, fail: false))
        let encoded = String(data: try JSONEncoder().encode(store.state), encoding: .utf8)!
        XCTAssertFalse(encoded.contains("phone"))
    }
    func testPastAndUnavailableSlots() {
        let now = Date()
        XCTAssertFalse(DeliverySlot(id: "old", start: now.addingTimeInterval(-60), end: now.addingTimeInterval(60)).valid(now: now, noSlots: false))
        XCTAssertFalse(DeliverySlot(id: "full", start: now.addingTimeInterval(60), end: now.addingTimeInterval(120), unavailable: true).valid(now: now, noSlots: false))
    }
    func testCocoaRejectsEspresso() {
        var options = Options(); options.shot = true
        XCTAssertThrowsError(try options.price(for: Drink.menu.first { $0.id == "cocoa" }!))
    }
    func testRepeatAndOfficeSwitch() throws {
        let store = ready()
        _ = try store.createOrder(attempt: store.state.attemptID, fail: false)
        let original = try XCTUnwrap(store.state.orders.first)
        store.repeatOrder(original)
        XCTAssertEqual(store.total, 920)
        XCTAssertNil(store.state.placeID)
        XCTAssertNil(store.state.slot)
        XCTAssertEqual(store.state.comment, "")
        store.selectOffice(Office.samples[1])
        XCTAssertTrue(store.state.cart.isEmpty)
        XCTAssertEqual(store.state.orders.first?.office.id, Office.samples[0].id)
        store.repeatOrder(original)
        XCTAssertNotNil(store.error)
        XCTAssertTrue(store.state.cart.isEmpty)
    }
    func testCashOrderRefusalDoesNotRefund() throws {
        let store = ready(); let id = try store.createOrder(attempt: store.state.attemptID, fail: false)
        let expected = store.state.orders[0].expected
        store.simulate(id, action: "delay")
        XCTAssertEqual(store.state.orders[0].expected.timeIntervalSince(expected), 900)
        store.simulate(id, action: "blocked"); store.advance(id)
        XCTAssertEqual(store.state.orders[0].status, .blocked)
        store.simulate(id, action: "refused")
        XCTAssertEqual(store.state.orders[0].refund, "")
        store.simulate(id, action: "refund")
        XCTAssertEqual(store.state.orders[0].refund, "")
        XCTAssertEqual(store.state.orders[0].total, 920)
    }
    func testPersistenceAndReset() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("state.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let store = DemoStore(file: file)
        store.selectOffice(Office.samples[0]); store.update { $0.demoName = "Тест"; $0.comment = "Демо" }
        let restored = DemoStore(file: file)
        XCTAssertEqual(restored.state.demoName, "Тест")
        XCTAssertEqual(restored.state.comment, "Демо")
        restored.reset()
        XCTAssertNil(DemoStore(file: file).state.officeID)
    }
    func testFilterRejectsAllMilkAndKeepsCoffeeShot() throws {
        let filter = try XCTUnwrap(Drink.menu.first { $0.id == "filter" })
        for milk in ["Обычное", "Овсяное"] {
            var options = Options(); options.milk = milk
            XCTAssertThrowsError(try options.price(for: filter))
        }
        var options = Options(); options.milk = "Без молока"
        XCTAssertEqual(try options.price(for: filter), 180)
        options.shot = true
        XCTAssertEqual(try options.price(for: filter), 240)
    }
    func testASAPSnapshotHasAbsoluteWindowAndSurvivesDelayAndSerialization() throws {
        let store = ready()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let id = try store.createOrder(attempt: store.state.attemptID, fail: false, now: now)
        let original = try XCTUnwrap(store.state.orders.first)
        XCTAssertEqual(original.slot.start, now.addingTimeInterval(20 * 60))
        XCTAssertEqual(original.slot.end, now.addingTimeInterval(35 * 60))
        XCTAssertEqual(original.expected, original.slot.end)
        store.simulate(id, action: "delay")
        XCTAssertEqual(store.state.orders[0].slot, original.slot)
        XCTAssertEqual(store.state.orders[0].expected, now.addingTimeInterval(50 * 60))
        let restored = try JSONDecoder().decode(DemoState.self, from: JSONEncoder().encode(store.state))
        XCTAssertEqual(restored.orders[0].slot, original.slot)
        XCTAssertEqual(restored.orders[0].paymentMethod, .cashOnDelivery)
    }

    func testLegacyOrderWithoutPaymentMethodDecodes() throws {
        let store = ready()
        _ = try store.createOrder(attempt: store.state.attemptID)
        let order = try XCTUnwrap(store.state.orders.first)
        let encoded = try JSONEncoder().encode(order)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "paymentMethod")
        let legacy = try JSONDecoder().decode(Order.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(legacy.paymentMethod)
        XCTAssertEqual(legacy.id, order.id)
        XCTAssertEqual(legacy.total, order.total)
    }

    func testDeleteArchivedOrderOnlyAndPreventReplay() throws {
        let store = ready()
        let attempt = store.state.attemptID
        let id = try store.createOrder(attempt: attempt)
        store.deleteArchivedOrder(id)
        XCTAssertNotNil(store.error)
        XCTAssertEqual(store.state.orders.count, 1)
        store.send("Тестовое сообщение", orderID: id)
        store.advance(id); store.advance(id); store.advance(id)
        XCTAssertTrue(store.state.orders[0].isArchived)
        store.deleteArchivedOrder(id)
        XCTAssertNil(store.error)
        XCTAssertTrue(store.state.orders.isEmpty)
        XCTAssertTrue(store.state.messages.isEmpty)
        XCTAssertThrowsError(try store.createOrder(attempt: attempt))
        let restored = try JSONDecoder().decode(DemoState.self, from: JSONEncoder().encode(store.state))
        XCTAssertEqual(restored.deletedAttempts, [attempt])
    }

}
