import SwiftUI

@main struct CoffeeToDeskApp: App {
    @StateObject private var store = DemoStore()
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store).tint(.coffeeYellow).preferredColorScheme(.dark)
        }
    }
}

extension Color {
    static let coffeeYellow = Color(red: 1, green: 0.83, blue: 0.28)
    static let coffeeCanvas = Color(red: 0.045, green: 0.045, blue: 0.05)
    static let coffeePanel = Color(red: 0.10, green: 0.10, blue: 0.11)
    static let coffeeRaised = Color(red: 0.17, green: 0.17, blue: 0.18)
    static let coffeeText = Color(red: 0.97, green: 0.97, blue: 0.96)
    static let coffeeInk = Color(red: 0.13, green: 0.11, blue: 0.09)
}

struct PrimaryButton: View {
    let title: String
    var disabled = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.headline).foregroundStyle(disabled ? Color.secondary : Color.coffeeInk)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(disabled ? Color.coffeeRaised : .coffeeYellow, in: RoundedRectangle(cornerRadius: 19))
        }.buttonStyle(.plain).disabled(disabled)
    }
}

struct CoffeeCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.coffeePanel, in: RoundedRectangle(cornerRadius: 20))
    }
}

struct CoffeeScreen<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) { content }.padding(.horizontal, 18).padding(.vertical, 16)
        }.background(Color.coffeeCanvas.ignoresSafeArea()).scrollDismissesKeyboard(.interactively)
    }
}

struct CoffeeBottom<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 10) { content }.padding(.horizontal, 20).padding(.vertical, 12)
            .background(Color.coffeeCanvas)
    }
}

enum PreviewTools {
    static var enabled: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("--qa-preview")
        #else
        return false
        #endif
    }
}

enum Route: Hashable { case drink(String), cart, profile(Bool), places, time, review, orders, order(UUID), support(UUID?), settings }

struct RootView: View {
    @EnvironmentObject var store: DemoStore
    @State private var path: [Route] = []
    @State private var offices = false
    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.office == nil { OfficeView(onSelected: {}) }
                else { MenuView(path: $path, changeOffice: { offices = true }) }
            }
            .navigationTitle("Кофе до столика")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .drink(let id): if let drink = Drink.menu.first(where: { $0.id == id }) { DrinkView(drink: drink, path: $path) }
                case .cart: CartView(path: $path)
                case .profile(let checkout): ProfileView(checkout: checkout, path: $path)
                case .places: PlacesView(path: $path)
                case .time: TimeView(path: $path)
                case .review: ReviewView(path: $path)
                case .orders: OrdersView(path: $path)
                case .order(let id): OrderView(id: id, path: $path)
                case .support(let id): SupportView(initialOrderID: id)
                case .settings: SettingsView(path: $path)
                }
            }
        }
        .sheet(isPresented: $offices) {
            NavigationStack {
                OfficeView { path = []; offices = false }
                    .navigationTitle("Бизнес-центр").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { offices = false }.foregroundStyle(Color.coffeeText) } }
            }
        }
        .alert("Проверьте действие", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("Понятно") { store.error = nil }
        } message: { Text(store.error ?? "") }
    }
}

// Kept for internal compatibility; safety context is shown at payment/support.
struct DemoFooter: View { var body: some View { EmptyView() } }

struct OfficeView: View {
    @EnvironmentObject var store: DemoStore
    var onSelected: () -> Void
    @State private var pending: Office?
    var body: some View {
        CoffeeScreen {
            Image(systemName: "cup.and.saucer.fill").font(.system(size: 38)).foregroundStyle(Color.coffeeInk)
                .frame(width: 76, height: 76).background(Color.coffeeYellow, in: RoundedRectangle(cornerRadius: 25))
            Text("Кофе к вашему столу").font(.system(size: 34, weight: .heavy, design: .rounded)).foregroundStyle(Color.coffeeText)
            Text("Выберите бизнес-центр").font(.title3).foregroundStyle(.secondary)
            ForEach(Office.samples) { office in
                Button {
                    if store.office != nil && store.office?.id != office.id && !store.state.cart.isEmpty { pending = office }
                    else { store.selectOffice(office); if store.error == nil { onSelected() } }
                } label: {
                    CoffeeCard {
                        HStack(spacing: 14) {
                            Image(systemName: "building.2.fill").font(.title2).frame(width: 48, height: 48).background(Color.coffeeCanvas, in: RoundedRectangle(cornerRadius: 14))
                            VStack(alignment: .leading, spacing: 6) { Text(office.name).font(.headline); Text(office.address).font(.subheadline).foregroundStyle(.secondary) }
                            Spacer()
                            Image(systemName: store.office?.id == office.id ? "checkmark.circle.fill" : "chevron.right").font(.headline)
                        }
                    }.foregroundStyle(Color.coffeeText)
                }.buttonStyle(.plain)
            }
            Text("Доступность доставки пока тестовая").font(.caption).foregroundStyle(.secondary)
        }
        .confirmationDialog("При смене офиса корзина будет очищена", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
            Button("Сменить офис", role: .destructive) { if let office = pending { store.selectOffice(office); if store.error == nil { onSelected() } }; pending = nil }
            Button("Отмена", role: .cancel) { pending = nil }
        }
    }
}

struct MenuView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    let changeOffice: () -> Void
    @State private var category = "Все"
    @State private var search = ""
    private var drinks: [Drink] {
        Drink.menu.filter { drink in
            (category == "Все" || (category == "Кофе" ? drink.coffee : !drink.coffee)) &&
            (search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || drink.name.localizedCaseInsensitiveContains(search.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
    }
    var body: some View {
        CoffeeScreen {
            Button(action: changeOffice) {
                HStack(spacing: 8) { Image(systemName: "location.fill"); Text(store.office?.name ?? "Выберите офис").lineLimit(1); Image(systemName: "chevron.down").font(.caption.bold()); Spacer(minLength: 0) }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.coffeeText)
            }.buttonStyle(.plain)
            Text("Меню").font(.system(size: 31, weight: .bold)).foregroundStyle(Color.coffeeText)
            if let office = store.office { Text(office.cafe.components(separatedBy: " · ").first ?? office.cafe).font(.subheadline).foregroundStyle(.secondary) }
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Найти напиток", text: $search).font(.subheadline)
                if !search.isEmpty { Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain).accessibilityLabel("Очистить поиск") }
            }.padding(12).background(Color.coffeePanel, in: RoundedRectangle(cornerRadius: 14))
            HStack(spacing: 8) {
                ForEach(["Все", "Кофе", "Без кофе"], id: \.self) { value in
                    Button { category = value } label: {
                        Text(value).font(.subheadline.weight(.semibold)).foregroundStyle(category == value ? Color.coffeeInk : Color.coffeeText).padding(.horizontal, 16).padding(.vertical, 12)
                            .background(category == value ? Color.coffeeYellow : .coffeePanel, in: Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(category == value ? .isSelected : [])
                }
            }
            if drinks.isEmpty { Text("Ничего не найдено").foregroundStyle(.secondary).padding(.vertical, 24) }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(drinks) { drink in
                    Button { path.append(.drink(drink.id)) } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            Image(drink.id).resizable().scaledToFit().frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 18))
                                .accessibilityHidden(true)
                            Text(drink.name).font(.headline).lineLimit(1)
                            HStack {
                                Text(drink.available ? "от \(drink.base) ₽" : "Нет в наличии").font(.subheadline.weight(.semibold)).lineLimit(1)
                                Spacer(minLength: 0)
                                if drink.available { Image(systemName: "plus").font(.body.weight(.medium)).frame(width: 34, height: 34).foregroundStyle(Color.coffeeInk).background(Color.coffeeYellow, in: Circle()) }
                            }
                        }.padding(10).frame(maxWidth: .infinity, alignment: .leading).background(Color.coffeePanel, in: RoundedRectangle(cornerRadius: 18))
                            .foregroundStyle(Color.coffeeText).opacity(drink.available ? 1 : 0.55)
                    }.buttonStyle(.plain).disabled(!drink.available)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            CoffeeBottom {
                if !store.state.cart.isEmpty {
                    PrimaryButton(title: "Корзина · \(store.total) ₽") { path.append(.cart) }
                }
                HStack {
                    navItem("Меню", icon: "cup.and.saucer.fill", selected: true) { path = [] }
                    navItem("Корзина", icon: "basket") { path.append(.cart) }
                    navItem("Заказы", icon: "receipt") { path.append(.orders) }
                    navItem("Профиль", icon: "person.crop.circle") { path.append(.profile(false)) }
                }
            }
        }
    }
    private func navItem(_ title: String, icon: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) { Image(systemName: icon).font(.system(size: 21)); Text(title).font(.caption2.weight(.semibold)) }
                .frame(maxWidth: .infinity, minHeight: 48).foregroundStyle(selected ? Color.coffeeYellow : Color.secondary)
                .background(selected ? Color.coffeeYellow.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 15))
        }.buttonStyle(.plain)
    }
}

struct ChoiceRow<T: Hashable>: View {
    let title: String
    @Binding var selection: T
    let choices: [(T, String)]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).foregroundStyle(Color.coffeeText)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 95), spacing: 8)], spacing: 8) {
                ForEach(choices.indices, id: \.self) { index in
                    let choice = choices[index]
                    Button { selection = choice.0 } label: {
                        Text(choice.1).font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
                            .foregroundStyle(selection == choice.0 ? Color.coffeeInk : Color.coffeeText).padding(8).frame(maxWidth: .infinity, minHeight: 46)
                            .background(selection == choice.0 ? Color.coffeeYellow : .coffeeRaised, in: RoundedRectangle(cornerRadius: 13))
                    }.buttonStyle(.plain).accessibilityAddTraits(selection == choice.0 ? .isSelected : [])
                }
            }
        }
    }
}

struct DrinkView: View {
    let drink: Drink
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    @State private var options = Options()
    @State private var quantity = 1
    @State private var extrasExpanded = false
    init(drink: Drink, path: Binding<[Route]>) {
        self.drink = drink; self._path = path
        var initial = Options(); if drink.id == "filter" { initial.milk = "Без молока" }; self._options = State(initialValue: initial)
    }
    var price: Int { (try? options.price(for: drink)) ?? 0 }
    var body: some View {
        CoffeeScreen {
            Image(drink.id).resizable().scaledToFit().frame(maxWidth: .infinity).frame(maxHeight: 300).clipShape(RoundedRectangle(cornerRadius: 28)).accessibilityLabel(drink.name)
            HStack { Text(drink.name).font(.system(size: 30, weight: .bold)); Spacer(); Text("\(price) ₽").font(.title2.weight(.semibold)) }.foregroundStyle(Color.coffeeText)
            CoffeeCard {
                VStack(alignment: .leading, spacing: 20) {
                    ChoiceRow(title: "Объём", selection: $options.size, choices: [(250, "250 мл"), (350, "350 мл +50 ₽")])
                    ChoiceRow(title: "Температура", selection: $options.temperature, choices: ["Горячий", "Тёплый", "Со льдом"].map { ($0, $0) })
                    Divider()
                    DisclosureGroup(isExpanded: $extrasExpanded) {
                        VStack(alignment: .leading, spacing: 18) {
                            if drink.id != "filter" { ChoiceRow(title: "Молоко", selection: $options.milk, choices: [("Обычное", "Обычное"), ("Овсяное", "Овсяное +50 ₽"), ("Без молока", "Без молока")]) }
                            ChoiceRow(title: "Сироп", selection: $options.syrup, choices: [("Без сиропа", "Без сиропа"), ("Ваниль", "Ваниль +30 ₽"), ("Карамель", "Карамель +30 ₽")])
                            ChoiceRow(title: "Посыпка", selection: $options.topping, choices: [("Без посыпки", "Без посыпки"), ("Корица", "Корица +20 ₽"), ("Шоколад", "Шоколад +30 ₽")])
                            ChoiceRow(title: "Сахар", selection: $options.sugar, choices: [(0, "Без сахара"), (1, "1 порция"), (2, "2 порции")])
                            if drink.coffee { Toggle("Дополнительный шот +60 ₽", isOn: $options.shot).tint(.coffeeYellow) }
                        }.padding(.top, 14)
                    } label: {
                        Label("Молоко и добавки", systemImage: "slider.horizontal.3").font(.headline).foregroundStyle(Color.coffeeText)
                    }.tint(.coffeeYellow)
                }
            }
        }.navigationTitle(drink.name).navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                CoffeeBottom {
                    Stepper("Количество: \(quantity)", value: $quantity, in: 1...20)
                    PrimaryButton(title: "Добавить · \(price * quantity) ₽", disabled: !drink.available || price == 0) { store.add(CartItem(drinkID: drink.id, options: options, quantity: quantity)); if store.error == nil { path.removeLast() } }
                }
            }
    }
}

struct CartView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    var body: some View {
        CoffeeScreen {
            if store.state.cart.isEmpty {
                ContentUnavailableView("Корзина пуста", systemImage: "basket", description: Text("Выберите любимый напиток"))
                PrimaryButton(title: "К меню") { path = [] }
            } else {
                ForEach(store.state.cart) { item in
                    CoffeeCard {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .top, spacing: 12) {
                                Color.clear.frame(width: 72, height: 72).overlay { Image(item.drinkID).resizable().scaledToFill() }.clipped().clipShape(RoundedRectangle(cornerRadius: 14))
                                VStack(alignment: .leading, spacing: 6) { Text(item.drink?.name ?? "Напиток").font(.headline); Text(item.options.description).font(.caption).foregroundStyle(.secondary) }
                                Spacer(minLength: 0)
                                Button { store.update { $0.cart.removeAll { $0.id == item.id } } } label: { Image(systemName: "trash").foregroundStyle(Color.coffeeText).frame(width: 44, height: 44) }.buttonStyle(.plain).accessibilityLabel("Удалить напиток")
                            }
                            HStack {
                                Stepper("\(item.quantity) шт.", value: Binding(get: { item.quantity }, set: { count in store.update { s in if let i = s.cart.firstIndex(where: { $0.id == item.id }) { s.cart[i].quantity = count } } }), in: 1...20)
                                Text("\(((try? item.unitPrice()) ?? 0) * item.quantity) ₽").font(.headline)
                            }
                        }
                    }
                }
                CoffeeCard { VStack(spacing: 12) { LabeledContent("Напитки", value: "\(store.total - 40) ₽"); LabeledContent("Доставка", value: "40 ₽"); Divider(); LabeledContent("Итого", value: "\(store.total) ₽").font(.headline) } }
                Button("Выбрать ещё напиток") { path = [] }.font(.headline).foregroundStyle(Color.coffeeText)
            }
        }.navigationTitle("Корзина").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !store.state.cart.isEmpty {
                    CoffeeBottom { PrimaryButton(title: "Продолжить · \(store.total) ₽") { path.append(store.state.demoName.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 ? .profile(true) : .places) } }
                }
            }
    }
}

struct ProfileView: View {
    @EnvironmentObject var store: DemoStore
    let checkout: Bool
    @Binding var path: [Route]
    @State private var name = ""
    @State private var editing = false
    @FocusState private var nameFocused: Bool
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func next(_ value: String) {
        nameFocused = false
        store.update { $0.demoName = value }
        guard store.error == nil else { return }
        if checkout { path.append(.places) } else { editing = false }
    }
    var body: some View {
        CoffeeScreen {
            if checkout || editing {
                Text(checkout ? "Как к вам обращаться?" : "Ваше имя").font(.title2.weight(.semibold))
                CoffeeCard {
                    TextField("Например, Саша", text: $name).textContentType(.nickname).focused($nameFocused).submitLabel(.continue)
                        .onChange(of: name) { _, value in name = String(value.prefix(40)) }
                        .onSubmit { if trimmedName.count >= 2 { next(trimmedName) } }
                }
                Text("Для теста используйте вымышленное имя.").font(.caption).foregroundStyle(.secondary)
                PrimaryButton(title: checkout ? "Продолжить" : "Сохранить", disabled: trimmedName.count < 2) { next(trimmedName) }
                if checkout { Button("Продолжить как гость") { next("Гость") }.font(.headline).foregroundStyle(Color.coffeeYellow).frame(maxWidth: .infinity, minHeight: 44) }
                else { Button("Отмена") { name = store.state.demoName; editing = false }.frame(maxWidth: .infinity, minHeight: 44) }
            } else {
                Button { name = store.state.demoName; editing = true } label: {
                    CoffeeCard {
                        HStack(spacing: 14) {
                            Image(systemName: "person.crop.circle.fill").font(.system(size: 36)).foregroundStyle(Color.coffeeInk).frame(width: 62, height: 62).background(Color.coffeeYellow, in: Circle())
                            VStack(alignment: .leading, spacing: 5) {
                                Text(store.state.demoName.isEmpty ? "Гость" : store.state.demoName).font(.title3.weight(.semibold))
                                Text("Редактировать имя").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }.foregroundStyle(Color.coffeeText)
                    }
                }.buttonStyle(.plain)
                CoffeeCard {
                    VStack(spacing: 0) {
                        profileRow("Мои заказы", icon: "receipt") { path.append(.orders) }
                        Divider()
                        profileRow("Поддержка", icon: "bubble.left.and.bubble.right") { path.append(.support(nil)) }
                    }
                }
                if !store.state.orders.isEmpty {
                    Text("Последние заказы").font(.title3.weight(.semibold)).padding(.top, 8)
                    ForEach(Array(store.state.orders.prefix(3))) { order in
                        Button { path.append(.order(order.id)) } label: {
                            CoffeeCard {
                                HStack(spacing: 12) {
                                    if let item = order.items.first { Image(item.drinkID).resizable().scaledToFit().frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 10)).accessibilityHidden(true) }
                                    VStack(alignment: .leading, spacing: 4) { Text("\(order.total) ₽").font(.headline); Text(order.created.officeTime()).font(.caption).foregroundStyle(.secondary) }
                                    Spacer(); Text(order.status.title).font(.caption).foregroundStyle(order.isArchived ? Color.secondary : Color.coffeeYellow)
                                }.foregroundStyle(Color.coffeeText)
                            }
                        }.buttonStyle(.plain)
                    }
                    Button("Вся история") { path.append(.orders) }.foregroundStyle(Color.coffeeYellow).frame(maxWidth: .infinity, minHeight: 44)
                }
                if PreviewTools.enabled { Button("Инструменты проверки") { path.append(.settings) } }
            }
        }.navigationTitle(checkout ? "Оформление" : "Профиль").navigationBarTitleDisplayMode(.inline)
          .onAppear { if name.isEmpty { name = store.state.demoName } }
    }
    private func profileRow(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(Color.coffeeYellow).frame(width: 28)
                Text(title).foregroundStyle(Color.coffeeText)
                Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, minHeight: 50).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
