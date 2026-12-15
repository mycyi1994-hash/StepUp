import { test } from 'node:test'
import assert from 'node:assert/strict'
import { existsSync, readFileSync } from 'node:fs'
import { profileRequest, profileMessage, verifyProfile } from '../link-address.js'
import { iosProfileMessage } from '../../attester/src/typed.js'

const user = '12345678-2222-3333-4444-aabbccddeeff'
const nonce = 'f'.repeat(32)
const address = '0x' + '1'.repeat(40)
const search = '?l=' + user + '.' + nonce

test('invalid or missing requests never open another page or login', () => {
  for (const s of ['', '?l=', '?l=a.b', search + '&next=x', search + '&l=x', search.slice(0, -1)]) {
    assert.equal(profileRequest(s), null)
  }
  assert.deepEqual(profileRequest(search), { user, nonce })
  const html = readFileSync(new URL('../link-address.html', import.meta.url), 'utf8')
  assert.doesNotMatch(html, /<a\b|<form|wallet\.js|wallet\.html|wallet-config|ga\.js/i)
  assert.match(html, /id="confirm" hidden/)
  // 주소 확인에는 보상이 없다(0148) — 페이지가 뽑기 · 선물을 말하지 않는다
  const js = readFileSync(new URL('../link-address.js', import.meta.url), 'utf8')
  assert.doesNotMatch(html + js, /뽑기|선물|\bdraws?\b|\bgift|reward/i)
})

test('profile confirmation matches worker message and uses only a personal signature', async () => {
  const calls = []
  const provider = { request: async call => {
    calls.push(call)
    return call.method === 'personal_sign' ? '0x1234' : [address]
  } }
  assert.equal(profileMessage(user, nonce), iosProfileMessage(user, nonce))
  await verifyProfile({ user, nonce }, provider, async (url, opts) => {
    assert.equal(url, 'https://stepup-attester.gana003.workers.dev/v2/profile/link')
    assert.equal(opts.credentials, 'omit')
    assert.equal(opts.redirect, 'error')
    assert.deepEqual(JSON.parse(opts.body), { user, nonce, address, signature: '0x1234' })
    return Response.json({ ok: true })
  })
  assert.deepEqual(calls.map(x => x.method), ['eth_requestAccounts', 'personal_sign'])
  assert.equal(Buffer.from(calls[1].params[0].slice(2), 'hex').toString(), iosProfileMessage(user, nonce))
  await assert.rejects(verifyProfile({ user, nonce }, provider, async () => Response.json({ ok: false })))
  await assert.rejects(verifyProfile({ user, nonce }, provider, async () => new Response(null, { status: 400 })))
})

test('the profile URL, verification route, message and browser policy stay in sync', () => {
  const read = path => readFileSync(new URL(path, import.meta.url), 'utf8')
  const android = read('../../app/build.gradle.kts')
  const wallet = read('../wallet-src.js')
  const worker = read('../../attester/src/index.js')
  const sql = read('../../supabase/migrations/0145_ios_wallet_profile.sql')
  const html = read('../link-address.html')
  const headers = read('../_headers')
  // main에는 iOS 앱이 없다. 기존 Android 경로는 항상 검사한다.
  assert.ok(android.includes('https://stepupcrew.com/wallet.html'))
  assert.ok(wallet.includes("'/v2/wallet/link-request'"))
  assert.ok(worker.includes("url.pathname === '/v2/wallet/link-request'"))
  if (existsSync(new URL('../../ios/StepUp', import.meta.url))) {
    const swift = read('../../ios/StepUp/Features/Profile/WalletAddressLink.swift')
    assert.ok(swift.includes('https://stepupcrew.com/link-address'))
    assert.doesNotMatch(swift, /wallet\.html/)
  }
  assert.match(html, /src="\/link-address\.js"/)
  assert.match(html, /href="\/link-address\.css"/)
  assert.ok(worker.includes("url.pathname === '/v2/profile/link'"))
  assert.ok(sql.includes(profileMessage('', '').split('\n')[0]))
  assert.match(html, /name="referrer" content="no-referrer"/)
  assert.match(headers, /\/link-address\*\n[^\n]*\n[^\n]*no-store\n[^\n]*connect-src https:\/\/stepup-attester\.gana003\.workers\.dev\/v2\/profile\/link;/)
})
