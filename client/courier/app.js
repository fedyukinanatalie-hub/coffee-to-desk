import { STORAGE_KEY, placeText, modifiers, MILKS, EXTRAS, TEMPERATURES, TOPPINGS, SUGARS, SHOTS } from '../core.js';
import { ORDER_LOCK, ISSUE_LABELS, isDispatchable, orderLabel, nextStep, changeOrder, orderGroup, compareUrgency } from './orders.js';

const byId = id => document.getElementById(id);
const queue = byId('queue');
const details = byId('details');
const workspace = byId('workspace');
const dialog = byId('action-dialog');
const nameInput = byId('courier-name');
const buttons = [...document.querySelectorAll('[data-group]')];
const clock = new Intl.DateTimeFormat('ru-RU', { hour: '2-digit', minute: '2-digit', timeZone: 'Europe/Moscow' });
const calendar = new Intl.DateTimeFormat('ru-RU', { day: 'numeric', month: 'short', timeZone: 'Europe/Moscow' });
const nameKey = 'coffee-to-desk-courier-name';
let group = 'new';
let selectedId;
let pending = false;

function el(tag, text, className) {
  const node = document.createElement(tag);
  if (text !== undefined) node.textContent = text;
  if (className) node.className = className;
  return node;
}

function control(text, click, className) {
  const button = el('button', text, className);
  button.type = 'button';
  button.disabled = pending;
  button.onclick = click;
  return button;
}

function read() {
  const raw = localStorage.getItem(STORAGE_KEY);
  if (!raw) return null;
  const state = JSON.parse(raw);
  if (state.version !== 1 || !Array.isArray(state.orders)) throw new Error('Не удалось прочитать очередь. Откройте клиентское меню и проверьте демо-данные.');
  return state;
}

function feedback(message) {
  byId('feedback').textContent = message;
  byId('feedback').hidden = !message;
}

function showGroup(next) {
  group = next;
  selectedId = undefined;
  workspace.classList.remove('show-detail');
  render();
}

function openOrder(id) {
  selectedId = id;
  workspace.classList.add('show-detail');
  render();
  details.querySelector('h2')?.focus({ preventScroll: true });
}

function windowLabel(slot, full = false) {
  if (!Number.isFinite(slot?.start) || !Number.isFinite(slot?.end)) return 'Время уточняется';
  const times = clock.format(slot.start) + '–' + clock.format(slot.end);
  return full ? calendar.format(slot.start) + ' · ' + times + ' МСК' : times;
}

function badge(order) {
  const status = el('span', orderLabel(order), 'badge');
  if (order.status === 'blocked') status.dataset.tone = 'attention';
  else if (order.courierDemo?.ready || order.status === 'delivered') status.dataset.tone = 'ready';
  return status;
}

function empty(container, title, caption) {
  const block = el('div', undefined, 'empty');
  block.append(el('strong', title));
  if (caption) block.append(el('p', caption));
  container.replaceChildren(block);
}

function showQueue(orders) {
  if (!orders.length) {
    const filtered = Boolean(byId('search').value.trim());
    const titles = { new: 'Новых заказов пока нет', active: 'Нет заказов в работе', closed: 'История пока пуста' };
    empty(queue, filtered ? 'Ничего не нашли' : titles[group],
      filtered ? 'Попробуйте другой запрос.' : group === 'new' ? 'Оформите заказ в клиентском меню, чтобы проверить очередь.' : '');
    return;
  }
  queue.replaceChildren(...orders.map(order => {
    const entry = control(undefined, () => openOrder(order.id), 'entry');
    if (selectedId === order.id) entry.setAttribute('aria-current', 'true');
    const meta = el('span', undefined, 'entry-meta');
    meta.append(el('span', order.id, 'meta'), badge(order));
    const delivery = [
      order.office?.name, windowLabel(order.expected || order.delivery), order.courierDemo?.courier
    ].filter(Boolean).join(' · ');
    entry.append(meta, el('strong', placeText(order.place)), el('span', delivery, 'meta'));
    return entry;
  }));
}

function drinkOptions(item) {
  const m = modifiers(item);
  const label = (options, value) => options.find(option => option.id === value)?.label;
  return [
    item.size && item.size + ' мл',
    item.milk === 'none' ? 'без молока' : label(MILKS, item.milk),
    label(TEMPERATURES, m.temperature),
    m.sugar === 'none' ? 'без сахара' : label(SUGARS, m.sugar) + ' сахара',
    item.extra !== 'none' && label(EXTRAS, item.extra),
    m.topping !== 'none' && label(TOPPINGS, m.topping),
    m.shot !== 'none' && label(SHOTS, m.shot)
  ].filter(Boolean).join(' · ');
}

function line(label, value) {
  const row = el('p');
  row.append(el('span', label + ' ', 'meta'), el('strong', value));
  return row;
}

function showDetails(order) {
  if (!order) {
    empty(details, 'Выберите заказ', 'Здесь будут место доставки, состав и следующее действие.');
    return;
  }
  const main = el('div', undefined, 'detail-main');
  const back = control('К списку', () => showGroup(group), 'mobile-back');
  const meta = el('div', undefined, 'detail-meta');
  meta.append(el('span', order.id, 'meta'), badge(order));
  const title = el('h2', placeText(order.place), 'place');
  title.tabIndex = -1;
  const destination = el('div', undefined, 'destination');
  destination.append(line('БЦ', order.office?.name || 'Уточняется'),
    line('Забрать в', order.office?.cafe || 'кофейне'),
    line('Обещано', windowLabel(order.delivery, true)));
  if (order.expected?.start !== order.delivery?.start && order.expected) {
    destination.append(line('Новое окно', windowLabel(order.expected, true)));
  }
  if (order.profile?.name) destination.append(line('Получатель', order.profile.name));
  if (order.courierDemo?.courier) destination.append(line('Курьер', order.courierDemo.courier));
  main.append(back, meta, title, destination);
  if (order.courierComment) main.append(el('p', order.courierComment, 'note'));
  const items = el('ul', undefined, 'items');
  for (const drink of order.items) {
    const item = el('li');
    const description = el('div');
    description.append(el('strong', drink.name), el('p', drinkOptions(drink), 'meta'));
    item.append(description, el('span', '× ' + drink.qty, 'qty'));
    items.append(item);
  }
  main.append(el('h3', 'Состав заказа'), items);
  details.replaceChildren(main);

  const step = nextStep(order);
  if (!step) return;
  const [action, label] = step;
  const actions = el('div', undefined, 'step');
  actions.append(control(label, () => {
    if (action === 'deliver') confirmDelivery(order);
    else void update(order.id, action);
  }, 'primary'));
  if (order.courierDemo?.courier && (order.status === 'transit'
      || (order.status === 'preparing' && !order.courierDemo.ready && order.scenario !== 'delay'))) {
    actions.append(control('Проблема', () => reportIssue(order), 'secondary'));
  }
  details.append(actions);
}

function render() {
  try {
    const orders = (read()?.orders || []).filter(isDispatchable);
    for (const button of buttons) {
      const status = button.dataset.group;
      button.setAttribute('aria-pressed', String(status === group));
      byId(status + '-count').textContent = orders.filter(order => orderGroup(order) === status).length;
    }
    const query = byId('search').value.trim().toLocaleLowerCase('ru');
    const listed = orders.filter(order => orderGroup(order) === group &&
      [order.id, order.office?.name, placeText(order.place)].join(' ').toLocaleLowerCase('ru').includes(query));
    listed.sort(group === 'closed' ? (a, b) => b.createdAt - a.createdAt : compareUrgency);
    const selected = orders.find(order => order.id === selectedId);
    if (!selected) workspace.classList.remove('show-detail');
    showQueue(listed);
    showDetails(selected);
  } catch (error) {
    feedback(error.message || 'Не удалось прочитать очередь.');
    empty(queue, 'Очередь недоступна');
    details.replaceChildren();
    workspace.classList.remove('show-detail');
  }
}

async function update(id, action, issue) {
  if (pending) return;
  const courier = nameInput.value.trim();
  if (action === 'claim' && !courier) {
    feedback('Укажите имя курьера, чтобы взять заказ.');
    nameInput.focus();
    return;
  }
  pending = true;
  feedback('');
  render();
  try {
    const transact = () => {
      const state = read();
      const index = state?.orders.findIndex(order => order.id === id) ?? -1;
      if (index < 0) throw new Error('Заказ больше недоступен.');
      const order = changeOrder(state.orders[index], action, { courier, issue });
      state.orders[index] = order;
      localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
      return orderGroup(order);
    };
    group = navigator.locks ? await navigator.locks.request(ORDER_LOCK, transact) : transact();
    feedback(action === 'issue' ? 'Проблема сохранена в демозаказе.' :
      action === 'deliver' ? 'Вручение подтверждено.' : 'Статус заказа обновлен.');
  } catch (error) {
    feedback(error.message || 'Не удалось сохранить статус. Попробуйте еще раз.');
  } finally {
    pending = false;
    render();
    details.querySelector('h2')?.focus({ preventScroll: true });
  }
}

function openDialog(title, body, label, apply) {
  const form = el('form');
  const actions = el('div', undefined, 'dialog-actions');
  const submit = el('button', label, 'primary');
  submit.type = 'submit';
  actions.append(submit, control('Назад', () => dialog.close(), 'secondary'));
  const heading = el('h2', title);
  heading.id = 'action-title';
  form.append(heading, body, actions);
  form.onsubmit = event => {
    event.preventDefault();
    dialog.close();
    apply();
  };
  dialog.setAttribute('aria-labelledby', heading.id);
  dialog.replaceChildren(form);
  dialog.showModal();
}

function confirmDelivery(order) {
  openDialog('Заказ передан?', el('p', placeText(order.place) + '. Клиент увидит статус доставки и демо-фото.'),
    'Да, заказ передан', () => update(order.id, 'deliver'));
}

function reportIssue(order) {
  const label = el('label', 'Причина');
  const select = el('select');
  const issues = order.status === 'preparing' ? ['delayed'] : ['access', 'recipient', 'damaged'];
  for (const issue of issues) {
    const option = el('option', ISSUE_LABELS[issue]);
    option.value = issue;
    select.append(option);
  }
  label.append(select);
  openDialog('Что случилось?', label, 'Сохранить', () => update(order.id, 'issue', select.value));
}

for (const button of buttons) button.onclick = () => showGroup(button.dataset.group);
byId('search').oninput = render;
nameInput.onchange = () => {
  try { localStorage.setItem(nameKey, nameInput.value.trim()); }
  catch { feedback('Имя сохранится только до закрытия страницы.'); }
};
window.addEventListener('storage', event => {
  if (event.key === STORAGE_KEY || event.key === null) render();
});
try { nameInput.value = localStorage.getItem(nameKey) || ''; } catch {}
render();
