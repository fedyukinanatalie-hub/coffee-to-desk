import SwiftUI

struct SupportView: View {
    @EnvironmentObject var store: DemoStore
    let initialOrderID: UUID?
    @State private var selectedID: UUID?
    @State private var text = ""
    private let faq: [(String, String)] = [
        ("Можно изменить место или отменить заказ?", "После оплаты самостоятельно отменить заказ или изменить место нельзя."),
        ("Что делать, если кофе не найден?", "Откройте поддержку из нужного заказа: его ID будет добавлен к обращению."),
        ("Деньги действительно списываются?", "Нет. Оплата и возврат — локальные демонстрации без настоящих транзакций."),
        ("Как повторить заказ?", "Откройте его в истории и нажмите «Повторить». Место и время выбираются заново, цена пересчитывается."),
        ("Почему нет моего офиса?", "Список предварительный. Наличие здания в каталоге не означает, что доставка или кофейня согласованы.")
    ]
    var body: some View {
        List {
            Section("Частые вопросы") { ForEach(faq.indices, id: \.self) { i in DisclosureGroup(faq[i].0) { Text(faq[i].1).padding(.vertical, 8) } } }
            Section("Обращение") {
                Picker("Заказ", selection: $selectedID) { Text("Общий вопрос").tag(nil as UUID?); ForEach(store.state.orders) { order in Text(order.shortID).tag(Optional(order.id)) } }
                Text(selectedID.flatMap { id in store.state.orders.first { $0.id == id }?.shortID }.map { "В обращение добавлен ID: \($0)" } ?? "Обращение без заказа").font(.footnote)
                Text("Демо-чат · ответы автоматические, оператор не подключён.").font(.subheadline)
            }
            Section("Чат с поддержкой") {
                ForEach(store.state.messages.filter { $0.orderID == selectedID }) { message in
                    VStack(alignment: .leading, spacing: 14) {
                        Text(message.text).frame(maxWidth: .infinity, alignment: .trailing).padding(14).background(Color.coffeeYellow.opacity(0.20)).clipShape(RoundedRectangle(cornerRadius: 18))
                        Label("Поддержка · автоответ", systemImage: "bubble.left.and.bubble.right").font(.caption).foregroundStyle(.secondary)
                        Text("Спасибо! После оформления изменить место или самостоятельно отменить заказ нельзя.").padding(14).background(Color(.secondarySystemGroupedBackground)).clipShape(RoundedRectangle(cornerRadius: 18))
                    }.padding(.vertical, 6)
                }
                TextField("Напишите, чем помочь (без личных данных)", text: $text, axis: .vertical).lineLimit(3...6).onChange(of: text) { _, value in text = String(value.prefix(1000)) }
                PrimaryButton(title: "Отправить сообщение", disabled: text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) { store.send(text, orderID: selectedID); if store.error == nil { text = "" } }
            }
        }.checkoutSurface().navigationTitle("Поддержка").onAppear { selectedID = initialOrderID }
    }
}
struct SettingsView: View {
    @EnvironmentObject var store: DemoStore
    @Binding var path: [Route]
    @State private var resetConfirmation = false
    var body: some View {
        Form {
            Section("Сценарии") { Toggle("Нет доступных интервалов", isOn: Binding(get: { store.state.noSlots }, set: { value in store.update { $0.noSlots = value; if value { $0.slot = nil } } })) }
            Section("О данных") { Text("Демо хранится только на этом устройстве в локальном JSON-файле. Ни телефон, ни платёжные реквизиты не собираются. Не вводите реальные данные. Это не защищённая авторизация и не результат пилота METRIC-002."); Text("Реальные названия БЦ используются в предварительном каталоге. Кофейни, цены и места тестовые; партнёрство и доставка не подтверждены.") }
            Section { Button("Сбросить все демо-данные", role: .destructive) { resetConfirmation = true } }
        }.navigationTitle("Настройки демо")
        .confirmationDialog("Удалить профиль, корзину, историю и сообщения на этом устройстве?", isPresented: $resetConfirmation, titleVisibility: .visible) { Button("Сбросить", role: .destructive) { store.reset(); if store.error == nil { path = [] } }; Button("Отмена", role: .cancel) {} }
    }
}
