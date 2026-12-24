package ru.coffeetodesk.demo

import kotlinx.serialization.Serializable
import java.util.UUID

fun newId(): String = UUID.randomUUID().toString()
@Serializable data class Office(val id: String, val name: String, val cafe: String)
@Serializable data class Drink(val id: String, val name: String, val price: Int, val coffee: Boolean = true, val milk: Boolean = true, val available: Boolean = true)
object Fixtures {
    // Buildings are real; cafés, menus and delivery availability are fictional demo data.
    val offices = listOf(Office("moscow-wtc", "Центр международной торговли · Краснопресненская набережная, 12", "Тихий угол · демо-кофейня"), Office("moscow-white-square", "Белая Площадь · Лесная, 5", "На этаже · демо-кофейня"))
    val menu = listOf(Drink("cappuccino", "Капучино", 220), Drink("latte", "Латте", 240), Drink("filter", "Фильтр-кофе", 180, milk = false), Drink("cocoa", "Какао", 230, coffee = false), Drink("matcha", "Матча · закончилась", 290, coffee = false, available = false))
}
@Serializable data class Item(
    val id: String = newId(), val drinkId: String, val size: Int = 250, val milk: String = "Обычное",
    val syrup: String = "Без сиропа", val temperature: String = "Горячий", val topping: String = "Без посыпки",
    val sugar: Int = 0, val shot: Boolean = false, val qty: Int = 1
) {
    fun drink(): Drink = Fixtures.menu.first { it.id == drinkId }
    fun unitPrice(): Int {
        val d = drink()
        require(d.available && size in listOf(250, 350) && qty in 1..20) { "Проверьте наличие, объём и количество" }
        require(milk in (if (d.milk) listOf("Обычное", "Овсяное") else listOf("Без молока"))) { "Молоко недоступно" }
        require(syrup in listOf("Без сиропа", "Ваниль", "Карамель") && temperature in listOf("Горячий", "Тёплый", "Со льдом")) { "Недопустимые настройки" }
        require(topping in listOf("Без посыпки", "Корица", "Шоколад") && sugar in 0..2 && (!shot || d.coffee)) { "Шот доступен только для кофе" }
        return d.price + (if (size == 350) 50 else 0) + (if (milk == "Овсяное") 50 else 0) + (if (syrup != "Без сиропа") 30 else 0) + when (topping) { "Корица" -> 20; "Шоколад" -> 30; else -> 0 } + (if (shot) 60 else 0)
    }
    fun description() = "$size мл · $milk · $syrup · $temperature · $topping · сахар $sugar" + if (shot) " · +шот" else ""
}
@Serializable data class Place(val id: String = newId(), val officeId: String, val floor: String, val row: String = "", val seat: String = "", val room: String = "", val isRoom: Boolean = false) {
    fun valid(): Boolean {
        val number = floor.toIntOrNull() ?: return false
        return number in 1..99 && (if (isRoom) room.trim().isNotEmpty() else row.trim().isNotEmpty() && seat.trim().isNotEmpty())
    }
    fun label() = "$floor этаж · " + if (isRoom) "переговорная $room" else "ряд $row · место $seat"
}
@Serializable data class Slot(val start: Long, val end: Long, val full: Boolean = false, val asap: Boolean = false) {
    fun valid(now: Long) = !full && (asap || (start > now && end > start))
}
fun slots(now: Long): List<Slot> {
    val base = (now / 900000 + 1) * 900000
    return listOf(Slot(now + 20 * 60000, now + 35 * 60000, asap = true)) + listOf(-2, 2, 3, 4, 5).mapIndexed { index, offset -> Slot(base + offset * 900000, base + (offset + 1) * 900000, full = index == 2) }
}
@Serializable data class OrderedItem(val options: Item, val name: String, val unitPrice: Int)
@Serializable data class Order(
    val id: String, val attemptId: String, val name: String, val office: Office, val place: Place, val items: List<OrderedItem>,
    val subtotal: Int, val fee: Int = 40, val comment: String, val slot: Slot, val expected: Slot = slot,
    val status: String = "Оформлен", val refund: String = "", val photo: Boolean = false, val reason: String = ""
) { val total: Int get() = subtotal + fee }
@Serializable data class Message(val orderId: String, val text: String, val answer: String)
@Serializable data class DemoState(
    val version: Int = 1, val officeId: String? = null, val name: String = "", val demoMode: Boolean = false,
    val cart: List<Item> = emptyList(), val places: List<Place> = emptyList(), val placeId: String? = null,
    val slot: Slot? = null, val comment: String = "", val attemptId: String = newId(),
    val orders: List<Order> = emptyList(), val messages: List<Message> = emptyList(), val noSlots: Boolean = false
) {
    fun office() = Fixtures.offices.find { it.id == officeId }
    fun place() = places.find { it.id == placeId && it.officeId == officeId }
    fun subtotal() = cart.sumOf { it.unitPrice() * it.qty }
    fun total() = subtotal() + if (cart.isEmpty()) 0 else 40
    fun selectOffice(id: String): DemoState {
        require(Fixtures.offices.any { it.id == id })
        if (officeId == id) return this
        return copy(officeId = id, cart = emptyList(), placeId = null, slot = null, comment = "", attemptId = newId())
    }
    fun savePlace(place: Place): DemoState {
        require(place.officeId == officeId && place.valid()) { "Заполните место полностью" }
        return copy(places = places.filterNot { it.id == place.id } + place, placeId = place.id)
    }
    fun pay(fail: Boolean, now: Long, attempt: String = attemptId): Pair<DemoState, Order> {
        orders.find { it.attemptId == attempt }?.let { return this to it }
        require(attempt == attemptId) { "Черновик изменился" }
        require(demoMode && name.trim().length in 2..40) { "Укажите демо-имя" }
        val office = requireNotNull(office()) { "Выберите офис" }
        require(cart.isNotEmpty()) { "Корзина пуста" }
        val place = requireNotNull(place()) { "Выберите место" }
        require(place.valid()) { "Заполните место" }
        val chosenSlot = requireNotNull(slot) { "Выберите время" }
        require(!noSlots && chosenSlot.valid(now)) { "Интервал больше недоступен" }
        require(comment.length <= 500) { "Комментарий до 500 символов" }
        val sum = subtotal() // validates options before payment
        require(!fail) { "Демо-оплата не прошла. Корзина сохранена, повторите попытку." }
        val delivery = if (chosenSlot.asap) Slot(now + 20 * 60000, now + 35 * 60000, asap = true) else chosenSlot
        val order = Order("DEMO-${attempt.take(8).uppercase()}", attempt, name.trim(), office.copy(), place.copy(), cart.map { OrderedItem(it.copy(), it.drink().name, it.unitPrice()) }, sum, comment = comment.trim(), slot = delivery)
        return copy(orders = listOf(order) + orders, cart = emptyList(), slot = null, comment = "", attemptId = newId()) to order
    }
    fun repeat(order: Order): DemoState {
        require(office() != null) { "Выберите офис для нового заказа" }
        val items = order.items.map { it.options.copy(id = newId()) }
        require(items.isNotEmpty()); items.forEach { it.unitPrice() }
        return copy(cart = items, placeId = null, slot = null, comment = "", attemptId = newId())
    }
    fun updateOrder(id: String, action: String): DemoState {
        val old = orders.first { it.id == id }
        val next = when (action) {
            "refund" -> { require(old.status == "Отменён сервисом" && old.refund == "Ожидается"); old.copy(refund = "Выполнен") }
            else -> {
                require(old.status !in listOf("Доставлен", "Отменён сервисом")) { "Заказ завершён" }
                when (action) {
                    "delay" -> old.copy(expected = old.expected.copy(start = old.expected.start + 900000, end = old.expected.end + 900000), reason = "Демонстрационная задержка на 15 минут")
                    "blocked" -> old.copy(status = "Место недоступно", reason = "Демонстрация: к месту нельзя пройти")
                    "refuse" -> old.copy(status = "Отменён сервисом", refund = "Ожидается", reason = "Демо: нет свободного исполнителя")
                    "next" -> when (old.status) {
                        "Оформлен" -> old.copy(status = "Готовится")
                        "Готовится" -> old.copy(status = "В пути")
                        "В пути" -> old.copy(status = "Доставлен", photo = true, reason = "")
                        else -> error("Сначала решите проблему с местом через поддержку")
                    }
                    else -> error("Неизвестный сценарий")
                }
            }
        }
        return copy(orders = orders.map { if (it.id == id) next else it })
    }
    fun send(orderId: String, text: String): DemoState {
        require(text.trim().isNotEmpty() && text.length <= 1000)
        require(orderId.isEmpty() || orders.any { it.id == orderId })
        val answer = "Имитация ответа оператора. ${if (orderId.isEmpty()) "Общий вопрос" else "Заказ $orderId"}: обращение сохранено только на устройстве. После оплаты нельзя самостоятельно отменить заказ или изменить место; чат не обходит это правило."
        return copy(messages = messages + Message(orderId, text.trim(), answer))
    }
}
