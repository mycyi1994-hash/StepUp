// Optional Play distribution telemetry. No DB writes or reward decisions.
import { importPKCS8, SignJWT } from 'npm:jose@6.1.3'
import { classify, importChallengeKey, issueChallenge, PACKAGE, validChallenge } from './policy.mjs'

const env = (name: string) => Deno.env.get(name)?.trim() ?? ''
const result = (status: number, challenge?: string) => new Response(
  challenge ? JSON.stringify({ challenge }) : null,
  { status, headers: { 'Cache-Control': 'no-store', 'Content-Type': 'application/json' } },
)
const counts = { recognized: 0, other: 0, unbound: 0, unavailable: 0 }
function count(category: keyof typeof counts) {
  counts[category]++
  if (Object.values(counts).reduce((sum, n) => sum + n, 0) >= 10) {
    console.log(JSON.stringify({ play_observations: counts }))
    counts.recognized = counts.other = counts.unbound = counts.unavailable = 0
  }
}

async function requestJson(url: string, options: RequestInit) {
  const response = await fetch(url, { ...options, redirect: 'error', signal: AbortSignal.timeout(4500) })
  if (!response.ok) return null
  return response.json()
}

// Only the dedicated service account's short-lived Google access token is cached.
let cached: { value: string; until: number } | undefined
async function googleAccess(account: string): Promise<string> {
  if (cached && cached.until > Date.now()) return cached.value
  const identity = JSON.parse(account)
  const oauth = 'https://oauth2.googleapis.com/token'
  const assertion = await new SignJWT({ scope: 'https://www.googleapis.com/auth/playintegrity' })
    .setProtectedHeader({ alg: 'RS256', typ: 'JWT' })
    .setIssuer(identity.client_email).setAudience(oauth).setIssuedAt().setExpirationTime('5m')
    .sign(await importPKCS8(identity.private_key, 'RS256'))
  const token = await requestJson(oauth, {
    method: 'POST', body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion,
    }),
  })
  if (!token?.access_token) throw new Error('Google authentication unavailable')
  cached = { value: token.access_token, until: Date.now() + (Number(token.expires_in) - 90) * 1000 }
  return cached.value
}

// Bound the actual body even when an HTTP/2 gateway omits Content-Length.
async function readInput(request: Request) {
  if (!request.body) return null
  const decoder = new TextDecoder('utf-8', { fatal: true })
  let size = 0
  let text = ''
  for await (const chunk of request.body) {
    size += chunk.byteLength
    if (size > 65536) return null
    text += decoder.decode(chunk, { stream: true })
  }
  return JSON.parse(text + decoder.decode())
}

Deno.serve(async (request) => {
  if (request.method !== 'POST') return result(405)
  const credential = env('PLAY_ATTEST_SERVICE_ACCOUNT')
  const secret = env('PLAY_ATTEST_CHALLENGE_KEY')
  const certs = env('PLAY_ATTEST_CERT_SHA256').split(',').map(c => c.trim().replace(/=$/, ''))
  if (!credential || secret.length < 32 || !certs.every(c => /^[A-Za-z0-9_-]{43}$/.test(c))) return result(204)
  const authorization = request.headers.get('Authorization') ?? ''
  if (!/^Bearer \S+$/.test(authorization)) return result(401)
  const length = Number(request.headers.get('Content-Length'))
  if (length > 65536) return result(413)
  try {
    const user = await requestJson(env('SUPABASE_URL') + '/auth/v1/user', {
      headers: { Authorization: authorization, apikey: env('SUPABASE_ANON_KEY') },
    })
    if (!user?.id || user.is_anonymous || user.role !== 'authenticated') return result(401)
    const input = await readInput(request).catch(() => null)
    const version = input?.version
    if (!Number.isSafeInteger(version) || version < 1 || version > 2_100_000_000) return result(400)
    const key = await importChallengeKey(secret)
    if (input.action === 'challenge') return result(200, await issueChallenge(key, user.id, version))
    if (input.action !== 'observe' || typeof input.token !== 'string' || !input.token ||
        !await validChallenge(key, user.id, version, input.challenge)) return result(400)
    const access = await googleAccess(credential)
    const decoded = await requestJson(`https://playintegrity.googleapis.com/v1/${PACKAGE}:decodeIntegrityToken`, {
      method: 'POST',
      headers: { Authorization: 'Bearer ' + access, 'Content-Type': 'application/json' },
      body: JSON.stringify({ integrity_token: input.token }),
    })
    if (decoded?.tokenPayloadExternal) {
      count(await classify(decoded.tokenPayloadExternal, version, input.challenge, certs))
    } else count('unavailable')
    return result(204)
  } catch {
    count('unavailable')
    return result(204)
  }
})
