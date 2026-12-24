import SwiftUI
import Combine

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
                                    .foregroundStyle(store.state.placeID == place.id ? Color.coffeeText : .gray)
                                VStack(alignment: .leading, spacing: 5) { Text(place.label.isEmpty ? "Место доставки" : place.label.replacingOccurrences(of: "Демо-", with: "")).font(.headline); Text(place.description).font(.subheadline).foregroundStyle(.secondary) }
                                Spacer(minLength: 0)
                            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Button { edited = place } label: { Image(systemName: "pencil").frame(width: 44, height: 44).background(Color.coffeeCanvas, in: Circle()) }.buttonStyle(.plain).accessibilityLabel("Изменить место")
                    }.foregroundStyle(Color.coffeeText)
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
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() }.foregroundStyle(Color.coffeeText) } }
    }
}
struct TimeView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    @State private var choices = DeliverySlot.samples()
    @State private var scheduled = false
    @State private var clock = Date()

    private var availableSlots: [DeliverySlot] {
        choices.filter { $0.id != "asap" && $0.valid(now: clock, noSlots: store.state.noSlots) }
    }
    private var canContinue: Bool {
        guard let slot = store.state.slot else { return false }
        return slot.valid(now: clock, noSlots: store.state.noSlots) && (scheduled ? slot.id != "asap" : slot.id == "asap")
    }
    private func selectASAP() {
        scheduled = false
        if let asap = choices.first(where: { $0.id == "asap" }), asap.valid(now: Date(), noSlots: store.state.noSlots) { store.update { $0.slot = asap } }
    }
    private func selectScheduled() {
        scheduled = true
        if store.state.slot?.id == "asap" { store.update { $0.slot = nil } }
    }
    private func modeCard(title: String, subtitle: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title2).foregroundStyle(selected ? Color.coffeeYellow : Color.secondary).frame(width: 38)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(Color.coffeeText)
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(selected ? Color.coffeeYellow : Color.secondary)
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.coffeePanel, in: RoundedRectangle(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(selected ? Color.coffeeYellow : .clear, lineWidth: 1.5) }
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func dayLabel(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Moscow") ?? .current
        if calendar.isDate(date, inSameDayAs: clock) { return "Сегодня" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: clock), calendar.isDate(date, inSameDayAs: tomorrow) { return "Завтра" }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "ru_RU"); formatter.timeZone = calendar.timeZone; formatter.dateFormat = "d MMM"
        return formatter.string(from: date)
    }
    private func slotLabel(_ slot: DeliverySlot) -> String {
        guard let start = slot.start, let end = slot.end else { return slot.label }
        return "\(start.officeTime(includeDate: false))–\(end.officeTime(includeDate: false))"
    }
    var body: some View {
        CoffeeScreen {
            Text("Когда доставить?").font(.system(size: 30, weight: .semibold))
            if store.state.noSlots {
                CoffeeCard { Text("Нет свободных интервалов") }
                Button("Связаться с поддержкой") { path.append(.support(nil)) }.foregroundStyle(Color.coffeeYellow)
            } else {
                modeCard(title: "Как можно скорее", subtitle: "20–35 минут", icon: "bolt.fill", selected: !scheduled) { selectASAP() }
                modeCard(title: "Ко времени", subtitle: "Выберите удобный интервал", icon: "clock", selected: scheduled) { selectScheduled() }
                if scheduled {
                    Text("Доступные интервалы · МСК").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 6)
                    if availableSlots.isEmpty {
                        CoffeeCard { Text("Свободных интервалов пока нет.").foregroundStyle(.secondary) }
                        Button("Обновить время") { clock = Date(); choices = DeliverySlot.samples(now: clock) }.foregroundStyle(Color.coffeeYellow)
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(availableSlots) { slot in
                                let chosen = store.state.slot?.id == slot.id
                                Button {
                                    clock = Date()
                                    if slot.valid(now: clock, noSlots: store.state.noSlots) { store.update { $0.slot = slot } }
                                } label: {
                                    VStack(spacing: 4) {
                                        if let start = slot.start { Text(dayLabel(start)).font(.caption).foregroundStyle(chosen ? Color.coffeeInk : Color.secondary) }
                                        Text(slotLabel(slot)).font(.subheadline.weight(.semibold)).monospacedDigit()
                                    }.frame(maxWidth: .infinity, minHeight: 62)
                                        .foregroundStyle(chosen ? Color.coffeeInk : Color.coffeeText)
                                        .background(chosen ? Color.coffeeYellow : Color.coffeePanel, in: RoundedRectangle(cornerRadius: 14))
                                }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
                            }
                        }
                    }
                }
            }
        }.navigationTitle("Время доставки").navigationBarTitleDisplayMode(.inline)
        .onAppear {
            clock = Date(); choices = DeliverySlot.samples(now: clock)
            if let slot = store.state.slot, slot.valid(now: clock, noSlots: store.state.noSlots) {
                scheduled = slot.id != "asap"
                if scheduled && !choices.contains(where: { $0.id == slot.id && $0.valid(now: clock, noSlots: store.state.noSlots) }) {
                    store.update { $0.slot = nil }
                }
            } else { selectASAP() }
        }
        .onReceive(Timer.publish(every: 15, on: .main, in: .common).autoconnect()) { clock = $0 }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            CoffeeBottom {
                PrimaryButton(title: "Продолжить", disabled: !canContinue) {
                    clock = Date()
                    if canContinue { path.append(.review) }
                }
                if scheduled && !canContinue && !store.state.noSlots { Text("Выберите доступный интервал").font(.caption).foregroundStyle(.secondary) }
            }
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
                HStack(spacing: 14) {
                    Image(systemName: "banknote").font(.title2).foregroundStyle(Color.coffeeInk).frame(width: 48, height: 48).background(Color.coffeeYellow, in: RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Способ оплаты").font(.caption).foregroundStyle(.secondary)
                        Text("Наличными при получении").font(.headline)
                        Text("\(store.total) ₽ при доставке").font(.subheadline.weight(.semibold)).foregroundStyle(Color.coffeeYellow)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.coffeeText)
                }
            }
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
            if PreviewTools.enabled { Toggle("Ошибка оформления", isOn: $failure) }
            Text("Тестовый заказ: деньги не принимаются.").font(.caption).foregroundStyle(.secondary)
            Text("После оформления изменить место и отменить заказ нельзя.").font(.footnote).foregroundStyle(.secondary)
            if let reason = store.checkoutError() { Text(reason).foregroundStyle(.red) }
        }.navigationTitle("Проверка заказа").navigationBarTitleDisplayMode(.inline)
        .onAppear { if attempt == nil { attempt = store.state.attemptID } }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            CoffeeBottom {
                Text("Наличными при получении").font(.caption).foregroundStyle(.secondary)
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
    @State private var pendingDelete: Order?
    @State private var pendingRepeat: Order?
    private var active: [Order] { store.state.orders.filter { !$0.isArchived } }
    private var archived: [Order] { store.state.orders.filter { $0.isArchived } }
    var body: some View {
        CoffeeScreen {
            if store.state.orders.isEmpty {
                ContentUnavailableView("Заказов пока нет", systemImage: "receipt", description: Text("Здесь появятся ваши заказы."))
                PrimaryButton(title: "К меню") { path = [] }
            }
            if !active.isEmpty {
                Text("Активные").font(.title2.weight(.semibold))
                ForEach(active) { order in orderCard(order) }
            }
            if !archived.isEmpty {
                Text("Архив").font(.title2.weight(.semibold)).padding(.top, active.isEmpty ? 0 : 8)
                ForEach(archived) { order in orderCard(order) }
            }
        }.navigationTitle("Мои заказы").navigationBarTitleDisplayMode(.inline)
        .alert("Удалить заказ?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("Удалить", role: .destructive) { if let order = pendingDelete { store.deleteArchivedOrder(order.id) }; pendingDelete = nil }
            Button("Отмена", role: .cancel) { pendingDelete = nil }
        } message: { Text("Заказ и связанные с ним сообщения будут удалены с этого устройства.") }
        .confirmationDialog("Повторить заказ?", isPresented: Binding(get: { pendingRepeat != nil }, set: { if !$0 { pendingRepeat = nil } }), titleVisibility: .visible) {
            Button("Повторить") { if let order = pendingRepeat { store.repeatOrder(order); if store.error == nil { path = [.cart] } }; pendingRepeat = nil }
            Button("Отмена", role: .cancel) { pendingRepeat = nil }
        } message: { Text("Текущая корзина будет заменена.") }
    }
    private func orderCard(_ order: Order) -> some View {
        CoffeeCard {
            VStack(alignment: .leading, spacing: 12) {
                Button { path.append(.order(order.id)) } label: {
                    HStack(alignment: .center, spacing: 12) {
                        if let item = order.items.first {
                            Image(item.drinkID).resizable().scaledToFit().frame(width: 62, height: 62).clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(order.total) ₽").font(.title3.weight(.semibold))
                            Text(order.items.map { $0.name }.joined(separator: ", ")).font(.subheadline).lineLimit(1)
                            Text(order.created.officeTime()).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(Color.coffeeText)
                HStack {
                    Text(order.status.title).font(.caption.weight(.medium)).padding(.horizontal, 10).padding(.vertical, 6)
                        .background(order.isArchived ? Color.coffeeRaised : Color.coffeeYellow.opacity(0.14), in: Capsule())
                        .foregroundStyle(order.isArchived ? Color.secondary : Color.coffeeYellow)
                    Spacer()
                    if order.isArchived {
                        Button { pendingRepeat = order } label: { Image(systemName: "arrow.clockwise").frame(width: 44, height: 44).background(Color.coffeeRaised, in: Circle()) }.buttonStyle(.plain).foregroundStyle(Color.coffeeYellow).accessibilityLabel("Повторить заказ")
                        Button { pendingDelete = order } label: { Image(systemName: "trash").frame(width: 44, height: 44).background(Color.coffeeRaised, in: Circle()) }.buttonStyle(.plain).foregroundStyle(Color.secondary).accessibilityLabel("Удалить заказ")
                    }
                }
            }
        }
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
                Section { Text(order.shortID).font(.headline); Text("Тестовый заказ").font(.caption).foregroundStyle(.secondary); Label(order.status.title, systemImage: order.status == .delivered ? "checkmark.circle.fill" : "cup.and.saucer.fill").font(.system(size: 28, weight: .bold, design: .rounded)).foregroundStyle(Color.coffeeText).padding(.vertical, 12); if ![OrderStatus.delivered, .refused].contains(order.status) { Text("Ожидаемое время: \(order.expected.officeTime())") }; if order.delayed && order.status != .delivered && order.status != .refused { Text("Задерживаемся. Время доставки обновлено.").foregroundStyle(.orange) } }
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
            .background(Color.coffeeCanvas)
            .listStyle(.insetGrouped)
            .tint(Color.coffeeYellow)
            .environment(\.defaultMinListRowHeight, 52)
            .preferredColorScheme(.dark)
    }
}
extension View {
    func checkoutSurface() -> some View { modifier(CheckoutSurface()) }
}
