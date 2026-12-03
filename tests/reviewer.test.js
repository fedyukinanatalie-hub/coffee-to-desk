import test from 'node:test';
import assert from 'node:assert/strict';
import {freshState,validateProfile,validatePlace,unitPrice,totals,slots,slotValid,checkoutErrors,placeOrder,progressOrder,simulate,modifiers,repeatOrder} from '../client/core.js';

const now = Date.parse('2026-11-20T10:00:00Z');
function ready() {
  const s=freshState();s.officeId='moscow-wtc';
  s.profile={name:'Тест',phone:'+7 000 000-00-00'};
  s.cart=[{id:'item-a',drinkId:'cappuccino',size:'350',milk:'oat',extra:'vanilla',qty:2}];
  s.slot={id:'asap'};
  return s;
}

test('CHECK-005: варианты и несколько позиций дают точную сумму 920 ₽',()=>{
  const s=ready();
  s.cart.push({id:'item-b',drinkId:'filter',size:'250',milk:'none',extra:'none',qty:1});
  assert.equal(unitPrice(s.cart[0]),350);
  assert.deepEqual(totals(s.cart),{subtotal:880,delivery:40,total:920});
  const result=placeOrder(s,{now});
  assert.equal(result.order.money.total,920);
  assert.equal(result.order.items.reduce((sum,i)=>sum+i.unitPrice*i.qty,0)+result.order.money.delivery,920);
});

test('CHECK-005: пустой/неполный профиль, корзина и место запрещают оформление',()=>{
  assert.equal(validateProfile({name:' ',phone:'+7 000 000-00-00'}),false);
  assert.equal(validateProfile({name:'Тест'}),true);
  for(const modify of [s=>s.profile=null,s=>s.cart=[],s=>s.placeId='missing',s=>s.places[0].seat=' ',s=>s.slot=null]) {
    const s=ready(); modify(s); assert.ok(checkoutErrors(s,now).length>0);assert.throws(()=>placeOrder(s,{now}));assert.equal(s.orders.length,0);
  }
  assert.deepEqual(totals([]),{subtotal:0,delivery:0,total:0});
});

test('CHECK-005: стол и переговорная требуют разных полей',()=>{
  assert.equal(validatePlace({type:'desk',floor:'7',row:'А',seat:'12'}),true);
  assert.equal(validatePlace({type:'desk',floor:'7',room:'Орбита'}),false);
  assert.equal(validatePlace({type:'room',floor:'5',room:'Орбита'}),true);
  assert.equal(validatePlace({type:'room',floor:'5',row:'А',seat:'12'}),false);
  assert.equal(validatePlace({type:'room',floor:'0',room:'Орбита'}),false);
  const s=ready();s.placeId='demo-room';const {order}=placeOrder(s,{now});assert.equal(order.place.type,'room');assert.equal(order.place.room,'Орбита');
});

test('CHECK-005: недоступные напиток/молоко и недопустимое количество отклоняются',()=>{
  for(const patch of [{drinkId:'matcha'},{milk:'coconut'},{qty:0},{qty:21},{qty:1.5},{size:'999'},{extra:'missing'}]) {
    const s=ready();Object.assign(s.cart[0],patch);assert.throws(()=>placeOrder(s,{now}));assert.equal(s.orders.length,0);
  }
});

test('CHECK-005: прошедший, занятый и отсутствующий интервал недоступны',()=>{
  const all=slots(now);assert.ok(all.some(s=>s.start<now));assert.ok(all.some(s=>s.full));assert.ok(all.some(s=>slotValid(s,now)));
  for(const slot of [all.find(s=>s.start<now),all.find(s=>s.full)]){const s=ready();s.slot=slot;assert.equal(slotValid(slot,now),false);assert.throws(()=>placeOrder(s,{now}));}
  const s=ready();s.noSlots=true;assert.equal(slotValid(s.slot,now,true),false);assert.throws(()=>placeOrder(s,{now}));
});

test('CHECK-005: выбранный интервал повторно валидируется непосредственно при оплате',()=>{
  const s=ready();s.slot=slots(now).find(s=>slotValid(s,now));assert.equal(checkoutErrors(s,now).length,0);
  assert.throws(()=>placeOrder(s,{now:s.slot.start+1}));
});

test('CHECK-005: неуспешная оплата сохраняет весь черновик; повтор успешен',()=>{
  const s=ready(),before=structuredClone(s);assert.throws(()=>placeOrder(s,{fail:true,now}),/Демо-оплата не прошла/);assert.deepEqual(s,before);
  const {state,order}=placeOrder(s,{now});assert.equal(state.orders.length,1);assert.equal(order.payment,'paid');assert.equal(state.cart.length,0);
});

test('CHECK-005: повтор одного attemptId после успеха не создаёт второго заказа',()=>{
  const s=ready(),attemptId=s.draftId;const first=placeOrder(s,{attemptId,now});
  const second=placeOrder(first.state,{attemptId,now:now+1});const third=placeOrder(second.state,{attemptId,fail:true,now:now+2});
  assert.equal(second.order.id,first.order.id);assert.equal(third.order.id,first.order.id);assert.equal(third.state.orders.length,1);
  assert.throws(()=>placeOrder(first.state,{attemptId:'unrelated',now}));
});

test('CHECK-005: сохранённый заказ не связан ссылками с корзиной, местом и профилем',()=>{
  const s=ready();const {state,order}=placeOrder(s,{now});const before=structuredClone(order);
  s.cart[0].qty=9;s.profile.name='Другой';s.places[0].seat='99';
  state.places[0].floor='2';state.places[0].row='Ж';state.profile.name='Новое имя';
  assert.deepEqual(order,before);assert.equal(order.place.seat,'12');assert.equal(order.money.total,740);
});

test('CHECK-005: сериализация состояния сохраняет заказ и исключает повтор после восстановления',()=>{
  const s=ready(),attemptId=s.draftId;const original=placeOrder(s,{now});const restored=JSON.parse(JSON.stringify(original.state));
  assert.deepEqual(restored.orders[0],original.order);assert.deepEqual(restored.places,original.state.places);
  assert.equal(placeOrder(restored,{attemptId,now:now+5000}).state.orders.length,1);
});

test('CHECK-005: весь путь статусов завершается фото; завершённый заказ стабилен',()=>{
  let {order}=placeOrder(ready(),{now});assert.equal(order.status,'placed');assert.equal(order.photo,false);
  for(const status of ['preparing','transit','delivered']){order=progressOrder(order);assert.equal(order.status,status);}
  assert.equal(order.photo,true);assert.deepEqual(progressOrder(order),order);assert.throws(()=>simulate(order,'delay'));
});

test('CHECK-005: задержка сохраняет первоначальное время, недоступное место не доставляется',()=>{
  const {order}=placeOrder(ready(),{now});const delayed=simulate(order,'delay');assert.equal(delayed.expected.end,order.expected.end+15*60000);assert.deepEqual(delayed.delivery,order.delivery);
  const blocked=simulate(delayed,'blocked');assert.equal(blocked.status,'blocked');assert.equal(blocked.photo,false);assert.equal(progressOrder(blocked).status,'blocked');assert.deepEqual(blocked.place,order.place);
});

test('CHECK-005: отказ сервиса содержит причину и ожидаемый возврат всей суммы',()=>{
  const {order}=placeOrder(ready(),{now});const cancelled=simulate(order,'refusal');
  assert.equal(cancelled.status,'cancelled');assert.ok(cancelled.reason);assert.equal(cancelled.refund,'pending');assert.equal(cancelled.payment,'paid');assert.equal(cancelled.money.total,740);assert.equal(cancelled.photo,false);assert.deepEqual(progressOrder(cancelled),cancelled);
});

// New user requirements from 2026-11-24. Legacy fixtures above intentionally omit modifiers.
test('CHECK-005 update: all paid modifiers and quantity produce 920 ₽ exactly',()=>{
  const s=ready();Object.assign(s.cart[0],{temperature:'iced',topping:'chocolate',sugar:'two',shot:'one'});
  assert.equal(unitPrice(s.cart[0]),440);assert.deepEqual(totals(s.cart),{subtotal:880,delivery:40,total:920});
  const {order}=placeOrder(s,{now});assert.equal(order.money.total,920);
  assert.deepEqual(modifiers(order.items[0]),{temperature:'iced',topping:'chocolate',sugar:'two',shot:'one'});
});

test('CHECK-005 update: unknown modifiers and espresso for cocoa are rejected',()=>{
  for(const patch of [{temperature:'boiling'},{topping:'unknown'},{sugar:'three'},{shot:'two'},{drinkId:'cocoa',shot:'one'}]) {
    const s=ready();Object.assign(s.cart[0],patch);assert.throws(()=>placeOrder(s,{now}));assert.equal(s.orders.length,0);
  }
  const cocoa={...ready().cart[0],drinkId:'cocoa',size:'250',milk:'regular',extra:'none',temperature:'warm',topping:'cinnamon',sugar:'one',shot:'none',qty:1};
  assert.equal(unitPrice(cocoa),250);
  assert.equal(unitPrice({...cocoa,drinkId:'filter',milk:'none',topping:'none',shot:'one'}),240);
});

test('CHECK-005 update: every offered temperature and sugar combination is price-neutral',()=>{
  for(const temperature of ['hot','warm','iced'])for(const sugar of ['none','one','two']) {
    assert.equal(unitPrice({...ready().cart[0],temperature,sugar}),350);
  }
});

test('CHECK-005 update: repeat preserves source and requires fresh place and time',()=>{
  const s=ready();Object.assign(s.cart[0],{temperature:'iced',topping:'cinnamon',sugar:'one',shot:'one'});
  const first=placeOrder(s,{now}),before=structuredClone(first.state);
  const repeated=repeatOrder(first.state,first.order.id);
  assert.deepEqual(first.state,before);assert.deepEqual(repeated.orders[0],first.order);
  assert.notEqual(repeated.draftId,first.order.attemptId);assert.notEqual(repeated.draftId,first.state.draftId);assert.notEqual(repeated.cart[0].id,first.order.items[0].id);
  assert.equal(repeated.placeId,null);assert.equal(repeated.slot,null);assert.equal(repeated.orders.length,1);
  const errors=checkoutErrors(repeated,now);assert.ok(errors.some(x=>x.includes('место')));assert.ok(errors.some(x=>x.includes('время')));assert.throws(()=>placeOrder(repeated,{now}));
  repeated.cart[0].qty=1;assert.equal(first.order.items[0].qty,2);
  repeated.placeId='demo-room';repeated.slot={id:'asap'};
  const second=placeOrder(repeated,{now:now+60000});assert.equal(second.state.orders.length,2);assert.notEqual(second.order.id,first.order.id);assert.equal(second.order.place.type,'room');assert.equal(first.order.place.type,'desk');
});

test('CHECK-005 update: legacy saved orders display defaults and repeat at current demo prices',()=>{
  const original=placeOrder(ready(),{now});const legacy=JSON.parse(JSON.stringify(original.state));
  assert.equal(legacy.orders[0].items[0].temperature,undefined);
  // A historical price is intentionally different; new drafts must use MENU, not stored totals.
  legacy.orders[0].items[0].unitPrice=1;legacy.orders[0].money={subtotal:2,delivery:40,total:42};
  const repeated=repeatOrder(legacy,legacy.orders[0].id);
  assert.deepEqual(modifiers(repeated.cart[0]),{temperature:'hot',topping:'none',sugar:'none',shot:'none'});
  assert.equal(totals(repeated.cart).total,740);assert.equal(repeated.orders[0].money.total,42);
  assert.deepEqual(repeated.orders,legacy.orders);
});

test('CHECK-005 update: repeat failure is atomic for unavailable drink, milk or invalid modifier',()=>{
  for(const patch of [{drinkId:'matcha'},{milk:'coconut'},{topping:'no-longer-offered'}]){
    const original=placeOrder(ready(),{now}).state;Object.assign(original.orders[0].items[0],patch);
    original.cart=[{...ready().cart[0],id:'existing-cart'}];const before=structuredClone(original);
    assert.throws(()=>repeatOrder(original,original.orders[0].id),/больше недоступен/);assert.deepEqual(original,before);
  }
  assert.throws(()=>repeatOrder(freshState(),'missing'),/Заказ не найден/);
});

test('CHECK-005 update: new modifier snapshot survives editing draft and serialization',()=>{
  const s=ready();Object.assign(s.cart[0],{temperature:'warm',topping:'chocolate',sugar:'two',shot:'one'});
  const created=placeOrder(s,{now});s.cart[0].topping='none';s.cart[0].shot='none';
  const restored=JSON.parse(JSON.stringify(created.state));assert.equal(restored.orders[0].items[0].topping,'chocolate');assert.equal(restored.orders[0].items[0].shot,'one');assert.equal(restored.orders[0].money.total,920);
  const repeated=repeatOrder(restored,restored.orders[0].id);assert.equal(repeated.cart[0].temperature,'warm');assert.equal(repeated.cart[0].sugar,'two');
});
