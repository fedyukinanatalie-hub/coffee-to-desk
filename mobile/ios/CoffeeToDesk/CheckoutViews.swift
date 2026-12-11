import SwiftUI

struct PlacesView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    @State private var edited: Place?
    var body: some View {
        List {
            Section("\(store.office?.name ?? "Офис") · тестовые места") {
                ForEach(store.places) { place in
                    VStack(alignment: .leading, spacing: 8) {
                        Button { store.update { $0.placeID = place.id } } label: { HStack { Image(systemName: store.state.placeID == place.id ? "checkmark.circle.fill" : "circle"); VStack(alignment: .leading) { Text(place.label.isEmpty ? "Место доставки" : place.label); Text(place.description).font(.subheadline) } }.foregroundStyle(.primary) }
                        Button("Изменить сохранённое место") { edited = place }.font(.subheadline)
                    }
                }
                Button("Добавить место") { edited = Place(officeID: store.state.officeID ?? "") }
            }
            Section { Text("Изменение сохранённого места не затрагивает старые заказы.").font(.footnote); PrimaryButton(title: "Выбрать время", disabled: store.selectedPlace?.valid != true) { path.append(.time) } }
        }.navigationTitle("Место доставки")
        .sheet(item: $edited) { place in NavigationStack { PlaceEditor(place: place) } }
    }
}
struct PlaceEditor: View {
    @EnvironmentObject var store: DemoStore
    @Environment(\.dismiss) var dismiss
    @State var place: Place
    var body: some View {
        Form {
            TextField("Название для себя", text: $place.label)
            Toggle("Переговорная", isOn: $place.room)
            TextField("Этаж (1–99)", text: $place.floor).keyboardType(.numberPad)
            if place.room { TextField("Название переговорной", text: $place.roomName) }
            else { TextField("Ряд", text: $place.row); TextField("Место", text: $place.seat) }
            Text("Используйте тестовые значения, не реальные рабочие места.").font(.footnote)
            PrimaryButton(title: "Сохранить", disabled: !place.valid) { store.savePlace(place); if store.error == nil { dismiss() } }
        }.navigationTitle("Сохранённое место").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
    }
}
struct TimeView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    @State private var choices = DeliverySlot.samples()
    var body: some View {
        List {
            if store.state.noSlots { Text("Нет доступных интервалов. Можно обратиться в поддержку или выключить сценарий в настройках демо.").foregroundStyle(.red) }
            ForEach(choices) { slot in
                let available = slot.valid(now: Date(), noSlots: store.state.noSlots)
                Button { store.update { $0.slot = slot } } label: {
                    HStack { Image(systemName: store.state.slot?.id == slot.id ? "checkmark.circle.fill" : "circle"); VStack(alignment: .leading) { Text(slot.label); if !available { Text(slot.unavailable ? "Интервал занят" : "Недоступен или уже прошёл").font(.footnote) } } }
                }.disabled(!available)
            }
            Section { Text("Время московское и демонстрационное. Доступность проверяется повторно при оплате.").font(.footnote); PrimaryButton(title: "Проверить заказ", disabled: store.state.slot?.valid(now: Date(), noSlots: store.state.noSlots) != true) { path.append(.review) } }
        }.navigationTitle("Время доставки")
    }
}
struct ReviewView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    var body: some View {
        Form {
            Section("Место и время") { Text(store.office?.name ?? "Выберите офис"); Text(store.selectedPlace?.description ?? "Выберите место"); Text(store.state.slot?.label ?? "Выберите время") }
            Section("Состав") { ForEach(store.state.cart) { item in VStack(alignment: .leading) { Text("\(item.drink?.name ?? "Напиток") × \(item.quantity)"); Text(item.options.description).font(.subheadline).foregroundStyle(.secondary) } }; LabeledContent("Итого с доставкой", value: "\(store.total) ₽") }
            Section("Комментарий курьеру · необязательно") {
                TextField("Например: не стучите, идёт встреча", text: Binding(get: { store.state.comment }, set: { value in store.update { $0.comment = String(value.prefix(500)) } }), axis: .vertical).lineLimit(3...6)
                Text("\(store.state.comment.count)/500. Не указывайте коды доступа или другие чувствительные данные.").font(.footnote).foregroundStyle(.secondary)
            }
            Section { Text("После демо-оплаты место и комментарий фиксируются. Самостоятельная отмена заказа недоступна."); PrimaryButton(title: "К демонстрационной оплате", disabled: store.checkoutError() != nil) { path.append(.payment) }; if let reason = store.checkoutError() { Text(reason).foregroundStyle(.red) } }
        }.navigationTitle("Проверка заказа")
    }
}
struct PaymentView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    @State private var failure = false
    @State private var busy = false
    @State private var attempt: UUID?
    var body: some View {
        Form {
            Section { Text("Демо-оплата").font(.title2.bold()); Text("\(store.total) ₽").font(.largeTitle.bold()); Text("Реальные деньги не списываются. Номер карты и платёжные данные не запрашиваем.") }
            Section("Управление демонстрацией") { Toggle("Воспроизвести ошибку оплаты", isOn: $failure) }
            Section { PrimaryButton(title: busy ? "Оформляем…" : "Оплатить в демо", disabled: busy || store.checkoutError() != nil) {
                guard !busy, let attempt else { return }; busy = true
                do { let id = try store.pay(attempt: attempt, fail: failure); path = [.order(id)] }
                catch { store.error = error.localizedDescription }
                busy = false
            }; if let reason = store.checkoutError() { Text(reason).foregroundStyle(.red) } }
        }.navigationTitle("Оплата").onAppear { if attempt == nil { attempt = store.state.attemptID } }
    }
}
struct OrdersView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    var body: some View {
        List {
            if store.state.orders.isEmpty { ContentUnavailableView("Заказов пока нет", systemImage: "receipt") }
            ForEach(store.state.orders) { order in Button { path.append(.order(order.id)) } label: { VStack(alignment: .leading, spacing: 8) { Text(order.shortID).font(.headline); Text("\(order.status.title) · \(order.total) ₽"); Text(order.office.name).font(.footnote).foregroundStyle(.secondary) }.foregroundStyle(.primary) } }
        }.navigationTitle("Мои заказы")
    }
}
struct OrderView: View {
    @EnvironmentObject var store: DemoStore
    let id: UUID
    @Binding var path: [Route]
    @State private var repeatConfirmation = false
    var order: Order? { store.state.orders.first { $0.id == id } }
    var body: some View {
        List {
            if let order {
                Section { Text(order.shortID).font(.headline); Text(order.status.title).font(.title2.bold()); if ![OrderStatus.delivered, .refused].contains(order.status) { Text("Ожидаемое время: \(order.expected.officeTime())") }; if order.delayed && order.status != .delivered && order.status != .refused { Text("Демонстрационная задержка: срок обновлён.").foregroundStyle(.orange) } }
                if order.status == .blocked { Section { Text("К месту не удалось пройти. Заказ не отмечен доставленным. Обратитесь в поддержку.") } }
                if order.status == .refused { Section("Демонстрационный возврат") { Text("Сервис не может выполнить заказ. \(order.total) ₽ · \(order.refund.lowercased()). Реального списания и возврата нет.") } }
                Section("Неизменяемый снимок заказа") {
                    Text(order.office.name); Text(order.office.cafe); Text(order.place.description); Text(order.slot.label)
                    ForEach(order.items) { item in VStack(alignment: .leading) { Text("\(item.name) × \(item.quantity) · \(item.unitPrice * item.quantity) ₽"); Text(item.options.description).font(.subheadline).foregroundStyle(.secondary) } }
                    LabeledContent("Доставка", value: "\(order.delivery) ₽"); LabeledContent("Итого", value: "\(order.total) ₽")
                    Text("Комментарий курьеру: \(order.courierComment.isEmpty ? "не указан" : order.courierComment)")
                }
                if order.status == .delivered { Section("Фото доставки · демонстрация") { Image("delivery").resizable().scaledToFit().accessibilityLabel("Стоковая фотография чашек, демонстрация доставки"); Text("Стоковое фото для прототипа. Это не доказательство реального вручения.").font(.footnote) } }
                Section { Button("Поддержка по заказу") { path.append(.support(order.id)) }; Button("Повторить заказ") { repeatConfirmation = true }; Text("Повтор пересчитает цены. Место и время нужно выбрать заново; комментарий не копируется.").font(.footnote) }
                Section("Управление демо · не действия клиента") {
                    if [.placed, .preparing, .transit].contains(order.status) { Button("Следующий демонстрационный статус") { store.advance(id) } }
                    if ![OrderStatus.delivered, .refused].contains(order.status) { Button("Задержка +15 минут") { store.simulate(id, action: "delay") }; Button("Недоступное место") { store.simulate(id, action: "blocked") }; Button("Отказ сервиса и возврат") { store.simulate(id, action: "refused") } }
                    if order.status == .refused && order.refund == "Ожидается" { Button("Завершить демо-возврат") { store.simulate(id, action: "refund") } }
                }
                DemoFooter()
            } else { Text("Заказ не найден.") }
        }.navigationTitle("Заказ")
        .confirmationDialog("Повторить заказ? Текущая корзина будет заменена.", isPresented: $repeatConfirmation, titleVisibility: .visible) { Button("Повторить") { if let order { store.repeatOrder(order); if store.error == nil { path = [.cart] } } }; Button("Отмена", role: .cancel) {} }
    }
}
