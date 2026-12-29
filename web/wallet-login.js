// 앱의 세션과 웹의 세션은 분리한다. 웹 탭에는 로그인 왕복 중에만 PKCE 검증값을 둔다.
import { jwtClaims } from './wallet-core.js'

const flowKey = 'stepup.wallet.login.v1'
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/
const failure = () => new Error('지갑을 열지 못했습니다. 앱에서 다시 열고 같은 계정으로 로그인해 주세요.')
const toBase64url = bytes => btoa(String.fromCharCode(...bytes)).replaceAll('+', '-').replaceAll('/', '_').replace(/=+$/, '')

export function readLaunch(hash) {
  if (!hash) return null
  const params = new URLSearchParams(hash.replace(/^#/, ''))
  if ([...params.keys()].length !== 1) throw failure()
  const ticket = params.get('launch')
  if (uuid.test(ticket)) return { ticket }
  // 이전 앱에서 건네는 정보는 계정 대조에만 쓰고 로그인 수단으로 받지 않는다.
  if (params.has('t')) {
    const expected = jwtClaims(params.get('t'))?.sub
    if (uuid.test(expected)) return { expected }
  }
  throw failure()
}

export async function startLogin(config, page, launch, storage) {
  if (!['https://stepupcrew.com/wallet', 'https://stepupcrew.com/wallet.html'].includes(page)) throw failure()
  const verifier = toBase64url(crypto.getRandomValues(new Uint8Array(32)))
  const challenge = toBase64url(new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(verifier))))
  storage.setItem(flowKey, JSON.stringify({ verifier, launch, expires: Date.now() + 300000 }))
  const url = new URL('/auth/v1/authorize', config.supabaseUrl)
  url.search = new URLSearchParams({
    provider: 'google', redirect_to: page, code_challenge: challenge, code_challenge_method: 's256',
  })
  return url.href
}

export function clearLogin(storage) {
  storage.removeItem(flowKey)
}

export async function finishLogin(config, code, storage, request = fetch) {
  const raw = storage.getItem(flowKey)
  clearLogin(storage)
  if (!raw || !code) throw failure()
  const { verifier, launch, expires } = JSON.parse(raw)
  if (!Number.isFinite(expires) || expires <= Date.now() || !/^[a-zA-Z0-9_-]{43}$/.test(verifier)) throw failure()
  const post = (path, body, authorization) => request(new URL(path, config.supabaseUrl).href, {
    method: 'POST', redirect: 'error', cache: 'no-store', credentials: 'omit',
    headers: { apikey: config.supabaseKey, 'content-type': 'application/json', ...(authorization ? { authorization } : {}) },
    body: JSON.stringify(body),
  })
  const reply = await post('/auth/v1/token?grant_type=pkce', { auth_code: code, code_verifier: verifier })
  if (!reply.ok) throw failure()
  const token = (await reply.json()).access_token
  const claims = jwtClaims(token)
  if (!uuid.test(claims?.sub) || !Number.isFinite(claims?.exp) || claims.exp * 1000 <= Date.now()) throw failure()
  if (launch) {
    try {
      if (uuid.test(launch.ticket)) {
        const check = await post('/rest/v1/rpc/wallet_page_finish', { p_ticket: launch.ticket }, 'Bearer ' + token)
        if (!check.ok || (await check.json()) !== true) throw failure()
      } else if (launch.expected !== claims.sub) throw failure()
    } catch {
      await post('/auth/v1/logout?scope=local', {}, 'Bearer ' + token).catch(() => {})
      throw failure()
    }
  }
  return token
}
