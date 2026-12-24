import test from 'node:test';
import assert from 'node:assert/strict';
import {freshState,courierComment,checkoutErrors,placeOrder,repeatOrder,progressOrder,simulate} from '../client/core.js';

const now=Date.parse('2026-12-02T10:00:00Z');
function ready(comment='') {
  const state=freshState();state.officeId='moscow-wtc';
  state.profile={name:'Демо',phone:'+7 000 000-00-00'};
  state.cart=[{id:'reviewer-item',drinkId:'latte',size:'250',milk:'regular',extra:'none',qty:1}];
  state.slot={id:'asap'};
  state.courierComment=comment;
  return state;
}

test('DEC2: optional and legacy comments remain compatible; whitespace normalizes',()=>{
  assert.equal(freshState().courierComment,'');
  for(const text of ['', ' \n\t ', undefined]) {
    const state=ready(text);
    if(text===undefined)delete state.courierComment;
    assert.deepEqual(checkoutErrors(state,now),[]);
    assert.equal(placeOrder(state,{now}).order.courierComment,'');
  }
  assert.equal(courierComment('  Демо: постучите\nНе звоните ☕  '),'Демо: постучите\nНе звоните ☕');
});

test('DEC2: model enforces comment type and 500 UTF-16 unit limit before charging',()=>{
  assert.equal(placeOrder(ready('я'.repeat(500)),{now}).order.courierComment.length,500);
  for(const text of ['я'.repeat(501),null,42,{},['текст']]) {
    const state=ready(text),before=structuredClone(state);
    assert.ok(checkoutErrors(state,now).some(x=>x.includes('Комментарий')));
    assert.throws(()=>placeOrder(state,{now}),/Комментарий/);
    assert.deepEqual(state,before);
  }
});

test('DEC2: payment failure preserves comment; retry snapshots it and clears new draft',()=>{
  const state=ready('  Демо: у двери\nСтол справа ☕  '),before=structuredClone(state);
  assert.throws(()=>placeOrder(state,{now,fail:true}),/не прошла/);
  assert.deepEqual(state,before);
  const result=placeOrder(state,{now});
  assert.equal(result.order.courierComment,'Демо: у двери\nСтол справа ☕');
  assert.equal(result.state.courierComment,'');
  assert.equal(result.order.money.total,280);
  state.courierComment='Другой текст';result.state.courierComment='Следующий заказ';
  assert.equal(result.order.courierComment,'Демо: у двери\nСтол справа ☕');
});

test('DEC2: comment is ordinary text and survives serialization and order lifecycle',()=>{
  const text='</textarea><img src=x onerror="alert(1)"> & \'кавычки\'\n☕';
  const result=placeOrder(ready(text),{now});
  const restored=JSON.parse(JSON.stringify(result.state));
  assert.equal(restored.orders[0].courierComment,text);
  for(const changed of [progressOrder(result.order),simulate(result.order,'delay'),simulate(result.order,'blocked'),simulate(result.order,'refusal')])assert.equal(changed.courierComment,text);
});

test('DEC2: repeat clears comment, place and time without changing historical order',()=>{
  const result=placeOrder(ready('Постучите в переговорную'),{now});
  result.state.courierComment='Текущий черновик';
  const before=structuredClone(result.state),repeated=repeatOrder(result.state,result.order.id);
  assert.deepEqual(result.state,before);
  assert.equal(repeated.courierComment,'');assert.equal(repeated.placeId,null);assert.equal(repeated.slot,null);
  assert.equal(repeated.orders[0].courierComment,'Постучите в переговорную');
  const legacy=structuredClone(result.state);delete legacy.orders[0].courierComment;
  assert.equal(repeatOrder(legacy,result.order.id).courierComment,'');
});

test('DEC2: same payment attempt cannot change stored comment or duplicate order',()=>{
  const state=ready('Первый комментарий'),attemptId=state.draftId,result=placeOrder(state,{now});
  const restored=JSON.parse(JSON.stringify(result.state));restored.courierComment='Другая инструкция';
  const again=placeOrder(restored,{attemptId,now:now+1});
  assert.equal(again.state.orders.length,1);
  assert.equal(again.order.id,result.order.id);
  assert.equal(again.order.courierComment,'Первый комментарий');
  assert.equal(again.state.courierComment,'Другая инструкция');
});
