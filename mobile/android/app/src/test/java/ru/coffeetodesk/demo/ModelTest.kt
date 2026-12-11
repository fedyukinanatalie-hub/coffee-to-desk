package ru.coffeetodesk.demo

import org.junit.Assert.*
import org.junit.Test
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

class ModelTest {
    private val now = 1800000000000L
    private fun ready(): DemoState {
        val office = Fixtures.offices.first().id
        val place = Place(officeId = office, floor = "7", row = "Б", seat = "12")
        return DemoState(officeId = office, name = "Саша", demoMode = true,
            cart = listOf(Item(drinkId = "cappuccino", size = 350, milk = "Овсяное", syrup = "Ваниль", topping = "Шоколад", shot = true, qty = 2)),
            places = listOf(place), placeId = place.id, slot = Slot(now + 600000, now + 1500000), comment = "Оставьте на столе")
    }
    private fun rejected(block: () -> Unit) { try { block(); fail("Expected validation rejection") } catch (_: IllegalArgumentException) {} }
    @Test fun optionsAndTotal() { assertEquals(440, ready().cart.first().unitPrice()); assertEquals(920, ready().total()) }
    @Test fun invalidSettingsAndNonCoffeeShot() {
        rejected { Item(drinkId = "cocoa", shot = true).unitPrice() }
        rejected { Item(drinkId = "cappuccino", qty = 0).unitPrice() }
        rejected { Item(drinkId = "cappuccino", milk = "Кокосовое").unitPrice() }
        rejected { Item(drinkId = "matcha").unitPrice() }
    }
    @Test fun checkoutGuards() {
        listOf(ready().copy(cart = emptyList()), ready().copy(placeId = null), ready().copy(name = ""), ready().copy(demoMode = false), ready().copy(officeId = null), ready().copy(comment = "x".repeat(501)), ready().copy(noSlots = true), ready().copy(slot = Slot(now - 1, now + 1000)), ready().copy(slot = Slot(now + 1000, now + 2000, full = true))).forEach { state -> rejected { state.pay(false, now) } }
    }
    @Test fun paymentRetryAndDoubleClick() {
        val state = ready()
        rejected { state.pay(true, now) }
        assertEquals(2, state.cart.first().qty)
        val (paid, order) = state.pay(false, now)
        val again = paid.pay(false, now, state.attemptId)
        assertEquals(order.id, again.second.id)
        assertEquals(1, again.first.orders.size)
        assertTrue(paid.cart.isEmpty())
    }
    @Test fun snapshotAndPersistence() {
        val (paid, order) = ready().pay(false, now)
        val edited = paid.savePlace(paid.places.first().copy(seat = "99"))
        val restored = Json.decodeFromString<DemoState>(Json.encodeToString(edited))
        assertEquals("12", restored.orders.first().place.seat)
        assertEquals("Оставьте на столе", restored.orders.first().comment)
        assertEquals(order, restored.orders.first())
    }
    @Test fun officeChangeAndRepeatAreNewDrafts() {
        val (paid, order) = ready().pay(false, now)
        val repeated = paid.repeat(order)
        assertEquals(920, repeated.total()); assertNull(repeated.placeId); assertNull(repeated.slot); assertEquals("", repeated.comment)
        assertNotEquals(paid.attemptId, repeated.attemptId)
        val switched = repeated.selectOffice(Fixtures.offices.last().id)
        assertTrue(switched.cart.isEmpty()); assertNull(switched.placeId); assertNull(switched.slot)
        assertEquals(order, switched.orders.first())
        rejected { switched.repeat(order) }
    }
    @Test fun deliveryPhotoAndFailureRefund() {
        val (paid, order) = ready().pay(false, now)
        var delivered = paid
        repeat(3) { delivered = delivered.updateOrder(order.id, "next") }
        assertEquals("Доставлен", delivered.orders.first().status); assertTrue(delivered.orders.first().photo)
        val delayed = paid.updateOrder(order.id, "delay")
        assertEquals(order.slot.end + 900000, delayed.orders.first().expected.end)
        val blocked = delayed.updateOrder(order.id, "blocked")
        assertFalse(blocked.orders.first().photo)
        val refund = blocked.updateOrder(order.id, "refuse").updateOrder(order.id, "refund")
        assertEquals("Выполнен", refund.orders.first().refund); assertEquals(920, refund.orders.first().total)
    }
    @Test fun supportKeepsOrderContext() {
        val (paid, order) = ready().pay(false, now)
        val message = paid.send(order.id, "Кофе не найден").messages.single()
        assertEquals(order.id, message.orderId); assertTrue(message.answer.contains("нельзя самостоятельно"))
    }
}
