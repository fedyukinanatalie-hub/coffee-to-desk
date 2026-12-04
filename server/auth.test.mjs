import test from 'node:test';
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {once} from 'node:events';
import {createHash} from 'node:crypto';
import {configuration, createAuthHandler} from './auth.mjs';
const origin = 'https://coffee.example';
const config = configuration({AUTH_ENABLED:'true', AUTH_PUBLIC_ORIGIN:origin, YANDEX_CLIENT_ID:'test-client-id', AUTH_IDENTITY_KEY:'testing-only-not-a-real-secret-key-12345'});
const cookieValue = (res, name) => res.headers.getSetCookie().find(x=>x.startsWith(`${name}=`))?.split(';')[0];
async function fixture(t, options = {}) {
  const calls = [];
  const provider = async (url, opts) => {
    calls.push({url, opts});
    if (url.endsWith('/token')) return new Response(JSON.stringify({access_token:'test-provider-token'}));
    return new Response(JSON.stringify({id:'provider-subject-1', client_id:config.clientId, default_email:'must-not-persist@example.test'}));
  };
  const handler = createAuthHandler({config, fetchImpl:provider, ...options});
  const server = createServer(handler).listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(()=>new Promise(resolve=>server.close(resolve)));
  const base = `http://127.0.0.1:${server.address().port}`;
  const request = (path, opts={}) => fetch(base+path,{redirect:'manual',...opts});
  const start = async () => {
    const response = await request('/auth/yandex/start',{method:'POST',headers:{Origin:origin}});
    const json = await response.json();
    return {response, auth:new URL(json.authorizeUrl), flowCookie:cookieValue(response,'__Host-coffee-flow')};
  };
  return {request, start, calls};
}

test('configuration fails closed for missing secrets, HTTP and URLs with paths',()=>{
  assert.equal(configuration({}).enabled,false);
  for(const value of ['http://coffee.example','https://coffee.example/path','https://u:p@coffee.example','https://coffee.example?x=1'])assert.equal(configuration({AUTH_ENABLED:'true',AUTH_PUBLIC_ORIGIN:value,YANDEX_CLIENT_ID:'test-client',AUTH_IDENTITY_KEY:'x'.repeat(32)}).enabled,false);
  assert.equal(config.enabled,true);
});
test('unconfigured service never redirects to provider or accepts client identity',async t=>{
  const f=await fixture(t,{config:configuration({})});
  assert.equal((await f.request('/auth/yandex/start',{method:'POST'})).status,503);
  assert.equal((await f.request('/me?userId=admin')).status,503);
  assert.equal(f.calls.length,0);
});
test('start requires exact origin, creates PKCE and secure browser-bound state',async t=>{
  const f=await fixture(t);
  for(const headers of [{},{Origin:'https://evil.example'}])assert.equal((await f.request('/auth/yandex/start',{method:'POST',headers})).status,403);
  const s=await f.start();
  assert.equal(s.auth.origin,'https://oauth.yandex.ru');
  assert.equal(s.auth.searchParams.get('code_challenge_method'),'S256');
  assert.equal(s.auth.searchParams.get('redirect_uri'),origin+'/auth/yandex/callback');
  assert.ok(s.auth.searchParams.get('state').length>=32);
  assert.match(s.response.headers.get('set-cookie'),/HttpOnly; Secure; SameSite=Lax/);
  assert.equal(s.auth.searchParams.has('client_secret'),false);
  assert.equal(s.auth.searchParams.has('scope'),false);
});
test('callback rejects forged/missing browser state and duplicate state before provider calls',async t=>{
  const f=await fixture(t),s=await f.start(),state=s.auth.searchParams.get('state');
  for(const [query,cookie] of [[`state=${state}&code=x`,''],['state=forged&code=x',s.flowCookie],[`state=${state}&state=${state}&code=x`,s.flowCookie]]){
    assert.equal((await f.request('/auth/yandex/callback?'+query,{headers:{Cookie:cookie}})).status,400);
  }
  assert.equal(f.calls.length,0);
});
test('valid callback exchanges verified identity, rotates session, prevents replay and logout revokes',async t=>{
  const f=await fixture(t),s=await f.start();
  const path='/auth/yandex/callback?'+new URLSearchParams({state:s.auth.searchParams.get('state'),code:'provider-code'});
  const response=await f.request(path,{headers:{Cookie:s.flowCookie}});
  assert.equal(response.status,303);assert.equal(response.headers.get('location'),origin+'/');
  const session=cookieValue(response,'__Host-coffee-session');assert.ok(session);
  const verifier=f.calls[0].opts.body.get('code_verifier');
  assert.equal(createHash('sha256').update(verifier).digest('base64url'),s.auth.searchParams.get('code_challenge'));
  assert.equal(f.calls[1].opts.headers.Authorization,'OAuth test-provider-token');
  assert.equal((await f.request(path,{headers:{Cookie:s.flowCookie}})).status,400);
  const me=await f.request('/me',{headers:{Cookie:session}});const data=await me.json();
  assert.match(data.id,/^[a-f0-9]{64}$/);assert.equal(JSON.stringify(data).includes('provider-subject'),false);assert.equal(JSON.stringify(data).includes('email'),false);
  assert.equal((await f.request('/me?userId='+data.id)).status,401);
  assert.equal((await f.request('/session/logout',{method:'POST',headers:{Cookie:session,Origin:'https://evil.example'}})).status,403);
  assert.equal((await f.request('/session/logout',{method:'POST',headers:{Cookie:session,Origin:origin}})).status,200);
  assert.equal((await f.request('/me',{headers:{Cookie:session}})).status,401);
});
test('denial consumes flow, expiry rejects flow, and flow capacity is bounded',async t=>{
  let now=0;const f=await fixture(t,{now:()=>now,capacity:1}),s=await f.start();
  assert.equal((await f.request('/auth/yandex/start',{method:'POST',headers:{Origin:origin}})).status,429);
  const query=new URLSearchParams({state:s.auth.searchParams.get('state'),error:'access_denied'});
  assert.equal((await f.request('/auth/yandex/callback?'+query,{headers:{Cookie:s.flowCookie}})).status,400);
  const s2=await f.start();now=300_001;
  assert.equal((await f.request('/auth/yandex/callback?'+new URLSearchParams({state:s2.auth.searchParams.get('state'),code:'x'}),{headers:{Cookie:s2.flowCookie}})).status,400);
  assert.equal(f.calls.length,0);
});
test('wrong provider client ID and network failure create no session or leak provider errors',async t=>{
  for(const fetchImpl of [async()=>new Response(JSON.stringify({access_token:'x',id:'user',client_id:'other-app'})),async()=>{throw new Error('secret-token') }]){
    const f=await fixture(t,{fetchImpl}),s=await f.start();
    const response=await f.request('/auth/yandex/callback?'+new URLSearchParams({state:s.auth.searchParams.get('state'),code:'x'}),{headers:{Cookie:s.flowCookie}});
    assert.equal(response.status,502);assert.equal(cookieValue(response,'__Host-coffee-session'),undefined);
    assert.deepEqual(await response.json(),{error:'identity_provider_unavailable'});
  }
});
test('expired server session is rejected even when cookie remains',async t=>{
  let now=0;const f=await fixture(t,{now:()=>now}),s=await f.start();
  const r=await f.request('/auth/yandex/callback?'+new URLSearchParams({state:s.auth.searchParams.get('state'),code:'x'}),{headers:{Cookie:s.flowCookie}});
  now=8*60*60_000+1;
  assert.equal((await f.request('/me',{headers:{Cookie:cookieValue(r,'__Host-coffee-session')}})).status,401);
});
test('new authentication revokes old session, duplicate security cookie is rejected',async t=>{
  const f=await fixture(t);
  async function login(existing='') {
    const s=await f.start();
    const r=await f.request('/auth/yandex/callback?'+new URLSearchParams({state:s.auth.searchParams.get('state'),code:'x'}),{headers:{Cookie:[s.flowCookie,existing].filter(Boolean).join('; ')}});
    assert.equal(r.status,303);return cookieValue(r,'__Host-coffee-session');
  }
  const old=await login(),fresh=await login(old);
  assert.notEqual(old,fresh);
  assert.equal((await f.request('/me',{headers:{Cookie:old}})).status,401);
  assert.equal((await f.request('/me',{headers:{Cookie:fresh}})).status,200);
  assert.equal((await f.request('/me',{headers:{Cookie:`${fresh}; ${fresh}`}})).status,401);
});
