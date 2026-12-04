import test from 'node:test';
import assert from 'node:assert/strict';
import {OFFICES,freshState,selectedOffice,selectOffice,migrateState,validateProfile,checkoutErrors,placeOrder,repeatOrder} from '../client/core.js';

const now=Date.parse('2026-12-03T10:00:00Z');
function ready(){const s=selectOffice(freshState(),'moscow-wtc');s.profile={name:'Демо'};s.cart=[{id:'one',drinkId:'latte',size:'250',milk:'regular',extra:'none',qty:1}];s.placeId='demo-desk';s.slot={id:'asap'};s.courierComment='У стола справа';return s;}

test('OFFICE: initial and unknown offices cannot be paid; name-only profile is valid',()=>{
  assert.equal(freshState().officeId,null);assert.equal(selectedOffice(freshState()),undefined);
  assert.equal(validateProfile({name:'Демо'}),true);
  for(const name of ['', ' ', 'А', 'я'.repeat(41)])assert.equal(validateProfile({name}),false);
  for(const officeId of [null,'unknown']){const s=ready();s.officeId=officeId;assert.ok(checkoutErrors(s,now).some(e=>e.includes('офис')));assert.throws(()=>placeOrder(s,{now}));}
  const s=ready(),before=structuredClone(s);assert.throws(()=>selectOffice(s,'unknown'));assert.deepEqual(s,before);
});

test('OFFICE: switching clears complete draft atomically and preserves history, profile and address book',()=>{
  const completed=placeOrder(ready(),{now});const s=repeatOrder(completed.state,completed.order.id);
  s.placeId='demo-desk';s.slot={id:'asap'};s.courierComment='Не переносить';s.chats=[{id:'chat',orderId:completed.order.id,text:'Тест'}];
  const before=structuredClone(s),next=selectOffice(s,'moscow-white-square');
  assert.deepEqual(s,before);assert.equal(next.officeId,'moscow-white-square');
  assert.deepEqual(next.cart,[]);assert.equal(next.placeId,null);assert.equal(next.slot,null);assert.equal(next.courierComment,'');assert.notEqual(next.draftId,s.draftId);
  for(const key of ['orders','profile','places','chats'])assert.deepEqual(next[key],s[key]);
  assert.deepEqual(selectOffice(s,'moscow-wtc'),s);
});

test('OFFICE: cross-office saved place is refused even when otherwise complete',()=>{
  const s=ready();s.placeId='oko-desk';assert.ok(checkoutErrors(s,now).some(e=>e.includes('место')));assert.throws(()=>placeOrder(s,{now}));
  const other=selectOffice(s,'moscow-white-square');other.cart=ready().cart;other.placeId='oko-room';other.slot={id:'asap'};
  const {order}=placeOrder(other,{now});assert.equal(order.office.id,'moscow-white-square');assert.equal(order.place.officeId,order.office.id);assert.equal(order.place.room,'Комета');
});

test('OFFICE: snapshot is independent of selected office, catalogue and saved-place edits',()=>{
  const {state,order}=placeOrder(ready(),{now});const before=structuredClone(order);
  assert.notStrictEqual(order.office,OFFICES[0]);assert.deepEqual(order.profile,{name:'Демо'});
  const switched=selectOffice(state,'moscow-white-square');switched.places[0].seat='99';switched.profile.name='Другая';
  assert.deepEqual(switched.orders[0],before);assert.deepEqual(order,before);
  assert.deepEqual(JSON.parse(JSON.stringify(switched)).orders[0],before);
});

test('OFFICE: migration strips phone without inventing office for legacy order or place',()=>{
  const legacy=ready();delete legacy.officeId;for(const p of legacy.places)delete p.officeId;
  legacy.profile.phone='+7 000 000-00-00';const historical=placeOrder(ready(),{now}).order;delete historical.office;historical.profile.phone='+7 000 000-00-00';legacy.orders=[historical];
  const before=structuredClone(legacy),next=migrateState(legacy);
  assert.deepEqual(legacy,before);assert.deepEqual(next.profile,{name:'Демо'});assert.deepEqual(next.orders[0].profile,{name:'Демо'});
  assert.equal(next.officeId,null);assert.equal(next.slot,null);assert.equal(next.placeId,null);assert.equal(next.orders[0].office,undefined);assert.equal(next.places[0].officeId,undefined);
  assert.equal(next.orders[0].place.seat,'12');assert.equal(next.orders[0].money.total,280);
  assert.deepEqual(migrateState(next),next);
});

test('OFFICE: repeat retains currently selected office but never prior location or comment',()=>{
  const first=placeOrder(ready(),{now});const s=selectOffice(first.state,'moscow-white-square');
  const repeated=repeatOrder(s,first.order.id);assert.equal(repeated.officeId,'moscow-white-square');assert.equal(repeated.placeId,null);assert.equal(repeated.slot,null);assert.equal(repeated.courierComment,'');
  repeated.placeId='oko-desk';repeated.slot={id:'asap'};
  const second=placeOrder(repeated,{now:now+1});assert.notEqual(second.order.id,first.order.id);assert.equal(second.order.office.id,'moscow-white-square');assert.equal(second.state.orders[1].office.id,'moscow-wtc');assert.equal(second.order.money.total,280);
});
