import SwiftUI

@main struct CoffeeToDeskApp: App {
    @StateObject private var store = DemoStore()
    var body: some Scene { WindowGroup { RootView().environmentObject(store).tint(.coffeeYellow) } }
}
extension Color { static let coffeeYellow = Color(red: 0.88, green: 0.67, blue: 0.02) }
struct PrimaryButton: View {
    let title: String
    var disabled = false
    let action: () -> Void
    var body: some View { Button(action: action) { Text(title).fontWeight(.semibold).frame(maxWidth: .infinity).padding(.vertical, 9) }.buttonStyle(.borderedProminent).foregroundStyle(.black).disabled(disabled) }
}
enum Route: Hashable { case drink(String), cart, profile(Bool), places, time, review, payment, orders, order(UUID), support(UUID?), settings }
struct RootView: View {
    @EnvironmentObject var store: DemoStore
    @State private var path: [Route] = []
    @State private var offices = false
    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.office == nil { OfficeView(onSelected: {}) }
                else { MenuView(path: $path) }
            }
            .navigationTitle("Кофе до столика")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { if let office = store.office { Button { offices = true } label: { Label(office.name, systemImage: "building.2") }.accessibilityLabel("Изменить офис: \(office.name)") } }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Мои заказы") { path.append(.orders) }
                        Button("Профиль") { path.append(.profile(false)) }
                        Button("Поддержка") { path.append(.support(nil)) }
                        Button("Настройки демо") { path.append(.settings) }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .accessibilityLabel("Меню приложения")
                    }
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .drink(let id): if let drink = Drink.menu.first(where: { $0.id == id }) { DrinkView(drink: drink, path: $path) }
                case .cart: CartView(path: $path)
                case .profile(let checkout): ProfileView(checkout: checkout, path: $path)
                case .places: PlacesView(path: $path)
                case .time: TimeView(path: $path)
                case .review: ReviewView(path: $path)
                case .payment: PaymentView(path: $path)
                case .orders: OrdersView(path: $path)
                case .order(let id): OrderView(id: id, path: $path)
                case .support(let id): SupportView(initialOrderID: id)
                case .settings: SettingsView(path: $path)
                }
            }
        }
        .sheet(isPresented: $offices) { NavigationStack { OfficeView { path = []; offices = false }.toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { offices = false } } } } }
        .alert("Проверьте действие", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) { Button("Понятно") { store.error = nil } } message: { Text(store.error ?? "") }
    }
}
struct DemoFooter: View { var body: some View { Text("Демо: вымышленные цены и места. Без платежей, SMS, доставки и отправки сообщений.").font(.footnote).foregroundStyle(.secondary) } }
struct OfficeView: View {
    @EnvironmentObject var store: DemoStore
    var onSelected: () -> Void
    @State private var pending: Office?
    var body: some View {
        List {
            Section { Text("Выберите офис или БЦ").font(.title2.bold()); Text("Предварительный каталог БЦ Москвы. Названия зданий реальные; кофейни и доставка не согласованы. Меню и места тестовые.").foregroundStyle(.secondary) }
            ForEach(Office.samples) { office in Button { if store.office != nil && store.office?.id != office.id { pending = office } else { store.selectOffice(office); if store.error == nil { onSelected() } } } label: { VStack(alignment: .leading) { Text(office.name).foregroundStyle(.primary); Text(office.address).font(.subheadline).foregroundStyle(.secondary); Text(office.cafe).font(.subheadline).foregroundStyle(.secondary) } } }
        }
        .confirmationDialog("Сменить офис? Корзина, место, время и комментарий черновика будут очищены. История заказов сохранится.", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
            Button("Сменить и очистить черновик", role: .destructive) { if let office = pending { store.selectOffice(office); if store.error == nil { onSelected() } }; pending = nil }
            Button("Остаться", role: .cancel) { pending = nil }
        }
    }
}
struct MenuView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(store.office?.cafe ?? "Меню").font(.title2.bold())
                Text("Демонстрационное меню · фотографии для примера").font(.footnote).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], spacing: 16) {
                    ForEach(Drink.menu) { drink in Button { path.append(.drink(drink.id)) } label: {
                        VStack(alignment: .leading, spacing: 10) { Image(drink.id).resizable().scaledToFill().frame(height: 130).clipped().accessibilityLabel(drink.name); Text(drink.name).font(.headline); Text(drink.available ? "от \(drink.base) ₽" : "Недоступен").font(.subheadline) }.foregroundStyle(.primary).padding(10).background(Color(.secondarySystemGroupedBackground)).clipShape(RoundedRectangle(cornerRadius: 16))
                    }.buttonStyle(.plain).disabled(!drink.available) }
                }
                PrimaryButton(title: "Корзина · \(store.total) ₽") { path.append(.cart) }
                Button("Поддержка и частые вопросы") { path.append(.support(nil)) }
                DemoFooter()
            }.padding()
        }.background(Color(.systemGroupedBackground))
    }
}
struct DrinkView: View {
    let drink: Drink
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    @State private var options = Options()
    @State private var quantity = 1
    init(drink: Drink, path: Binding<[Route]>) {
        self.drink = drink
        self._path = path
        var initial = Options()
        if drink.id == "filter" { initial.milk = "Без молока" }
        self._options = State(initialValue: initial)
    }
    var price: Int { (try? options.price(for: drink)) ?? 0 }
    var body: some View {
        Form {
            Section { Image(drink.id).resizable().scaledToFit().accessibilityLabel("\(drink.name), стоковое фото"); Text("Фото для примера, не продукция реальной кофейни.").font(.caption) }
            Section("Настройки напитка · демо") {
                Picker("Объём", selection: $options.size) { Text("250 мл").tag(250); Text("350 мл (+50 ₽)").tag(350) }
                if drink.id == "filter" { LabeledContent("Молоко", value: "Без молока") }
                else { Picker("Молоко", selection: $options.milk) { Text("Обычное").tag("Обычное"); Text("Овсяное (+50 ₽)").tag("Овсяное"); Text("Без молока").tag("Без молока") } }
                Picker("Сироп", selection: $options.syrup) { Text("Без сиропа").tag("Без сиропа"); Text("Ваниль (+30 ₽)").tag("Ваниль"); Text("Карамель (+30 ₽)").tag("Карамель") }
                Picker("Температура", selection: $options.temperature) { ForEach(["Горячий", "Тёплый", "Со льдом"], id: \.self) { Text($0) } }
                Picker("Посыпка", selection: $options.topping) { Text("Без посыпки").tag("Без посыпки"); Text("Корица (+20 ₽)").tag("Корица"); Text("Шоколад (+30 ₽)").tag("Шоколад") }
                Picker("Сахар", selection: $options.sugar) { Text("Без сахара").tag(0); Text("1 порция").tag(1); Text("2 порции").tag(2) }
                if drink.coffee { Toggle("Шот эспрессо (+60 ₽)", isOn: $options.shot) }
                Stepper("Количество: \(quantity)", value: $quantity, in: 1...20)
            }
            Section { PrimaryButton(title: "Добавить · \(price * quantity) ₽", disabled: !drink.available) { store.add(CartItem(drinkID: drink.id, options: options, quantity: quantity)); if store.error == nil { path.removeLast() } } }
        }.navigationTitle(drink.name)
    }
}
struct CartView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    var body: some View {
        List {
            if store.state.cart.isEmpty { ContentUnavailableView("Корзина пуста", systemImage: "cup.and.saucer", description: Text("Выберите напиток в меню.")); Button("К меню") { path = [] } }
            ForEach(store.state.cart) { item in
                VStack(alignment: .leading, spacing: 8) {
                    Text(item.drink?.name ?? "Напиток недоступен").font(.headline)
                    Text(item.options.description).font(.subheadline).foregroundStyle(.secondary)
                    HStack { Stepper("\(item.quantity) шт.", value: Binding(get: { item.quantity }, set: { count in store.update { s in if let i = s.cart.firstIndex(where: { $0.id == item.id }) { s.cart[i].quantity = count } } }), in: 1...20); Text("\(((try? item.unitPrice()) ?? 0) * item.quantity) ₽") }
                    Button("Удалить", role: .destructive) { store.update { $0.cart.removeAll { $0.id == item.id } } }
                }
            }
            if !store.state.cart.isEmpty { Section { LabeledContent("Доставка", value: "40 ₽"); LabeledContent("Итого", value: "\(store.total) ₽"); PrimaryButton(title: "Продолжить оформление") { path.append(store.state.demoName.count < 2 ? .profile(true) : .places) } } }
            DemoFooter()
        }.navigationTitle("Корзина")
    }
}
struct ProfileView: View {
    @EnvironmentObject var store: DemoStore
    let checkout: Bool
    @Binding var path: [Route]
    @State private var name = ""
    var body: some View {
        Form {
            Section("Настоящий вход") { Button("Войти с Яндекс ID") {}.disabled(true); Text("Реальная авторизация пока не подключена: ожидаются регистрация OAuth-приложения, сервер и настройки оператора данных. Номер телефона не запрашиваем.").font(.subheadline) }
            Section("Отдельный демонстрационный режим") {
                TextField("Вымышленное имя", text: $name).textContentType(.nickname).onChange(of: name) { _, value in name = String(value.prefix(40)) }
                Text("Это локальный демо-профиль, а не авторизация через Яндекс.").font(.footnote)
                PrimaryButton(title: checkout ? "Продолжить в демо-режиме" : "Сохранить демо-профиль", disabled: name.trimmingCharacters(in: .whitespacesAndNewlines).count < 2) { store.update { $0.demoName = name.trimmingCharacters(in: .whitespacesAndNewlines) }; if store.error == nil { if checkout { path.append(.places) } else { path.removeLast() } } }
            }
            Section { Button("Поддержка") { path.append(.support(nil)) }; Button("Настройки и сброс демо") { path.append(.settings) } }
        }.navigationTitle("Профиль").onAppear { name = store.state.demoName }
    }
}
