import test from 'node:test';
import assert from 'node:assert/strict';
import { freshState, placeOrder, selectOffice } from '../client/core.js';
import { changeOrder, compareUrgency, nextStep, orderGroup } from '../client/courier/orders.js';

function checkout(now = Date.UTC(2026, 11, 25, 10)) {
  const state = selectOffice(freshState(), 'moscow-wtc');
  state.placeId = 'demo-desk';
  state.profile = { name: 'Тест' };
  state.courierComment = 'У окна';
  state.cart = [{ drinkId: 'latte', size: '250', milk: 'regular', extra: 'none', qty: 2 }];
  state.slot = { id: 'asap' };
  return placeOrder(state, { now }).order;
}

test('customer snapshot survives claim, readiness, pickup and delivery', () => {
  const placed = checkout();
  assert.equal(orderGroup(placed), 'new');
  const assigned = changeOrder(placed, 'claim', { courier: ' Саша ' });
  assert.equal(assigned.courierDemo.courier, 'Саша');
  assert.equal(orderGroup(assigned), 'active');
  assert.throws(() => changeOrder(assigned, 'claim', { courier: 'Маша' }));
  assert.throws(() => changeOrder(assigned, 'pickup'));
  const ready = changeOrder(assigned, 'ready');
  assert.equal(nextStep(ready)[0], 'pickup');
  const transit = changeOrder(ready, 'pickup');
  const delivered = changeOrder(transit, 'deliver');
  assert.equal(delivered.status, 'delivered');
  assert.equal(delivered.photo, true);
  assert.equal(orderGroup(delivered), 'closed');
  assert.throws(() => changeOrder(delivered, 'deliver'));
  for (const key of ['id', 'place', 'office', 'profile', 'items', 'courierComment', 'delivery']) {
    assert.deepEqual(delivered[key], placed[key]);
  }
});

test('wait updates only the current ETA; an access issue can be resumed', () => {
  const placed = checkout();
  const assigned = changeOrder(placed, 'claim', { courier: 'Саша' });
  const delayed = changeOrder(assigned, 'issue', { issue: 'delayed' });
  assert.deepEqual(delayed.delivery, placed.delivery);
  assert.equal(delayed.expected.end, placed.expected.end + 15 * 60_000);
  assert.throws(() => changeOrder(delayed, 'issue', { issue: 'delayed' }));
  const transit = changeOrder(changeOrder(delayed, 'ready'), 'pickup');
  const blocked = changeOrder(transit, 'issue', { issue: 'access' });
  assert.equal(blocked.status, 'blocked');
  assert.throws(() => changeOrder(blocked, 'deliver'));
  const resumed = changeOrder(blocked, 'resume');
  assert.equal(resumed.status, 'transit');
  assert.equal(resumed.courierDemo.issue, undefined);
  assert.equal(resumed.courierDemo.courier, 'Саша');
});

test('orders with earlier expected deadlines go first', () => {
  const first = checkout();
  const second = checkout(first.createdAt + 60_000);
  assert.deepEqual([second, first].sort(compareUrgency), [first, second]);
});
