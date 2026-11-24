export const STORAGE_KEY = 'coffee-to-desk-demo-v1';
export const DELIVERY_FEE = 40;
export const MENU = [
  {id:'cappuccino',name:'Капучино',description:'Эспрессо и воздушная молочная пена',price:220,category:'Кофе',color:'peach',tag:'Любимый ритуал',available:true,milk:true},
  {id:'latte',name:'Латте',description:'Мягкий кофе с большим количеством молока',price:240,category:'Кофе',color:'lavender',tag:'Нежный',available:true,milk:true},
  {id:'flat',name:'Флэт уайт',description:'Двойной эспрессо, молоко и тонкая пена',price:260,category:'Кофе',color:'sage',tag:'Покрепче',available:true,milk:true},
  {id:'filter',name:'Фильтр-кофе',description:'Чёрный кофе с нотами шоколада и орехов',price:180,category:'Кофе',color:'sand',tag:'Чистый вкус',available:true,milk:false},
  {id:'cocoa',name:'Какао',description:'Тёмный шоколад и тёплое молоко',price:230,category:'Без кофе',color:'pink',tag:'Без кофеина',available:true,milk:true},
  {id:'matcha',name:'Матча латте',description:'Зелёный чай и бархатное молоко',price:290,category:'Без кофе',color:'mint',tag:'Закончился',available:false,milk:true}
];
export const SIZES = [{id:'250',label:'250 мл',price:0},{id:'350',label:'350 мл',price:50}];
export const MILKS = [{id:'regular',label:'Обычное',price:0},{id:'oat',label:'Овсяное',price:50},{id:'coconut',label:'Кокосовое · нет',price:50,disabled:true}];
export const EXTRAS = [{id:'none',label:'Без добавок',price:0},{id:'vanilla',label:'Ваниль',price:30},{id:'caramel',label:'Карамель',price:30}];
export const TEMPERATURES = [{id:'hot',label:'Горячий',price:0},{id:'warm',label:'Тёплый',price:0},{id:'iced',label:'Со льдом',price:0}];
export const TOPPINGS = [{id:'none',label:'Без посыпки',price:0},{id:'cinnamon',label:'Корица',price:20},{id:'chocolate',label:'Шоколад',price:30}];
export const SUGARS = [{id:'none',label:'Без сахара',price:0},{id:'one',label:'1 порция',price:0},{id:'two',label:'2 порции',price:0}];
export const SHOTS = [{id:'none',label:'Без доп. шота',price:0},{id:'one',label:'+1 шот эспрессо',price:60}];
export function modifiers(item) {return {temperature:item.temperature??'hot',topping:item.topping??'none',sugar:item.sugar??'none',shot:item.shot??'none'};}
export const id = () => globalThis.crypto.randomUUID();
export const clone = value => structuredClone(value);
export function freshState() {
  return {version:1,profile:null,cart:[],places:[{id:'demo-desk',type:'desk',label:'Мой стол',floor:'7',row:'Б',seat:'12'},{id:'demo-room',type:'room',label:'Для встречи',floor:'5',room:'Орбита'}],placeId:'demo-desk',slot:null,draftId:id(),orders:[],chats:[],noSlots:false};
}
export function validateProfile(p) {return !!p && p.name.trim().length >= 2 && /^[+]?\d[\d ()-]*$/.test(p.phone) && p.phone.replace(/\D/g,'').length === 11;}
export function validatePlace(p) {
  return !!p && /^\d{1,2}$/.test(p.floor) && Number(p.floor)>0 && (p.type==='desk' ? !!p.row?.trim() && !!p.seat?.trim() : p.type==='room' && !!p.room?.trim());
}
export function placeText(p) {return p ? `${p.floor} этаж · ${p.type==='desk' ? `ряд ${p.row} · место ${p.seat}` : `переговорная «${p.room}»`}` : 'Место не выбрано';}
export function unitPrice(item) {
  const drink=MENU.find(x=>x.id===item.drinkId), size=SIZES.find(x=>x.id===item.size), milk=MILKS.find(x=>x.id===item.milk), extra=EXTRAS.find(x=>x.id===item.extra);
  if(!drink?.available || !size || !extra || !Number.isInteger(item.qty) || item.qty<1 || item.qty>20 || (drink.milk ? !milk || milk.disabled : item.milk!=='none')) throw new Error('Проверьте доступность и настройки напитка.');
  const chosen=modifiers(item);
  const temperature=TEMPERATURES.find(x=>x.id===chosen.temperature), topping=TOPPINGS.find(x=>x.id===chosen.topping), sugar=SUGARS.find(x=>x.id===chosen.sugar), shot=SHOTS.find(x=>x.id===chosen.shot);
  if(!temperature||!topping||!sugar||!shot||(drink.category!=='Кофе'&&chosen.shot!=='none'))throw new Error('Проверьте настройки: шот эспрессо доступен только для кофе.');
  return drink.price+size.price+(drink.milk?milk.price:0)+extra.price+temperature.price+topping.price+sugar.price+shot.price;
}
export function totals(cart) {const subtotal=cart.reduce((sum,item)=>sum+unitPrice(item)*item.qty,0);return {subtotal,delivery:cart.length?DELIVERY_FEE:0,total:subtotal+(cart.length?DELIVERY_FEE:0)};}
export function slots(now=Date.now()) {
  const start=Math.ceil(now/900000)*900000;
  return [-2,2,3,4,5].map((offset,i)=>({id:`slot-${start+offset*900000}`,start:start+offset*900000,end:start+(offset+1)*900000,full:i===2}));
}
export function slotValid(slot, now=Date.now(),noSlots=false) {return !noSlots && !!slot && (slot.id==='asap' || (!slot.full && slot.start>now && slot.end>slot.start));}
export function checkoutErrors(s,now=Date.now()) {
 const errors=[];
 if(!validateProfile(s.profile))errors.push('Укажите имя и полный номер телефона в профиле.');
 if(!s.cart.length)errors.push('Добавьте напиток в корзину.');
 try{totals(s.cart);}catch(e){errors.push(e.message);}
 if(!validatePlace(s.places.find(p=>p.id===s.placeId)))errors.push('Выберите и заполните место доставки.');
 if(!slotValid(s.slot,now,s.noSlots))errors.push('Выберите доступное будущее время доставки.');
 return errors;
}
export function placeOrder(state,{attemptId=state.draftId,fail=false,now=Date.now()}={}) {
 const old=state.orders.find(o=>o.attemptId===attemptId);
 if(old)return {state,order:old};
 if(attemptId!==state.draftId)throw new Error('Корзина изменилась. Проверьте заказ заново.');
 const errors=checkoutErrors(state,now);if(errors.length)throw new Error(errors.join(' '));
 if(fail)throw new Error('Демо-оплата не прошла. Деньги не списаны, корзина сохранена. Попробуйте ещё раз.');
 const next=clone(state),money=totals(state.cart), delivery=state.slot.id==='asap'?{id:'asap',start:now+20*60000,end:now+35*60000}:state.slot;
 const order={id:`DEMO-${attemptId.slice(0,8).toUpperCase()}`,attemptId,createdAt:now,profile:clone(state.profile),items:state.cart.map(item=>({...clone(item),name:MENU.find(d=>d.id===item.drinkId).name,unitPrice:unitPrice(item)})),money,place:clone(state.places.find(p=>p.id===state.placeId)),delivery:clone(delivery),expected:clone(delivery),status:'placed',payment:'paid',refund:null,scenario:'normal',photo:false,demo:true};
 next.orders.unshift(order);next.cart=[];next.slot=null;next.draftId=id();return {state:next,order};
}
export function progressOrder(order) {
 const o=clone(order);
 if(o.status==='delivered'||o.status==='cancelled'||o.status==='blocked')return o;
 if(o.status==='placed')o.status='preparing';
 else if(o.status==='preparing')o.status='transit';
 else {o.status='delivered';o.photo=true;}
 return o;
}
export function simulate(order,scenario) {
 const o=clone(order);
 if(['delivered','cancelled'].includes(o.status))throw new Error('Этот заказ уже завершён. Создайте новый для другого сценария.');
 o.scenario=scenario;
 if(scenario==='delay'){o.expected={...o.expected,start:o.expected.start+15*60000,end:o.expected.end+15*60000};}
 else if(scenario==='blocked'){o.status='blocked';o.photo=false;}
 else if(scenario==='refusal'){o.status='cancelled';o.refund='pending';o.reason='Кофейня не может исполнить заказ: нет свободного исполнителя.';o.photo=false;}
 return o;
}
export const STATUS={placed:'Оформлен',preparing:'Готовится',transit:'В пути',delivered:'Доставлен',blocked:'Место недоступно',cancelled:'Отменён сервисом'};

// A repeat is a new draft, repriced from today's demo menu. Historical orders remain intact.
export function repeatOrder(state,orderId) {
 const order=state.orders.find(o=>o.id===orderId);
 if(!order)throw new Error('Заказ не найден.');
 const cart=order.items.map(item=>({id:id(),drinkId:item.drinkId,size:item.size,milk:item.milk,extra:item.extra,qty:item.qty,...modifiers(item)}));
 try{totals(cart);}catch{throw new Error('Один из напитков или вариантов больше недоступен. Соберите новый заказ из меню.');}
 if(!cart.length)throw new Error('В этом заказе нет напитков.');
 const next=clone(state);next.cart=cart;next.slot=null;next.placeId=null;next.draftId=id();return next;
}
