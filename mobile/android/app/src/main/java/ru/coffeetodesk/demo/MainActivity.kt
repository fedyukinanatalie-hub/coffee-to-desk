package ru.coffeetodesk.demo

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val store = DemoStore(this)
        setContent {
            MaterialTheme(colorScheme = lightColorScheme(primary = Color(0xFF705900), onPrimary = Color.White, primaryContainer = Color(0xFFFFDF53), onPrimaryContainer = Color(0xFF252521), background = Color(0xFFFFFDF4), surface = Color(0xFFFFFDF4))) {
                CoffeeApp(store)
            }
        }
    }
}
private fun rub(value: Int) = "$value ₽"
private fun period(slot: Slot): String {
    val format = DateTimeFormatter.ofPattern("dd.MM HH:mm").withZone(ZoneId.of("Europe/Moscow"))
    return "${format.format(Instant.ofEpochMilli(slot.start))}–${DateTimeFormatter.ofPattern("HH:mm").withZone(ZoneId.of("Europe/Moscow")).format(Instant.ofEpochMilli(slot.end))} МСК"
}
@Composable private fun Title(text: String) { Text(text, style = MaterialTheme.typography.headlineSmall) }
@Composable private fun Note(text: String) { Text(text, style = MaterialTheme.typography.bodyMedium) }
@Composable private fun Action(text: String, enabled: Boolean = true, onClick: () -> Unit) {
    Button(onClick = onClick, enabled = enabled, modifier = Modifier.fillMaxWidth(), colors = ButtonDefaults.buttonColors(containerColor = Color(0xFFFFDF53), contentColor = Color(0xFF252521))) { Text(text) }
}
@Composable private fun Field(label: String, value: String, max: Int, onValue: (String) -> Unit) {
    OutlinedTextField(value, { if (it.length <= max) onValue(it) }, label = { Text(label) }, modifier = Modifier.fillMaxWidth(), supportingText = { if (max == 500) Text("${value.length}/500 · не пишите персональные данные") })
}
@Composable private fun Choices(label: String, choices: List<String>, selected: String, onChoose: (String) -> Unit) {
    Text(label, style = MaterialTheme.typography.titleMedium)
    choices.forEach { option -> OutlinedButton(onClick = { onChoose(option) }, modifier = Modifier.fillMaxWidth()) { Text((if (option == selected) "✓ " else "") + option.ifEmpty { "Общий вопрос" }) } }
}
@Composable private fun DrinkPhoto(id: String) {
    val resource = when (id) { "cappuccino" -> R.drawable.cappuccino; "latte" -> R.drawable.latte; "filter" -> R.drawable.filter; else -> R.drawable.cocoa }
    Image(painterResource(resource), "Фотография напитка для примера", modifier = Modifier.fillMaxWidth().height(170.dp), contentScale = ContentScale.Crop)
}

@Composable fun CoffeeApp(store: DemoStore) {
    val initial = remember { runCatching { store.load() } }
    var state by remember { mutableStateOf(initial.getOrElse { DemoState() }) }
    var error by remember { mutableStateOf(initial.exceptionOrNull()?.let { "Демо-данные повреждены. Откройте настройки и сбросьте их. ${it.message}" } ?: "") }
    var route by rememberSaveable { mutableStateOf(if (state.officeId == null) "office" else "menu") }
    var selectedDrink by rememberSaveable { mutableStateOf("cappuccino") }
    var activeOrderId by rememberSaveable { mutableStateOf(state.orders.firstOrNull()?.id ?: "") }
    var supportId by rememberSaveable { mutableStateOf("") }
    var editPlaceId by rememberSaveable { mutableStateOf("") }
    var pendingOffice by remember { mutableStateOf<Office?>(null) }
    var pendingRepeat by remember { mutableStateOf<Order?>(null) }
    var reset by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    fun save(next: DemoState) { store.save(next); state = next }
    fun attempt(block: () -> Unit) { try { error = ""; block() } catch (e: Exception) { error = e.message ?: "Ошибка демонстрации" } }
    fun go(page: String) { error = ""; route = page }
    fun repeat(order: Order) { attempt { save(state.repeat(order)); go("cart") } }
    fun openOrder(order: Order) { activeOrderId = order.id; go("order") }
    BackHandler(enabled = route !in listOf("menu", "office")) { go(if (state.officeId == null) "office" else "menu") }
    Scaffold(
        topBar = { Surface { Column(Modifier.fillMaxWidth().statusBarsPadding().padding(16.dp)) {
            Text("кофе до столика", style = MaterialTheme.typography.titleLarge)
            Text("Демонстрация · без реальных операций", style = MaterialTheme.typography.labelMedium)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                TextButton(onClick = { go("office") }, modifier = Modifier.weight(1f)) { Text(state.office()?.name ?: "Выбрать офис") }
                TextButton(onClick = { supportId = activeOrderId; go("support") }) { Text("Помощь") }
            }
        } } },
        bottomBar = { NavigationBar {
            listOf("menu" to "Меню", "cart" to "Корзина", "orders" to "Заказы", "settings" to "Профиль").forEach { (page, label) ->
                NavigationBarItem(selected = route == page, onClick = { go(if (state.officeId == null && page != "settings") "office" else page) }, icon = { Text(when(page) { "menu" -> "☕"; "cart" -> state.cart.sumOf { it.qty }.toString(); "orders" -> "≡"; else -> "○" }) }, label = { Text(label) })
            }
        } }
    ) { padding ->
        Column(Modifier.padding(padding).fillMaxSize().imePadding().verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            if (error.isNotEmpty()) { Card(colors = CardDefaults.cardColors(containerColor = Color(0xFFFFE6DF))) { Text(error, Modifier.padding(16.dp)) } }
            when (route) {
                "office" -> {
                    Title("Где вы работаете?")
                    Note("Выберите офис перед первым заказом. Названия и адреса московских БЦ реальные. Кофейни, меню и доступность доставки вымышлены и не подтверждены. Это предварительный каталог для демонстрации.")
                    Fixtures.offices.forEach { office ->
                        Action("${office.name}\n${office.cafe}") {
                            if (state.officeId != null && state.officeId != office.id) pendingOffice = office
                            else attempt { save(state.selectOffice(office.id)); go("menu") }
                        }
                    }
                }
                "menu" -> {
                    Title(state.office()?.cafe ?: "Меню")
                    Note("Демо-цены. Фотографии иллюстрируют напитки. Доставка 40 ₽.")
                    state.orders.firstOrNull { it.office.id == state.officeId }?.let { last -> Action("Повторить последний заказ") { if (state.cart.isEmpty()) repeat(last) else pendingRepeat = last } }
                    Fixtures.menu.forEach { drink ->
                        Card { Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            if (drink.available) DrinkPhoto(drink.id)
                            Text(drink.name, style = MaterialTheme.typography.titleLarge)
                            Text("от ${rub(drink.price)}")
                            Action(if (drink.available) "Выбрать" else "Недоступен", drink.available) { selectedDrink = drink.id; go("drink") }
                        } }
                    }
                }
                "drink" -> {
                    val d = Fixtures.menu.first { it.id == selectedDrink }
                    var item by remember(selectedDrink) { mutableStateOf(Item(drinkId = d.id, milk = if (d.milk) "Обычное" else "Без молока")) }
                    Title(d.name); DrinkPhoto(d.id)
                    Choices("Объём", listOf("250", "350"), item.size.toString()) { item = item.copy(size = it.toInt()) }
                    if (d.milk) Choices("Молоко · овсяное +50 ₽", listOf("Обычное", "Овсяное"), item.milk) { item = item.copy(milk = it) }
                    if (d.milk) Note("Кокосовое молоко временно недоступно")
                    Choices("Сироп · +30 ₽", listOf("Без сиропа", "Ваниль", "Карамель"), item.syrup) { item = item.copy(syrup = it) }
                    Choices("Температура", listOf("Горячий", "Тёплый", "Со льдом"), item.temperature) { item = item.copy(temperature = it) }
                    Choices("Посыпка · корица +20 ₽, шоколад +30 ₽", listOf("Без посыпки", "Корица", "Шоколад"), item.topping) { item = item.copy(topping = it) }
                    Choices("Сахар, порции", listOf("0", "1", "2"), item.sugar.toString()) { item = item.copy(sugar = it.toInt()) }
                    if (d.coffee) Row { Checkbox(item.shot, { item = item.copy(shot = it) }); Text("Дополнительный шот · +60 ₽", Modifier.padding(top = 12.dp)) }
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        OutlinedButton(onClick = { item = item.copy(qty = item.qty - 1) }, enabled = item.qty > 1) { Text("−") }
                        Text("${item.qty}", Modifier.padding(top = 12.dp))
                        OutlinedButton(onClick = { item = item.copy(qty = item.qty + 1) }, enabled = item.qty < 20) { Text("+") }
                    }
                    Action("Добавить · ${rub(item.unitPrice() * item.qty)}") { attempt { save(state.copy(cart = state.cart + item.copy(id = newId()))); go("cart") } }
                }
                "cart" -> {
                    Title("Корзина")
                    if (state.cart.isEmpty()) { Note("Добавьте напиток из меню"); Action("В меню") { go("menu") } }
                    state.cart.forEach { item ->
                        Card { Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text("${item.drink().name} × ${item.qty}", style = MaterialTheme.typography.titleMedium)
                            Note(item.description()); Text(rub(item.unitPrice() * item.qty))
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                OutlinedButton(onClick = { attempt { save(state.copy(cart = state.cart.map { if(it.id == item.id) it.copy(qty = it.qty - 1) else it })) } }, enabled = item.qty > 1) { Text("−") }
                                OutlinedButton(onClick = { attempt { save(state.copy(cart = state.cart.map { if(it.id == item.id) it.copy(qty = it.qty + 1) else it })) } }, enabled = item.qty < 20) { Text("+") }
                                TextButton(onClick = { attempt { save(state.copy(cart = state.cart.filterNot { it.id == item.id })) } }) { Text("Удалить") }
                            }
                        } }
                    }
                    if (state.cart.isNotEmpty()) { Note("Напитки ${rub(state.subtotal())} + доставка 40 ₽"); Title("Итого ${rub(state.total())}") }
                    Action("Оформить", state.cart.isNotEmpty()) { go(if (state.demoMode && state.name.trim().length >= 2) "place" else "profile") }
                }
                "profile" -> {
                    Title("Как к вам обращаться?")
                    Note("Настоящий вход ещё не подключён: нужны регистрация Яндекс OAuth, сервер и настройки оператора персональных данных. Номер телефона не запрашиваем.")
                    Action("Войти через Яндекс · не настроено", false) {}
                    Field("Вымышленное имя", state.name, 40) { attempt { save(state.copy(name = it)) } }
                    Action("Продолжить в демо-режиме", state.name.trim().length >= 2) { attempt { save(state.copy(demoMode = true)); go(if (state.officeId == null) "office" else if (state.cart.isEmpty()) "menu" else "place") } }
                    Note("Это отдельный демонстрационный режим, а не успешная авторизация Яндекса.")
                }
                "place" -> {
                    Title("Куда принести?")
                    state.places.filter { it.officeId == state.officeId }.forEach { place ->
                        Card { Column(Modifier.padding(16.dp)) {
                            Note(place.label())
                            Action(if (state.placeId == place.id) "✓ Выбрано" else "Выбрать") { attempt { save(state.copy(placeId = place.id)) } }
                            TextButton(onClick = { editPlaceId = place.id; go("place-form") }) { Text("Редактировать сохранённое место") }
                        } }
                    }
                    Action("Добавить место") { editPlaceId = ""; go("place-form") }
                    Note("Изменение сохранённого места не затронет прежние заказы.")
                    Action("К выбору времени", state.place()?.valid() == true && state.cart.isNotEmpty()) { go("time") }
                }
                "place-form" -> {
                    val old = state.places.find { it.id == editPlaceId }
                    var floor by rememberSaveable(editPlaceId) { mutableStateOf(old?.floor ?: "") }
                    var row by rememberSaveable(editPlaceId) { mutableStateOf(old?.row ?: "") }
                    var seat by rememberSaveable(editPlaceId) { mutableStateOf(old?.seat ?: "") }
                    var room by rememberSaveable(editPlaceId) { mutableStateOf(old?.room ?: "") }
                    var isRoom by rememberSaveable(editPlaceId) { mutableStateOf(old?.isRoom ?: false) }
                    Title(if(old == null) "Новое место" else "Изменить место")
                    Choices("Тип места", listOf("Стол", "Переговорная"), if (isRoom) "Переговорная" else "Стол") { isRoom = it == "Переговорная" }
                    Field("Этаж 1–99", floor, 2) { floor = it.filter(Char::isDigit) }
                    if(isRoom) Field("Название переговорной", room, 60) { room = it }
                    else { Field("Ряд", row, 20) { row = it }; Field("Место", seat, 20) { seat = it } }
                    val candidate = Place(old?.id ?: "new", state.officeId ?: "", floor, row, seat, room, isRoom)
                    Action("Сохранить", candidate.valid()) { attempt { save(state.savePlace(candidate.copy(id = old?.id ?: newId()))); go("place") } }
                }
                "time" -> {
                    Title("Когда доставить?")
                    val choices = remember { slots(System.currentTimeMillis()) }
                    if(state.noSlots) Note("Демо: доступных интервалов нет. Попробуйте позже или откройте поддержку.")
                    choices.forEach { slot ->
                        val available = !state.noSlots && slot.valid(System.currentTimeMillis())
                        val label = if (slot.asap) "Как можно скорее · 20–35 минут" else period(slot)
                        Action((if (state.slot == slot) "✓ " else "") + label + if (slot.full) " · занят" else if (!slot.asap && slot.start <= System.currentTimeMillis()) " · прошёл" else "", available) { attempt { require(slot.valid(System.currentTimeMillis()) && !state.noSlots) { "Интервал больше недоступен" }; save(state.copy(slot = slot)) } }
                    }
                    Note("Время демонстрационное, часовой пояс Москва. Перед оплатой доступность проверяется снова.")
                    Action("Проверить заказ", !state.noSlots && state.slot?.valid(System.currentTimeMillis()) == true) { go("review") }
                }
                "review" -> {
                    Title("Проверка заказа")
                    Note("${state.office()?.name}\n${state.office()?.cafe}\n${state.name}\n${state.place()?.label()}")
                    state.slot?.let { Note(if(it.asap) "Как можно скорее · 20–35 минут" else period(it)) }
                    state.cart.forEach { Note("${it.drink().name} × ${it.qty}\n${it.description()}\n${rub(it.unitPrice() * it.qty)}") }
                    Field("Комментарий курьеру · необязательно", state.comment, 500) { attempt { save(state.copy(comment = it)) } }
                    Title("Итого ${rub(state.total())}")
                    Note("После оплаты нельзя самостоятельно отменить заказ, изменить место или комментарий. Поддержка доступна всегда.")
                    Action("К демонстрационной оплате", state.cart.isNotEmpty() && state.place()?.valid() == true && state.slot?.valid(System.currentTimeMillis()) == true && !state.noSlots) { go("payment") }
                    TextButton(onClick = { go("place") }) { Text("Изменить место и время") }
                }
                "payment" -> {
                    var fail by rememberSaveable { mutableStateOf(false) }
                    val attemptId = state.attemptId
                    Title("Демо-оплата ${rub(state.total())}")
                    Note("Реквизиты не нужны. Деньги не списываются.")
                    Row { Checkbox(fail, { fail = it }); Text("Сымитировать ошибку оплаты", Modifier.padding(top = 12.dp)) }
                    Action("Оплатить в демо", !busy && state.cart.isNotEmpty()) {
                        if (!busy) { busy = true; attempt { val result = state.pay(fail, System.currentTimeMillis(), attemptId); save(result.first); openOrder(result.second) }; busy = false }
                    }
                }
                "orders" -> {
                    Title("Мои заказы")
                    if(state.orders.isEmpty()) Note("Заказов ещё нет")
                    state.orders.forEach { order -> Action("${order.id}\n${order.office.name}\n${order.status} · ${rub(order.total)}") { openOrder(order) } }
                }
                "order" -> {
                    val order = state.orders.find { it.id == activeOrderId }
                    if(order == null) Note("Заказ не найден") else {
                        Title(order.status); Note("${order.id} · ${rub(order.total)}")
                        Note("${order.office.name}\n${order.office.cafe}\n${order.place.label()}\n${period(order.expected)}")
                        order.items.forEach { Note("${it.name} × ${it.options.qty}\n${it.options.description()}\n${rub(it.unitPrice * it.options.qty)}") }
                        Note("Доставка ${rub(order.fee)}\nКомментарий: ${order.comment.ifEmpty { "не указан" }}")
                        if(order.reason.isNotEmpty()) Note(order.reason)
                        if(order.refund.isNotEmpty()) Note("Демонстрационный возврат: ${order.refund} · ${rub(order.total)}")
                        if(order.photo) { Image(painterResource(R.drawable.delivery), "Демонстрационное фото доставки", Modifier.fillMaxWidth().height(220.dp), contentScale = ContentScale.Crop); Note("Стоковая фотография для демонстрации. Это не доказательство реальной доставки.") }
                        Action("Поддержка по заказу") { supportId = order.id; go("support") }
                        Action("Повторить состав") { if(state.cart.isEmpty()) repeat(order) else pendingRepeat = order }
                        HorizontalDivider(); Text("Управление демонстрацией", style = MaterialTheme.typography.titleMedium)
                        if(order.status !in listOf("Доставлен", "Отменён сервисом")) {
                            if(order.status != "Место недоступно") Action("Следующий демо-статус") { attempt { save(state.updateOrder(order.id, "next")) } }
                            Action("Задержка +15 минут") { attempt { save(state.updateOrder(order.id, "delay")) } }
                            Action("Место недоступно") { attempt { save(state.updateOrder(order.id, "blocked")) } }
                            Action("Отказ сервиса и возврат") { attempt { save(state.updateOrder(order.id, "refuse")) } }
                        }
                        if(order.refund == "Ожидается") Action("Завершить демо-возврат") { attempt { save(state.updateOrder(order.id, "refund")) } }
                    }
                }
                "support" -> {
                    Title("Поддержка")
                    Note("FAQ")
                    listOf("Можно изменить адрес или отменить?" to "После оплаты это недоступно. Чат не обещает обойти запрет.", "Где мой кофе?" to "Откройте статус и фото заказа. Если не нашли кофе, напишите в демо-чат.", "Когда вернут деньги?" to "В прототипе возврат только имитируется. Реальные сроки пока не установлены.", "Как повторить?" to "Повторите состав из заказа. Место и время выбираются заново, цены пересчитываются.").forEach { (question, answer) ->
                        var expanded by remember { mutableStateOf(false) }
                        TextButton(onClick = { expanded = !expanded }) { Text(question) }
                        if(expanded) Note(answer)
                    }
                    HorizontalDivider()
                    Note("Демо-чат: сообщения никуда не отправляются.")
                    Choices("Контекст обращения", listOf("") + state.orders.map { it.id }, supportId) { supportId = it }
                    Note(if(supportId.isEmpty()) "Общий вопрос" else "В обращение добавлен ID $supportId")
                    state.messages.filter { it.orderId == supportId }.forEach { Note("Вы: ${it.text}"); Card { Text(it.answer, Modifier.padding(16.dp)) } }
                    var message by rememberSaveable(supportId) { mutableStateOf("") }
                    Field("Сообщение без персональных данных", message, 1000) { message = it }
                    Action("Отправить в демо-чат", message.isNotBlank()) { attempt { save(state.send(supportId, message)); message = "" } }
                }
                "settings" -> {
                    Title("Профиль и демо")
                    Note("${state.name.ifBlank { "Демо-профиль не заполнен" }}\nРежим: ${if(state.demoMode) "демонстрация" else "гость"}")
                    Action("Имя и способ входа") { go("profile") }
                    Action("Офис / БЦ") { go("office") }
                    if(state.officeId != null) Action("Сохранённые места") { go("place") }
                    Row { Checkbox(state.noSlots, { attempt { save(state.copy(noSlots = it, slot = null)) } }); Text("Демо: нет доступных интервалов", Modifier.padding(top = 12.dp)) }
                    Action("Сбросить демо-данные") { reset = true }
                    Note("Данные сохраняются только на этом устройстве. Заказы не входят в METRIC-002. Авторизация Яндекса, SMS, платежи и реальная доставка не подключены.")
                }
            }
            Spacer(Modifier.height(20.dp))
        }
    }
    pendingOffice?.let { office -> AlertDialog(onDismissRequest = { pendingOffice = null }, title = { Text("Сменить офис?") }, text = { Text("Корзина, место, время и комментарий текущего черновика будут очищены. История заказов сохранится.") }, confirmButton = { TextButton(onClick = { attempt { save(state.selectOffice(office.id)); pendingOffice = null; go("menu") } }) { Text("Сменить") } }, dismissButton = { TextButton(onClick = { pendingOffice = null }) { Text("Остаться") } }) }
    pendingRepeat?.let { order -> AlertDialog(onDismissRequest = { pendingRepeat = null }, title = { Text("Заменить корзину?") }, text = { Text("Текущая корзина будет заменена составом заказа. Место, время и комментарий нужно указать заново.") }, confirmButton = { TextButton(onClick = { pendingRepeat = null; repeat(order) }) { Text("Повторить") } }, dismissButton = { TextButton(onClick = { pendingRepeat = null }) { Text("Оставить корзину") } }) }
    if(reset) AlertDialog(onDismissRequest = { reset = false }, title = { Text("Удалить демо-данные?") }, text = { Text("Профиль, корзина, места, заказы и переписка будут удалены с этого устройства.") }, confirmButton = { TextButton(onClick = { attempt { save(DemoState()); reset = false; activeOrderId = ""; supportId = ""; go("office") } }) { Text("Сбросить") } }, dismissButton = { TextButton(onClick = { reset = false }) { Text("Сохранить") } })
}
