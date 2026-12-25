import { STATUS, simulate } from '../core.js';

export const ORDER_LOCK = 'coffee-demo-payment';
export const ISSUE_LABELS = {
  delayed: 'Кофе еще готовится',
  access: 'Нет доступа к месту',
  recipient: 'Получателя нет на месте',
  damaged: 'Напиток поврежден'
};

export const isDispatchable = order => order.demo === true && order.payment === 'paid';
export const isClosed = order => ['delivered', 'cancelled'].includes(order.status);

export function orderLabel(order) {
  if (order.status === 'blocked' && order.courierDemo?.issue) return ISSUE_LABELS[order.courierDemo.issue];
  if (order.status === 'preparing' && order.courierDemo?.ready) return 'Готов к выдаче';
  return STATUS[order.status] || 'Статус уточняется';
}

export function nextStep(order) {
  if (isClosed(order)) return null;
  if (order.status === 'blocked') return ['resume', 'Продолжить доставку'];
  if (!order.courierDemo?.courier) return ['claim', 'Взять заказ'];
  if (order.status === 'preparing') {
    return order.courierDemo.ready ? ['pickup', 'Забрал заказ'] : ['ready', 'Отметить готовность'];
  }
  if (order.status === 'transit') return ['deliver', 'Подтвердить вручение'];
  return null;
}

export function changeOrder(order, action, { courier, issue } = {}) {
  if (!isDispatchable(order) || isClosed(order)) throw new Error('Этот заказ уже закрыт или недоступен.');
  const current = order.courierDemo || {};
  if (action !== 'issue' && nextStep(order)?.[0] !== action) {
    throw new Error('Заказ уже изменился. Проверьте его текущий статус.');
  }

  switch (action) {
    case 'claim': {
      const name = courier?.trim();
      if (!name || name.length > 40) throw new Error('Укажите имя курьера до 40 символов.');
      return { ...order, status: order.status === 'placed' ? 'preparing' : order.status,
        courierDemo: { ...current, courier: name } };
    }
    case 'ready':
      return { ...order, courierDemo: { ...current, ready: true } };
    case 'pickup':
      return { ...order, status: 'transit', courierDemo: { ...current, ready: false } };
    case 'deliver':
      return { ...order, status: 'delivered', photo: true };
    case 'resume': {
      const { issue: previousIssue, previousStatus, ...details } = current;
      if (!['preparing', 'transit'].includes(previousStatus)) {
        throw new Error('Эта проблема создана в клиентской симуляции. Проверьте ее в клиентском приложении.');
      }
      return { ...order, status: previousStatus, scenario: 'normal', courierDemo: details };
    }
    case 'issue':
      if (!current.courier || order.status === 'blocked') throw new Error('Проблему можно отметить у активного заказа.');
      if (issue === 'delayed' && order.status === 'preparing' && !current.ready && order.scenario !== 'delay') {
        return simulate(order, 'delay');
      }
      if (!['access', 'recipient', 'damaged'].includes(issue) || order.status !== 'transit') {
        throw new Error('Эта причина недоступна на текущем этапе.');
      }
      return { ...simulate(order, 'blocked'), courierDemo: { ...current, issue, previousStatus: order.status } };
    default:
      throw new Error('Действие недоступно.');
  }
}

export function orderGroup(order) {
  if (isClosed(order)) return 'closed';
  return order.courierDemo?.courier || order.status === 'blocked' ? 'active' : 'new';
}

export function compareUrgency(a, b) {
  return (a.expected?.end ?? a.delivery?.end ?? Infinity) - (b.expected?.end ?? b.delivery?.end ?? Infinity)
    || a.createdAt - b.createdAt;
}
