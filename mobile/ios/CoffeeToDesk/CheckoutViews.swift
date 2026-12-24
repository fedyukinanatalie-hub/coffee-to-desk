import SwiftUI

struct PlacesView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    @State private var edited: Place?
    var body: some View {
        CoffeeScreen {
            Text("Куда принести кофе?").font(.system(size: 30, weight: .heavy, design: .rounded))
            Text(store.office?.name ?? "Офис").foregroundStyle(.secondary)
            ForEach(store.places) { place in
                CoffeeCard {
                    HStack(spacing: 10) {
                        Button { store.update { $0.placeID = place.id } } label: {
                            HStack(spacing: 12) {
                                Image(systemName: store.state.placeID == place.id ? "checkmark.circle.fill" : "circle").font(.title2)
                                    .foregroundStyle(store.state.placeID == place.id ? Color.coffeeInk : .gray)
                                VStack(alignment: .leading, spacing: 5) { Text(place.label.isEmpty ? "Место доставки" : place.label.replacingOccurrences(of: "Демо-", with: "")).font(.headline); Text(place.description).font(.subheadline).foregroundStyle(.secondary) }
                                Spacer(minLength: 0)
                            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Button { edited = place } label: { Image(systemName: "pencil").frame(width: 44, height: 44).background(Color.coffeeCream, in: Circle()) }.buttonStyle(.plain).accessibilityLabel("Изменить место")
                    }.foregroundStyle(Color.coffeeInk)
                }
            }
            Button { edited = Place(officeID: store.state.officeID ?? "") } label: { Label("Добавить место", systemImage: "plus.circle").font(.headline).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.plain)
        }.navigationTitle("Место доставки").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            CoffeeBottom { PrimaryButton(title: "Выбрать время", disabled: store.selectedPlace?.valid != true) { path.append(.time) } }
        }
        .sheet(item: $edited) { place in NavigationStack { PlaceEditor(place: place) } }
    }
}
struct PlaceEditor: View {
    @EnvironmentObject var store: DemoStore
    @Environment(\.dismiss) var dismiss
    @State var place: Place
    var body: some View {
        CoffeeScreen {
            Text("Ваше место").font(.system(size: 30, weight: .heavy, design: .rounded))
            CoffeeCard {
                VStack(alignment: .leading, spacing: 16) {
                    TextField("Название для себя", text: $place.label)
                    Divider()
                    Toggle("Переговорная", isOn: $place.room).tint(.coffeeYellow)
                    Divider()
                    TextField("Этаж (1–99)", text: $place.floor).keyboardType(.numberPad)
                    if place.room { Divider(); TextField("Название переговорной", text: $place.roomName) }
                    else { Divider(); TextField("Ряд", text: $place.row); Divider(); TextField("Место", text: $place.seat) }
                }
            }
            Text("Для теста выберите вымышленное место.").font(.caption).foregroundStyle(.secondary)
        }.navigationTitle("Место доставки").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) { CoffeeBottom { PrimaryButton(title: "Сохранить", disabled: !place.valid) { store.savePlace(place); if store.error == nil { dismiss() } } } }
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() }.foregroundStyle(Color.coffeeInk) } }
    }
}
struct TimeView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    @State private var choices = DeliverySlot.samples()
    var body: some View {
        CoffeeScreen {
            Text("Когда доставить?").font(.system(size: 30, weight: .heavy, design: .rounded))
            Text("Время по Москве").foregroundStyle(.secondary)
            if store.state.noSlots {
                CoffeeCard { Text("Нет свободных интервалов") }
                Button("Связаться с поддержкой") { path.append(.support(nil)) }.foregroundStyle(Color.coffeeInk)
            }
            ForEach(choices) { slot in
                let available = slot.valid(now: Date(), noSlots: store.state.noSlots)
                Button { store.update { $0.slot = slot } } label: {
                    CoffeeCard {
                        HStack(spacing: 12) {
                            Image(systemName: store.state.slot?.id == slot.id ? "checkmark.circle.fill" : "circle").font(.title2)
                            VStack(alignment: .leading, spacing: 5) { Text(slot.label).font(.headline); if !available { Text("Недоступен").font(.caption).foregroundStyle(.secondary) } }
                            Spacer(minLength: 0)
                        }.foregroundStyle(Color.coffeeInk)
                    }.opacity(available ? 1 : 0.45)
                }.buttonStyle(.plain).disabled(!available)
            }
        }.navigationTitle("Время доставки").navigationBarTitleDisplayMode(.inline)
        .onAppear {
            choices = DeliverySlot.samples()
            if store.state.slot?.valid(now: Date(), noSlots: store.state.noSlots) != true,
               let asap = choices.first, asap.valid(now: Date(), noSlots: store.state.noSlots) { store.update { $0.slot = asap } }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            CoffeeBottom { PrimaryButton(title: "Проверить заказ", disabled: store.state.slot?.valid(now: Date(), noSlots: store.state.noSlots) != true) { path.append(.review) } }
        }
    }
}
struct ReviewView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    @State private var busy = false
    @State private var failure = false
    @State private var attempt: UUID?
    var body: some View {
        CoffeeScreen {
            Text("Ваш заказ").font(.system(size: 30, weight: .heavy, design: .rounded))
            CoffeeCard {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Куда", systemImage: "location").font(.headline)
                    Text(store.office?.name ?? "Выберите офис"); Text(store.selectedPlace?.description ?? "Выберите место").foregroundStyle(.secondary)
                    Divider(); Label("Когда", systemImage: "clock").font(.headline); Text(store.state.slot?.label ?? "Выберите время")
                    Divider(); Label(store.state.demoName, systemImage: "person.crop.circle")
                }
            }
            CoffeeCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Состав заказа").font(.headline)
                    ForEach(store.state.cart) { item in
                        VStack(alignment: .leading, spacing: 4) { Text("\(item.drink?.name ?? "Напиток") × \(item.quantity)").font(.headline); Text(item.options.description).font(.caption).foregroundStyle(.secondary) }
                    }
                    Divider(); LabeledContent("Доставка", value: "40 ₽"); LabeledContent("Итого", value: "\(store.total) ₽").font(.headline)
                }
            }
            CoffeeCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Комментарий курьеру").font(.headline)
                    TextField("Например: не стучите, идёт встреча", text: Binding(get: { store.state.comment }, set: { value in store.update { $0.comment = String(value.prefix(500)) } }), axis: .vertical).lineLimit(3...6)
                    Text("\(store.state.comment.count)/500").font(.caption).foregroundStyle(.secondary)
                }
            }
            CoffeeCard {
                HStack(spacing: 14) {
                    Image(systemName: "banknote").font(.title2).frame(width: 48, height: 48).background(Color.coffeeYellow, in: RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Наличными при получении").font(.headline)
                        Text("\(store.total) ₽ курьеру").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.coffeeInk)
                }
            }
            if PreviewTools.enabled { Toggle("Ошибка оформления", isOn: $failure) }
            Text("Тестовый заказ: деньги не принимаются.").font(.caption).foregroundStyle(.secondary)
            Text("После оформления изменить место и отменить заказ нельзя.").font(.footnote).foregroundStyle(.secondary)
            if let reason = store.checkoutError() { Text(reason).foregroundStyle(.red) }
        }.navigationTitle("Проверка заказа").navigationBarTitleDisplayMode(.inline)
        .onAppear { if attempt == nil { attempt = store.state.attemptID } }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            CoffeeBottom {
                PrimaryButton(title: busy ? "Оформляем…" : "Заказать · \(store.total) ₽", disabled: busy || store.checkoutError() != nil) {
                    guard !busy, let attempt else { return }
                    busy = true
                    do { let id = try store.createOrder(attempt: attempt, fail: PreviewTools.enabled && failure); store.error = nil; path = [.order(id)] }
                    catch { store.error = error.localizedDescription }
                    busy = false
                }
            }
        }
    }
}
struct OrdersView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    var body: some View {
        List {
            if store.state.orders.isEmpty { ContentUnavailableView("Заказов пока нет", systemImage: "receipt") }
            ForEach(store.state.orders) { order in Button { path.append(.order(order.id)) } label: { VStack(alignment: .leading, spacing: 8) { Text(order.shortID).font(.headline); Text("\(order.status.title) · \(order.total) ₽"); Text(order.office.name).font(.footnote).foregroundStyle(.secondary) }.foregroundStyle(.primary) } }
        }.checkoutSurface().navigationTitle("Мои заказы")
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
                Section { Text(order.shortID).font(.headline); Text("Тестовый заказ").font(.caption).foregroundStyle(.secondary); Label(order.status.title, systemImage: order.status == .delivered ? "checkmark.circle.fill" : "cup.and.saucer.fill").font(.system(size: 28, weight: .bold, design: .rounded)).foregroundStyle(.black).padding(.vertical, 12); if ![OrderStatus.delivered, .refused].contains(order.status) { Text("Ожидаемое время: \(order.expected.officeTime())") }; if order.delayed && order.status != .delivered && order.status != .refused { Text("Задерживаемся. Время доставки обновлено.").foregroundStyle(.orange) } }
                if order.status == .blocked { Section { Text("К месту не удалось пройти. Заказ не отмечен доставленным. Обратитесь в поддержку.") } }
                if order.status == .refused {
                    if order.paymentMethod == .cashOnDelivery { Section { Text("Заказ не выполнен. Оплата не требуется.") } }
                    else { Section("Демонстрационный возврат") { Text("Сервис не может выполнить заказ. \(order.total) ₽ · \(order.refund.lowercased()). Реального списания и возврата нет.") } }
                }
                Section("Детали заказа") {
                    Text(order.office.name); Text(order.office.cafe.components(separatedBy: " · ").first ?? order.office.cafe); Text(order.place.description); Text(order.slot.label)
                    ForEach(order.items) { item in VStack(alignment: .leading) { Text("\(item.name) × \(item.quantity) · \(item.unitPrice * item.quantity) ₽"); Text(item.options.description).font(.subheadline).foregroundStyle(.secondary) } }
                    LabeledContent("Доставка", value: "\(order.delivery) ₽"); LabeledContent("Итого", value: "\(order.total) ₽")
                    if order.paymentMethod == .cashOnDelivery {
                        Label("Наличными при получении", systemImage: "banknote")
                        Text(order.status == .refused ? "К оплате 0 ₽" : "\(order.total) ₽ при получении").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Text("Комментарий курьеру: \(order.courierComment.isEmpty ? "не указан" : order.courierComment)")
                }
                if order.status == .delivered { Section("Фото доставки · демонстрация") { Image("delivery").resizable().scaledToFit().accessibilityLabel("Стоковая фотография чашек, демонстрация доставки"); Text("Пример фото доставки").font(.caption).foregroundStyle(.secondary) } }
                Section { Button("Поддержка по заказу") { path.append(.support(order.id)) }; Button("Повторить заказ") { repeatConfirmation = true }; Text("Повтор пересчитает цены. Место и время нужно выбрать заново; комментарий не копируется.").font(.footnote) }
                if PreviewTools.enabled {
                    Section("Инструменты проверки") {
                        if [.placed, .preparing, .transit].contains(order.status) { Button("Следующий статус") { store.advance(id) } }
                        if ![OrderStatus.delivered, .refused].contains(order.status) { Button("Задержка") { store.simulate(id, action: "delay") }; Button("Недоступное место") { store.simulate(id, action: "blocked") }; Button(order.paymentMethod == .cashOnDelivery ? "Отказ сервиса" : "Отказ и возврат") { store.simulate(id, action: "refused") } }
                        if order.status == .refused && order.refund == "Ожидается" { Button("Завершить возврат") { store.simulate(id, action: "refund") } }
                    }
                }
            } else { Text("Заказ не найден.") }
        }.checkoutSurface().navigationTitle("Заказ")
        .task(id: id) {
            // Local preview progression; no delivery request is sent.
            guard !PreviewTools.enabled else { return }
            for _ in 0..<3 {
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                guard !Task.isCancelled, let current = order,
                      [.placed, .preparing, .transit].contains(current.status) else { return }
                store.advance(id)
            }
        }
        .confirmationDialog("Повторить заказ? Текущая корзина будет заменена.", isPresented: $repeatConfirmation, titleVisibility: .visible) { Button("Повторить") { if let order { store.repeatOrder(order); if store.error == nil { path = [.cart] } } }; Button("Отмена", role: .cancel) {} }
    }
}


// Shared appearance for the customer checkout and support screens.
private struct CheckoutSurface: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(Color.coffeeCream)
            .listStyle(.insetGrouped)
            .tint(Color.coffeeInk)
            .environment(\.defaultMinListRowHeight, 52)
            .preferredColorScheme(.light)
    }
}
extension View {
    func checkoutSurface() -> some View { modifier(CheckoutSurface()) }
}
