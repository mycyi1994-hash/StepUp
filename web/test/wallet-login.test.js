import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { readLaunch, startLogin, finishLogin, clearLogin } from '../wallet-login.js'

const page = 'https://stepupcrew.com/wallet'
const config = { supabaseUrl: 'https://test.invalid', supabaseKey: 'public' }
const uid = '11111111-1111-4111-8111-111111111111'
const ticket = '22222222-2222-4222-8222-222222222222'
const token = 'a.' + Buffer.from(JSON.stringify({ sub: uid, exp: 9999999999 })).toString('base64url') + '.c'
function store() {
  const map = new Map()
  return { setItem: (k, v) => map.set(k, v), getItem: k => map.get(k), removeItem: k => map.delete(k), map }
}

test('앱은 번호만 넘기고 웹은 별도 로그인 후 한 번만 계정 확인', async () => {
  const storage = store()
  const url = new URL(await startLogin(config, page, readLaunch('#launch=' + ticket), storage))
  assert.equal(url.searchParams.get('redirect_to'), page)
  assert.equal(url.searchParams.get('code_challenge_method'), 's256')
  assert.equal(url.href.includes(ticket), false)
  const calls = []
  const request = async (url, options) => {
    calls.push([url, options])
    return Response.json(calls.length === 1 ? { access_token: token } : true)
  }
  assert.equal(await finishLogin(config, 'callback', storage, request), token)
  assert.equal(storage.map.size, 0)
  assert.match(calls[0][0], /grant_type=pkce/)
  const verifier = JSON.parse(calls[0][1].body).code_verifier
  const challenge = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(verifier))
  assert.equal(Buffer.from(challenge).toString('base64url'), url.searchParams.get('code_challenge'))
  assert.equal(calls[1][1].headers.authorization, 'Bearer ' + token)
  assert.equal(calls[1][1].redirect, 'error')
  assert.deepEqual(JSON.parse(calls[1][1].body), { p_ticket: ticket })
  await assert.rejects(finishLogin(config, 'callback', storage, request))
  assert.equal(calls.length, 2)
})

test('다른 계정·만료·취소는 연결로 표시하지 않는다', async () => {
  const storage = store()
  const start = () => startLogin(config, page, { ticket }, storage)
  const paths = []
  const request = async url => {
    paths.push(url)
    return Response.json(url.includes('grant_type') ? { access_token: token } : false)
  }
  await start()
  await assert.rejects(finishLogin(config, 'code', storage, request))
  assert.match(paths[2], /logout\?scope=local/)
  await start()
  const [k, v] = [...storage.map][0]
  storage.setItem(k, JSON.stringify({ ...JSON.parse(v), expires: 0 }))
  await assert.rejects(finishLogin(config, 'expired', storage, request))
  await start()
  clearLogin(storage)
  await assert.rejects(finishLogin(config, 'cancelled', storage, request))
  assert.equal(paths.length, 3)
})

test('직접 로그인과 이전 앱의 계정 대조 · 앱 인증값으로 웹 세션을 만들지 않는다', async () => {
  const storage = store()
  assert.deepEqual(readLaunch('#t=' + token), { expected: uid })
  assert.throws(() => readLaunch('#access_token=' + token))
  assert.throws(() => readLaunch('#launch=bad'))
  await assert.rejects(startLogin(config, page + '/other', null, storage))
  await startLogin(config, page, null, storage)
  assert.equal(await finishLogin(config, 'callback', storage, async () => Response.json({ access_token: token })), token)
  assert.doesNotMatch(readFileSync(new URL('../wallet-src.js', import.meta.url), 'utf8'), /(?:session|local)Storage\.setItem/)
})

test('이전 앱으로 열어도 같은 계정만 허용하고, 중복 번호는 받지 않는다', async () => {
  const storage = store()
  assert.throws(() => readLaunch('#launch=' + ticket + '&launch=' + uid))
  const launch = readLaunch('#t=' + token)
  await startLogin(config, page + '.html', launch, storage)
  assert.equal(await finishLogin(config, 'code', storage, async () => Response.json({ access_token: token })), token)
  await startLogin(config, page, { expected: ticket }, storage)
  await assert.rejects(finishLogin(config, 'code', storage, async () => Response.json({ access_token: token })))
  assert.equal(storage.map.size, 0)
})
